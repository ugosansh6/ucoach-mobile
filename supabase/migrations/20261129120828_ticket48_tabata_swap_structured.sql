-- #48: fixed interval is the dose authority in structured Composer Tabata.
DO $guard$
DECLARE def text; patched text; anchor text;
BEGIN
 def:=pg_get_functiondef('public.c4_non_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure);
 IF md5(def)<>'7e89704dcc8608cbdcddaf982161e7ee' THEN RAISE EXCEPTION 'Unexpected non-WOD swap source';END IF;
 patched:=replace(def,'v_other_pres jsonb;','v_other_pres jsonb; v_tab_block jsonb; v_tab_protocol jsonb; v_saved jsonb; v_progress jsonb;');
 anchor:='  -- Structured automatic Composer warm-up only; authored and legacy blocks are unchanged.';
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Tabata anchor';END IF;
 patched:=replace(patched,anchor,$rule$  if v_block_key='tabata' and target.prescription_json->>'source'='w11_composer_day_j_v1' and target.prescription_json->>'finalized'='true' then
    select b into v_tab_block from jsonb_array_elements(coalesce(ws.generated_workout->'blocks','[]')) b where b->>'block_key'='tabata' limit 1;
    v_tab_protocol:=target.prescription_json->'protocol';
    if v_tab_block->>'mechanic' is distinct from 'TABATA' or v_block_minutes<>4
      or not coalesce(v_tab_protocol @> '{"rounds":8,"work_seconds":20,"rest_seconds":10}',false)
      or not coalesce(v_tab_block#>'{mechanic_json,parameters}' @> '{"rounds":8,"work_seconds":20,"rest_seconds":10,"exercise_count":2}',false)
      or not public.exercise_environment_eligible_v1(v_candidate.id,ws.planned_environment_code)
      or (select count(*) from public.workout_session_exercises where session_id=target.session_id and block_key='tabata')<>2 then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','TABATA_SWAP_PROTOCOL_UNAVAILABLE','session_exercise_id',p_session_exercise_id);
    end if;
    v_saved:=ws.planning_context_json->'composer_player_progress_v1'; v_progress:=v_saved->'progress';
    if exists(select 1 from public.workout_session_exercises where session_id=target.session_id and block_key='tabata' and user_execution_status<>'pending')
      or coalesce(v_progress#>>'{tabataRuntime,started}','false')='true'
      or coalesce(v_progress#>>'{timedRuntimes,tabata,started}','false')='true'
      or exists(select 1 from jsonb_array_elements(coalesce(v_progress->'exercises','[]')) e join public.workout_session_exercises w on w.id::text=e->>'sessionExerciseId' where w.session_id=target.session_id and w.block_key='tabata' and (e->>'status'<>'pending' or e->>'userExecutionStatus'<>'pending')) then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','TABATA_SWAP_REALIZED_BLOCK_PROTECTED','session_exercise_id',p_session_exercise_id);
    end if;
    if v_saved is not null and (v_saved->>'contract_key' is distinct from public.composer_player_contract_key_v1(ws.generated_workout,ws.mechanic_json) or jsonb_typeof(v_saved->'contract_instances') is distinct from 'array') then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','TABATA_SWAP_PROGRESS_CONTRACT_CHANGED','session_exercise_id',p_session_exercise_id);
    end if;
    -- The compiler uses a fixed effort window, not C2 repetition targets or a second per-side timer.
    v_unit:=public.c2_solver_prescription(p_user_id,v_candidate.id,'{}'::jsonb,'TABATA',ws.progression_intent,v_inventory);
    v_pres:=jsonb_build_object('source','w11_composer_day_j_v1','finalized',true,'tracking_modes',coalesce(to_jsonb(v_candidate.tracking_modes),'[]'::jsonb),
      'target_rpe_min',v_unit->'target_rpe_min','target_rpe_max',v_unit->'target_rpe_max','solver_reference',v_unit,
      'duration_budget_minutes',v_block_minutes,'mechanic','TABATA','protocol',v_tab_protocol,'duration_seconds',v_tab_protocol->'work_seconds','text',target.prescription_json->'text');
  end if;

$rule$||anchor);
 anchor:='  select coalesce(jsonb_build_object(''source'',''user_exercise_coach_state''';
 patched:=replace(patched,anchor,$rule$  if v_block_key='tabata' and v_pres->>'source'='w11_composer_day_j_v1' then
    v_expected:=v_pres||jsonb_build_object('block_key','tabata','core_only',true);
  end if;

$rule$||anchor);
 EXECUTE patched;
 def:=pg_get_functiondef('public.c4_swap_session_exercise_v3_pre_provenance_roundtrip(uuid,uuid,text,text[],boolean)'::regprocedure);
 IF md5(def)<>'eeb7015368dc95acc6406755a76688aa' THEN RAISE EXCEPTION 'Unexpected mutation source';END IF;
 patched:=replace(def,'  v_manual_history_used boolean:=false;','  v_manual_history_used boolean:=false; v_tab_rebase jsonb; v_tab_key text;');
 anchor:='    v_result:=jsonb_build_object(''status'',''APPLIED'',''session_id'',target.session_id,''session_exercise_id'',p_session_exercise_id,''block_key'',v_block_key,''exercises'',jsonb_build_array(v_sub));';
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Tabata rebase anchor';END IF;
 patched:=replace(patched,anchor,$rule$    if v_block_key='tabata' and v_pres->>'source'='w11_composer_day_j_v1' and ws.planning_context_json?'composer_player_progress_v1' then
      select public.composer_player_contract_key_v1(generated_workout,mechanic_json) into v_tab_key from public.workout_sessions where id=target.session_id;
      v_tab_rebase:=public.composer_player_progress_rebase_v1(target.session_id,v_tab_key);
      if coalesce(v_tab_rebase->>'status','') not in ('REBASED','UNCHANGED') then raise exception 'TABATA_SWAP_PLAYER_REBASE_REFUSED';end if;
    end if;
$rule$||anchor);
 EXECUTE patched;
END $guard$;

