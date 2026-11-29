-- #48: route automatic structured GYM Composer strength blocks through the existing swap.
CREATE FUNCTION public.gym_composer_strength_swap_route_v1(p_env text,p_block text,p_decision jsonb,p_pres jsonb)
RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path TO 'public' AS $$
 SELECT coalesce(upper(p_env)='GYM' AND lower(p_block)='strength'
 AND p_decision->>'source'='w11_composer_day_j_v1' AND p_decision->>'original_block_type'='STRENGTH'
 AND p_pres->>'source'='w11_composer_day_j_v1' AND p_pres->>'finalized'='true'
 AND NOT (p_pres?'manual_dose'),false)
$$;
DO $guard$
DECLARE def text; patched text; anchor text; n text;
BEGIN
 def:=pg_get_functiondef('public.gym_strength_swap_candidate_v1(uuid,uuid,text,text[],text)'::regprocedure);
 IF md5(def)<>'59d2f7dfd52432f314dbd433e360a468' THEN RAISE EXCEPTION 'Unexpected strength candidate';END IF;
 patched:=replace(def,'  v_sets int;','  v_sets int; v_structured boolean; v_rest int; v_budget int; v_solver jsonb; v_block jsonb; v_rows jsonb; v_row record; v_timing jsonb; v_scalar jsonb; v_unit jsonb; v_est jsonb; v_actual_total numeric; v_active numeric; v_time jsonb; n text; v_saved jsonb; v_progress jsonb;');
 anchor:=$a$  if upper(coalesce(ws.planned_environment_code,'')) <> 'GYM'
     or upper(coalesce(target.solver_decision_json->>'module_code','')) <> 'STRENGTH' then$a$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Candidate route anchor';END IF;
 patched:=replace(patched,anchor,$a$  v_structured:=public.gym_composer_strength_swap_route_v1(ws.planned_environment_code,target.block_key,target.solver_decision_json,target.prescription_json);
  if v_structured and (auth.uid() is distinct from p_user_id or auth.uid() is null) then
    raise exception 'Forbidden user' using errcode='42501';
  end if;
  if v_structured and coalesce(target.user_execution_status,'pending')<>'pending' then
    return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_ALREADY_EXECUTED','mutated',false);
  end if;
  -- Match the existing Player rebase protection: do not invalidate realized strength work.
  if v_structured then
    v_saved:=ws.planning_context_json->'composer_player_progress_v1';
    if v_saved is not null then
      v_progress:=v_saved->'progress';
      if v_saved->>'contract_key' is distinct from public.composer_player_contract_key_v1(ws.generated_workout,ws.mechanic_json)
        or jsonb_typeof(v_saved->'contract_instances') is distinct from 'array' then
        return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_PROGRESS_CONTRACT_CHANGED','mutated',false);
      end if;
      if exists(select 1 from public.workout_session_exercises used where used.session_id=target.session_id and used.block_key='strength'
        and (used.user_execution_status<>'pending' or used.id::text in (
          select e->>'sessionExerciseId' from jsonb_array_elements(coalesce(v_progress->'exercises','[]')) e where e->>'status'<>'pending'
            or e->>'userExecutionStatus'<>'pending' or (jsonb_typeof(e#>'{performanceActualJson,gym_sets}')='array' and jsonb_array_length(e#>'{performanceActualJson,gym_sets}')>0)
          union select k from jsonb_each(coalesce(v_progress->'strengthDrafts','{}')) d(k,v) where exists(select 1 from jsonb_array_elements(coalesce(v->'sets','[]')) z where z->>'done'='true')
          union select split_part(k,':',1) from jsonb_object_keys(coalesce(v_progress#>'{strengthRuntime,results}','{}')) k
          union select v_progress#>>'{playerCursor,sessionExerciseId}' where v_progress#>>'{strengthRuntime,runningSince}' is not null
        ))) then return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_REALIZED_BLOCK_PROTECTED','mutated',false);end if;
    end if;
  end if;
  if not v_structured and (upper(coalesce(ws.planned_environment_code,'')) <> 'GYM'
     or upper(coalesce(target.solver_decision_json->>'module_code','')) <> 'STRENGTH') then$a$);
 patched:=replace(patched,$a$and upper(coalesce(used.solver_decision_json->>'module_code',''))='STRENGTH'$a$,$a$and (upper(coalesce(used.solver_decision_json->>'module_code',''))='STRENGTH' or (v_structured and used.block_key='strength'))$a$);
 anchor:=$a$  select coalesce(
    jsonb_build_object(
      'source','user_exercise_coach_state',$a$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Candidate fit anchor';END IF;
 patched:=replace(patched,anchor,$a$  if v_structured then
    select b into v_block from jsonb_array_elements(coalesce(ws.generated_workout->'blocks','[]')) b where b->>'block_key'='strength' limit 1;
    v_budget:=nullif(v_block->>'duration_minutes','')::int;
    v_rest:=nullif(target.prescription_json->>'rest_seconds','')::int;
    if v_block->>'mechanic' is distinct from 'SETS_REPS' or v_sets is null or v_sets<1 or v_rest is null or v_rest<0 or v_budget is null or v_budget<1 then
      return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_SLOT_UNAVAILABLE','mutated',false);
    end if;
    v_solver:=public.c2_solver_prescription(p_user_id,v_candidate.id,
      public.build_session_stimulus_target(coalesce(ws.focus,'Strength'),ws.duration_minutes,coalesce(ws.readiness,'normal'),ws.target_region,coalesce(ws.progression_intent,'MAINTAIN'),'c1-default'),
      'STRENGTH',ws.progression_intent,v_inventory);
    v_pres:=jsonb_strip_nulls(jsonb_build_object('source','w11_composer_day_j_v1','finalized',true,'solver_reference',v_solver,
      'tracking_modes',v_solver->'tracking_modes','target_rpe_min',v_solver->'target_rpe_min','target_rpe_max',v_solver->'target_rpe_max',
      'duration_budget_minutes',v_budget,'sets',v_sets,'rest_seconds',v_rest,'reps_semantics',coalesce(v_solver->>'reps_semantics','total'),
      'execution_side_mode',v_solver->'execution_side_mode','execution_side',v_solver->'execution_side','rest_between_sides_seconds',v_solver->'rest_between_sides_seconds',
      'load_scope',v_solver->'load_scope','load_kg',v_solver->'load_kg','band_resistance_label',v_solver->'band_resistance_label'));
    if jsonb_typeof(v_solver->'reps_min')='number' and (v_solver->>'reps_min')::numeric>0 then
      v_pres:=v_pres||jsonb_build_object('reps_min',v_solver->'reps_min','reps_max',v_solver->'reps_min');
    elsif jsonb_typeof(v_solver->'duration_seconds_min')='number' and (v_solver->>'duration_seconds_min')::numeric>0 then
      v_pres:=v_pres||jsonb_strip_nulls(jsonb_build_object('duration_seconds',v_solver->'duration_seconds_min','duration_semantics',v_solver->'duration_semantics'));
    elsif jsonb_typeof(v_solver->'distance_meters_min')='number' and (v_solver->>'distance_meters_min')::numeric>0 then
      v_pres:=v_pres||jsonb_strip_nulls(jsonb_build_object('distance_meters',v_solver->'distance_meters_min','distance_semantics',v_solver->'distance_semantics'));
    else return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_DOSE_UNAVAILABLE','mutated',false);end if;
    v_pres:=public.week_composer_manual_exercise_v1(v_candidate.id,v_pres,null,'STRENGTH',null);
    v_scalar:=v_pres;
    if v_scalar?'duration_seconds' then v_scalar:=v_scalar||jsonb_build_object('duration_seconds_min',v_scalar->'duration_seconds','duration_seconds_max',v_scalar->'duration_seconds');end if;
    if v_scalar?'distance_meters' then v_scalar:=v_scalar||jsonb_build_object('distance_meters_min',v_scalar->'distance_meters','distance_meters_max',v_scalar->'distance_meters');end if;
    v_pres:=v_pres||jsonb_build_object('text',v_sets||' × '||public.c4_prescription_text(v_scalar)||case when v_scalar->>'duration_semantics'='per_side' or v_scalar->>'distance_semantics'='per_side' then ' par côté' else '' end);
    -- Reuse C3 and the common elapsed engine on a timing-only copy of the actual block.
    v_rows:='[]';
    for v_row in select id,exercise_id,prescription_json from public.workout_session_exercises where session_id=target.session_id and block_key='strength' order by position loop
      v_timing:=case when v_row.id=target.id then v_pres else v_row.prescription_json end;
      n:=case when v_row.id=target.id then v_candidate.id else v_row.exercise_id end;
      if jsonb_typeof(v_timing->'sets') is distinct from 'number' or (v_timing->>'sets')::int<1 then return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_SLOT_UNAVAILABLE','mutated',false);end if;
      v_scalar:=v_timing;
      if jsonb_typeof(v_scalar->'execution_target_reps')='number' then v_scalar:=v_scalar||jsonb_build_object('reps_min',v_scalar->'execution_target_reps','reps_max',v_scalar->'execution_target_reps');end if;
      if jsonb_typeof(v_scalar->'duration_seconds')='number' then v_scalar:=v_scalar||jsonb_build_object('duration_seconds_min',v_scalar->'duration_seconds','duration_seconds_max',v_scalar->'duration_seconds');end if;
      if jsonb_typeof(v_scalar->'distance_meters')='number' then v_scalar:=v_scalar||jsonb_build_object('distance_meters_min',v_scalar->'distance_meters','distance_meters_max',v_scalar->'distance_meters');end if;
      v_unit:=public.c3_unit_estimate(n,v_scalar,'c3-sim-default');
      v_est:=public.ugerod_estimate_block_elapsed_v1(jsonb_build_object('block_key','strength','mechanic','SETS_REPS','exercises',jsonb_build_array(jsonb_build_object('exercise_id',n,'prescription',v_timing))));
      v_active:=greatest((v_unit->>'estimated_active_work_seconds')::numeric,(v_est->>'active_seconds')::numeric/(v_timing->>'sets')::int);
      v_timing:=v_timing||jsonb_build_object('duration_seconds',v_active);
      v_rows:=v_rows||jsonb_build_array(jsonb_build_object('exercise_id',n,'prescription',v_timing));
    end loop;
    v_est:=public.ugerod_estimate_block_elapsed_v1(v_block||jsonb_build_object('exercises',v_rows));
    v_actual_total:=coalesce((v_est->>'active_seconds')::numeric,0)+coalesce((v_est->>'rest_seconds')::numeric,0)+coalesce((v_est->>'setup_seconds')::numeric,0)+coalesce((v_est->>'transition_seconds')::numeric,0)+coalesce((v_est->>'load_adjustment_seconds')::numeric,0);
    if v_actual_total>v_budget*60 then return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_DOSE_NOT_FEASIBLE','mutated',false);end if;
    v_time:=jsonb_build_object('budget_seconds',v_budget*60,'prescribed_seconds',v_actual_total,'utilization_percent',round(v_actual_total/(v_budget*60)*100,2),
      'duration_is_maximum_not_fill_target',true,'components',jsonb_build_object('active',v_est->'active_seconds','rest',v_est->'rest_seconds','setup',v_est->'setup_seconds','transitions',v_est->'transition_seconds','load_adjustment',v_est->'load_adjustment_seconds'));
  end if;

$a$||anchor);
 patched:=replace(patched,$a$    'version','gym-strength-swap-candidate-v1'
  );$a$,$a$    'version','gym-strength-swap-candidate-v1'
  )||case when v_structured then jsonb_build_object('structured_composer',true,'block_time',v_time) else '{}'::jsonb end;$a$);
 IF patched=def OR patched NOT LIKE '%v_structured boolean;%' THEN RAISE EXCEPTION 'Candidate patch missing';END IF;
 EXECUTE patched;
 FOR n IN SELECT unnest(ARRAY['get_workout_swap_availability(uuid)','get_workout_swap_availability_for_exercise_v1(uuid)']) LOOP
  def:=pg_get_functiondef(('public.'||n)::regprocedure);
  IF md5(def) IS DISTINCT FROM (CASE WHEN n='get_workout_swap_availability(uuid)' THEN '7a0032777a56943a5f855ded4641338c' ELSE 'eeb33385a8384168e09a293c694ebae7' END) THEN RAISE EXCEPTION 'Availability source %',n;END IF;
  patched:=replace(def,'exercise_id,solver_decision_json','exercise_id,solver_decision_json,prescription_json');
  patched:=replace(patched,'wse.exercise_id,wse.solver_decision_json','wse.exercise_id,wse.solver_decision_json,wse.prescription_json');
  anchor:=$a$and upper(coalesce(r.solver_decision_json->>'module_code',''))='STRENGTH';$a$;
  IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Availability anchor';END IF;
  patched:=replace(patched,anchor,$a$and (upper(coalesce(r.solver_decision_json->>'module_code',''))='STRENGTH'
      or public.gym_composer_strength_swap_route_v1(v_session.planned_environment_code,r.block_key,r.solver_decision_json,r.prescription_json));$a$);
  EXECUTE patched;
 END LOOP;
 def:=pg_get_functiondef('public.gym_swap_session_exercise_v1(uuid,uuid,text,text[],boolean)'::regprocedure);
 IF md5(def)<>'bee5c4855610e2a9d347a7690dc07534' THEN RAISE EXCEPTION 'Gym apply source';END IF;
 patched:=replace(def,$a$      expected_rpe_min=nullif(v_pres->>'target_rpe_min','')::numeric,$a$,$a$      expected_outcome_json=case when v_preview->>'structured_composer'='true' then v_pres else expected_outcome_json end,
      expected_rpe_min=nullif(v_pres->>'target_rpe_min','')::numeric,$a$);
 patched:=replace(patched,$a$          jsonb_set(
            b,
            '{exercises}',$a$,$a$          jsonb_set(
            case when v_preview->>'structured_composer'='true' then jsonb_set(b,'{mechanic_json,parameters,time}',v_preview->'block_time',true) else b end,
            '{exercises}',$a$);
 patched:=replace(patched,$a$  if not public.c4_session_block_functionally_coherent_v1(target.session_id,'wod') then$a$,$a$  if not public.c4_session_block_functionally_coherent_v1(target.session_id,case when v_preview->>'structured_composer'='true' then 'strength' else 'wod' end) then$a$);
 -- Reuse the existing atomic Player rebase; a failed rebase rolls back the swap.
 patched:=replace(patched,'  v_blocks jsonb;','  v_blocks jsonb; v_rebase jsonb; v_key text;');
 anchor:=$a$  if p_undo then
    update public.workout_session_swap_history$a$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Rebase anchor';END IF;
 patched:=replace(patched,anchor,$a$  if v_preview->>'structured_composer'='true' and ws.planning_context_json?'composer_player_progress_v1' then
    select public.composer_player_contract_key_v1(generated_workout,mechanic_json) into v_key from public.workout_sessions where id=target.session_id;
    v_rebase:=public.composer_player_progress_rebase_v1(target.session_id,v_key);
    if coalesce(v_rebase->>'status','') not in ('REBASED','UNCHANGED') then raise exception 'STRENGTH_SWAP_PLAYER_REBASE_REFUSED';end if;
  end if;

$a$||anchor);
 EXECUTE patched;
 def:=pg_get_functiondef('public.c4_swap_session_exercise_v3(uuid,uuid,text,text[],boolean)'::regprocedure);
 IF md5(def)<>'fae0427116f0466aa68f73e34c679f28' THEN RAISE EXCEPTION 'Unified apply source';END IF;
 patched:=replace(def,'select wse.id,wse.session_id,wse.exercise_id,wse.selection_provenance','select wse.id,wse.session_id,wse.exercise_id,wse.selection_provenance,wse.block_key,wse.solver_decision_json,wse.prescription_json,ws.planned_environment_code');
 anchor:=$a$  v_result:=public.c4_swap_session_exercise_v3_pre_provenance_roundtrip(
    p_user_id,p_session_exercise_id,p_direction,p_excluded_exercise_ids,p_undo
  );$a$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Unified route anchor';END IF;
 patched:=replace(patched,anchor,$a$  if public.gym_composer_strength_swap_route_v1(v_before.planned_environment_code,v_before.block_key,v_before.solver_decision_json,v_before.prescription_json) then
    if auth.uid() is distinct from p_user_id or auth.uid() is null then raise exception 'Forbidden user' using errcode='42501';end if;
    v_result:=public.gym_swap_session_exercise_v1(p_user_id,p_session_exercise_id,p_direction,p_excluded_exercise_ids,p_undo);
  else
    v_result:=public.c4_swap_session_exercise_v3_pre_provenance_roundtrip(p_user_id,p_session_exercise_id,p_direction,p_excluded_exercise_ids,p_undo);
  end if;$a$);
 EXECUTE patched;
END $guard$;
-- Existing anonymous grants on these authenticated, owner-scoped operations are not needed.
REVOKE EXECUTE ON FUNCTION public.gym_strength_swap_candidate_v1(uuid,uuid,text,text[],text) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.gym_swap_session_exercise_v1(uuid,uuid,text,text[],boolean) FROM PUBLIC, anon;

