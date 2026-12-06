-- INT-01/09 prototype, not a migration or public RPC.
-- Isolated candidate: C2/C4 Strength and C3 exact units, no runtime activation.
begin;
create temporary table int01_prototype_session_guard(id int) on commit drop;
create function pg_temp.training_skill_candidate_v1(p_user_id uuid,p_context jsonb)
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
   out_ex:=out_ex||jsonb_build_array(jsonb_build_object('id',x->>'id','exercise_id',x->>'id','prescription',dose,'unit_estimate',unit));
 end loop;
 if array(select value->>'id' from jsonb_array_elements(out_ex)) is distinct from seen then
   return jsonb_build_object('status','REJECTED','reason','STRENGTH_ORDER_DRIFT');
 end if;
 return jsonb_build_object('status','CANDIDATE','source','C2+C4_STRENGTH+C3_EXACT_UNITS',
   'authority_status',plan->>'status','exercises',out_ex,
   'time_components',jsonb_build_object('budget_seconds',m*60,'active_seconds',active_s,'rest_between_sets_seconds',recovery_s,
     'c3_transition_seconds',transition_s,'rest_between_sides_seconds',side_s,
     'component_sum_seconds',active_s+recovery_s+transition_s+side_s,
     'strength_legacy_estimate_seconds',plan#>'{time,prescribed_seconds}',
     'strength_legacy_setup_seconds',plan#>'{time,components,setup}',
     'strength_legacy_load_adjustment_seconds',plan#>'{time,components,load_adjustment}'),
   'ready_for_player',false,'requires_complete_elapsed_and_session_workload_validation',true);
end
$candidate$;

do $qa$
declare
 athlete uuid:=gen_random_uuid(); eq text[]; ctx jsonb; x jsonb; p jsonb; m int; e text;
 report jsonb:='[]'; ordinary jsonb:='[{"id":"EX321"},{"id":"EX009"},{"id":"EX051"}]';
begin
 insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
 values(athlete,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-int01-proto-'||athlete||'@example.invalid',now(),now());
 insert into public.profiles(id,weight,experience,subscription_tier) values(athlete,80,'intermediate','FREE')
 on conflict(id) do update set weight=80,experience='intermediate',subscription_tier='FREE';
 perform set_config('request.jwt.claim.sub',athlete::text,true);
 select array_agg(name order by id) into eq from public.equipment_catalog_v2;
 ctx:=jsonb_build_object('preferences','{"version":"composer-preferences-v1","preferred_regions":["Upper","Lower"],"skill_target_path_key":null}'::jsonb,
 'session_minutes',60,'block_minutes',27,'environment_code','HOME','focus','Strength','equipment_names',to_jsonb(eq),'readiness','normal','progression_intent','MAINTAIN','exercises',ordinary);
 foreach m in array array[12,27,45] loop
   p:=pg_temp.training_skill_candidate_v1(athlete,ctx||jsonb_build_object('block_minutes',m));
   if p->>'status'<>'CANDIDATE' or p->>'ready_for_player'<>'false' or jsonb_array_length(p->'exercises')<>3 then raise exception 'PROTOTYPE_ORDINARY_%: %',m,p; end if;
   report:=report||jsonb_build_array(jsonb_build_object('case','ordinary','minutes',m,'authority_status',p->>'authority_status','time',p->'time_components','sets',p#>'{exercises,0,prescription,sets}'));
 end loop;
 foreach e in array array['EX087','EX301','EX051'] loop
   p:=pg_temp.training_skill_candidate_v1(athlete,ctx||jsonb_build_object('exercises',jsonb_build_array(jsonb_build_object('id',e))));
   if p->>'status'<>'CANDIDATE' then raise exception 'PROTOTYPE_UNIT_%: %',e,p; end if;
   x:=p#>'{exercises,0,prescription}';
   if e='EX301' and (x->>'execution_target_distance_meters' is null or x->>'execution_target_reps' is not null or x->>'execution_target_duration_seconds' is not null) then raise exception 'DISTANCE_UNIT_CORRUPTED: %',x; end if;
   if e='EX087' and (x->>'execution_target_duration_seconds' is null or x->>'execution_target_reps' is not null) then raise exception 'HOLD_UNIT_CORRUPTED'; end if;
   if e='EX051' and x->>'execution_target_reps' is null then raise exception 'REPS_UNIT_MISSING'; end if;
   report:=report||jsonb_build_array(jsonb_build_object('case','unit','id',e,'reps',x->'execution_target_reps','seconds',x->'execution_target_duration_seconds','meters',x->'execution_target_distance_meters'));
 end loop;
 p:=pg_temp.training_skill_candidate_v1(athlete,ctx||'{"preferences":{"version":"composer-preferences-v1","skill_target_path_key":"HANDSTAND_HSPU","preferred_regions":[]}}');
 if p->>'status'<>'NOT_APPLICABLE' then raise exception 'TECHNICAL_PATH_OVERWRITTEN'; end if;
 p:=pg_temp.training_skill_candidate_v1(athlete,ctx||'{"exercises":[{"id":"EX301"}],"equipment_names":[]}');
 if p->>'status'<>'REJECTED' then raise exception 'MISSING_EQUIPMENT_ACCEPTED: %',p; end if;
 p:=pg_temp.training_skill_candidate_v1(athlete,ctx||'{"exercises":[{"id":"EX009"},{"id":"EX009"}]}');
 if p->>'status'<>'REJECTED' then raise exception 'DUPLICATE_ACCEPTED'; end if;
 begin
  perform pg_temp.training_skill_candidate_v1(gen_random_uuid(),ctx);
  raise exception 'FOREIGN_USER_ACCEPTED';
 exception when insufficient_privilege then null;
 end;
 perform set_config('ugerod.qa_training_skill_proto',jsonb_build_object('results',report,'technical_path_protected',true,'missing_equipment_rejected',true,'duplicate_rejected',true,'foreign_user_rejected',true,'runtime_activation',false)::text,true);
end $qa$;
select current_setting('ugerod.qa_training_skill_proto')::jsonb result;
rollback;
