-- #48: the full-block WOD resimulation must not invalidate an engaged Composer protocol.
DO $guard$
DECLARE def text; patched text; anchor text;
BEGIN
 def:=pg_get_functiondef('public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure);
 IF md5(def)<>'cabbb0dc3d0bdc08ed4666f5e323c730' THEN RAISE EXCEPTION 'Unexpected WOD candidate';END IF;
 patched:=replace(def,'  v_manual_direct_progression boolean:=false;','  v_saved jsonb; v_progress jsonb; v_manual_direct_progression boolean:=false;');
 anchor:='  if v_direction=''harder''';
 IF strpos(def,anchor)=0 THEN RAISE EXCEPTION 'WOD guard anchor';END IF;
 -- insert only before the first readiness guard
 patched:=substring(patched from 1 for strpos(patched,anchor)-1)||$rule$  if ws.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J' then
    v_saved:=ws.planning_context_json->'composer_player_progress_v1'; v_progress:=v_saved->'progress';
    if ws.wod_started_at is not null
      or coalesce(v_progress#>>'{wodRuntime,started}','false')='true'
      or coalesce(v_progress#>>'{timedRuntimes,wod,started}','false')='true'
      or exists(select 1 from public.workout_session_exercises where session_id=target.session_id and block_key='wod' and (status<>'pending' or user_execution_status<>'pending'))
      or exists(select 1 from jsonb_array_elements(coalesce(v_progress->'exercises','[]')) e join public.workout_session_exercises w on w.id::text=e->>'sessionExerciseId'
        where w.session_id=target.session_id and w.block_key='wod' and (e->>'status'<>'pending' or e->>'userExecutionStatus'<>'pending')) then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','WOD_SWAP_REALIZED_BLOCK_PROTECTED','session_exercise_id',p_session_exercise_id);
    end if;
    if v_saved is not null and (v_saved->>'contract_key' is distinct from public.composer_player_contract_key_v1(ws.generated_workout,ws.mechanic_json)
      or jsonb_typeof(v_saved->'contract_instances') is distinct from 'array') then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','WOD_SWAP_PROGRESS_CONTRACT_CHANGED','session_exercise_id',p_session_exercise_id);
    end if;
  end if;

$rule$||substring(patched from strpos(patched,anchor));
 EXECUTE patched;
 def:=pg_get_functiondef('public.c4_swap_session_exercise_v3_pre_provenance_roundtrip(uuid,uuid,text,text[],boolean)'::regprocedure);
 IF md5(def)<>'818aaaaacf4f01b78f046aa8537e7844' THEN RAISE EXCEPTION 'Unexpected mutation source';END IF;
 patched:=replace(def,'v_tab_key text;','v_tab_key text; v_wod_rebase jsonb; v_wod_key text;');
 anchor:='    select value into v_applied_sub';
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'WOD rebase anchor';END IF;
 patched:=replace(patched,anchor,$rule$    if ws.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J' and ws.planning_context_json?'composer_player_progress_v1' then
      select public.composer_player_contract_key_v1(generated_workout,mechanic_json) into v_wod_key from public.workout_sessions where id=target.session_id;
      v_wod_rebase:=public.composer_player_progress_rebase_v1(target.session_id,v_wod_key);
      if coalesce(v_wod_rebase->>'status','') not in ('REBASED','UNCHANGED') then raise exception 'WOD_SWAP_PLAYER_REBASE_REFUSED';end if;
    end if;

$rule$||anchor);
 EXECUTE patched;
END $guard$;

