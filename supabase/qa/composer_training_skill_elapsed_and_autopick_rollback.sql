-- Qualification source for the versioned internal authority; not activated.
-- All objects and synthetic fixtures rollback.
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
 x jsonb; row_e record; v_id text; seen text[]:='{}'; plan jsonb; dose jsonb; unit jsonb;
 out_ex jsonb:='[]'; sets int; rest_s numeric; unit_count int;
 active_s numeric:=0; recovery_s numeric:=0; transition_s numeric:=0; side_s numeric:=0;
 change_rest_s numeric:=0; setup_s numeric; load_s numeric; elapsed numeric; candidate jsonb; gate jsonb; projection jsonb; envelope jsonb;
 previous_dose jsonb;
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
 plan:=public.week_composer_strength_authority_v2(p_user_id,chosen,duration,m,intent,equipment,focus,region,readiness,env);
 if coalesce(plan->>'status','') not in ('READY','UNDERFILLED') or coalesce((plan->>'sets')::int,0)<1 then
   return jsonb_build_object('status','REJECTED','reason','STRENGTH_AUTHORITY_REJECTED','authority_status',plan->>'status');
 end if;
 if jsonb_array_length(plan->'exercises')<>jsonb_array_length(chosen) then
   return jsonb_build_object('status','REJECTED','reason','STRENGTH_SELECTION_DRIFT');
 end if;
 for x in select value from jsonb_array_elements(plan->'exercises') loop
   unit_count:=num_nonnulls(x->>'reps',x->>'duration_seconds',x->>'distance_meters');
   if unit_count<>1 then return jsonb_build_object('status','REJECTED','reason','AMBIGUOUS_UNIT','exercise_id',x->>'id'); end if;
   if x->>'reps' is not null and not coalesce((x->>'reps')::numeric between (x#>>'{solver_reference,reps_min}')::numeric and (x#>>'{solver_reference,reps_max}')::numeric,false) then
     return jsonb_build_object('status','REJECTED','reason','REPS_OUTSIDE_C2_BOUNDS');
   elsif x->>'duration_seconds' is not null and not coalesce((x->>'duration_seconds')::numeric between (x#>>'{solver_reference,duration_seconds_min}')::numeric and (x#>>'{solver_reference,duration_seconds_max}')::numeric,false) then
     return jsonb_build_object('status','REJECTED','reason','TIME_OUTSIDE_C2_BOUNDS');
   elsif x->>'distance_meters' is not null and not coalesce((x->>'distance_meters')::numeric between (x#>>'{solver_reference,distance_meters_min}')::numeric and (x#>>'{solver_reference,distance_meters_max}')::numeric,false) then
     return jsonb_build_object('status','REJECTED','reason','DISTANCE_OUTSIDE_C2_BOUNDS');
   end if;
   dose:=(x->'solver_reference')||jsonb_strip_nulls(jsonb_build_object(
     'execution_target_reps',x->'reps','execution_target_duration_seconds',x->'duration_seconds','execution_target_distance_meters',x->'distance_meters',
     'sets',x->'sets','rest_seconds',x->'rest_seconds','rest_between_sets_seconds',x->'rest_seconds'));
   dose:=public.week_composer_manual_exercise_v1(x->>'id',dose,'{}'::jsonb,'SKILL',null);
   unit:=public.c3_unit_estimate(x->>'id',dose,'c3-sim-default');
   if unit->>'estimate_basis'='fallback_20_seconds'
    or (x->>'reps' is not null and (unit->>'reps_each')::numeric is distinct from (x->>'reps')::numeric)
    or (x->>'duration_seconds' is not null and (unit->>'duration_seconds')::numeric is distinct from (x->>'duration_seconds')::numeric)
    or (x->>'distance_meters' is not null and (unit->>'distance_meters')::numeric is distinct from (x->>'distance_meters')::numeric) then
      return jsonb_build_object('status','REJECTED','reason','C3_EXECUTION_UNIT_DRIFT','exercise_id',x->>'id');
   end if;
   sets:=(x->>'sets')::int; rest_s:=(x->>'rest_seconds')::numeric;
   active_s:=active_s+sets*(unit->>'estimated_active_work_seconds')::numeric;
   transition_s:=transition_s+sets*(unit->>'estimated_transition_seconds')::numeric;
   recovery_s:=recovery_s+greatest(0,sets-1)*rest_s;
   if (x->>'reps' is not null and dose->>'reps_semantics'='per_side') or
      (x->>'duration_seconds' is not null and dose->>'duration_semantics'='per_side') or
      (x->>'distance_meters' is not null and dose->>'distance_semantics'='per_side') then
     side_s:=side_s+sets*greatest(0,coalesce((dose->>'rest_between_sides_seconds')::numeric,0));
   end if;
   -- The sequential Player gives no implicit recovery after the last series of a movement.
   -- It uses the explicit transition rest on the preceding movement only, if present.
   if previous_dose is not null then
     change_rest_s:=change_rest_s+greatest(0,coalesce((previous_dose->>'rest_between_exercises_seconds')::numeric,0));
   end if;
   previous_dose:=dose;
   out_ex:=out_ex||jsonb_build_array(jsonb_build_object('id',x->>'id','exercise_id',x->>'id','name',x->>'name','prescription',dose,'unit_estimate',unit));
 end loop;
 if array(select value->>'id' from jsonb_array_elements(out_ex)) is distinct from seen then
   return jsonb_build_object('status','REJECTED','reason','STRENGTH_ORDER_DRIFT');
 end if;
 -- Reuse the existing preparation/load allowances, but not the historical
 -- active/rest/transition estimate which ignores exact units and latéralité.
 setup_s:=coalesce((plan#>>'{time,components,setup}')::numeric,0);
 load_s:=coalesce((plan#>>'{time,components,load_adjustment}')::numeric,0);
 elapsed:=ceil(active_s+recovery_s+transition_s+side_s+change_rest_s+setup_s+load_s);
 if elapsed>m*60 then
   return jsonb_build_object('status','REJECTED','reason','EXACT_ELAPSED_OVER_BUDGET',
     'budget_seconds',m*60,'prescribed_seconds',elapsed);
 end if;
 -- Use the existing quality rules and athlete workload envelope. Uniform sets
 -- are owned by the Strength authority; no WOD role/count restriction is added.
 candidate:=jsonb_build_object('mechanic','SETS_REPS','exercises',out_ex,
   'c4_final',jsonb_build_object('feasible',true,'predicted_volume',jsonb_build_object('active_work_seconds',active_s),
     'mechanic_json',jsonb_build_object('parameters',jsonb_build_object('sets',plan->'sets'))));
 gate:=public.c4_candidate_quality_gate(candidate,readiness,focus,pain,inventory,max_complexity,'c4-final-default');
 if not coalesce((gate->>'pass')::boolean,false) then
   return jsonb_build_object('status','REJECTED','reason','C4_QUALITY_GATE','reasons',gate->'hard_gate_reasons');
 end if;
 projection:=public.c4_candidate_workload_projection_v1(candidate,'c3-sim-default');
 envelope:=public.c4_athlete_workload_envelope_v1(p_user_id,m,focus,readiness,intent,jsonb_array_length(out_ex));
 if (projection->>'weighted_work_seconds')::numeric>(envelope->>'max_weighted_work_seconds')::numeric
    or (projection->>'max_single_exercise_weighted_seconds')::numeric>(envelope->>'max_single_exercise_weighted_seconds')::numeric then
   return jsonb_build_object('status','REJECTED','reason','C4_ATHLETE_WORKLOAD_ENVELOPE','projection',projection,'envelope',envelope);
 end if;
 return jsonb_build_object('status','CANDIDATE','source','C2+C4_STRENGTH+C3_EXACT_UNITS',
   'version','COMPOSER_TRAINING_SKILL_CANDIDATE_V1','authority_status',plan->>'status',
   'exercises',out_ex,'quality_gate',gate,'workload_projection',projection,'workload_envelope',envelope,
   'time',jsonb_build_object('budget_seconds',m*60,'prescribed_seconds',elapsed,
     'utilization_percent',round(elapsed*100.0/(m*60),2),'unused_seconds',m*60-elapsed,
     'components',jsonb_build_object('active_seconds',active_s,'rest_between_sets_seconds',recovery_s,
       'rest_between_sides_seconds',side_s,'rest_between_exercises_seconds',change_rest_s,
       'c3_transition_seconds',transition_s,'setup_seconds',setup_s,'load_adjustment_seconds',load_s),
     'estimate_version','COMPOSER_SEQUENTIAL_C3_V1','operational_allowances_are_estimates',true,
     'strength_legacy_estimate_seconds',plan#>'{time,prescribed_seconds}'),
   'ready_for_player',false,'requires_session_workload_validation',true);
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

do $qa$
declare
 athlete uuid:=gen_random_uuid(); eq text[]; ctx jsonb; x jsonb; p jsonb; m int; e text;
 report jsonb:='[]'; chosen jsonb; best numeric;
 candidates jsonb:='[{"id":"EX321"},{"id":"EX009"},{"id":"EX051"},{"id":"EX033"},{"id":"EX087"},{"id":"EX301"}]';
begin
 insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
 values(athlete,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-int01-elapsed-'||athlete||'@example.invalid',now(),now());
 insert into public.profiles(id,weight,experience,subscription_tier) values(athlete,80,'intermediate','FREE')
 on conflict(id) do update set weight=80,experience='intermediate',subscription_tier='FREE';
 perform set_config('request.jwt.claim.sub',athlete::text,true);
 select array_agg(name order by id) into eq from public.equipment_catalog_v2;
 ctx:=jsonb_build_object('preferences','{"version":"composer-preferences-v1","preferred_regions":["Upper","Lower"],"skill_target_path_key":null}'::jsonb,
 'session_minutes',60,'block_minutes',27,'environment_code','HOME','focus','Strength','equipment_names',to_jsonb(eq),'readiness','normal','progression_intent','MAINTAIN','candidates',candidates);
 foreach m in array array[12,27,45] loop
   p:=public.week_composer_training_skill_autopick_v1(athlete,ctx||jsonb_build_object('block_minutes',m));
   if p->>'status'<>'CANDIDATE' or p->>'ready_for_player'<>'false' or (p#>>'{time,prescribed_seconds}')::numeric>m*60 then raise exception 'AUTOPICK_%: %',m,p; end if;
   select min((v#>>'{time,unused_seconds}')::numeric) into best from jsonb_array_elements(p->'trials') v where v->>'status'='CANDIDATE';
   if best is distinct from (p#>>'{time,unused_seconds}')::numeric then raise exception 'WRONG_PREFIX_%',m; end if;
   report:=report||jsonb_build_array(jsonb_build_object('case','ranked_prefix','minutes',m,'plan',p));
 end loop;
 foreach e in array array['EX087','EX301','EX051'] loop
   p:=public.week_composer_training_skill_candidate_v1(athlete,ctx||jsonb_build_object('exercises',jsonb_build_array(jsonb_build_object('id',e))));
   if p->>'status'<>'CANDIDATE' then raise exception 'EXACT_UNIT_%: %',e,p; end if;
   x:=p#>'{exercises,0,prescription}';
   if e='EX301' and (x->>'execution_target_distance_meters' is null or x->>'execution_target_reps' is not null or x->>'execution_target_duration_seconds' is not null) then raise exception 'DISTANCE_UNIT_CORRUPTED: %',x; end if;
   if e='EX087' and (x->>'execution_target_duration_seconds' is null or x->>'execution_target_reps' is not null) then raise exception 'HOLD_UNIT_CORRUPTED'; end if;
   if e='EX051' and x->>'execution_target_reps' is null then raise exception 'REPS_UNIT_MISSING'; end if;
   report:=report||jsonb_build_array(jsonb_build_object('case','unit','id',e,'plan',p));
 end loop;
 p:=public.week_composer_training_skill_autopick_v1(athlete,ctx||'{"preferences":{"version":"composer-preferences-v1","skill_target_path_key":"HANDSTAND_HSPU","preferred_regions":[]}}');
 if p->>'status'<>'NOT_APPLICABLE' then raise exception 'TECHNICAL_PATH_OVERWRITTEN'; end if;
 p:=public.week_composer_training_skill_candidate_v1(athlete,ctx||'{"exercises":[{"id":"EX301"}],"equipment_names":[]}');
 if p->>'status'<>'REJECTED' then raise exception 'MISSING_EQUIPMENT_ACCEPTED: %',p; end if;
 p:=public.week_composer_training_skill_autopick_v1(athlete,ctx||'{"candidates":[{"id":"EX009"},{"id":"EX009"}]}');
 if p->>'status'<>'REJECTED' then raise exception 'DUPLICATE_ACCEPTED'; end if;
 begin
  perform public.week_composer_training_skill_candidate_v1(gen_random_uuid(),ctx);
  raise exception 'FOREIGN_USER_ACCEPTED';
 exception when insufficient_privilege then null;
 end;
 if has_function_privilege('anon','public.week_composer_training_skill_candidate_v1(uuid,jsonb)','execute') or
    has_function_privilege('authenticated','public.week_composer_training_skill_autopick_v1(uuid,jsonb)','execute') then raise exception 'DIRECT_API_ACCESS_NOT_REVOKED'; end if;
 perform set_config('ugerod.qa_training_skill_elapsed',jsonb_build_object('results',report,'technical_path_protected',true,'missing_equipment_rejected',true,'duplicate_rejected',true,'foreign_user_rejected',true,'api_access_revoked',true)::text,true);
end $qa$;
select current_setting('ugerod.qa_training_skill_elapsed')::jsonb result;

rollback;
