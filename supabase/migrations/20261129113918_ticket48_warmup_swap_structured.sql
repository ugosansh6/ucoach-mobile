-- #48: preserve structured warm-up rounds, use the same C2 preparation context and C3 time check.
DO $guard$
DECLARE def text; patched text; anchor text;
BEGIN
 def:=pg_get_functiondef('public.c4_non_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure);
 IF md5(def)<>'749144a5576bd42aaa075529ed0fa5bc' THEN RAISE EXCEPTION 'Unexpected swap source'; END IF;
 patched:=replace(def,'v_lesson_count int;','v_lesson_count int; v_rounds int; v_rest int; v_scalar int; v_unit jsonb; v_total numeric; v_other record; v_other_pres jsonb;');
 anchor:='  -- Structured practice is fitted inside the existing slot; other exercises are untouched.';
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Warmup anchor';END IF;
 patched:=replace(patched,anchor,$rule$  -- Structured automatic Composer warm-up only; authored and legacy blocks are unchanged.
  if v_block_key='warmup' and target.prescription_json->>'source'='w11_composer_day_j_v1'
     and target.prescription_json->>'finalized'='true' then
    v_rounds:=nullif(target.prescription_json->>'sets','')::int;
    v_rest:=nullif(target.prescription_json->>'rest_seconds','')::int;
    if v_rounds is null or v_rounds<1 or v_rest is null or v_rest<0 or v_block_minutes<1
      or not public.exercise_environment_eligible_v1(v_candidate.id,ws.planned_environment_code) then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','WARMUP_SWAP_SLOT_UNAVAILABLE','session_exercise_id',p_session_exercise_id);
    end if;
    v_unit:=public.c2_solver_prescription(p_user_id,v_candidate.id,'{"preparation_context":"composer_mobility_v1"}'::jsonb,'WARMUP',ws.progression_intent,v_inventory);
    v_pres:=v_unit;
    if jsonb_typeof(v_unit->'reps_min')='number' then
      v_scalar:=greatest(1,least(30,(v_unit->>'reps_min')::int));
      v_pres:=v_unit||jsonb_build_object('reps_min',v_scalar,'reps_max',v_scalar);
    elsif jsonb_typeof(v_unit->'duration_seconds_min')='number' then
      v_scalar:=case when v_unit->>'mobility_warmup_contract'='v1' then (v_unit->>'duration_seconds_min')::int else least(40,greatest(10,(v_unit->>'duration_seconds_min')::int)) end;
      v_pres:=v_unit||jsonb_build_object('duration_seconds',v_scalar,'duration_seconds_min',v_scalar,'duration_seconds_max',v_scalar);
    elsif jsonb_typeof(v_unit->'distance_meters_min')='number' then
      v_scalar:=(v_unit->>'distance_meters_min')::int;
      v_pres:=v_unit||jsonb_build_object('distance_meters',v_scalar,'distance_meters_min',v_scalar,'distance_meters_max',v_scalar);
    else
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','WARMUP_SWAP_DOSE_UNAVAILABLE','session_exercise_id',p_session_exercise_id);
    end if;
    v_pres:=(v_pres||jsonb_build_object('source','w11_composer_day_j_v1','finalized',true,'solver_reference',v_unit,
      'block_role','warmup','warmup_role',v_candidate.warmup_role,'duration_budget_minutes',v_block_minutes,
      'sets',v_rounds,'rest_seconds',v_rest)) - 'target_rpe_min' - 'target_rpe_max' - 'target_duration_minutes';
    v_unit:=public.c3_unit_estimate(v_candidate.id,v_pres,'c3-sim-default');
    v_total:=v_rounds*((v_unit->>'estimated_active_work_seconds')::numeric+(v_unit->>'estimated_transition_seconds')::numeric)+greatest(0,v_rounds-1)*v_rest;
    for v_other in select exercise_id,prescription_json from public.workout_session_exercises where session_id=target.session_id and id<>target.id and block_key in ('warmup','warm_up') loop
      v_other_pres:=v_other.prescription_json;
      if (v_other_pres->>'sets')::int is distinct from v_rounds or (v_other_pres->>'rest_seconds')::int is distinct from v_rest then
        return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','WARMUP_SWAP_SLOT_UNAVAILABLE','session_exercise_id',p_session_exercise_id);
      end if;
      if jsonb_typeof(v_other_pres->'duration_seconds')='number' then v_other_pres:=v_other_pres||jsonb_build_object('duration_seconds_min',v_other_pres->'duration_seconds','duration_seconds_max',v_other_pres->'duration_seconds');end if;
      if jsonb_typeof(v_other_pres->'distance_meters')='number' then v_other_pres:=v_other_pres||jsonb_build_object('distance_meters_min',v_other_pres->'distance_meters','distance_meters_max',v_other_pres->'distance_meters');end if;
      v_unit:=public.c3_unit_estimate(v_other.exercise_id,v_other_pres,'c3-sim-default');
      v_total:=v_total+v_rounds*((v_unit->>'estimated_active_work_seconds')::numeric+(v_unit->>'estimated_transition_seconds')::numeric)+greatest(0,v_rounds-1)*v_rest;
    end loop;
    if v_total>v_block_minutes*60 then return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','WARMUP_SWAP_DOSE_NOT_FEASIBLE','session_exercise_id',p_session_exercise_id);end if;
    v_pres:=v_pres||jsonb_build_object('text',public.c4_prescription_text(v_pres)||case when v_pres->>'duration_semantics'='per_side' or v_pres->>'distance_semantics'='per_side' then ' par côté' else '' end);
  end if;

$rule$||anchor);
 anchor:='  select coalesce(jsonb_build_object(''source'',''user_exercise_coach_state''';
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Expected outcome anchor';END IF;
 patched:=replace(patched,anchor,$rule$  if v_block_key='warmup' and v_pres->>'source'='w11_composer_day_j_v1' then
    v_expected:=v_pres||jsonb_build_object('block_key','warmup','rpe_target_applicable',false,'preparation_metadata_version','preparation-v1.1');
  end if;

$rule$||anchor);
 IF patched=def OR patched NOT LIKE '%v_rounds int;%' THEN RAISE EXCEPTION 'Unexpected warmup patch';END IF;
 EXECUTE patched;
END $guard$;

