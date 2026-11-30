-- The persisted checkpoint is created by the shared owner-checked Player RPC.
-- The existing occurrence validator and contract fingerprint qualify the WOD.
DO $migration$
DECLARE d text; anchor text; routine text; expected_hash text;
BEGIN
  d:=pg_get_functiondef('public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure);
  IF md5(d)<>'87ffe3586d1006ebaff7be5ba2794083' THEN RAISE EXCEPTION 'Unexpected WOD swap candidate'; END IF;
  anchor:=$sql$  if ws.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J' then
    v_saved:=$sql$;
  IF strpos(d,anchor)=0 THEN RAISE EXCEPTION 'Missing candidate checkpoint qualification'; END IF;
  d:=replace(d,anchor,$sql$  if ws.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J'
    or (ws.wod_started_at is not null and ws.planning_context_json?'composer_player_progress_v1') then
    v_saved:=$sql$);
  anchor:=$sql$if ws.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J' and auth.uid()=p_user_id then
      v_candidate:=$sql$;
  IF strpos(d,anchor)=0 THEN RAISE EXCEPTION 'Missing other station preservation'; END IF;
  d:=replace(d,anchor,$sql$if (ws.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J' or v_partial)
      and auth.uid()=p_user_id then
      v_candidate:=$sql$);
  EXECUTE d;

  d:=pg_get_functiondef('public.c4_swap_session_exercise_v3_pre_provenance_roundtrip(uuid,uuid,text,text[],boolean)'::regprocedure);
  IF md5(d)<>'c91530f5cc67a2e5dd0ba6bb03f499ae' THEN RAISE EXCEPTION 'Unexpected WOD swap mutation'; END IF;
  anchor:=$sql$    if ws.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J' and ws.planning_context_json?'composer_player_progress_v1' then$sql$;
  IF strpos(d,anchor)=0 THEN RAISE EXCEPTION 'Missing atomic WOD rebase'; END IF;
  d:=replace(d,anchor,$sql$    if (ws.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J' or v_preview->>'future_station_swap'='true')
      and ws.planning_context_json?'composer_player_progress_v1' then$sql$);
  EXECUTE d;

  FOR routine,expected_hash IN VALUES ('c4_finalize_chipper_candidate_m41','29c5ddd76bfba032b6d512423dde842b'),
    ('c4_finalize_rep_target_candidate_m41','9bbddf4f604e46d1d4f58201f16664af') LOOP
    d:=pg_get_functiondef(('public.'||routine||'(jsonb,jsonb,integer,integer,text,text)')::regprocedure);
    IF md5(d)<>expected_hash THEN RAISE EXCEPTION 'Unexpected WOD finalizer %',routine; END IF;
    anchor:=$sql$        and s.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J'$sql$;
    IF strpos(d,anchor)=0 THEN RAISE EXCEPTION 'Missing shared preservation lock %',routine; END IF;
    d:=replace(d,anchor,$sql$        and (s.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J'
          or (s.wod_started_at is not null and s.planning_context_json?'composer_player_progress_v1'))$sql$);
    EXECUTE d;
  END LOOP;
END $migration$;
