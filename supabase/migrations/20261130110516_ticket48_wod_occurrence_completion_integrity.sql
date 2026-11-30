DO $guard$
DECLARE definition text; anchor text;
BEGIN
  definition:=pg_get_functiondef('ugerod_private.apply_timed_wod_assignments_v1(uuid,jsonb,jsonb)'::regprocedure);
  IF md5(definition)<>'a1d898e09a105a5969fb05b553eb32fd' THEN RAISE EXCEPTION 'Unexpected occurrence completion'; END IF;
  anchor:=$sql$       IF EXISTS(SELECT 1 FROM jsonb_each(v) x WHERE x.key=ANY(metrics) AND x.value<>'null'::jsonb)$sql$;
  IF strpos(definition,anchor)=0 THEN RAISE EXCEPTION 'Missing occurrence metrics validation'; END IF;
  definition:=replace(definition,anchor,anchor||$sql$
          OR (jsonb_typeof(v->'performance_actual_json')='object' AND
              jsonb_strip_nulls(v->'performance_actual_json') -
                ARRAY['execution_status_origin','execution_detail','protocol_finish_reason'] <> '{}'::jsonb)
          OR (jsonb_typeof(v->'actual_attempts')='array' AND v->'actual_attempts'<>'[]'::jsonb)$sql$);
  EXECUTE definition;

  -- A historical assignment is timing context. It has no observation score.
  definition:=pg_get_functiondef('public.complete_workout_session_v1_pre_block_filter(uuid,integer,integer,text,jsonb,jsonb)'::regprocedure);
  IF md5(definition)<>'1749857c57c138dbc89529f0503a8052' THEN RAISE EXCEPTION 'Unexpected locked closure'; END IF;
  anchor:=$sql$    v_pain:=coalesce(v_reason='PAIN_DISCOMFORT',false);$sql$;
  IF strpos(definition,anchor)=0 THEN RAISE EXCEPTION 'Missing occurrence observation quality assignment'; END IF;
  definition:=replace(definition,anchor,$sql$    IF v_wse.prescription_json#>>'{wod_occurrence_scope,observation}'='timed_window_only' AND EXISTS (
      SELECT 1 FROM ugerod_private.wod_occurrence_assignments a WHERE a.archive_id=v_instance_id
    ) THEN
      v_quality:=NULL;
      v_capability_eligible:=false;
    END IF;
$sql$||anchor);
  EXECUTE definition;

  -- On replay, reuse the read-only result of the locked completion validator.
  -- The V2 payload augmentation would otherwise merge stale measurements.
  definition:=pg_get_functiondef('public.complete_workout_session_v3(uuid,integer,integer,text,jsonb,jsonb,text,text,text[],text)'::regprocedure);
  IF md5(definition)<>'cb5a4f335f7d01b1233ab03796544729' THEN RAISE EXCEPTION 'Unexpected canonical closure'; END IF;
  anchor:=$sql$  v_working:=public.gym_enrich_completion_payload_v1(p_session_id,p_exercises);$sql$;
  IF strpos(definition,anchor)=0 THEN RAISE EXCEPTION 'Missing occurrence closure pipeline'; END IF;
  definition:=replace(definition,anchor,$sql$  IF EXISTS (
    SELECT 1
    FROM public.workout_sessions s
    JOIN public.workout_session_exercises w ON w.session_id=s.id
    JOIN ugerod_private.wod_occurrence_assignments a ON a.station_id=w.id
    WHERE s.id=p_session_id AND s.status='completed'
  ) THEN
    RETURN public.complete_workout_session_v1_pre_block_filter(
      p_session_id,p_global_rpe,p_post_workout_feeling,p_notes,'[]'::jsonb,NULL
    );
  END IF;
$sql$||anchor);
  EXECUTE definition;
END $guard$;
