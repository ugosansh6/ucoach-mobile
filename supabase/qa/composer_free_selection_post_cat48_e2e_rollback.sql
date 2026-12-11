-- Versioned free composition integration (DEV qualification only).
begin;
set local statement_timeout='55s';
create function public.week_composer_free_series_v1(p_user_id uuid,p_context jsonb)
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
 block_type text:=upper(coalesce(p_context->>'block_type','SKILL'));
 manual boolean:=coalesce(p_context->>'selection_mode','MANUAL')='MANUAL';
 actual_sets int; actual_rest numeric; advisory jsonb; best_gap numeric; gap numeric;
 edit jsonb; projection_one jsonb; weighted numeric; max_weighted numeric; reps_total numeric;
 equipment text[]; pain text[]; inventory jsonb; max_complexity int; region text;
 x jsonb; row_e record; v_id text; seen text[]:='{}';
 stimulus jsonb; dose jsonb; unit jsonb; base_doses jsonb:='[]'; out_ex jsonb; v_name text;
 max_sets int; sets int; rest_s numeric; unit_count int; lo numeric; hi numeric; target numeric;
 active_s numeric; recovery_s numeric; transition_s numeric; side_s numeric; change_rest_s numeric;
 setup_s numeric; load_s numeric; elapsed numeric; candidate jsonb; gate jsonb; projection jsonb; envelope jsonb; allowance jsonb;
 previous_dose jsonb; best jsonb; best_elapsed numeric; trials jsonb:='[]'; v_reason text;
begin
 if auth.uid() is null or auth.uid()<>p_user_id then raise exception 'FORBIDDEN_TRAINING_SKILL_CANDIDATE' using errcode='42501'; end if;
 if (block_type='SKILL' and prefs->>'skill_target_path_key' is not null) or env not in ('HOME','BOX','GYM') or block_type not in ('SKILL','STRENGTH') then
   return jsonb_build_object('status','NOT_APPLICABLE','reason','PRESERVE_EXISTING_SKILL_CONTRACT');
 end if;
 if m is null or m not between 2 and 90 or duration is null or duration not between 20 and 90 or m>duration
  or jsonb_typeof(chosen) is distinct from 'array' or jsonb_array_length(chosen)<1 then
   return jsonb_build_object('status','REJECTED','reason','INVALID_STRENGTH_CONTEXT');
 end if;
 select coalesce(array_agg(value),'{}') into equipment from jsonb_array_elements_text(coalesce(p_context->'equipment_names','[]'));
 select coalesce(array_agg(value),'{}') into pain from jsonb_array_elements_text(coalesce(p_context->'pain_zones','[]'));
 inventory:=public.resolve_user_equipment_inventory(p_user_id,equipment,'c4-final-default',env);
 max_complexity:=public.c4_user_max_swap_complexity(p_user_id,readiness);
 region:=case when jsonb_array_length(prefs->'preferred_regions')=1 then prefs#>>'{preferred_regions,0}' else null end;
 -- Retain the current Skill context predicates; Strength alone is insufficient.
 for x in select value from jsonb_array_elements(chosen) loop
   v_id:=x->>'id';
   select e.id,e.technical_complexity,e.warmup_only,e.manual_selectable,e.coach_selectable into row_e from public.exercises e where e.id=v_id;
   if row_e.id is null or v_id=any(seen) then return jsonb_build_object('status','REJECTED','reason','INVALID_OR_DUPLICATE_EXERCISE','exercise_id',v_id); end if;
   if (manual and row_e.manual_selectable is not true) or (not manual and row_e.coach_selectable is not true) then
     return jsonb_build_object('status','REJECTED','reason','EXERCISE_SELECTION_CLOSED','exercise_id',v_id);
   end if;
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
   dose:=public.week_composer_manual_exercise_v1(v_id,dose||jsonb_build_object('block_mechanic','SETS_REPS'),'{}'::jsonb,block_type,null);
   unit:=public.c3_unit_estimate(v_id,dose,'c3-sim-default');
   if unit->>'estimate_basis'='fallback_20_seconds'
    or (dose->>'execution_target_reps' is not null and (unit->>'reps_each')::numeric is distinct from target)
    or (dose->>'execution_target_duration_seconds' is not null and (unit->>'duration_seconds')::numeric is distinct from target)
    or (dose->>'execution_target_distance_meters' is not null and (unit->>'distance_meters')::numeric is distinct from target) then
      return jsonb_build_object('status','REJECTED','reason','C3_EXECUTION_UNIT_DRIFT','exercise_id',v_id);
   end if;
   base_doses:=base_doses||jsonb_build_array(jsonb_build_object('id',v_id,'exercise_id',v_id,'name',v_name,'prescription',dose,'unit_estimate',unit,'manual_dose',coalesce(x->'manual_dose','{}'::jsonb)));
 end loop;
 -- The same C4 set bounds are explored against the actual sequential Player
 -- contract, rather than its historical round-style rest approximation.
 for sets in (case when manual then 1 else 2 end)..max_sets loop
   active_s:=0; recovery_s:=0; transition_s:=0; side_s:=0; change_rest_s:=0;
   previous_dose:=null; out_ex:='[]';
   for x in select value from jsonb_array_elements(base_doses) loop
     dose:=x->'prescription'; unit:=x->'unit_estimate';
     dose:=dose||jsonb_build_object('sets',sets,'rest_seconds',rest_s,'rest_between_sets_seconds',rest_s,
       'block_role',lower(block_type),'source','COMPOSER_FREE_SERIES_V1',
       'composer_series_version','COMPOSER_FREE_SERIES_V1',
       'finalized',true,'duration_budget_minutes',m,
       'text',sets||' × '||case when dose->>'execution_target_reps' is not null then (dose->>'execution_target_reps')||' reps'||case when dose->>'reps_semantics'='per_side' then ' / côté' else '' end
         when dose->>'execution_target_duration_seconds' is not null then (dose->>'execution_target_duration_seconds')||' s'||case when dose->>'duration_semantics'='per_side' then ' / côté' else '' end
         else (dose->>'execution_target_distance_meters')||' m'||case when dose->>'distance_semantics'='per_side' then ' / côté' else '' end end||' · repos '||rest_s||' s');
     if manual then
       edit:=coalesce(x->'manual_dose','{}');
       dose:=public.week_composer_manual_exercise_v1(x->>'id',dose,edit,block_type,null);
       unit:=public.week_composer_manual_unit_v1(x->>'id',dose);
     end if;
     actual_sets:=(dose->>'sets')::int;
     actual_rest:=(dose->>'rest_seconds')::numeric;
     active_s:=active_s+actual_sets*(unit->>'estimated_active_work_seconds')::numeric;
     transition_s:=transition_s+actual_sets*(unit->>'estimated_transition_seconds')::numeric;
     recovery_s:=recovery_s+greatest(0,actual_sets-1)*actual_rest;
     if (dose->>'execution_target_reps' is not null and dose->>'reps_semantics'='per_side') or
        (dose->>'execution_target_duration_seconds' is not null and dose->>'duration_semantics'='per_side') or
        (dose->>'execution_target_distance_meters' is not null and dose->>'distance_semantics'='per_side') then
       side_s:=side_s+actual_sets*greatest(0,coalesce((dose->>'rest_between_sides_seconds')::numeric,0));
     end if;
     if previous_dose is not null then
       change_rest_s:=change_rest_s+greatest(0,coalesce((previous_dose->>'rest_between_exercises_seconds')::numeric,0));
     end if;
     previous_dose:=dose;
     out_ex:=out_ex||jsonb_build_array((x-'manual_dose')||jsonb_build_object('prescription',dose,'unit_estimate',unit));
   end loop;
   allowance:=public.ugerod_estimate_block_elapsed_v1(jsonb_build_object('block_key',lower(block_type),'mechanic','SETS_REPS','duration_minutes',m,'exercises',out_ex));
   setup_s:=coalesce((allowance->>'setup_seconds')::numeric,0);
   load_s:=coalesce((allowance->>'load_adjustment_seconds')::numeric,0);
   elapsed:=ceil(active_s+recovery_s+transition_s+side_s+change_rest_s+setup_s+load_s);
   v_reason:=null;
   advisory:='[]';
   if elapsed>m*60 then
     if manual then advisory:=advisory||jsonb_build_array('DURATION_OVER_TARGET'); else v_reason:='EXACT_ELAPSED_OVER_BUDGET'; end if;
   end if;
   candidate:=jsonb_build_object('mechanic','SETS_REPS','exercises',out_ex,
     'c4_final',jsonb_build_object('feasible',true,'predicted_volume',jsonb_build_object('active_work_seconds',active_s),
       'mechanic_json',jsonb_build_object('parameters',jsonb_build_object('sets',sets))));
   if v_reason is null then
     gate:=public.c4_candidate_quality_gate(candidate,readiness,focus,pain,inventory,max_complexity,'c4-final-default');
     if not coalesce((gate->>'pass')::boolean,false) then
       if manual and not exists(select 1 from jsonb_array_elements_text(gate->'hard_gate_reasons') r where r not in ('MAX_JUMP_COUNT','HIGH_JOINT_IMPACT_COUNT','CONDITIONING_ANCHOR_REQUIRED')) then
         advisory:=advisory||gate->'hard_gate_reasons';
       else v_reason:='C4_QUALITY_GATE'; end if;
     end if;
   end if;
   if v_reason is null then
     -- Calculate each actual dose separately, including edited, unequal sets.
     weighted:=0;max_weighted:=0;reps_total:=0;
     for x in select value from jsonb_array_elements(out_ex) loop
       actual_sets:=(x#>>'{prescription,sets}')::int;
       projection_one:=public.c4_candidate_workload_projection_v1(
         jsonb_build_object('mechanic','SETS_REPS','exercises',jsonb_build_array(x),
           'c4_final',jsonb_build_object('predicted_volume',jsonb_build_object('active_work_seconds',actual_sets*(x#>>'{unit_estimate,estimated_active_work_seconds}')::numeric),
           'mechanic_json',jsonb_build_object('parameters',jsonb_build_object('sets',actual_sets)))),'c3-sim-default');
       weighted:=weighted+(projection_one->>'weighted_work_seconds')::numeric;
       max_weighted:=greatest(max_weighted,(projection_one->>'max_single_exercise_weighted_seconds')::numeric);
       reps_total:=reps_total+(projection_one->>'total_reps')::numeric;
     end loop;
     projection:=jsonb_build_object('weighted_work_seconds',weighted,'max_single_exercise_weighted_seconds',max_weighted,'total_reps',reps_total,'active_work_seconds',active_s);
     envelope:=public.c4_athlete_workload_envelope_v1(p_user_id,m,focus,readiness,intent,jsonb_array_length(out_ex));
     if (projection->>'weighted_work_seconds')::numeric>(envelope->>'max_weighted_work_seconds')::numeric
        or (projection->>'max_single_exercise_weighted_seconds')::numeric>(envelope->>'max_single_exercise_weighted_seconds')::numeric then
       if manual then advisory:=advisory||jsonb_build_array('HIGH_ESTIMATED_WORKLOAD'); else v_reason:='C4_ATHLETE_WORKLOAD_ENVELOPE'; end if;
     end if;
   end if;
   trials:=trials||jsonb_build_array(jsonb_build_object('sets',sets,'seconds',elapsed,'accepted',v_reason is null,'reason',v_reason));
   -- Prefer a feasible duration, otherwise preserve the complete manual list
   -- with its shortest valid estimate. No count-driven truncation or rejection.
   gap:=case when elapsed<=m*60 then m*60-elapsed else elapsed-m*60+m*60 end;
   if v_reason is null and (best is null or gap<best_gap) then
     best_elapsed:=elapsed;best_gap:=gap;
     best:=jsonb_build_object('status','CANDIDATE','source','C2+C4_STRENGTH_POLICY+C3_EXACT_UNITS',
       'version','COMPOSER_FREE_SERIES_V1','block_type',block_type,'exercises',out_ex,'quality_gate',gate,'advisories',advisory,'selection_mode',case when manual then 'MANUAL' else 'AUTOMATIC' end,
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
revoke all on function public.week_composer_free_series_v1(uuid,jsonb) from public,anon,authenticated;


-- Automatic search only: no sporting exercise-count maximum. Each prefix
-- is evaluated against C2/C3/C4. Stop when every set option is over budget.
create function public.week_composer_free_series_autopick_v1(p_user_id uuid,p_context jsonb)
returns jsonb language plpgsql stable security invoker set search_path to public,pg_temp
as $autopick$
declare choices jsonb:=p_context->'candidates'; subset jsonb; plan jsonb; best jsonb;
 trials jsonb:='[]'; n int; gap numeric; best_gap numeric;
begin
 if auth.uid() is null or auth.uid()<>p_user_id then raise exception 'FORBIDDEN_FREE_SERIES_AUTOPICK' using errcode='42501';end if;
 if jsonb_typeof(choices) is distinct from 'array' or jsonb_array_length(choices)<1
   or exists(select 1 from jsonb_array_elements(choices) x where nullif(x->>'id','') is null)
   or (select count(distinct x->>'id') from jsonb_array_elements(choices) x)<>jsonb_array_length(choices)
 then return jsonb_build_object('status','REJECTED','reason','INVALID_RANKED_SHORTLIST');end if;
 for n in 1..jsonb_array_length(choices) loop
   select jsonb_agg(jsonb_build_object('id',value->>'id') order by ord) into subset from jsonb_array_elements(choices) with ordinality t(value,ord) where ord<=n;
   plan:=public.week_composer_free_series_v1(p_user_id,p_context||jsonb_build_object('exercises',subset,'selection_mode','AUTOMATIC'));
   if plan->>'status'='NOT_APPLICABLE' then return plan;end if;
   trials:=trials||jsonb_build_array(jsonb_build_object('count',n,'status',plan->>'status','reason',plan->>'reason','exercise_id',plan->>'exercise_id','time',plan->'time'));
   if plan->>'status'='CANDIDATE' then
     gap:=(plan#>>'{time,unused_seconds}')::numeric;
     if best is null or gap<best_gap then best:=plan;best_gap:=gap;end if;
   elsif plan->>'exercise_id' is not null then
     exit; -- Longer prefixes contain the same rejected exercise; client can replace it.
   elsif jsonb_array_length(coalesce(plan->'set_trials','[]'))>0
     and not exists(select 1 from jsonb_array_elements(plan->'set_trials') t where t->>'reason' is distinct from 'EXACT_ELAPSED_OVER_BUDGET')
   then exit;end if;
 end loop;
 if best is null then return jsonb_build_object('status','NEEDS_RECOMPOSITION','reason','NO_FEASIBLE_RANKED_PREFIX','trials',trials);end if;
 return best||jsonb_build_object('trials',trials,'selected_exercise_count',jsonb_array_length(best->'exercises'),'selection_scope','RANKED_PREFIX_ONLY');
end $autopick$;
revoke all on function public.week_composer_free_series_autopick_v1(uuid,jsonb) from public,anon,authenticated;

CREATE OR REPLACE FUNCTION public.week_composer_skill_context_v1(p_draft jsonb, p_block jsonb, p_equipment text[], p_pain text[] DEFAULT '{}'::text[], p_readiness text DEFAULT 'normal'::text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
 select public.week_composer_outdoor_context_v1(p_draft)||jsonb_build_object('preferences',public.week_composer_preferences_v1(p_draft),
   'session_minutes',p_draft->'duration_minutes','block_minutes',p_block->'minutes',
   'free_selection_version',p_draft->'free_selection_version','block_type',p_block->'type','selection_mode',coalesce(p_block->>'selection_mode','MANUAL'),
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
 if p_context->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1'
   and env in ('HOME','BOX','GYM') and (coalesce(p_context->>'block_type','SKILL')='STRENGTH' or target is null) then
   if propose and jsonb_typeof(p_context->'candidates')='array' then
     plan:=public.week_composer_free_series_autopick_v1(p_user_id,p_context);
   else
     plan:=public.week_composer_free_series_v1(p_user_id,p_context);
   end if;
   if plan->>'status'='CANDIDATE' then return plan||jsonb_build_object('status','READY','minutes',minutes);end if;
   return plan||jsonb_build_object('status','NEEDS_RECOMPOSITION');
 end if;
 if jsonb_array_length(chosen)>3 then
   return jsonb_build_object('status','NEEDS_RECOMPOSITION','reason','SKILL_MAX_THREE_EXERCISES','block_type','SKILL');
 end if;
 select coalesce(array_agg(value),'{}') into equipment from jsonb_array_elements_text(coalesce(p_context->'equipment_names','[]'));
 select coalesce(array_agg(value),'{}') into pain from jsonb_array_elements_text(coalesce(p_context->'pain_zones','[]'));
 inventory:=public.resolve_user_equipment_inventory(p_user_id,equipment,'c4-final-default',env);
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
   select e.* into x from public.exercises e where id=coalesce(ex->>'exercise_id',ex->>'id') and (e.manual_selectable or e.coach_selectable);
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

-- Warm-up follows the actual round-based prescription, not the declared budget.
create function public.week_composer_free_warmup_time_v1(p_exercises jsonb,p_minutes int)
returns jsonb language plpgsql stable security invoker set search_path to public,pg_temp
as $warmup$
declare x jsonb; p jsonb; u jsonb; id text; sets int; active_s numeric:=0; transitions_s numeric:=0; side_s numeric:=0; elapsed numeric;
begin
 for x in select value from jsonb_array_elements(p_exercises) loop
   id:=coalesce(x->>'id',x->>'exercise_id');
   p:=coalesce(x->'prescription_json',x->'prescription',x);
   sets:=coalesce((p->>'sets')::int,1);
   u:=public.week_composer_manual_unit_v1(id,p);
   -- Preparation has explicit zero rest between rounds. Include explicit
   -- paired-side recovery only when it is actually prescribed.
   active_s:=active_s+sets*(u->>'estimated_active_work_seconds')::numeric;
   transitions_s:=transitions_s+sets*(u->>'estimated_transition_seconds')::numeric;
   if p->>'reps_semantics'='per_side' or p->>'duration_semantics'='per_side' or p->>'distance_semantics'='per_side' or p->>'count_semantics'='per_side' then
      side_s:=side_s+sets*greatest(0,coalesce((p->>'rest_between_sides_seconds')::numeric,0));
   end if;
 end loop;
 elapsed:=ceil(active_s+transitions_s+side_s);
 return jsonb_build_object('budget_seconds',p_minutes*60,'prescribed_seconds',elapsed,
  'estimate_version','COMPOSER_FREE_WARMUP_C3_V1','components',jsonb_build_object('active_seconds',active_s,'transition_seconds',transitions_s,'rest_between_sides_seconds',side_s),
  'advisories',case when elapsed>p_minutes*60 then '["DURATION_OVER_TARGET"]'::jsonb else '[]'::jsonb end);
end $warmup$;
revoke all on function public.week_composer_free_warmup_time_v1(jsonb,int) from public,anon,authenticated;

CREATE OR REPLACE FUNCTION public.week_composer_prescription_preview_v1(p_user_id uuid, p_draft jsonb, p_equipment_names text[] DEFAULT '{}'::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
 b jsonb; x jsonb; sol jsonb; blocks jsonb:='[]'; exercises jsonb; inventory jsonb;
 k text; mechanic text; n int; count_ex int; sets_count int; rest_s int; rounds_count int;
 reps int; total int:=0; duration int; intent text; seen text[]:='{}';
 strength_plan jsonb; wod_plan jsonb; skill_plan jsonb; cardio_plan jsonb;
BEGIN
 IF auth.uid() IS NULL OR auth.uid()<>p_user_id THEN
   RAISE EXCEPTION 'FORBIDDEN_PREVIEW' USING ERRCODE='42501';
 END IF;
 IF p_draft->>'personal_program_version'='PERSONAL_PROGRAM_V1' THEN RETURN public.week_personal_program_preview_v1(p_user_id,p_draft,p_equipment_names); END IF;
 IF jsonb_typeof(p_draft #> '{architecture,blocks}')<>'array'
    OR jsonb_array_length(p_draft #> '{architecture,blocks}') NOT BETWEEN 1 AND 6 THEN
   RAISE EXCEPTION 'INVALID_PREVIEW_BLOCKS';
 END IF;
 duration:=NULLIF(p_draft->>'duration_minutes','')::int;
 IF duration NOT BETWEEN 15 AND 180 THEN RAISE EXCEPTION 'INVALID_PREVIEW_DURATION'; END IF;
 mechanic:=upper(coalesce(p_draft #>> '{mechanic,key}',''));
 intent:=coalesce(nullif(p_draft->>'progression_intent',''),'MAINTAIN');
 inventory:=public.resolve_user_equipment_inventory(p_user_id,coalesce(p_equipment_names,'{}'::text[]),'c4-final-default',p_draft->>'environment_code');
 FOR b IN SELECT value FROM jsonb_array_elements(p_draft #> '{architecture,blocks}') LOOP
   k:=upper(coalesce(b->>'type','')); n:=nullif(b->>'minutes','')::int;
   IF k NOT IN ('WARMUP','TABATA','STRENGTH','SKILL','WOD','CARDIO') OR n NOT BETWEEN 2 AND 90
     OR k=ANY(seen) OR jsonb_typeof(b->'exercises')<>'array'
     OR jsonb_array_length(b->'exercises')<1
     OR (jsonb_array_length(b->'exercises')>8 AND NOT coalesce((p_draft->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1' AND p_draft->>'environment_code' IN ('HOME','BOX','GYM')) AND (k IN ('STRENGTH','WARMUP') OR (k='SKILL' AND public.week_composer_preferences_v1(p_draft)->>'skill_target_path_key' IS NULL)),false)) THEN
     RAISE EXCEPTION 'INVALID_PREVIEW_BLOCK';
   END IF;
   seen:=array_append(seen,k); total:=total+n; count_ex:=jsonb_array_length(b->'exercises');
   IF k<>'WOD' AND coalesce(b->'manual_parameters','{}')<>'{}' THEN RAISE EXCEPTION 'COMPOSER_MANUAL_UNSUPPORTED_BLOCK'; END IF;
   IF (k NOT IN ('SKILL','STRENGTH','WOD') OR (k='SKILL' AND public.week_composer_preferences_v1(p_draft)->>'skill_target_path_key' IS NOT NULL) OR (k='WOD' AND p_draft->>'wod_engine_version' IS DISTINCT FROM 'C4_COMPOSER_V2'))
    AND (coalesce(b->'manual_parameters','{}')<>'{}' OR EXISTS(SELECT 1 FROM jsonb_array_elements(b->'exercises') q WHERE coalesce(q->'manual_dose','{}')<>'{}'))
   THEN RAISE EXCEPTION 'COMPOSER_MANUAL_UNSUPPORTED_BLOCK'; END IF;

   if k='CARDIO' then
     cardio_plan:=public.week_composer_cardio_authority_v1(p_user_id,public.week_composer_outdoor_context_v1(p_draft)||jsonb_build_object('focus',p_draft#>>'{intent,focus}','session_minutes',duration,'block_minutes',n,
       'environment_code',p_draft->>'environment_code','equipment_names',to_jsonb(p_equipment_names),'exercises',b->'exercises',
       'target_region',p_draft->>'target_region','progression_intent',intent));
     if cardio_plan->>'status'<>'READY' then return cardio_plan||jsonb_build_object('block_type','CARDIO'); end if;
     select jsonb_agg(jsonb_build_object('id',e->>'exercise_id','name',e->>'name','prescription_json',e->'prescription',
       'duration_seconds',e#>'{prescription,duration_seconds}','text',e#>'{prescription,text}') order by ord) into exercises
       from jsonb_array_elements(cardio_plan#>'{block,exercises}') with ordinality e(e,ord);
     blocks:=blocks||jsonb_build_array(jsonb_build_object('type','CARDIO','minutes',n,'mechanic',cardio_plan#>>'{block,mechanic}',
       'parameters',cardio_plan#>'{block,mechanic_json,parameters}','exercises',exercises,'source',cardio_plan->>'source','time',cardio_plan#>'{block,time}'));
     continue;
   end if;
   if k='WOD' and p_draft->>'wod_engine_version'='C4_COMPOSER_V2' then
     wod_plan:=public.week_composer_wod_authority_v2(p_user_id,jsonb_build_object(
       'mechanic_key',mechanic,'variant_key',p_draft#>>'{mechanic,variant_key}',
       'session_minutes',duration,'block_minutes',n,'exercises',b->'exercises',
       'equipment_names',to_jsonb(p_equipment_names),'environment_code',p_draft->>'environment_code',
       'focus',p_draft#>>'{intent,focus}','target_region',p_draft->>'target_region',
       'progression_intent',intent,'readiness','normal'));
     if wod_plan->>'status'<>'READY' then
       return wod_plan||jsonb_build_object('block_type','WOD','block_minutes',n);
     end if;
     wod_plan:=public.week_composer_manual_wod_v1(wod_plan,b);
     select jsonb_agg(jsonb_build_object('id',e->>'exercise_id','name',e->>'name',
       'reps',coalesce(e#>'{prescription,execution_target_reps}',e#>'{prescription,reps_min}'),
       'reps_semantics',e#>'{prescription,reps_semantics}',
       'duration_seconds',coalesce(e#>'{prescription,execution_target_duration_seconds}',e#>'{prescription,duration_seconds}',e#>'{prescription,duration_seconds_min}'),
       'distance_meters',coalesce(e#>'{prescription,execution_target_distance_meters}',e#>'{prescription,distance_meters}',e#>'{prescription,distance_meters_min}'),
       'sets',e#>'{prescription,sets}','rest_seconds',e#>'{prescription,rest_seconds}',
       'load_kg',e#>'{prescription,load_kg}','load_scope',e#>'{prescription,load_scope}',
       'prescription_json',e->'prescription') ORDER BY ordinality) into exercises
       from jsonb_array_elements(wod_plan#>'{candidate,exercises}') WITH ORDINALITY e(e,ordinality);
     blocks:=blocks||jsonb_build_array(jsonb_build_object('type',k,'minutes',n,'mechanic',mechanic,
       'variant_key',p_draft#>>'{mechanic,variant_key}','parameters',wod_plan->'parameters',
       'time',wod_plan->'time','exercises',exercises,'source',wod_plan->>'source'));
     continue;
   end if;
   if (p_draft->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1' AND p_draft->>'environment_code' IN ('HOME','BOX','GYM')) and (k='STRENGTH' or (k='SKILL' and public.week_composer_preferences_v1(p_draft)->>'skill_target_path_key' is null)) then
     skill_plan:=public.week_composer_skill_authority_v1(p_user_id,public.week_composer_skill_context_v1(p_draft,b,p_equipment_names));
     if skill_plan->>'status'<>'READY' then return skill_plan||jsonb_build_object('block_minutes',n);end if;
     select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id',e->>'exercise_id','name',e->>'name',
       'reps',e#>'{prescription,execution_target_reps}','reps_semantics',e#>'{prescription,reps_semantics}',
       'duration_seconds',e#>'{prescription,execution_target_duration_seconds}','duration_semantics',e#>'{prescription,duration_semantics}',
       'distance_meters',e#>'{prescription,execution_target_distance_meters}','distance_semantics',e#>'{prescription,distance_semantics}',
       'sets',e#>'{prescription,sets}','rest_seconds',e#>'{prescription,rest_seconds}',
       'load_kg',e#>'{prescription,load_kg}','load_scope',e#>'{prescription,load_scope}',
       'prescription_json',e->'prescription')) order by ord) into exercises
       from jsonb_array_elements(skill_plan->'exercises') with ordinality t(e,ord);
     blocks:=blocks||jsonb_build_array(jsonb_build_object('type',k,'minutes',n,'source','COMPOSER_FREE_SERIES_V1',
       'time',skill_plan->'time','advisories',skill_plan->'advisories','selection_mode',skill_plan->'selection_mode','exercises',exercises));
     continue;
   end if;
   if k='SKILL' and p_draft->>'skill_engine_version'='C4_COMPOSER_SKILL_V1' then
     skill_plan:=public.week_composer_skill_authority_v1(p_user_id,
       public.week_composer_skill_context_v1(p_draft,b,p_equipment_names));
     if skill_plan->>'status'<>'READY' then return skill_plan||jsonb_build_object('block_minutes',n); end if;
     select jsonb_agg(jsonb_build_object('id',e->>'exercise_id','name',e->>'name',
       'reps',coalesce(e#>'{prescription,execution_target_reps}',e#>'{prescription,reps_min}'),
       'reps_semantics',e#>'{prescription,reps_semantics}',
       'duration_seconds',coalesce(e#>'{prescription,execution_target_duration_seconds}',e#>'{prescription,duration_seconds}'),
       'distance_meters',coalesce(e#>'{prescription,execution_target_distance_meters}',e#>'{prescription,distance_meters}'),
       'sets',e#>'{prescription,sets}','rest_seconds',e#>'{prescription,rest_seconds}',
       'load_kg',e#>'{prescription,load_kg}','load_scope',e#>'{prescription,load_scope}',
       'prescription_json',e->'prescription') order by ord) into exercises
       from jsonb_array_elements(skill_plan->'exercises') with ordinality e(e,ord);
     blocks:=blocks||jsonb_build_array(jsonb_build_object('type',k,'minutes',n,
       'source',skill_plan->'source','time',skill_plan->'time','skill_contract',skill_plan->'skill_contract',
       'curriculum',skill_plan->'curriculum','skill_path',skill_plan->'skill_path','exercises',exercises));
     continue;
   end if;
   strength_plan:=null;
   if k='STRENGTH' then
     strength_plan:=public.week_composer_strength_authority_v2(
       p_user_id,b->'exercises',duration,n,intent,p_equipment_names,
       coalesce(nullif(p_draft#>>'{intent,focus}',''),'Strength'),
       nullif(p_draft->>'target_region',''),'normal',
       coalesce(nullif(p_draft->>'environment_code',''),'BOX')
     );
     if strength_plan->>'status'<>'READY' then
       return jsonb_build_object(
         'status','NEEDS_RECOMPOSITION',
         'reason','STRENGTH_BLOCK_TIME_MISMATCH',
         'block_type',k,'block_minutes',n,
         'time',strength_plan->'time',
         'calculated_exercises',strength_plan->'exercises',
         'source',strength_plan->>'source'
       );
     end if;
   end if;
   sets_count:=CASE WHEN k='WARMUP' THEN CASE WHEN p_draft->>'skill_engine_version'='C4_COMPOSER_SKILL_V1' THEN 3 WHEN n>=6 THEN 2 ELSE 1 END
     WHEN k='STRENGTH' THEN (strength_plan->>'sets')::int
     WHEN k='SKILL' THEN CASE WHEN n>=15 THEN 3 ELSE 2 END ELSE NULL END;
   rest_s:=CASE WHEN k='STRENGTH' THEN (strength_plan->>'rest_seconds')::int WHEN k='SKILL' THEN 60 ELSE NULL END;
   rounds_count:=CASE WHEN k='TABATA' THEN 8
     WHEN k='WOD' AND mechanic='EMOM' THEN floor(n::numeric/count_ex)::int
     WHEN k='WOD' AND mechanic='FOR_TIME' THEN greatest(1,least(5,floor(n::numeric/4)::int))
     WHEN k='WOD' AND mechanic='CIRCUIT' THEN greatest(2,least(4,floor(n::numeric/5)::int))
     WHEN k='WOD' AND mechanic='HIIT' THEN floor(n::numeric/count_ex)::int
     ELSE NULL END;
   exercises:='[]';
   FOR x IN SELECT value FROM jsonb_array_elements(b->'exercises') LOOP
     IF NOT EXISTS(SELECT 1 FROM public.exercises WHERE id=x->>'id' AND (manual_selectable OR coach_selectable)) THEN
       RAISE EXCEPTION 'UNKNOWN_PREVIEW_EXERCISE';
     END IF;
     if k='STRENGTH' then
       select value->'solver_reference' into sol
       from jsonb_array_elements(strength_plan->'exercises') value
       where value->>'id'=x->>'id' limit 1;
     else
       sol:=public.c2_solver_prescription(p_user_id,x->>'id',CASE WHEN k='WARMUP' THEN '{"preparation_context":"composer_mobility_v1"}'::jsonb ELSE '{}'::jsonb END,
         CASE WHEN k='SKILL' THEN 'STRENGTH' WHEN k='WOD' THEN mechanic ELSE k END,
         intent,inventory);
     end if;
     IF jsonb_typeof(sol)<>'object' THEN RAISE EXCEPTION 'MISSING_C2_PREVIEW'; END IF;
     reps:=coalesce(nullif(sol->>'reps_min','')::int,nullif(sol->>'reps_max','')::int);
     IF reps IS NOT NULL THEN
       if k='STRENGTH' then
         reps:=greatest(1,reps); -- Keep exact C2 dose used by C4 and Day J.
       else
         reps:=greatest(1,least(30,reps));
       end if;
       IF k='WOD' AND mechanic='EMOM' THEN reps:=least(10,reps); END IF;
     END IF;
     exercises:=exercises||jsonb_build_array(jsonb_build_object(
       'id',x->>'id','name',x->>'name','sets',sets_count,'rest_seconds',rest_s,
       'reps',CASE WHEN k='TABATA' OR (k='WARMUP' AND sol->>'count_unit'='pas') THEN NULL ELSE reps END,
       'reps_semantics',CASE WHEN k='WARMUP' AND sol->>'count_unit'='pas' THEN NULL ELSE sol->>'reps_semantics' END,
       'duration_seconds',CASE WHEN k<>'TABATA' AND reps IS NULL AND jsonb_typeof(sol->'duration_seconds_min')='number'
         THEN CASE WHEN k='STRENGTH' OR (k='WARMUP' AND sol->>'mobility_warmup_contract'='v1') THEN (sol->>'duration_seconds_min')::int ELSE least(40,greatest(10,(sol->>'duration_seconds_min')::int)) END ELSE NULL END,
       'distance_meters',CASE WHEN k<>'TABATA' AND reps IS NULL AND jsonb_typeof(sol->'distance_meters_min')='number'
         THEN (sol->>'distance_meters_min')::int ELSE NULL END,
       'load_kg',CASE WHEN jsonb_typeof(sol->'load_kg')='number' THEN sol->'load_kg' ELSE NULL END,
       'load_scope',sol->'load_scope','band_resistance_label',sol->'band_resistance_label',
       'target_rpe_min',sol->'target_rpe_min','target_rpe_max',sol->'target_rpe_max',
       'evidence_count',sol->'valid_evidence_count',
       'intervals_per_exercise',CASE WHEN k='TABATA' AND 8%count_ex=0 THEN 8/count_ex ELSE NULL END,
       'work_seconds',CASE WHEN k='TABATA' THEN 20 ELSE NULL END,
       'solver_version',sol->'solver_version') || CASE WHEN k IN ('WARMUP','SKILL','STRENGTH') THEN jsonb_strip_nulls(jsonb_build_object('duration_semantics',CASE WHEN reps IS NULL AND jsonb_typeof(sol->'duration_seconds_min')='number' THEN sol->'duration_semantics' END,'distance_semantics',CASE WHEN reps IS NULL AND jsonb_typeof(sol->'duration_seconds_min') IS DISTINCT FROM 'number' AND jsonb_typeof(sol->'distance_meters_min')='number' THEN sol->'distance_semantics' END,'execution_side_mode',sol->'execution_side_mode','execution_side',sol->'execution_side','rest_between_sides_seconds',sol->'rest_between_sides_seconds')) ELSE '{}'::jsonb END
       || CASE WHEN k='WARMUP' AND sol->>'direction_semantics'='total' THEN jsonb_build_object('direction_semantics','total','execution_directions',sol->'execution_directions','direction_instruction',sol->'direction_instruction') ELSE '{}'::jsonb END
       || CASE WHEN k='WARMUP' AND sol->>'count_unit'='pas' THEN jsonb_strip_nulls(jsonb_build_object('execution_target_count',reps,'count_unit','pas','count_semantics','total','movement_instruction',sol->'movement_instruction')) ELSE '{}'::jsonb END);
   END LOOP;
   blocks:=blocks||jsonb_build_array(jsonb_build_object(
     'type',k,'minutes',n,'mechanic',CASE WHEN k='WOD' THEN mechanic ELSE NULL END,
     'rounds',rounds_count,'work_seconds',CASE WHEN k='TABATA' THEN 20 WHEN k='WOD' AND mechanic='HIIT' THEN 40 ELSE NULL END,
     'rest_seconds',CASE WHEN k='TABATA' THEN 10 WHEN k='WOD' AND mechanic='HIIT' THEN 20 ELSE NULL END,
     'exercises',exercises,'time',CASE WHEN k='STRENGTH' THEN strength_plan->'time'
       WHEN k='WARMUP' AND p_draft->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1' AND p_draft->>'environment_code' IN ('HOME','BOX','GYM') THEN public.week_composer_free_warmup_time_v1(exercises,n)
       ELSE NULL END));
 END LOOP;
 IF total>duration THEN RAISE EXCEPTION 'PREVIEW_TIME_BUDGET_EXCEEDED'; END IF;
 SELECT jsonb_agg(CASE WHEN q.value->>'type' IN ('STRENGTH','SKILL') AND q.value->>'source' IS DISTINCT FROM 'COMPOSER_FREE_SERIES_V1' THEN public.week_composer_manual_series_preview_v1(q.value,a.value) ELSE q.value END ORDER BY q.ordinality)
 INTO blocks FROM jsonb_array_elements(blocks) WITH ORDINALITY q(value,ordinality)
 JOIN jsonb_array_elements(p_draft#>'{architecture,blocks}') a(value) ON a.value->>'type'=q.value->>'type';
 RETURN jsonb_build_object('status','PREVIEW','version','composer-c2-preview-v1',
   'provisional',true,'duration_minutes',duration,'planned_block_minutes',total,'blocks',blocks,
   'shared_engine',true,'strength_authority','C2+C3+C4+UGEROD_TIME_ENGINE');
END;
$function$;

CREATE OR REPLACE FUNCTION public.week_compile_composer_day_j_v1(p_user_id uuid, p_plan_item_id uuid, p_local_date date, p_readiness integer, p_pain_zones text[], p_available_equipment text[], p_environment_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_item public.user_training_plan_items%rowtype;
  v_draft jsonb; v_program_preview jsonb;
  v_blocks jsonb;
  v_b jsonb;
  v_e jsonb;
  v_ex public.exercises%rowtype;
  v_inventory jsonb;
  v_mechanic text;
  v_env text;
  v_focus text;
  v_region text;
  v_intent text;
  v_duration integer;
  v_minutes integer;
  v_wod_minutes integer;
  v_total_minutes integer := 0;
  v_count integer;
  v_cycles integer;
  v_sets integer;
  v_rounds integer;
  v_rest integer;
  v_reps integer;
  v_reps_max integer;
  v_work integer;
  v_work_seconds integer;
  v_estimated_round_seconds integer;
  v_block_key text;
  v_type text;
  v_pres jsonb;
  v_solver jsonb;
  v_strength_plan jsonb;
  v_wod_plan jsonb;
  v_deck_plan jsonb;
  v_deck_caps numeric[];
  v_shared_wod boolean;
  v_skill_plan jsonb;
  v_cardio_plan jsonb;
  v_params jsonb;
  v_ejson jsonb;
  v_out_blocks jsonb := '[]'::jsonb;
  v_out_exercises jsonb;
  v_ids text[] := '{}';
  v_block_ids text[] := '{}';
  v_keys text[] := '{}';
  v_id text;
  v_session_id uuid;
  v_exercise_instance_id uuid;
  v_active uuid;
  v_existing_status text;
  v_existing_source text;
  v_block_idx integer := 0;
  v_item_idx integer;
  v_wod_mechanic text;
  v_wod_params jsonb;
  v_pres_text text;
  v_rep_time integer;
  v_max_station integer;
  v_ctx jsonb;
  v_result jsonb;
  v_expected_stimulus jsonb;
begin
  if auth.uid() is not null and auth.uid() <> p_user_id then
    raise exception 'Forbidden user' using errcode='42501';
  end if;
  if p_user_id is null or p_plan_item_id is null or p_local_date is null then
    raise exception 'Missing Composer identity/date';
  end if;
  if p_readiness is null or p_readiness not between 1 and 10 then
    raise exception 'READINESS_REQUIRED';
  end if;
  if p_pain_zones is null or cardinality(p_pain_zones)=0 then
    raise exception 'PAIN_CHECK_REQUIRED';
  end if;
  if p_available_equipment is null then
    raise exception 'EQUIPMENT_CONFIRMATION_REQUIRED';
  end if;
  if p_local_date < current_date-1 or p_local_date > current_date+1 then
    raise exception 'DAY_J_ONLY';
  end if;

  -- Serialize same-day Composer and standard generation.
  perform pg_advisory_xact_lock(hashtextextended('ugerod:environment-generation:'||p_user_id::text||':'||p_local_date::text,0));
  perform pg_advisory_xact_lock(hashtextextended('ugerod:adaptive-generation:'||p_user_id::text||':'||p_local_date::text,0));
  select * into v_item
  from public.user_training_plan_items
  where id=p_plan_item_id and user_id=p_user_id
  for update;
  if not found or v_item.recommended_date is distinct from p_local_date then
    raise exception 'COMPOSER_DAY_MISMATCH';
  end if;
  if v_item.session_id is not null then
    select status,planning_context_json->>'session_source'
      into v_existing_status,v_existing_source
    from public.workout_sessions
    where id=v_item.session_id and user_id=p_user_id;
    if v_existing_source='W11_COMPOSER_DAY_J' then
      return jsonb_build_object('status','ALREADY_READY','session_id',v_item.session_id,
        'session_status',v_existing_status,'plan_item_id',v_item.id,'idempotent',true);
    end if;
    raise exception 'PLAN_ITEM_ALREADY_BOUND_TO_ANOTHER_SESSION';
  end if;
  if v_item.status not in ('available','claimed') then
    raise exception 'PLAN_ITEM_NOT_EDITABLE';
  end if;
  select id into v_active from public.workout_sessions
  where user_id=p_user_id and generation_local_date=p_local_date and status in ('generated','in_progress')
  order by generated_at desc limit 1;
  if v_active is not null then
    return jsonb_build_object('status','OTHER_SESSION_ACTIVE','session_id',v_active,
      'plan_item_id',v_item.id,'idempotent',false);
  end if;

  v_draft:=v_item.planning_context_json #> '{w11,composer_draft}';
  if jsonb_typeof(v_draft)<>'object' or coalesce(v_draft->>'version','')<>'w11-composer-draft-v1' then
    raise exception 'COMPOSER_DRAFT_NOT_FOUND';
  end if;
  if coalesce((v_draft->>'structure_stable')::boolean,false)<>true then
    raise exception 'UNSTABLE_COMPOSITION';
  end if;
  v_shared_wod:=coalesce(v_draft->>'wod_engine_version','')='C4_COMPOSER_V2';
  v_blocks:=v_draft #> '{architecture,blocks}';
  if jsonb_typeof(v_blocks)<>'array' or jsonb_array_length(v_blocks) not between 1 and 6 then
    raise exception 'COMPOSER_BLOCKS_INVALID';
  end if;
  v_duration:=nullif(v_draft->>'duration_minutes','')::integer;
  if v_duration is null or v_duration not between 15 and 180 then
    raise exception 'COMPOSER_DURATION_INVALID';
  end if;
  v_env:=upper(coalesce(v_draft->>'environment_code',''));
  if v_env not in ('HOME','BOX','GYM','OUTDOOR')
     or v_env<>upper(coalesce(p_environment_code,'')) then
    raise exception 'ENVIRONMENT_CHANGED_REQUIRES_RECOMPOSITION';
  end if;
  -- Outdoor needs the same explicit terrain gate as the standard generator.
  if v_env='OUTDOOR' and nullif(v_item.planning_context_json #>> '{w11,future_context,surface_code}','') is null then
    raise exception 'OUTDOOR_SURFACE_REQUIRED';
  end if;
  v_region:=nullif(v_draft->>'target_region','');
  v_focus:=coalesce(nullif(v_draft#>>'{intent,focus}',''),'General Fitness');
  v_intent:=coalesce(nullif(v_item.planned_progression_intent,''),'MAINTAIN');
  v_inventory:=public.resolve_user_equipment_inventory(p_user_id,p_available_equipment,'c4-final-default',v_env);
  v_mechanic:=upper(coalesce(v_draft#>>'{mechanic,key}',''));
  IF v_draft->>'personal_program_version'='PERSONAL_PROGRAM_V1' THEN v_program_preview:=public.week_personal_program_preview_v1(p_user_id,v_draft,p_available_equipment); END IF;
  if exists(select 1 from jsonb_array_elements(v_blocks) b where upper(b->>'type')='WOD') then
    if not v_shared_wod and (v_mechanic not in ('AMRAP','EMOM','FOR_TIME','CIRCUIT','HIIT')
       or not exists(select 1 from public.workout_mechanics m where m.mechanic_key=v_mechanic
          and m.active and m.mechanic_kind='core' and m.manual_free_eligible)) then
      raise exception 'COMPOSER_MECHANIC_NOT_EXECUTABLE_%',v_mechanic;
    end if;
  end if;

  -- Preflight the entire user-selected structure before creating anything.
  for v_b in select value from jsonb_array_elements(v_blocks) loop
    v_block_ids:='{}'; -- separate uniqueness per authored block
    v_type:=upper(coalesce(v_b->>'type',''));
    IF v_type<>'WOD' AND coalesce(v_b->'manual_parameters','{}')<>'{}' THEN RAISE EXCEPTION 'COMPOSER_MANUAL_UNSUPPORTED_BLOCK'; END IF;
    IF (v_type NOT IN ('SKILL','STRENGTH','WOD') OR (v_type='SKILL' AND public.week_composer_preferences_v1(v_draft)->>'skill_target_path_key' IS NOT NULL) OR (v_type='WOD' AND NOT v_shared_wod))
      AND (coalesce(v_b->'manual_parameters','{}')<>'{}' OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_b->'exercises') q WHERE coalesce(q->'manual_dose','{}')<>'{}'))
    THEN RAISE EXCEPTION 'COMPOSER_MANUAL_UNSUPPORTED_BLOCK'; END IF;
    if v_type not in ('WARMUP','TABATA','STRENGTH','SKILL','WOD','CARDIO') then
      raise exception 'COMPOSER_UNSUPPORTED_BLOCK_%',v_type;
    end if;
    if v_type=any(v_keys) then raise exception 'COMPOSER_DUPLICATE_BLOCK_%',v_type; end if;
    v_keys:=array_append(v_keys,v_type);
    v_minutes:=nullif(v_b->>'minutes','')::integer;
    if v_minutes is null or v_minutes<2 or v_minutes>90 then
      raise exception 'COMPOSER_INVALID_BLOCK_DURATION_%',v_type;
    end if;
    if v_type='TABATA' and v_minutes<>4 then
      raise exception 'TABATA_MUST_BE_4_MINUTES';
    end if;
    v_total_minutes:=v_total_minutes+v_minutes;
    if jsonb_typeof(v_b->'exercises')<>'array' or jsonb_array_length(v_b->'exercises')=0
       or (jsonb_array_length(v_b->'exercises')>8 and not coalesce((v_draft->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1' AND v_env IN ('HOME','BOX','GYM')) and (v_type IN ('STRENGTH','WARMUP') or (v_type='SKILL' and public.week_composer_preferences_v1(v_draft)->>'skill_target_path_key' is null)),false)) then
      raise exception 'COMPOSER_BLOCK_EXERCISES_INVALID_%',v_type;
    end if;
    if v_type='WOD' and v_mechanic='EMOM'
       and v_minutes<jsonb_array_length(v_b->'exercises') then
      raise exception 'EMOM_TOO_SHORT_FOR_STATIONS';
    end if;
    for v_e in select value from jsonb_array_elements(v_b->'exercises') loop
      v_id:=v_e->>'id';
      if v_id is null or v_id=any(v_block_ids) then
        raise exception 'COMPOSER_DUPLICATE_OR_MISSING_EXERCISE_%',coalesce(v_id,'null');
      end if;
      v_block_ids:=array_append(v_block_ids,v_id);
      v_ids:=array_append(v_ids,v_id);
      select * into v_ex from public.exercises where id=v_id;
      if not found then raise exception 'COMPOSER_UNKNOWN_EXERCISE_%',v_id; end if;
      if (v_ex.catalogue_v23_managed and not (v_ex.manual_selectable or v_ex.coach_selectable))
        or not public.exercise_environment_eligible_v1(v_id,v_env)
        or not public.exercise_safe_for_zones(v_id,public.normalize_body_zone_ids(p_pain_zones))
        or not public.exercise_equipment_compatible(v_id,v_inventory) then
        raise exception 'COMPOSER_EXERCISE_INCOMPATIBLE_%',v_id;
      end if;
      if v_type='WARMUP' and not coalesce(v_ex.warmup_eligible,false) then
        raise exception 'COMPOSER_NOT_WARMUP_ELIGIBLE_%',v_id;
      end if;
      if v_type='TABATA' and not coalesce(v_ex.tabata_eligible,false) then
        raise exception 'COMPOSER_NOT_TABATA_ELIGIBLE_%',v_id;
      end if;
    end loop;
  end loop;
  if v_total_minutes>v_duration then
    raise exception 'COMPOSER_TIME_BUDGET_EXCEEDED';
  end if;

  -- Store the selected workload as an explicit user-authored expected-stimulus
  -- contract; the generic C4 target policy may not support every Composer focus.
  begin
    v_expected_stimulus:=public.build_session_stimulus_target(v_focus,v_duration,
      p_readiness::text,v_region,v_intent,'c4-final-default');
  exception when others then
    v_expected_stimulus:=jsonb_build_object(
      'stimulus_model_status','USER_AUTHORED_NOT_AUTO_DERIVED');
  end;
  v_expected_stimulus:=coalesce(v_expected_stimulus,'{}'::jsonb)||
    jsonb_build_object('source','W11_COMPOSER_DAY_J','user_authored',true,
      'focus',v_focus,'duration_minutes',v_duration,'readiness',p_readiness,
      'target_region',v_region,'progression_intent',v_intent,
      'auto_generation_used',false);

  -- A single transaction owns both the session and every exercise; any failed
  -- dose, compatibility or density check rolls everything back.
  v_session_id:=gen_random_uuid();
  insert into public.workout_sessions (
    id,user_id,status,duration_minutes,target_region,readiness,focus,
    available_equipment,injured_zones,generated_at,progression_intent,
    generated_workout,planning_context_json,expected_stimulus_json,quality_gate_json,generation_local_date,
    planned_environment_code,planned_environment_source,planned_environment_selected_at,planned_surface_code
  ) values (
    v_session_id,p_user_id,'generated',v_duration,v_region,p_readiness::text,v_focus,
    p_available_equipment,p_pain_zones,now(),v_intent,
    jsonb_build_object('version','w11-composer-player-v1','blocks','[]'::jsonb),
    jsonb_build_object('session_source','W11_COMPOSER_DAY_J','plan_item_id',v_item.id,
      'composer_draft',v_draft,'user_block_order_preserved',true,'day_j_readiness',p_readiness),
    v_expected_stimulus,
    jsonb_build_object('source','w11-composer-finalizer-v1','pass',true,
      'user_exercise_choices_preserved',true,'time_budget_minutes',v_duration),
    p_local_date,v_env,'USER_COMPOSER',now(),
    nullif(v_item.planning_context_json #>> '{w11,future_context,surface_code}','')
  );

  for v_b in select value from jsonb_array_elements(v_blocks) loop
    v_block_idx:=v_block_idx+1;
    v_type:=upper(v_b->>'type');
    v_minutes:=(v_b->>'minutes')::integer;
    v_count:=jsonb_array_length(v_b->'exercises');
    v_block_key:=case v_type when 'WARMUP' then 'warm_up'
      when 'TABATA' then 'tabata' when 'STRENGTH' then 'strength'
      when 'SKILL' then 'skill' else 'wod' end;
    v_params:='{}'::jsonb;
    v_rounds:=null;
    v_rest:=null;
    v_wod_minutes:=v_minutes;
    v_wod_plan:=null;
    v_skill_plan:=null;
    if v_type='CARDIO' then
      v_cardio_plan:=public.week_composer_cardio_authority_v1(p_user_id,public.week_composer_outdoor_context_v1(v_draft)||jsonb_build_object('focus',v_focus,'session_minutes',v_duration,
        'block_minutes',v_minutes,'environment_code',v_env,'equipment_names',to_jsonb(p_available_equipment),
        'pain_zones',to_jsonb(p_pain_zones),'readiness',p_readiness::text,'target_region',v_region,
        'progression_intent',v_intent,'exercises',v_b->'exercises'));
      if v_cardio_plan->>'status'<>'READY' then raise exception 'COMPOSER_CARDIO_RECOMPOSITION_REQUIRED_%',v_cardio_plan->>'reason'; end if;
      v_out_exercises:='[]'; v_item_idx:=0;
      for v_e in select value from jsonb_array_elements(v_cardio_plan#>'{block,exercises}') loop
        v_item_idx:=v_item_idx+1; v_exercise_instance_id:=gen_random_uuid();
        insert into public.workout_session_exercises(id,session_id,exercise_id,exercise_name,block_key,position,prescription,prescription_json,status,user_execution_status,expected_outcome_json,selection_provenance)
          values(v_exercise_instance_id,v_session_id,v_e->>'exercise_id',v_e->>'name','cardio',v_item_idx,
            v_e#>>'{prescription,text}',v_e->'prescription','pending','pending',v_e->'prescription','USER_SELECTED');
        v_out_exercises:=v_out_exercises||jsonb_build_array(v_e||jsonb_build_object('session_exercise_id',v_exercise_instance_id));
      end loop;
      v_out_blocks:=v_out_blocks||jsonb_build_array((v_cardio_plan->'block')||jsonb_build_object('exercises',v_out_exercises,'block_order',v_block_idx,'module_code','CARDIO','manual_selection',true));
      continue;
    end if;
    if v_type='WOD' and v_shared_wod then
      v_wod_plan:=public.week_composer_wod_authority_v2(p_user_id,jsonb_build_object(
        'mechanic_key',v_mechanic,'variant_key',v_draft#>>'{mechanic,variant_key}',
        'session_minutes',v_duration,'block_minutes',v_minutes,'exercises',v_b->'exercises',
        'equipment_names',to_jsonb(p_available_equipment),'environment_code',v_env,'focus',v_focus,
        'target_region',v_region,'progression_intent',v_intent,'readiness',p_readiness::text,
        'pain_zones',to_jsonb(p_pain_zones)));
      if v_wod_plan->>'status'<>'READY' then
        raise exception 'COMPOSER_WOD_RECOMPOSITION_REQUIRED_%',v_wod_plan->>'reason';
      end if;
      v_wod_plan:=public.week_composer_manual_wod_v1(v_wod_plan,v_b);
      v_params:=v_wod_plan->'parameters';
      if v_mechanic='DECK' then
        select array_agg(public.c4_deck_exercise_rep_cap_v1(p_user_id,value->>'exercise_id',p_readiness::text,v_intent) order by ordinality)
        into v_deck_caps from jsonb_array_elements(v_wod_plan#>'{candidate,exercises}') with ordinality;
        v_deck_plan:=public.c4_build_deck_plan_v2(v_session_id,(v_params->>'cards')::int,v_deck_caps);
        if not coalesce((v_deck_plan->>'safe')::boolean,false) then raise exception 'COMPOSER_NO_SAFE_DECK_DRAW'; end if;
        v_params:=v_params||jsonb_build_object('deck_order',v_deck_plan->'deck_order',
          'deck_order_version','deck-adaptive-order-v1','deck_suit_reps',v_deck_plan->'suit_reps',
          'deck_suit_card_counts',v_deck_plan->'suit_card_counts','deck_shuffle_attempt',v_deck_plan->'shuffle_attempt',
          'source_deck_cards',52,'without_replacement',true,'safe_random_draw',true);
      end if;
      v_sets:=null;
    elsif v_program_preview IS NOT NULL AND v_type IN ('WARMUP','STRENGTH') THEN
      SELECT value INTO v_ctx FROM jsonb_array_elements(v_program_preview->'blocks') WHERE value->>'type'=v_type;
      v_sets:=CASE WHEN v_type='WARMUP' THEN (v_ctx#>>'{exercises,0,sets}')::int ELSE NULL END;
      v_params:=jsonb_build_object('duration_minutes',v_minutes,'time',v_ctx->'time','manual_per_exercise',true,'dose_authority','PERSONAL_PROGRAM_V1')||CASE WHEN v_type='WARMUP' THEN jsonb_build_object('rounds',v_sets) ELSE '{}'::jsonb END;
    elsif v_type='WARMUP' then
      v_sets:=case when v_draft->>'skill_engine_version'='C4_COMPOSER_SKILL_V1' then 3 when v_minutes>=6 then 2 else 1 end;
      v_params:=jsonb_build_object('rounds',v_sets);
    elsif v_type='TABATA' then
      v_sets:=1;
      v_params:=jsonb_build_object('rounds',8,'work_seconds',20,'rest_seconds',10,
        'duration_minutes',4,'exercise_count',v_count);
    elsif (v_draft->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1' AND v_env IN ('HOME','BOX','GYM')) and (v_type='STRENGTH' or (v_type='SKILL' and public.week_composer_preferences_v1(v_draft)->>'skill_target_path_key' is null)) then
      v_skill_plan:=public.week_composer_skill_authority_v1(p_user_id,public.week_composer_skill_context_v1(v_draft,v_b,p_available_equipment,p_pain_zones,p_readiness::text));
      if v_skill_plan->>'status'<>'READY' then raise exception 'COMPOSER_FREE_SERIES_RECOMPOSITION_REQUIRED_%',v_skill_plan->>'reason';end if;
      v_sets:=null;
      v_params:=jsonb_build_object('duration_minutes',v_minutes,'dose_authority','COMPOSER_FREE_SERIES_V1','time',v_skill_plan->'time','manual_per_exercise',true);
    elsif v_type='STRENGTH' then
      v_strength_plan:=public.week_composer_strength_authority_v2(
        p_user_id,v_b->'exercises',v_duration,v_minutes,v_intent,
        p_available_equipment,v_focus,v_region,
        public.normalize_session_readiness(p_readiness::text),v_env
      );
      if v_strength_plan->>'status'<>'READY' then
        raise exception 'COMPOSER_STRENGTH_RECOMPOSITION_REQUIRED_%',v_strength_plan->>'status';
      end if;
      v_sets:=(v_strength_plan->>'sets')::int;
      v_rest:=(v_strength_plan->>'rest_seconds')::int;
      v_params:=jsonb_build_object(
        'sets',v_sets,'rest_seconds',v_rest,'duration_minutes',v_minutes,
        'dose_authority',v_strength_plan->>'source','time',v_strength_plan->'time'
      );
    elsif v_type='SKILL' then
      if v_draft->>'skill_engine_version'='C4_COMPOSER_SKILL_V1' then
        v_skill_plan:=public.week_composer_skill_authority_v1(p_user_id,
          public.week_composer_skill_context_v1(v_draft,v_b,p_available_equipment,p_pain_zones,p_readiness::text));
        if v_skill_plan->>'status'<>'READY' then
          raise exception 'COMPOSER_SKILL_RECOMPOSITION_REQUIRED_%',v_skill_plan->>'reason';
        end if;
        v_sets:=null;
        v_params:=jsonb_build_object('duration_minutes',v_minutes,'dose_authority',v_skill_plan->>'source','time',v_skill_plan->'time');
      else
        v_sets:=case when v_minutes>=15 then 3 else 2 end;
        v_rest:=60;
        v_params:=jsonb_build_object('sets',v_sets,'rest_seconds',v_rest,'duration_minutes',v_minutes);
      end if;
    else
      v_sets:=null;
      if v_mechanic='EMOM' then
        v_cycles:=floor(v_minutes::numeric/v_count)::integer;
        v_wod_minutes:=v_cycles*v_count;
        v_params:=jsonb_build_object('duration_minutes',v_wod_minutes,
          'cycles',v_cycles,'station_seconds',60,'exercise_count',v_count,
          'transition_budget_minutes',v_minutes-v_wod_minutes);
      elsif v_mechanic='AMRAP' then
        v_params:=jsonb_build_object('duration_minutes',v_minutes,'exercise_count',v_count);
      elsif v_mechanic='FOR_TIME' then
        v_rounds:=greatest(1,least(5,floor(v_minutes::numeric/4)::integer));
        v_params:=jsonb_build_object('rounds',v_rounds,'time_cap_minutes',v_minutes,
          'cap_seconds',v_minutes*60);
      elsif v_mechanic='CIRCUIT' then
        v_rounds:=greatest(2,least(4,floor(v_minutes::numeric/5)::integer));
        v_params:=jsonb_build_object('rounds',v_rounds,'rest_seconds',45,'rest_between_rounds_seconds',45,
          'duration_minutes',v_minutes);
      elsif v_mechanic='HIIT' then
        v_cycles:=floor(v_minutes::numeric/v_count)::integer;
        if v_cycles<2 then raise exception 'HIIT_TOO_SHORT_FOR_STATIONS'; end if;
        v_wod_minutes:=v_cycles*v_count;
        v_params:=jsonb_build_object('rounds',v_cycles,'exercise_count',v_count,
          'work_seconds',40,'rest_seconds',20,'duration_minutes',v_wod_minutes,
          'transition_budget_minutes',v_minutes-v_wod_minutes);
      end if;
    end if;
    v_estimated_round_seconds:=0;
    v_out_exercises:='[]'::jsonb;
    v_item_idx:=0;
    for v_e in select value from jsonb_array_elements(v_b->'exercises') loop
      v_item_idx:=v_item_idx+1;
      v_id:=v_e->>'id';
      select * into v_ex from public.exercises where id=v_id;
      if v_program_preview IS NOT NULL then
        SELECT ex->'prescription_json' INTO v_pres FROM jsonb_array_elements(v_program_preview->'blocks') z CROSS JOIN LATERAL jsonb_array_elements(z->'exercises') ex WHERE z->>'type'=v_type AND ex->>'id'=v_id;
        IF v_pres IS NULL THEN RAISE EXCEPTION 'PERSONAL_PROGRAM_DOSE_MISSING'; END IF;
        v_solver:=v_pres;
      elsif v_skill_plan is not null then
        select value->'prescription' into v_pres from jsonb_array_elements(v_skill_plan->'exercises')
          where value->>'exercise_id'=v_id;
        if v_pres is null then raise exception 'COMPOSER_SKILL_DOSE_MISSING'; end if;
        v_solver:=v_pres;
      elsif v_wod_plan is not null then
        select value->'prescription' into v_pres from jsonb_array_elements(v_wod_plan#>'{candidate,exercises}')
        where value->>'exercise_id'=v_id;
        if v_pres is null then raise exception 'COMPOSER_WOD_DOSE_MISSING'; end if;
        v_pres:=v_pres||jsonb_build_object('block_parameters',v_params);
        v_solver:=v_pres;
      else
      if v_type='STRENGTH' then
        select value->'solver_reference' into v_solver
        from jsonb_array_elements(v_strength_plan->'exercises') value
        where value->>'id'=v_id limit 1;
      else
        v_solver:=public.c2_solver_prescription(p_user_id,v_id,case when v_type='WARMUP' then '{"preparation_context":"composer_mobility_v1"}'::jsonb else '{}'::jsonb end,
          case when v_type='WARMUP' then 'WARMUP'
            when v_type='TABATA' then 'TABATA'
            when v_type='SKILL' then 'STRENGTH'
            else v_mechanic end,v_intent,v_inventory);
      end if;
      if jsonb_typeof(v_solver)<>'object' then raise exception 'COMPOSER_DOSE_UNAVAILABLE_%',v_id; end if;
      v_reps:=case when jsonb_typeof(v_solver->'reps_min')='number'
        then (v_solver->>'reps_min')::integer else null end;
      v_reps_max:=case when jsonb_typeof(v_solver->'reps_max')='number'
        then (v_solver->>'reps_max')::integer else null end;
      v_reps:=coalesce(v_reps,v_reps_max);
      v_pres:=jsonb_build_object('source','w11_composer_day_j_v1','finalized',true,
        'tracking_modes',case when v_type='WARMUP' and v_solver->>'mobility_warmup_contract'='v1' then v_solver->'tracking_modes' else coalesce(to_jsonb(v_ex.tracking_modes),'[]'::jsonb) end,
        'target_rpe_min',v_solver->'target_rpe_min','target_rpe_max',v_solver->'target_rpe_max',
        'solver_reference',v_solver,'duration_budget_minutes',v_minutes);
      if v_type='TABATA' then
        v_pres:=v_pres||jsonb_build_object('mechanic','TABATA','protocol',
          jsonb_build_object('rounds',8,'work_seconds',20,'rest_seconds',10),
          'duration_seconds',20,'text','20 s effort / 10 s récupération · 4 cycles par mouvement');
      elsif v_reps is not null and v_reps>0 then
        -- Strength doses are owned by C2/C4; do not apply a second cap.
        if v_type='STRENGTH' then
          v_reps:=greatest(1,v_reps);
        else
          v_reps:=greatest(1,least(v_reps,30));
        end if;
        -- Keep a real rest window inside each EMOM minute. Cap prescribed reps
        -- from the solver, never increase them to fill the available minute.
        if v_type='WOD' and v_mechanic='EMOM' then
          v_reps:=least(v_reps,10);
        end if;
        v_rep_time:=case when v_type='WOD' then 4 else 5 end;
        v_work_seconds:=v_reps*v_rep_time;
        v_estimated_round_seconds:=v_estimated_round_seconds+v_work_seconds+10;
        if v_type='WOD' and v_mechanic='EMOM' and v_work_seconds>42 then
          v_reps:=greatest(1,floor(42.0/v_rep_time)::integer);
          v_work_seconds:=v_reps*v_rep_time;
        end if;
        v_pres:=v_pres||jsonb_build_object('reps_min',v_reps,'reps_max',v_reps,
          'reps_semantics',coalesce(v_solver->>'reps_semantics','total'));
        if v_sets is not null then
          v_pres:=v_pres||jsonb_build_object('sets',v_sets,'rest_seconds',coalesce(v_rest,0));
        end if;
        v_pres:=v_pres||jsonb_build_object('text',
          case when v_sets is not null then v_sets||' × ' else '' end||v_reps||' reps');
      elsif jsonb_typeof(v_solver->'duration_seconds_min')='number' then
        v_work_seconds:=case when v_type='STRENGTH' or (v_type='WARMUP' and v_solver->>'mobility_warmup_contract'='v1') then
          (v_solver->>'duration_seconds_min')::integer
          else least(40,greatest(10,(v_solver->>'duration_seconds_min')::integer)) end;
        v_estimated_round_seconds:=v_estimated_round_seconds+v_work_seconds*case when v_type='WARMUP' and v_solver->>'mobility_warmup_contract'='v1' then 2 else 1 end+10;
        v_pres:=v_pres||jsonb_build_object('duration_seconds',v_work_seconds,
          'text',v_work_seconds||' s'||case when v_type='WARMUP' and v_solver->>'mobility_warmup_contract'='v1' then ' / côté' else '' end);
      elsif jsonb_typeof(v_solver->'distance_meters_min')='number' then
        v_pres:=v_pres||jsonb_build_object('distance_meters',
          (v_solver->>'distance_meters_min')::integer,
          'text',(v_solver->>'distance_meters_min')||' m');
        v_estimated_round_seconds:=v_estimated_round_seconds+45;
      else
        raise exception 'COMPOSER_EXERCISE_DOSE_NOT_ACTIONABLE_%',v_id;
      end if;
      -- Preserve explicit series scope/mode, without inferring from anatomy or changing fixed intervals.
      if v_type in ('WARMUP','SKILL','STRENGTH') then
        v_pres:=v_pres||jsonb_strip_nulls(jsonb_build_object('duration_semantics',CASE WHEN v_reps IS NULL AND jsonb_typeof(v_solver->'duration_seconds_min')='number' THEN v_solver->'duration_semantics' END,'distance_semantics',CASE WHEN v_reps IS NULL AND jsonb_typeof(v_solver->'duration_seconds_min') IS DISTINCT FROM 'number' AND jsonb_typeof(v_solver->'distance_meters_min')='number' THEN v_solver->'distance_semantics' END,'execution_side_mode',v_solver->'execution_side_mode','execution_side',v_solver->'execution_side','rest_between_sides_seconds',v_solver->'rest_between_sides_seconds'));
      end if;
      if v_type='WARMUP' and v_solver->>'count_unit'='pas' and v_solver->>'count_semantics'='total' and v_reps is not null then
        v_pres:=public.exercise_preparation_count_projection_v1(v_id,v_pres||jsonb_strip_nulls(jsonb_build_object('count_unit','pas','count_semantics','total','direction_semantics',v_solver->'direction_semantics','execution_directions',v_solver->'execution_directions','direction_instruction',v_solver->'direction_instruction','movement_instruction',v_solver->'movement_instruction')),v_reps)
          -ARRAY['target_rpe_min','target_rpe_max','target_duration_minutes'];
        v_pres:=v_pres||jsonb_build_object('text',case when v_sets is not null then v_sets||' × ' else '' end||v_reps||' pas au total · '||coalesce(v_solver->>'direction_instruction',v_solver->>'movement_instruction'));
      elsif v_type='WARMUP' and v_id='EX426' and v_solver->>'direction_semantics'='total' and v_pres->>'reps_semantics'='per_side' then
        v_pres:=(v_pres||jsonb_build_object('direction_semantics','total','execution_directions',v_solver->'execution_directions','direction_instruction',v_solver->'direction_instruction','text',(v_pres->>'text')||' / hanche · '||(v_solver->>'direction_instruction')))-ARRAY['target_rpe_min','target_rpe_max','target_duration_minutes'];
      elsif v_type='WARMUP' and v_solver->>'direction_semantics'='total' and v_pres->>'reps_semantics'='total' then
        v_pres:=(v_pres||jsonb_build_object('direction_semantics','total','execution_directions',v_solver->'execution_directions','direction_instruction',v_solver->'direction_instruction','text',(v_pres->>'text')||' au total · '||(v_solver->>'direction_instruction')))-ARRAY['target_rpe_min','target_rpe_max','target_duration_minutes'];
      end if;
      -- Preserve explicit unit in structured strength even without confirmed kg.
      if v_type='STRENGTH' and v_solver->>'load_scope' in ('per_implement','single_implement','total_external') then
        v_pres:=v_pres||jsonb_build_object('load_scope',v_solver->'load_scope');
      end if;
      -- Numeric loads only from confirmed engine prescriptions (never inferred).
      if jsonb_typeof(v_solver->'load_kg')='number' then
        v_pres:=v_pres||jsonb_build_object('load_kg',v_solver->'load_kg',
          'load_scope',v_solver->'load_scope');
      end if;
      end if; -- canonical WOD prescriptions bypass the legacy scalar formatter
      if v_type in ('WARMUP','STRENGTH','SKILL') and v_sets is not null then
        v_pres:=v_pres||jsonb_build_object('sets',v_sets,'rest_seconds',coalesce(v_rest,0),
          'reps_semantics',coalesce(v_pres->>'reps_semantics',v_solver->>'reps_semantics','total'));
        if v_pres?'execution_target_count' and v_pres?'count_semantics' then v_pres:=v_pres-'reps_semantics';end if;
      end if;
      IF v_program_preview IS NULL AND v_type IN ('STRENGTH','SKILL') AND v_pres->>'composer_series_version' IS DISTINCT FROM 'COMPOSER_FREE_SERIES_V1' THEN
        v_pres:=public.week_composer_manual_exercise_v1(v_id,v_pres,v_e->'manual_dose',v_type,null);
      END IF;
      v_exercise_instance_id:=gen_random_uuid();
      insert into public.workout_session_exercises (
        id,session_id,exercise_id,exercise_name,block_key,position,status,
        prescription,prescription_json,expected_outcome_json,
        expected_rpe_min,expected_rpe_max,solver_decision_json,selection_provenance,user_execution_status
      ) values (
        v_exercise_instance_id,v_session_id,v_id,coalesce(v_ex.display_name,v_ex.name),
        v_block_key,v_item_idx,'pending',v_pres->>'text',v_pres,v_pres,
        nullif(v_pres->>'target_rpe_min','')::numeric,
        nullif(v_pres->>'target_rpe_max','')::numeric,
        jsonb_build_object('source','w11_composer_day_j_v1','selection_provenance','USER_COMPOSER',
          'solver_source',v_solver->>'solver_version','original_block_type',v_type),
        'USER_SELECTED','pending'
      );
      v_ejson:=jsonb_build_object('id',v_id,'exercise_id',v_id,
        'session_exercise_id',v_exercise_instance_id,
        'name',coalesce(v_ex.display_name,v_ex.name),
        'family',v_ex.exercise_family,'region',v_ex.body_region,
        'pattern',v_ex.movement_pattern,'tracking_modes',case when v_type='WARMUP' and v_solver->>'mobility_warmup_contract'='v1' then v_solver->'tracking_modes' else to_jsonb(v_ex.tracking_modes) end,
        'prescription',v_pres,'prescription_json',v_pres);
      v_out_exercises:=v_out_exercises||jsonb_build_array(v_ejson);
    end loop;
    if v_type='WOD' and v_wod_plan is null and (
       (v_mechanic='AMRAP' and v_estimated_round_seconds>v_minutes*60*0.85)
       or (v_mechanic in ('FOR_TIME','CIRCUIT')
         and (v_estimated_round_seconds*v_rounds
            + greatest(0,v_rounds-1)*coalesce(v_params->>'rest_seconds','0')::integer)>v_minutes*60*0.85)
       ) then
      raise exception 'COMPOSER_DENSITY_EXCEEDS_BUDGET';
    end if;
    IF v_program_preview IS NULL AND v_type IN ('SKILL','STRENGTH') AND (v_skill_plan->>'version') IS DISTINCT FROM 'COMPOSER_FREE_SERIES_V1' THEN
      v_ctx:=public.week_composer_manual_series_preview_v1(jsonb_build_object('type',v_type,'minutes',v_minutes,'time',v_params->'time','exercises',v_out_exercises),jsonb_build_object('exercises','[]'::jsonb));
      IF v_ctx#>>'{time,manual_estimate}'='true' THEN
        v_params:=v_params||jsonb_build_object('time',v_ctx->'time','manual_per_exercise',true);
        IF v_skill_plan IS NOT NULL THEN v_skill_plan:=v_skill_plan||jsonb_build_object('time',v_ctx->'time'); END IF;
      END IF;
    END IF;
    if v_type='WARMUP' and v_draft->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1' and v_env in ('HOME','BOX','GYM') then
      v_params:=v_params||jsonb_build_object('time',public.week_composer_free_warmup_time_v1(v_out_exercises,v_minutes));
    end if;
    if v_type='WOD' then
      v_wod_mechanic:=v_mechanic;
      v_wod_params:=v_params;
    end if;
    v_out_blocks:=v_out_blocks||jsonb_build_array(jsonb_build_object(
      'block_key',v_block_key,'block_name',coalesce(v_b->>'label',initcap(v_type)),
      'module_code',v_type,'duration_minutes',v_wod_minutes,
      'mechanic',case when v_type='WOD' then v_mechanic when v_type='STRENGTH' then 'SETS_REPS'
        when v_type='TABATA' then 'TABATA' when v_type='WARMUP' then 'WARMUP' else 'SKILL' end,
      'mechanic_json',jsonb_build_object(
        'mechanic_key',case when v_type='WOD' then v_mechanic when v_type='STRENGTH' then 'SETS_REPS'
        when v_type='TABATA' then 'TABATA' when v_type='WARMUP' then 'WARMUP' else 'SKILL' end,
        'variant_key',case when v_type='WOD' and v_shared_wod then v_draft#>>'{mechanic,variant_key}' else null end,
        'parameters',v_params,'source','W11_COMPOSER_DAY_J'),
      'exercises',v_out_exercises,'user_editable',true,'manual_selection',true,
      'block_order',v_block_idx,'warmup_rounds',case when v_type='WARMUP' then v_sets else null end
    )||case when v_type='WARMUP' and v_draft->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1' and v_env in ('HOME','BOX','GYM') then jsonb_build_object('time',v_params->'time') else '{}'::jsonb end||case when v_skill_plan is not null then jsonb_build_object(
      'skill_contract',v_skill_plan->'skill_contract','curriculum',v_skill_plan->'curriculum',
      'skill_path',v_skill_plan->'skill_path','time',v_skill_plan->'time','advisories',v_skill_plan->'advisories') else '{}'::jsonb end);
  end loop;

  update public.workout_sessions
    set generated_workout=jsonb_build_object('version','w11-composer-player-v1',
      'meta',jsonb_build_object('source','w11_composer','plan_item_id',v_item.id,'environment_code',v_env,
        'focus',v_focus,'target_region',v_region,'total_duration_minutes',v_duration,
        'day_j_dose_finalized',true,'original_selection_preserved',true),
      'blocks',v_out_blocks),
      mechanic_json=case when v_wod_mechanic is null then '{}'::jsonb else
        jsonb_build_object('mechanic_key',v_wod_mechanic,
          'variant_key',case when v_shared_wod then v_draft#>>'{mechanic,variant_key}' else null end,
          'parameters',v_wod_params,'source','W11_COMPOSER_DAY_J') end,
      updated_at=now()
    where id=v_session_id;
  update public.user_training_plan_items
    set session_id=v_session_id,status='claimed',claimed_at=coalesce(claimed_at,now()),
      updated_at=now()
    where id=v_item.id;
  return jsonb_build_object('status','READY','session_id',v_session_id,
    'plan_item_id',v_item.id,'idempotent',false,
    'block_count',jsonb_array_length(v_out_blocks),
    'exercise_count',cardinality(v_ids),
    'mechanic',v_wod_mechanic,
    'duration_minutes',v_duration,'planned_block_minutes',v_total_minutes,
    'source','W11_COMPOSER_DAY_J_V1');
end;
$function$;


do $warm$
declare u uuid:=gen_random_uuid(); eq text[]; draft jsonb; p jsonb; c jsonb; item uuid; sid uuid; result jsonb; actual jsonb;
begin
 insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at) values(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-free-warmup-'||u||'@example.invalid',now(),now());
 insert into public.profiles(id,weight,experience,subscription_tier) values(u,80,'intermediate','FREE') on conflict(id) do update set weight=80,experience='intermediate',subscription_tier='FREE';
 perform set_config('request.jwt.claim.sub',u::text,true);
 select array_agg(name order by id) into eq from public.equipment_catalog_v2;
 draft:='{"version":"w11-composer-draft-v1","structure_stable":true,"free_selection_version":"COMPOSER_FREE_SELECTION_V1","skill_engine_version":"C4_COMPOSER_SKILL_V1","duration_minutes":45,"environment_code":"HOME","progression_intent":"MAINTAIN","preferences":{"version":"composer-preferences-v1","preferred_regions":["Lower"]},"intent":{"key":"STRENGTH","focus":"Strength"},"architecture":{"key":"qa-warmup","blocks":[{"type":"WARMUP","minutes":8,"exercises":[{"id":"EX421"},{"id":"EX422"},{"id":"EX429"},{"id":"EX430"},{"id":"EX433"},{"id":"EX438"},{"id":"EXW001"},{"id":"EXW037"},{"id":"EX323"},{"id":"EX423"}]},{"type":"TABATA","minutes":4,"exercises":[{"id":"EX081"}]},{"type":"SKILL","minutes":28,"selection_mode":"MANUAL","exercises":[{"id":"EX033"},{"id":"EX051"}]}]}}'::jsonb;
 p:=public.week_composer_prescription_preview_v1(u,draft,eq);
 if p->>'status'<>'PREVIEW' or jsonb_array_length(p#>'{blocks,0,exercises}')<>10 then raise exception 'FREE_WARMUP_PREVIEW: %',p;end if;
 if not (p#>'{blocks,0,time,advisories}'?'DURATION_OVER_TARGET') then raise exception 'WARMUP_OVER_TARGET_HIDDEN';end if;
 insert into public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json)
 values(u,0,current_date,'available',45,'Strength','MAINTAIN','{"w11":{}}'::jsonb) returning id into item;
 perform public.week_save_composer_draft_v1(u,item,draft);
 c:=public.week_compile_composer_day_j_v1(u,item,current_date,6,array['Aucune'],eq,'HOME');
 if c->>'status'<>'READY' then raise exception 'FREE_WARMUP_COMPILE: %',c;end if;
 sid:=(c->>'session_id')::uuid;
 select v into actual from public.workout_sessions ws,jsonb_array_elements(ws.generated_workout->'blocks') v where ws.id=sid and v->>'block_key'='warm_up';
 if (select count(*) from public.workout_session_exercises where session_id=sid and block_key='warm_up')<>10 then raise exception 'FREE_WARMUP_COUNT';end if;
 if actual->'time' is distinct from p#>'{blocks,0,time}' then raise exception 'FREE_WARMUP_TIME_DRIFT: % vs %',actual->'time',p#>'{blocks,0,time}';end if;
 result:=jsonb_build_object('warmup_count',10,'rounds',actual->'warmup_rounds','time',actual->'time','compile_status',c->>'status','preview_status',p->>'status');
 perform set_config('ugerod.qa_free_warmup',result::text,true);
end $warm$;
select current_setting('ugerod.qa_free_warmup')::jsonb result;

do $qa$
declare u uuid; eq text[]; b text; env text; m int; total int; n int:=0; ids jsonb:='[{"id":"EX009"},{"id":"EX033"},{"id":"EX051"},{"id":"EX084"},{"id":"EX093"},{"id":"EX095"},{"id":"EX301"},{"id":"EX307"},{"id":"EX309"},{"id":"EX321"}]'; draft jsonb; preview jsonb; compiled jsonb; again jsonb; item uuid; sid uuid; actual jsonb; e jsonb; persisted jsonb; result jsonb:='[]'; t jsonb;
begin
 select array_agg(name order by id) into eq from public.equipment_catalog_v2;
 foreach b in array array['SKILL','STRENGTH'] loop
 foreach env in array array['HOME','BOX','GYM'] loop
 foreach m in array array[12,27,45] loop
   n:=n+1;total:=case when m=12 then 30 else 60 end;
   u:=gen_random_uuid();perform set_config('request.jwt.claim.sub','',true);
   insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at) values(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-free-series-e2e-'||u||'@example.invalid',now(),now());
   insert into public.profiles(id,weight,experience,subscription_tier) values(u,80,'intermediate','FREE') on conflict(id) do update set weight=80,experience='intermediate',subscription_tier='FREE';
   perform set_config('request.jwt.claim.sub',u::text,true);
   if env in ('BOX','GYM') then
     insert into public.user_environment_equipment_presets(user_id,environment_code,equipment_id,quantity)
     select u,env,id,2 from public.equipment_catalog_v2
     on conflict(user_id,environment_code,equipment_id) do update set quantity=excluded.quantity;
   end if;
   draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'free_selection_version','COMPOSER_FREE_SELECTION_V1','skill_engine_version','C4_COMPOSER_SKILL_V1','duration_minutes',total,'environment_code',env,'progression_intent','MAINTAIN','preferences','{"version":"composer-preferences-v1","preferred_regions":["Lower"]}'::jsonb,'intent','{"key":"STRENGTH","focus":"Strength"}'::jsonb,
    'architecture',jsonb_build_object('key','qa-free','blocks',jsonb_build_array(jsonb_build_object('type','WARMUP','minutes',5,'exercises','[{"id":"EX158"}]'::jsonb),jsonb_build_object('type','TABATA','minutes',4,'exercises','[{"id":"EX081"}]'::jsonb),jsonb_build_object('type',b,'minutes',m,'selection_mode','MANUAL','exercises',ids))));
   if m=27 then draft:=jsonb_set(draft,'{architecture,blocks,2,exercises,1,manual_dose}','{"sets":4,"reps":12,"rest_seconds":90}'::jsonb,true);end if;
   preview:=public.week_composer_prescription_preview_v1(u,draft,eq);
   if preview->>'status'<>'PREVIEW' or jsonb_array_length(preview#>'{blocks,2,exercises}')<>10 then raise exception 'FREE_PREVIEW_%: %',n,preview;end if;
   insert into public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json)
   values(u,0,current_date,'available',total,'Strength','MAINTAIN','{"w11":{}}'::jsonb) returning id into item;
   perform public.week_save_composer_draft_v1(u,item,draft);
   compiled:=public.week_compile_composer_day_j_v1(u,item,current_date,6,array['Aucune'],eq,env);
   if compiled->>'status'<>'READY' then raise exception 'FREE_COMPILE_%: %',n,compiled;end if;
   sid:=(compiled->>'session_id')::uuid;
   select v into actual from public.workout_sessions ws,jsonb_array_elements(ws.generated_workout->'blocks') v where ws.id=sid and v->>'block_key'=lower(b);
   if (actual#>>'{time,prescribed_seconds}')::numeric is distinct from (preview#>>'{blocks,2,time,prescribed_seconds}')::numeric then raise exception 'FREE_TIME_PARITY_%',n;end if;
   if (select count(*) from public.workout_session_exercises where session_id=sid and block_key=lower(b))<>10 then raise exception 'FREE_COUNT_PARITY_%',n;end if;
   for e in select value from jsonb_array_elements(preview#>'{blocks,2,exercises}') loop
     select prescription_json into persisted from public.workout_session_exercises where session_id=sid and block_key=lower(b) and exercise_id=e->>'id';
     if persisted is distinct from e->'prescription_json' then raise exception 'FREE_DOSE_PARITY_%_%: % vs %',n,e->>'id',persisted,e->'prescription_json';end if;
   end loop;
   again:=public.week_compile_composer_day_j_v1(u,item,current_date,6,array['Aucune'],eq,env);
   if again->>'status'<>'ALREADY_READY' or again->>'session_id'<>sid::text then raise exception 'FREE_IDEMPOTENCE_%',n;end if;
   result:=result||jsonb_build_array(jsonb_build_object('block',b,'env',env,'minutes',m,'count',10,'seconds',actual#>'{time,prescribed_seconds}','advisories',actual->'advisories','dose_parity',true,'time_parity',true,'idempotent',true));
 end loop;end loop;end loop;
 perform set_config('ugerod.qa_free_e2e',result::text,true);
end $qa$;
select current_setting('ugerod.qa_free_e2e')::jsonb result;

-- Model round-trip uses the same free authority as preview and Jour J.
do $model_setup$
declare u uuid:=gen_random_uuid(); a uuid; b uuid;
begin
 insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
 values(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-free-model-'||u||'@example.invalid',now(),now());
 insert into public.profiles(id,weight,experience,subscription_tier) values(u,80,'intermediate','FREE')
 on conflict(id) do update set weight=80,experience='intermediate',subscription_tier='FREE';
 insert into public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json)
 values(u,0,current_date,'available',60,'Strength','MAINTAIN','{"w11":{}}') returning id into a;
 insert into public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json)
 values(u,1,current_date+1,'available',60,'Strength','MAINTAIN','{"w11":{}}') returning id into b;
 perform set_config('request.jwt.claim.sub',u::text,true);
 perform set_config('ugerod.qa_free_model_a',a::text,true);
 perform set_config('ugerod.qa_free_model_b',b::text,true);
end $model_setup$;
set local role authenticated;
do $model_qa$
declare u uuid:=auth.uid(); a uuid:=current_setting('ugerod.qa_free_model_a')::uuid; b uuid:=current_setting('ugerod.qa_free_model_b')::uuid;
 eq text[]; d jsonb; p jsonb; saved jsonb; imported jsonb; reused jsonb; ca jsonb; cb jsonb; e jsonb; persisted jsonb; sid uuid; m uuid;
begin
 select array_agg(name order by id) into eq from public.equipment_catalog_v2;
 d:='{"version":"w11-composer-draft-v1","structure_stable":true,"free_selection_version":"COMPOSER_FREE_SELECTION_V1","skill_engine_version":"C4_COMPOSER_SKILL_V1","duration_minutes":60,"environment_code":"HOME","progression_intent":"MAINTAIN","preferences":{"version":"composer-preferences-v1","preferred_regions":["Lower"]},"intent":{"key":"STRENGTH","focus":"Strength"},"architecture":{"key":"qa-free-model","title":"QA free model","blocks":[{"type":"WARMUP","minutes":5,"exercises":[{"id":"EX158"}]},{"type":"TABATA","minutes":4,"exercises":[{"id":"EX081"}]},{"type":"SKILL","minutes":27,"selection_mode":"MANUAL","exercises":[{"id":"EX009"},{"id":"EX033","manual_dose":{"sets":4,"reps":12,"rest_seconds":90}},{"id":"EX051"},{"id":"EX084"},{"id":"EX093"},{"id":"EX095"},{"id":"EX301"},{"id":"EX307"},{"id":"EX309"},{"id":"EX321"}]}]}}';
 p:=public.week_composer_prescription_preview_v1(u,d,eq);
 if p->>'status' is distinct from 'PREVIEW' or jsonb_array_length(p#>'{blocks,2,exercises}') is distinct from 10 then raise exception 'FREE_MODEL_PREVIEW_FAILED %',p; end if;
 d:=d||jsonb_build_object('prescription_preview',p);
 saved:=public.week_save_composer_with_model_v1(u,a,d,null,false);
 if saved->>'status' is distinct from 'SAVED' or saved->>'model_id' is null then raise exception 'FREE_MODEL_SAVE_FAILED %',saved; end if;
 m:=(saved->>'model_id')::uuid;
 select draft into imported from public.personal_workout_models where id=m;
 if imported->>'free_selection_version' is distinct from 'COMPOSER_FREE_SELECTION_V1'
 or imported->'architecture' is distinct from d->'architecture'
 or imported->'prescription_preview' is distinct from p then raise exception 'FREE_MODEL_SNAPSHOT_DRIFT'; end if;
 reused:=public.week_save_composer_with_model_v1(u,b,imported||jsonb_build_object('target_date',current_date+1),null,false);
 if reused->>'status' is distinct from 'SAVED' or reused->>'model_id' is distinct from m::text then raise exception 'FREE_MODEL_REUSE_FAILED %',reused; end if;
 ca:=public.week_compile_composer_day_j_v1(u,a,current_date,6,array['Aucune'],eq,'HOME');
 cb:=public.week_compile_composer_day_j_v1(u,b,current_date+1,6,array['Aucune'],eq,'HOME');
 if ca->>'status' is distinct from 'READY' or cb->>'status' is distinct from 'READY' or ca->>'session_id' is not distinct from cb->>'session_id' then raise exception 'FREE_MODEL_COMPILE_FAILED % %',ca,cb; end if;
 foreach sid in array array[(ca->>'session_id')::uuid,(cb->>'session_id')::uuid] loop
   if (select count(*) from public.workout_session_exercises where session_id=sid and block_key='skill')<>10 then raise exception 'FREE_MODEL_COUNT_DRIFT'; end if;
   for e in select value from jsonb_array_elements(p#>'{blocks,2,exercises}') loop
      select prescription_json into persisted from public.workout_session_exercises where session_id=sid and block_key='skill' and exercise_id=e->>'id';
      if persisted is distinct from e->'prescription_json' then raise exception 'FREE_MODEL_DOSE_DRIFT_%',e->>'id'; end if;
   end loop;
   if (select prescription_json->>'composer_series_version' from public.workout_session_exercises where session_id=sid and exercise_id='EX033' and block_key='skill') is distinct from 'COMPOSER_FREE_SERIES_V1' then raise exception 'FREE_MODEL_VERSION_DRIFT';end if;
 end loop;
end $model_qa$;
reset role;
select 'PASS free model: version, ordered architecture, preview, same model, two independent sessions, all 20 exact doses' result;


-- Free series replacement dose projection. Internal only: the existing
-- directional candidate selector must still qualify the relation and runtime.
-- No mutation, no new public RPC, no change to legacy selection.
create function ugerod_private.composer_free_swap_dose_v1(p_user_id uuid,p_instance_id uuid,p_candidate_id text)
returns jsonb language plpgsql stable security invoker set search_path to public,pg_temp
as $free_swap$
declare target record; ws public.workout_sessions%rowtype; d jsonb; b jsonb; ctx jsonb; plan jsonb; dose jsonb; old_dose jsonb;
begin
 if auth.uid() is null or auth.uid()<>p_user_id then raise exception 'FORBIDDEN_FREE_SWAP' using errcode='42501';end if;
 select wse.* into target from public.workout_session_exercises wse join public.workout_sessions s on s.id=wse.session_id
 where wse.id=p_instance_id and s.user_id=p_user_id;
 if not found then return jsonb_build_object('status','REJECTED','reason','INSTANCE_NOT_ACCESSIBLE');end if;
 old_dose:=target.prescription_json;
 if old_dose->>'composer_series_version' is distinct from 'COMPOSER_FREE_SERIES_V1' or target.block_key not in ('skill','strength') then
 return jsonb_build_object('status','NOT_APPLICABLE','reason','NOT_FREE_SERIES');end if;
 select * into ws from public.workout_sessions where id=target.session_id and user_id=p_user_id;
 if ws.status not in ('generated','in_progress') or p_candidate_id is null or p_candidate_id=target.exercise_id
 or exists(select 1 from public.workout_session_exercises e where e.session_id=target.session_id and e.id<>target.id and e.exercise_id=p_candidate_id) then
 return jsonb_build_object('status','REJECTED','reason','INVALID_REPLACEMENT_CONTEXT');end if;
 if not exists(select 1 from public.exercises e where e.id=p_candidate_id and e.coach_selectable is true) then
 return jsonb_build_object('status','REJECTED','reason','EXERCISE_SELECTION_CLOSED');end if;
 if jsonb_typeof(old_dose->'sets') is distinct from 'number' or jsonb_typeof(old_dose->'rest_seconds') is distinct from 'number' then
 return jsonb_build_object('status','REJECTED','reason','FREE_SWAP_SLOT_UNAVAILABLE');end if;
 d:=ws.planning_context_json->'composer_draft';
 select value into b from jsonb_array_elements(d#>'{architecture,blocks}') where value->>'type'=upper(target.block_key);
 if d->>'free_selection_version' is distinct from 'COMPOSER_FREE_SELECTION_V1' or b is null then
 return jsonb_build_object('status','REJECTED','reason','FREE_SWAP_CONTEXT_UNAVAILABLE');end if;
 d:=d||jsonb_build_object('environment_code',ws.planned_environment_code);
 b:=b||jsonb_build_object('selection_mode','MANUAL','exercises',jsonb_build_array(jsonb_build_object('id',p_candidate_id,
 'manual_dose',jsonb_build_object('sets',old_dose->'sets','rest_seconds',old_dose->'rest_seconds'))));
 ctx:=public.week_composer_skill_context_v1(d,b,ws.available_equipment,ws.injured_zones,ws.readiness::text);
 plan:=public.week_composer_free_series_v1(p_user_id,ctx);
 if plan->>'status' is distinct from 'CANDIDATE' then return plan;end if;
 dose:=plan#>'{exercises,0,prescription}';
 if dose->>'composer_series_version' is distinct from 'COMPOSER_FREE_SERIES_V1'
 or dose->'sets' is distinct from old_dose->'sets' or dose->'rest_seconds' is distinct from old_dose->'rest_seconds' then
 return jsonb_build_object('status','REJECTED','reason','FREE_SWAP_DOSE_DRIFT');end if;
 return jsonb_build_object('status','CANDIDATE','exercise_id',p_candidate_id,'session_exercise_id',p_instance_id,
 'prescription',dose,'replacement_only_time',plan->'time','advisories',plan->'advisories',
 'requires_directional_and_runtime_validation',true,'mutated',false);
end $free_swap$;
revoke all on function ugerod_private.composer_free_swap_dose_v1(uuid,uuid,text) from public,anon,authenticated;

do $swap_baseline$
declare u uuid; eq text[]; d jsonb; item uuid; c jsonb; sid uuid; xid uuid; r jsonb; dose jsonb; env text; b text; results jsonb:='[]'; alt jsonb; wrong jsonb;
begin
 select array_agg(name order by id) into eq from public.equipment_catalog_v2;
 foreach env in array array['HOME','BOX','GYM'] loop
 foreach b in array array['SKILL','STRENGTH'] loop
 u:=gen_random_uuid();perform set_config('request.jwt.claim.sub','',true);
 insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at) values(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-free-swap-'||u||'@example.invalid',now(),now());
 insert into public.profiles(id,weight,experience,subscription_tier) values(u,80,'intermediate','FREE') on conflict(id) do update set weight=80,experience='intermediate',subscription_tier='FREE';
 perform set_config('request.jwt.claim.sub',u::text,true);
 if env in ('BOX','GYM') then
 insert into public.user_environment_equipment_presets(user_id,environment_code,equipment_id,quantity)
 select u,env,id,2 from public.equipment_catalog_v2 on conflict(user_id,environment_code,equipment_id) do update set quantity=excluded.quantity;
 end if;
 d:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'free_selection_version','COMPOSER_FREE_SELECTION_V1','skill_engine_version','C4_COMPOSER_SKILL_V1','duration_minutes',60,'environment_code',env,'progression_intent','MAINTAIN','preferences','{"version":"composer-preferences-v1","preferred_regions":["Lower"]}'::jsonb,'intent','{"key":"STRENGTH","focus":"Strength"}'::jsonb,'architecture',jsonb_build_object('key','qa-swap','blocks',jsonb_build_array(jsonb_build_object('type','WARMUP','minutes',5,'exercises','[{"id":"EX158"}]'::jsonb),jsonb_build_object('type','TABATA','minutes',4,'exercises','[{"id":"EX081"}]'::jsonb),jsonb_build_object('type',b,'minutes',27,'selection_mode','MANUAL','exercises','[{"id":"EX033","manual_dose":{"sets":4,"reps":12,"rest_seconds":90}},{"id":"EX009"}]'::jsonb))));
 insert into public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) values(u,0,current_date,'available',60,'Strength','MAINTAIN','{"w11":{}}') returning id into item;
 perform public.week_save_composer_draft_v1(u,item,d);
 c:=public.week_compile_composer_day_j_v1(u,item,current_date,6,array['Aucune'],eq,env);
 if c->>'status' is distinct from 'READY' then raise exception 'SWAP_BASE_COMPILE %',c;end if;
 sid:=(c->>'session_id')::uuid;
 select id,prescription_json into xid,dose from public.workout_session_exercises where session_id=sid and block_key=lower(b) and exercise_id='EX033';
 if dose->>'composer_series_version' is distinct from 'COMPOSER_FREE_SERIES_V1' then raise exception 'FREE_VERSION_MISSING';end if;
 r:=public.c4_swap_session_exercise_v3(u,xid,'easier','{}',false);
 if (r->>'status') is distinct from (case when b='SKILL' then 'NO_SAFE_SWAP' else 'NOT_SUPPORTED' end) then raise exception 'SWAP_BASE_CHANGED %',r;end if;
 alt:=ugerod_private.composer_free_swap_dose_v1(u,xid,'EX030');
 if alt->>'status' is distinct from 'CANDIDATE' or alt#>>'{prescription,sets}' is distinct from '4' or alt#>>'{prescription,rest_seconds}' is distinct from '90'
 or alt#>>'{prescription,composer_series_version}' is distinct from 'COMPOSER_FREE_SERIES_V1'
 or alt#>'{prescription,execution_target_reps}' is null then raise exception 'FREE_SWAP_PROJECTION_FAILED %',alt;end if;
 wrong:=ugerod_private.composer_free_swap_dose_v1(u,xid,'EX601');
 if wrong->>'reason' is distinct from 'EXERCISE_SELECTION_CLOSED' then raise exception 'FREE_SWAP_CLOSED_CATALOGUE %',wrong;end if;
 wrong:=ugerod_private.composer_free_swap_dose_v1(u,xid,'EX009');
 if wrong->>'reason' is distinct from 'INVALID_REPLACEMENT_CONTEXT' then raise exception 'FREE_SWAP_DUPLICATE %',wrong;end if;
 if (select prescription_json from public.workout_session_exercises where id=xid) is distinct from dose then raise exception 'FREE_SWAP_PREVIEW_MUTATED';end if;
 begin
 perform ugerod_private.composer_free_swap_dose_v1(gen_random_uuid(),xid,'EX030');
 raise exception 'FREE_SWAP_FOREIGN_USER_ALLOWED';
 exception when insufficient_privilege then null;end;
 results:=results||jsonb_build_array(jsonb_build_object('env',env,'block',b,'legacy_status',r->>'status','projection',alt->>'status','sets',alt#>'{prescription,sets}','reps',alt#>'{prescription,execution_target_reps}','rest',alt#>'{prescription,rest_seconds}','version',alt#>'{prescription,composer_series_version}','closed_catalogue_rejected',true,'duplicate_rejected',true,'foreign_user_rejected',true,'no_mutation',true));
 end loop;end loop;
 perform set_config('ugerod.qa_free_swap_baseline',results::text,true);
end $swap_baseline$;
select current_setting('ugerod.qa_free_swap_baseline')::jsonb result;

rollback;
