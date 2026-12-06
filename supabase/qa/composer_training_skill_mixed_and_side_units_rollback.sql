-- Transactional opt-in integration qualification; DO NOT apply as migration.
-- The active runtime is restored by ROLLBACK.
begin;
create function public.week_composer_training_skill_candidate_v1(p_user_id uuid,p_context jsonb)
returns jsonb language plpgsql stable security invoker set search_path to public,pg_temp
as $candidate$
declare
 prefs jsonb:=public.week_composer_preferences_v1(p_context);
 env text:=upper(coalesce(p_context->>'environment_code',''));
 focus text:=coalesce(p_context->>'focus','');
 m int:=(p_context->>'block_minutes')::int;
 duration int:=(p_context->>'session_minutes')::int;
 readiness text:=public.normalize_session_readiness(coalesce(p_context->>'readiness','normal'));
 intent text:=coalesce(p_context->>'progression_intent','MAINTAIN');
 chosen jsonb:=p_context->'exercises';
 equipment text[]; pain text[]; inventory jsonb; max_complexity int; region text;
 x jsonb; row_e record; v_id text; seen text[]:='{}';
 stimulus jsonb; dose jsonb; unit jsonb; base_doses jsonb:='[]'; out_ex jsonb; v_name text;
 max_sets int; sets int; rest_s numeric; unit_count int; lo numeric; hi numeric; target numeric;
 active_s numeric; recovery_s numeric; transition_s numeric; side_s numeric; change_rest_s numeric;
 setup_s numeric; load_s numeric; elapsed numeric; candidate jsonb; gate jsonb; projection jsonb; envelope jsonb; allowance jsonb;
 previous_dose jsonb; best jsonb; best_elapsed numeric; trials jsonb:='[]'; v_reason text;
begin
 if auth.uid() is null or auth.uid()<>p_user_id then raise exception 'FORBIDDEN_TRAINING_SKILL_CANDIDATE' using errcode='42501'; end if;
 if prefs->>'skill_target_path_key' is not null or env not in ('HOME','BOX') or focus<>'Strength' then
   return jsonb_build_object('status','NOT_APPLICABLE','reason','PRESERVE_EXISTING_SKILL_CONTRACT');
 end if;
 if m is null or m not between 2 and 90 or duration is null or duration not between 20 and 90 or m>duration
  or jsonb_typeof(chosen) is distinct from 'array' or jsonb_array_length(chosen) not between 1 and 8 then
   return jsonb_build_object('status','REJECTED','reason','INVALID_STRENGTH_CONTEXT');
 end if;
 select coalesce(array_agg(value),'{}') into equipment from jsonb_array_elements_text(coalesce(p_context->'equipment_names','[]'));
 select coalesce(array_agg(value),'{}') into pain from jsonb_array_elements_text(coalesce(p_context->'pain_zones','[]'));
 inventory:=public.resolve_user_equipment_inventory(p_user_id,equipment,'c4-final-default');
 max_complexity:=public.c4_user_max_swap_complexity(p_user_id,readiness);
 region:=case when jsonb_array_length(prefs->'preferred_regions')=1 then prefs#>>'{preferred_regions,0}' else null end;
 -- Retain the current Skill context predicates; Strength alone is insufficient.
 for x in select value from jsonb_array_elements(chosen) loop
   v_id:=x->>'id';
   select e.id,e.technical_complexity,e.warmup_only into row_e from public.exercises e where e.id=v_id;
   if row_e.id is null or v_id=any(seen) then return jsonb_build_object('status','REJECTED','reason','INVALID_OR_DUPLICATE_EXERCISE','exercise_id',v_id); end if;
   seen:=array_append(seen,v_id);
   if not public.exercise_environment_eligible_v1(v_id,env)
      or not public.exercise_equipment_compatible(v_id,inventory)
      or not public.exercise_safe_for_zones(v_id,public.normalize_body_zone_ids(pain))
      or coalesce(row_e.technical_complexity,99)>max_complexity
      or coalesce(row_e.warmup_only,false) then
      return jsonb_build_object('status','REJECTED','reason','SKILL_CONTEXT_INCOMPATIBLE','exercise_id',v_id);
   end if;
 end loop;

 -- Existing C4 strength policy: minimum two sets in the existing finalizer;
 -- maximum from C4 policy and recovery from C3 policy, never new constants.
 select (config#>>'{mechanic_defaults,strength_max_sets}')::int into max_sets
 from public.session_engine_policy where policy_key='c4-final-default';
 select (config#>>'{operational_assumptions,strength_rest_seconds}')::numeric into rest_s
 from public.session_engine_policy where policy_key='c3-sim-default';
 if max_sets is null or max_sets<2 or rest_s is null or rest_s<0 then
   return jsonb_build_object('status','REJECTED','reason','MISSING_STRENGTH_POLICY');
 end if;
 stimulus:=public.build_session_stimulus_target(focus,duration,readiness,region,intent,'c1-default');
 -- C2 owns the dose; existing #57 projection selects an exact target without
 -- inventing a quantity or altering the range. Ambiguous units fail closed.
 for x in select value from jsonb_array_elements(chosen) loop
   v_id:=x->>'id';
   select coalesce(e.display_name,e.name) into v_name from public.exercises e where e.id=v_id;
   dose:=public.m72_execution_target_prescription(public.c2_solver_prescription(p_user_id,v_id,stimulus,'STRENGTH',intent,inventory));
   unit_count:=num_nonnulls(dose->>'execution_target_reps',dose->>'execution_target_duration_seconds',dose->>'execution_target_distance_meters',dose->>'execution_target_count');
   if unit_count<>1 or dose->>'execution_target_count' is not null then
     return jsonb_build_object('status','REJECTED','reason','UNSUPPORTED_OR_AMBIGUOUS_UNIT','exercise_id',v_id);
   end if;
   if dose->>'execution_target_reps' is not null then
     lo:=(dose->>'reps_min')::numeric; hi:=(dose->>'reps_max')::numeric; target:=(dose->>'execution_target_reps')::numeric;
     dose:=dose||jsonb_build_object('reps',target);
   elsif dose->>'execution_target_duration_seconds' is not null then
     lo:=(dose->>'duration_seconds_min')::numeric; hi:=(dose->>'duration_seconds_max')::numeric; target:=(dose->>'execution_target_duration_seconds')::numeric;
     dose:=dose||jsonb_build_object('duration_seconds',target);
   else
     lo:=(dose->>'distance_meters_min')::numeric; hi:=(dose->>'distance_meters_max')::numeric; target:=(dose->>'execution_target_distance_meters')::numeric;
     dose:=dose||jsonb_build_object('distance_meters',target);
   end if;
   if target is null or target<=0 or trunc(target)<>target or lo is null or hi is null or target not between lo and hi then
     return jsonb_build_object('status','REJECTED','reason','TARGET_OUTSIDE_C2_BOUNDS','exercise_id',v_id);
   end if;
   dose:=public.week_composer_manual_exercise_v1(v_id,dose||jsonb_build_object('block_mechanic','SETS_REPS'),'{}'::jsonb,'SKILL',null);
   unit:=public.c3_unit_estimate(v_id,dose,'c3-sim-default');
   if unit->>'estimate_basis'='fallback_20_seconds'
    or (dose->>'execution_target_reps' is not null and (unit->>'reps_each')::numeric is distinct from target)
    or (dose->>'execution_target_duration_seconds' is not null and (unit->>'duration_seconds')::numeric is distinct from target)
    or (dose->>'execution_target_distance_meters' is not null and (unit->>'distance_meters')::numeric is distinct from target) then
      return jsonb_build_object('status','REJECTED','reason','C3_EXECUTION_UNIT_DRIFT','exercise_id',v_id);
   end if;
   base_doses:=base_doses||jsonb_build_array(jsonb_build_object('id',v_id,'exercise_id',v_id,'name',v_name,'prescription',dose,'unit_estimate',unit));
 end loop;
 -- The same C4 set bounds are explored against the actual sequential Player
 -- contract, rather than its historical round-style rest approximation.
 for sets in 2..max_sets loop
   active_s:=0; recovery_s:=0; transition_s:=0; side_s:=0; change_rest_s:=0;
   previous_dose:=null; out_ex:='[]';
   for x in select value from jsonb_array_elements(base_doses) loop
     dose:=x->'prescription'; unit:=x->'unit_estimate';
     dose:=dose||jsonb_build_object('sets',sets,'rest_seconds',rest_s,'rest_between_sets_seconds',rest_s,
       'block_role','skill','source','COMPOSER_TRAINING_SKILL_V1',
       'composer_skill_version','C4_COMPOSER_TRAINING_SKILL_V1',
       'finalized',true,'duration_budget_minutes',m,
       'text',sets||' × '||case when dose->>'execution_target_reps' is not null then (dose->>'execution_target_reps')||' reps'||case when dose->>'reps_semantics'='per_side' then ' / côté' else '' end
         when dose->>'execution_target_duration_seconds' is not null then (dose->>'execution_target_duration_seconds')||' s'||case when dose->>'duration_semantics'='per_side' then ' / côté' else '' end
         else (dose->>'execution_target_distance_meters')||' m'||case when dose->>'distance_semantics'='per_side' then ' / côté' else '' end end||' · repos '||rest_s||' s');
     active_s:=active_s+sets*(unit->>'estimated_active_work_seconds')::numeric;
     transition_s:=transition_s+sets*(unit->>'estimated_transition_seconds')::numeric;
     recovery_s:=recovery_s+greatest(0,sets-1)*rest_s;
     if (dose->>'execution_target_reps' is not null and dose->>'reps_semantics'='per_side') or
        (dose->>'execution_target_duration_seconds' is not null and dose->>'duration_semantics'='per_side') or
        (dose->>'execution_target_distance_meters' is not null and dose->>'distance_semantics'='per_side') then
       side_s:=side_s+sets*greatest(0,coalesce((dose->>'rest_between_sides_seconds')::numeric,0));
     end if;
     if previous_dose is not null then
       change_rest_s:=change_rest_s+greatest(0,coalesce((previous_dose->>'rest_between_exercises_seconds')::numeric,0));
     end if;
     previous_dose:=dose;
     out_ex:=out_ex||jsonb_build_array(x||jsonb_build_object('prescription',dose));
   end loop;
   allowance:=public.ugerod_estimate_block_elapsed_v1(jsonb_build_object('block_key','skill','mechanic','SETS_REPS','duration_minutes',m,'exercises',out_ex));
   setup_s:=coalesce((allowance->>'setup_seconds')::numeric,0);
   load_s:=coalesce((allowance->>'load_adjustment_seconds')::numeric,0);
   elapsed:=ceil(active_s+recovery_s+transition_s+side_s+change_rest_s+setup_s+load_s);
   v_reason:=null;
   if elapsed>m*60 then v_reason:='EXACT_ELAPSED_OVER_BUDGET'; end if;
   candidate:=jsonb_build_object('mechanic','SETS_REPS','exercises',out_ex,
     'c4_final',jsonb_build_object('feasible',true,'predicted_volume',jsonb_build_object('active_work_seconds',active_s),
       'mechanic_json',jsonb_build_object('parameters',jsonb_build_object('sets',sets))));
   if v_reason is null then
     gate:=public.c4_candidate_quality_gate(candidate,readiness,focus,pain,inventory,max_complexity,'c4-final-default');
     if not coalesce((gate->>'pass')::boolean,false) then v_reason:='C4_QUALITY_GATE'; end if;
   end if;
   if v_reason is null then
     projection:=public.c4_candidate_workload_projection_v1(candidate,'c3-sim-default');
     envelope:=public.c4_athlete_workload_envelope_v1(p_user_id,m,focus,readiness,intent,jsonb_array_length(out_ex));
     if (projection->>'weighted_work_seconds')::numeric>(envelope->>'max_weighted_work_seconds')::numeric
        or (projection->>'max_single_exercise_weighted_seconds')::numeric>(envelope->>'max_single_exercise_weighted_seconds')::numeric then
       v_reason:='C4_ATHLETE_WORKLOAD_ENVELOPE';
     end if;
   end if;
   trials:=trials||jsonb_build_array(jsonb_build_object('sets',sets,'seconds',elapsed,'accepted',v_reason is null,'reason',v_reason));
   if v_reason is null and (best is null or elapsed>best_elapsed) then
     best_elapsed:=elapsed;
     best:=jsonb_build_object('status','CANDIDATE','source','C2+C4_STRENGTH_POLICY+C3_EXACT_UNITS',
       'version','COMPOSER_TRAINING_SKILL_CANDIDATE_V1','exercises',out_ex,'quality_gate',gate,
       'workload_projection',projection,'workload_envelope',envelope,
       'time',jsonb_build_object('budget_seconds',m*60,'prescribed_seconds',elapsed,
         'utilization_percent',round(elapsed*100.0/(m*60),2),'unused_seconds',m*60-elapsed,
         'components',jsonb_build_object('active_seconds',active_s,'rest_between_sets_seconds',recovery_s,
           'rest_between_sides_seconds',side_s,'rest_between_exercises_seconds',change_rest_s,
           'c3_transition_seconds',transition_s,'setup_seconds',setup_s,'load_adjustment_seconds',load_s),
         'estimate_version','COMPOSER_SEQUENTIAL_C3_V1','operational_allowances_are_estimates',true),
       'ready_for_player',false,'requires_session_workload_validation',true);
   end if;
 end loop;
 if best is null then return jsonb_build_object('status','REJECTED','reason','NO_FEASIBLE_SET_COUNT','set_trials',trials); end if;
 return best||jsonb_build_object('set_trials',trials);
end
$candidate$;

-- Ranked shortlist input (from the current Composer ranker), bounded by the
-- existing eight-item Strength payload limit, not a sporting exercise quota.
-- Compare each prefix, including a single movement, without mutating manual choices.
create function public.week_composer_training_skill_autopick_v1(p_user_id uuid,p_context jsonb)
returns jsonb language plpgsql stable security invoker set search_path to public,pg_temp
as $autopick$
declare
 candidates jsonb:=p_context->'candidates'; subset jsonb; plan jsonb; best jsonb;
 trials jsonb:='[]'; n int; gap numeric; best_gap numeric;
begin
 if auth.uid() is null or auth.uid()<>p_user_id then raise exception 'FORBIDDEN_TRAINING_SKILL_AUTOPICK' using errcode='42501'; end if;
 if jsonb_typeof(candidates) is distinct from 'array' or jsonb_array_length(candidates) not between 1 and 8 then
   return jsonb_build_object('status','REJECTED','reason','INVALID_RANKED_SHORTLIST');
 end if;
 if exists(select 1 from jsonb_array_elements(candidates) x where nullif(x->>'id','') is null)
 or (select count(distinct x->>'id') from jsonb_array_elements(candidates) x)<>jsonb_array_length(candidates) then
   return jsonb_build_object('status','REJECTED','reason','INVALID_RANKED_SHORTLIST');
 end if;
 for n in 1..jsonb_array_length(candidates) loop
   select jsonb_agg(value order by ord) into subset from jsonb_array_elements(candidates) with ordinality t(value,ord) where ord<=n;
   plan:=public.week_composer_training_skill_candidate_v1(p_user_id,p_context||jsonb_build_object('exercises',subset));
   if plan->>'status'='NOT_APPLICABLE' then return plan; end if;
   trials:=trials||jsonb_build_array(jsonb_build_object('count',n,'status',plan->>'status','reason',plan->>'reason','time',plan->'time'));
   if plan->>'status'='CANDIDATE' then
     gap:=(plan#>>'{time,unused_seconds}')::numeric;
     if best is null or gap<best_gap then best:=plan;best_gap:=gap;end if;
   end if;
 end loop;
 if best is null then return jsonb_build_object('status','NEEDS_RECOMPOSITION','reason','NO_FEASIBLE_RANKED_PREFIX','trials',trials); end if;
 return best||jsonb_build_object('selection_version','COMPOSER_TRAINING_SKILL_PREFIX_V1',
   'selected_exercise_count',jsonb_array_length(best->'exercises'),'trials',trials,
   'selection_scope','RANKED_PREFIX_ONLY','ready_for_player',false);
end
$autopick$;

-- Internal DEV functions: no direct access from the API until integration is qualified.
revoke all on function public.week_composer_training_skill_candidate_v1(uuid,jsonb) from public,anon,authenticated;
revoke all on function public.week_composer_training_skill_autopick_v1(uuid,jsonb) from public,anon,authenticated;
CREATE OR REPLACE FUNCTION public.week_composer_skill_context_v1(p_draft jsonb, p_block jsonb, p_equipment text[], p_pain text[] DEFAULT '{}'::text[], p_readiness text DEFAULT 'normal'::text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
 select public.week_composer_outdoor_context_v1(p_draft)||jsonb_build_object('preferences',public.week_composer_preferences_v1(p_draft),
   'session_minutes',p_draft->'duration_minutes','block_minutes',p_block->'minutes',
   'training_skill_version',p_draft->'training_skill_version',
   'environment_code',p_draft->'environment_code','focus',p_draft#>'{intent,focus}',
   'progression_intent',coalesce(p_draft->>'progression_intent','MAINTAIN'),
   'equipment_names',to_jsonb(coalesce(p_equipment,'{}')),'pain_zones',to_jsonb(coalesce(p_pain,'{}')),
   'readiness',p_readiness,'exercises',p_block->'exercises',
   'wod_exercises',coalesce((select jsonb_agg(jsonb_build_object('exercise_id',ex->>'id'))
     from jsonb_array_elements(p_draft#>'{architecture,blocks}') b,
       jsonb_array_elements(b->'exercises') ex where b->>'type'='WOD'),'[]'::jsonb));
$function$;
CREATE OR REPLACE FUNCTION public.week_composer_skill_authority_v1(p_user_id uuid, p_context jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
 prefs jsonb:=public.week_composer_preferences_v1(p_context);
 target text:=prefs->>'skill_target_path_key';
 minutes int:=(p_context->>'block_minutes')::int;
 duration int:=(p_context->>'session_minutes')::int;
 env text:=upper(coalesce(p_context->>'environment_code','HOME'));
 readiness text:=public.normalize_session_readiness(coalesce(p_context->>'readiness','normal'));
 intent text:=coalesce(p_context->>'progression_intent','MAINTAIN');
 chosen jsonb:=coalesce(p_context->'exercises','[]'::jsonb);
 propose boolean:=coalesce((p_context->>'propose')::boolean,false);
 equipment text[]; pain text[]; inventory jsonb; complexity int; region text;
 plan jsonb; b jsonb; ex jsonb; sol jsonb; contract jsonb; pres jsonb;
 output jsonb:='[]'::jsonb; ids text[]:='{}'; target_ids text[]; chosen_ids text[];
 elapsed numeric:=0; x record; alloc int; stimulus jsonb;
begin
 if auth.uid() is null or auth.uid()<>p_user_id then raise exception 'FORBIDDEN_COMPOSER_SKILL' using errcode='42501'; end if;
 if minutes is null or minutes not between 2 and 90 or duration is null or duration not between 20 and 90
   or minutes>duration or env not in ('HOME','BOX','GYM','OUTDOOR') or jsonb_typeof(chosen)<>'array' then
   raise exception 'INVALID_COMPOSER_SKILL_CONTEXT';
 end if;
 -- Temporary qualification of a versioned opt-in. Never routes old drafts.
 if p_context->>'training_skill_version'='C4_COMPOSER_TRAINING_SKILL_V1' and target is null and env in ('HOME','BOX') and p_context->>'focus'='Strength' then
   if propose and jsonb_typeof(p_context->'candidates')='array' then
     plan:=public.week_composer_training_skill_autopick_v1(p_user_id,p_context);
   else
     plan:=public.week_composer_training_skill_candidate_v1(p_user_id,p_context);
   end if;
   if plan->>'status'<>'CANDIDATE' then return plan||jsonb_build_object('status','NEEDS_RECOMPOSITION','block_type','SKILL'); end if;
   return plan||jsonb_build_object('status','READY','block_type','SKILL','minutes',minutes,'qa_only',true);
 end if;
 if jsonb_array_length(chosen)>3 then
   return jsonb_build_object('status','NEEDS_RECOMPOSITION','reason','SKILL_MAX_THREE_EXERCISES','block_type','SKILL');
 end if;
 select coalesce(array_agg(value),'{}') into equipment from jsonb_array_elements_text(coalesce(p_context->'equipment_names','[]'));
 select coalesce(array_agg(value),'{}') into pain from jsonb_array_elements_text(coalesce(p_context->'pain_zones','[]'));
 inventory:=public.resolve_user_equipment_inventory(p_user_id,equipment,'c4-final-default');
 complexity:=public.c4_user_max_swap_complexity(p_user_id,readiness);
 region:=case when jsonb_array_length(prefs->'preferred_regions')=1 then prefs#>>'{preferred_regions,0}' else null end;
 stimulus:=public.build_session_stimulus_target(coalesce(p_context->>'focus','General Fitness'),duration,readiness,region,intent,'c1-default');
 -- An automatic new Outdoor Gym selection comes from the existing street producer.
 if env='OUTDOOR' and p_context->>'outdoor_engine_version'='COMPOSER_OUTDOOR_V1' and target is null
   and propose and coalesce((p_context->>'automatic_selection')::boolean,false) then
   plan:=public.outdoor_build_street_gym_block_v1(p_user_id,pain,inventory,complexity,'Intermédiaire',minutes,intent);
   if plan->>'status' is distinct from 'READY' then
     return jsonb_build_object('status','NEEDS_RECOMPOSITION','reason','OUTDOOR_GYM_UNAVAILABLE','block_type','SKILL'); end if;
   chosen:=plan->'exercises';
 end if;
 if target is not null then
   if not exists(select 1 from public.skill_paths where path_key=target and active) then
     return jsonb_build_object('status','NEEDS_RECOMPOSITION','reason','SKILL_TARGET_UNAVAILABLE','block_type','SKILL');
   end if;
   -- The existing path engine owns entry step, trajectory and progression.
   -- The explicit request narrows its catalogue, not the athlete's mastery.
   plan:=jsonb_build_object('status','READY','stimulus',stimulus,
     'architecture',jsonb_build_object('requested_skill_path_key',target,'preferred_regions',prefs->'preferred_regions',
       'skill_practice_only',true,'skill_reason','composer_learning'),
     'blocks',jsonb_build_array(jsonb_build_object('block_key','skill','duration_minutes',minutes,'exercises','[]'::jsonb),
       jsonb_build_object('block_key','wod','exercises',coalesce(p_context->'wod_exercises','[]'::jsonb))));
   plan:=public.c4_apply_skill_path_v2(p_user_id,plan,pain,inventory,region,complexity,intent,readiness);
   if plan#>>'{architecture,skill_path,path_key}' is distinct from target then
     return jsonb_build_object('status','NEEDS_RECOMPOSITION','reason','SKILL_TARGET_NOT_FEASIBLE','block_type','SKILL',
       'details',plan#>'{architecture,skill_path}');
   end if;
   plan:=public.c4_apply_skill_curriculum_v3(p_user_id,plan,pain,inventory,complexity,intent,readiness);
   select value into b from jsonb_array_elements(plan->'blocks') where value->>'block_key'='skill';
   if b is null or jsonb_array_length(b->'exercises') not between 1 and 3 then
     return jsonb_build_object('status','NEEDS_RECOMPOSITION','reason','SKILL_LESSON_EXCEEDS_THREE','block_type','SKILL',
       'required_exercises',b->'exercises'); -- Never truncate a required lesson.
   end if;
   select array_agg(value->>'exercise_id' order by ord) into target_ids
     from jsonb_array_elements(b->'exercises') with ordinality e(value,ord);
   select array_agg(value->>'id' order by ord) into chosen_ids
     from jsonb_array_elements(chosen) with ordinality e(value,ord);
   if not propose and chosen_ids is distinct from target_ids then
     return jsonb_build_object('status','NEEDS_RECOMPOSITION','reason','SKILL_LESSON_CHANGED','block_type','SKILL',
       'required_exercises',b->'exercises');
   end if;
   chosen:=b->'exercises';
 else
   if jsonb_array_length(chosen)<1 then raise exception 'SKILL_EXERCISES_REQUIRED'; end if;
   b:=jsonb_build_object('block_key','skill','block_name','Skill','duration_minutes',minutes);
 end if;
 alloc:=floor(minutes*60.0/greatest(1,jsonb_array_length(chosen)))::int;
 for ex in select value from jsonb_array_elements(chosen) loop
   select e.* into x from public.exercises e where id=coalesce(ex->>'exercise_id',ex->>'id');
   if x.id is null or x.id=any(ids) then raise exception 'INVALID_SKILL_EXERCISE'; end if;
   ids:=array_append(ids,x.id);
   if env='OUTDOOR' and p_context->>'outdoor_engine_version'='COMPOSER_OUTDOOR_V1' and target is null
     and not exists(select 1 from public.outdoor_street_exercise_catalog_v1 c where c.exercise_id=x.id and c.active
       and c.street_role in ('PULL','PUSH','SUPPORT','PREP','LEGS')) then
     return jsonb_build_object('status','NEEDS_RECOMPOSITION','reason','OUTDOOR_GYM_CATALOG_REQUIRED','block_type','SKILL','exercise_id',x.id); end if;
   if not public.exercise_environment_eligible_v1(x.id,env)
     or not public.exercise_equipment_compatible(x.id,inventory)
     or not public.exercise_safe_for_zones(x.id,public.normalize_body_zone_ids(pain))
     or coalesce(x.technical_complexity,99)>complexity then
     return jsonb_build_object('status','NEEDS_RECOMPOSITION','reason','SKILL_CONTEXT_INCOMPATIBLE','block_type','SKILL','exercise_id',x.id);
   end if;
   if target is not null then
     pres:=ex->'prescription';
   else
     sol:=public.c2_solver_prescription(p_user_id,x.id,stimulus,'SKILL',intent,inventory)
       ||jsonb_build_object('practice_only',true);
     contract:=public.c4_skill_contract_v1(p_user_id,x.id,'composer_mastery',greatest(1,ceil(alloc/60.0)::int),intent,readiness,sol);
     pres:=sol||coalesce(contract->'prescription_patch','{}'::jsonb);
   end if;
   pres:=public.skill_curriculum_duration_fit_v1(x.id,pres->>'curriculum_role',pres,alloc,jsonb_array_length(chosen));
   -- Publish aliases consumed by the existing runtime; numeric dose is untouched.
   pres:=pres||jsonb_strip_nulls(jsonb_build_object('source','COMPOSER_SHARED_SKILL_V1',
     'rest_seconds',coalesce(pres->'rest_between_sets_seconds',pres->'rest_seconds'),
     'reps_min',coalesce(pres->'execution_target_reps',pres->'reps_min'),
     'duration_seconds',coalesce(pres->'execution_target_duration_seconds',pres->'duration_seconds'),
     'distance_meters',coalesce(pres->'execution_target_distance_meters',pres->'distance_meters'),
     'composer_skill_version','C4_COMPOSER_SKILL_V1'));
   if pres->>'duration_fit_status' is distinct from 'FIT' then
     return jsonb_build_object('status','NEEDS_RECOMPOSITION','reason','SKILL_TIME_MISMATCH','block_type','SKILL','exercise_id',x.id,'prescription',pres);
   end if;
   if coalesce((pres->>'test_score_required')::boolean,false) then
     return jsonb_build_object('status','NEEDS_RECOMPOSITION','reason','SKILL_TEST_CONFIRMATION_REQUIRED','block_type','SKILL');
   end if;
   elapsed:=elapsed+coalesce((pres->>'predicted_elapsed_seconds')::numeric,0);
   output:=output||jsonb_build_array(coalesce(ex,'{}'::jsonb)||jsonb_build_object('id',x.id,'exercise_id',x.id,
     'name',coalesce(x.display_name,x.name),'prescription',pres));
 end loop;
 return jsonb_build_object('status','READY','source','C2+SKILL_PATH+CURRICULUM+DURATION_FIT',
   'version','C4_COMPOSER_SKILL_V1','block_type','SKILL','minutes',minutes,'exercises',output,
   'skill_contract',b->'skill_contract','curriculum',b->'curriculum','skill_path',b->'skill_path',
   'time',jsonb_build_object('budget_seconds',minutes*60,'prescribed_seconds',elapsed,'duration_is_maximum_not_fill_target',true));
end $function$;

do $qa$
declare athlete uuid; level public.experience_level; eq text[]; env text; m int; total int; i int:=0;
ctx jsonb; p jsonb; draft jsonb; selected jsonb; blocks jsonb; prev jsonb; comp jsonb; item uuid; sid uuid; e jsonb; persisted jsonb; actual jsonb; report jsonb:='[]'; unit_report jsonb:='[]'; r text; ex_id text;
begin
 select array_agg(name order by id) into eq from public.equipment_catalog_v2;
 foreach level in array enum_range(null::public.experience_level) loop
   athlete:=gen_random_uuid();perform set_config('request.jwt.claim.sub','',true);
   insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at) values(athlete,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-int01-wod-'||athlete||'@example.invalid',now(),now());
   insert into public.profiles(id,weight,experience,subscription_tier) values(athlete,80,level,'FREE') on conflict(id) do update set weight=80,experience=level,subscription_tier='FREE';
   perform set_config('request.jwt.claim.sub',athlete::text,true);
   ctx:=jsonb_build_object('training_skill_version','C4_COMPOSER_TRAINING_SKILL_V1','preferences','{"version":"composer-preferences-v1","preferred_regions":["Upper","Lower"],"skill_target_path_key":null}'::jsonb,
       'session_minutes',45,'block_minutes',23,'environment_code','HOME','focus','Strength','equipment_names',to_jsonb(eq),'readiness','normal','progression_intent','MAINTAIN','propose',true,'candidates','[{"id":"EX321"},{"id":"EX009"},{"id":"EX051"},{"id":"EX087"},{"id":"EX301"}]'::jsonb,'exercises','[]'::jsonb);
   if level::text='intermediate' then
     foreach ex_id in array array['EX539','EX302','EX474','EX481'] loop
       p:=public.week_composer_training_skill_candidate_v1(athlete,ctx||jsonb_build_object('block_minutes',27,'exercises',jsonb_build_array(jsonb_build_object('id',ex_id))));
       unit_report:=unit_report||jsonb_build_array(jsonb_build_object('id',ex_id,'case','unit','plan',p));
     end loop;
     foreach r in array array['low','normal','high'] loop
       p:=public.week_composer_training_skill_autopick_v1(athlete,ctx||jsonb_build_object('block_minutes',27,'readiness',r));
       unit_report:=unit_report||jsonb_build_array(jsonb_build_object('readiness',r,'case','readiness','status',p->>'status','seconds',p#>'{time,prescribed_seconds}','count',jsonb_array_length(p->'exercises'),'sets',p#>'{exercises,0,prescription,sets}','reason',p->>'reason'));
     end loop;
   end if;
   p:=public.week_composer_skill_authority_v1(athlete,ctx);
   if p->>'status'<>'READY' then raise exception 'MIXED_PROPOSAL_%: %',level,p; end if;
   select jsonb_agg(jsonb_build_object('id',v->'id','name',v->'name') order by ord) into selected from jsonb_array_elements(p->'exercises') with ordinality t(v,ord);
   blocks:=jsonb_build_array(
       jsonb_build_object('type','WARMUP','minutes',5,'exercises','[{"id":"EX158"}]'::jsonb),
       jsonb_build_object('type','TABATA','minutes',4,'exercises','[{"id":"EX081"}]'::jsonb),
       jsonb_build_object('type','SKILL','minutes',23,'exercises',selected),
       jsonb_build_object('type','WOD','minutes',8,'exercises','[{"id":"EX033"},{"id":"EX006"}]'::jsonb));
   draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'skill_engine_version','C4_COMPOSER_SKILL_V1','training_skill_version','C4_COMPOSER_TRAINING_SKILL_V1','wod_engine_version','C4_COMPOSER_V2','mechanic','{"key":"AMRAP"}'::jsonb,'duration_minutes',45,'environment_code','HOME','progression_intent','MAINTAIN','preferences',ctx->'preferences','intent','{"key":"STRENGTH","focus":"Strength"}'::jsonb,'architecture',jsonb_build_object('key','qa-skill-wod','blocks',blocks));
   prev:=public.week_composer_prescription_preview_v1(athlete,draft,eq);
   if prev->>'status'<>'PREVIEW' then
      report:=report||jsonb_build_array(jsonb_build_object('level',level,'preview_status',prev->>'status','reason',prev->'reason','reasons',prev->'reasons'));continue;
   end if;
   if (prev#>>'{blocks,2,time,prescribed_seconds}')::numeric is distinct from (p#>>'{time,prescribed_seconds}')::numeric then raise exception 'MIXED_TIME_DRIFT';end if;
   insert into public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json)
       values(athlete,0,current_date,'available',45,'Strength','MAINTAIN','{"w11":{}}'::jsonb) returning id into item;
   perform public.week_save_composer_draft_v1(athlete,item,draft);
   comp:=public.week_compile_composer_day_j_v1(athlete,item,current_date,6,array['Aucune'],eq,'HOME');
   if comp->>'status'<>'READY' then raise exception 'MIXED_COMPILE_%: %',level,comp;end if;
   sid:=(comp->>'session_id')::uuid;
   for e in select value from jsonb_array_elements(prev#>'{blocks,2,exercises}') loop
      select prescription_json into persisted from public.workout_session_exercises where session_id=sid and block_key='skill' and exercise_id=e->>'id';
      if persisted is distinct from e->'prescription_json' then raise exception 'MIXED_PERSISTED_DOSE_DRIFT_%',e->>'id';end if;
   end loop;
   if exists(select 1 from public.workout_session_exercises where session_id=sid and block_key='wod' and prescription_json?'composer_skill_version') then raise exception 'MIXED_SKILL_DOSE_LEAKED';end if;
   report:=report||jsonb_build_array(jsonb_build_object('level',level,'preview_status','PREVIEW','compile_status','READY','skill_seconds',p#>'{time,prescribed_seconds}','skill_count',jsonb_array_length(selected),'wod_time',prev#>'{blocks,3,time}','dose_parity',true));

 end loop;
 if jsonb_array_length(unit_report)<>7 then raise exception 'INCOMPLETE_UNIT_READINESS_RECIPE'; end if;
 perform set_config('ugerod.qa_training_skill_mixed',jsonb_build_object('mixed',report,'units',unit_report)::text,true);
end $qa$;
select current_setting('ugerod.qa_training_skill_mixed')::jsonb result;
rollback;
