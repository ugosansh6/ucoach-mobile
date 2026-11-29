-- #48: rebuild structured Skill practice using the same contract and duration fit.
-- Do not copy exercise-specific performance or reinterpret an explicit test.
DO $guard$
DECLARE def text; patched text;
BEGIN
 def:=pg_get_functiondef('public.c4_non_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure);
 IF md5(def)<>'53d67332bb24ff652b9c29df083d1e99' THEN RAISE EXCEPTION 'Unexpected swap source'; END IF;
 patched:=replace(def,'v_complexity_cap_bypassed boolean:=false;','v_complexity_cap_bypassed boolean:=false; v_skill_contract jsonb; v_alloc int; v_lesson_count int;');
 patched:=replace(patched,$anchor$  v_expected:=coalesce(target.expected_outcome_json,'{}'::jsonb);$anchor$,$body$  -- Structured practice is fitted inside the existing slot; other exercises are untouched.
  if v_block_key='skill' and target.prescription_json->>'composer_skill_version'='C4_COMPOSER_SKILL_V1'
     and not coalesce((target.prescription_json->>'test_score_required')::boolean,false)
     and nullif(target.prescription_json->>'curriculum_path_key','') is null then
    v_alloc:=nullif(target.prescription_json->>'allocated_duration_seconds','')::int;
    select count(*) into v_lesson_count from public.workout_session_exercises
      where session_id=target.session_id and block_key='skill';
    if v_alloc is null or v_alloc<60 or v_alloc>v_block_minutes*60 or v_lesson_count<1 then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','SKILL_SWAP_SLOT_UNAVAILABLE','session_exercise_id',p_session_exercise_id);
    end if;
    v_pres:=v_pres||jsonb_build_object('practice_only',true);
    v_skill_contract:=public.c4_skill_contract_v1(p_user_id,v_candidate.id,'composer_mastery',greatest(1,ceil(v_alloc/60.0)::int),ws.progression_intent,ws.readiness,v_pres);
    v_pres:=v_pres||coalesce(v_skill_contract->'prescription_patch','{}'::jsonb);
    v_pres:=public.skill_curriculum_duration_fit_v1(v_candidate.id,v_pres->>'curriculum_role',v_pres,v_alloc,v_lesson_count);
    if v_pres->>'duration_fit_status' is distinct from 'FIT' or coalesce((v_pres->>'test_score_required')::boolean,false) then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','SKILL_SWAP_DOSE_NOT_FEASIBLE','session_exercise_id',p_session_exercise_id);
    end if;
    v_pres:=v_pres||jsonb_strip_nulls(jsonb_build_object('source','COMPOSER_SHARED_SKILL_V1',
      'rest_seconds',coalesce(v_pres->'rest_between_sets_seconds',v_pres->'rest_seconds'),
      'reps_min',coalesce(v_pres->'execution_target_reps',v_pres->'reps_min'),
      'duration_seconds',coalesce(v_pres->'execution_target_duration_seconds',v_pres->'duration_seconds'),
      'distance_meters',coalesce(v_pres->'execution_target_distance_meters',v_pres->'distance_meters'),
      'composer_skill_version','C4_COMPOSER_SKILL_V1'));
  end if;

  v_expected:=coalesce(target.expected_outcome_json,'{}'::jsonb);$body$);
 IF patched=def OR (length(def)-length(replace(def,$anchor$  v_expected:=coalesce(target.expected_outcome_json,'{}'::jsonb);$anchor$,'')))/length($anchor$  v_expected:=coalesce(target.expected_outcome_json,'{}'::jsonb);$anchor$)<>1 OR patched NOT LIKE '%v_skill_contract jsonb;%' THEN RAISE EXCEPTION 'Unexpected swap anchors';END IF;
 EXECUTE patched;
END $guard$;

