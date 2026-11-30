CREATE FUNCTION public.wod_group_clock_v1(p_mechanic text,p_params jsonb)
RETURNS integer[] LANGUAGE plpgsql IMMUTABLE SET search_path TO 'public' AS $$
DECLARE seconds numeric; cap numeric;
BEGIN
  IF p_mechanic IS NULL OR p_mechanic NOT IN ('EVERY_X_MINUTES','PROGRESSIVE_INTERVAL') THEN RETURN NULL; END IF;
  seconds:=public.jsonb_num(p_params,'interval_seconds');
  cap:=CASE WHEN p_mechanic='EVERY_X_MINUTES' THEN seconds*public.jsonb_num(p_params,'cycles')
    ELSE public.jsonb_num(p_params,'time_limit_seconds') END;
  IF seconds IS NULL OR seconds<=0 OR trunc(seconds)<>seconds OR seconds>2147483647
    OR cap IS NULL OR cap<=0 OR trunc(cap)<>cap OR cap>2147483647 THEN RETURN NULL; END IF;
  RETURN ARRAY[seconds::int,cap::int];
END $$;

CREATE FUNCTION ugerod_private.wod_progressive_partial_for_slot_v1(p_outcome jsonb,p_exercise_id text,p_slot int)
RETURNS numeric LANGUAGE sql IMMUTABLE SET search_path TO 'public' AS $$
  SELECT CASE WHEN p_outcome->>'mechanic_key'='PROGRESSIVE_INTERVAL' AND p_outcome->>'finish_reason'='observed_failure'
    AND public.jsonb_num(p_outcome,'failed_stage')=p_slot+1 THEN
      public.jsonb_num(p_outcome->'partial_reps_by_exercise',p_exercise_id) END
$$;
REVOKE ALL ON FUNCTION ugerod_private.wod_progressive_partial_for_slot_v1(jsonb,text,int) FROM PUBLIC,anon,authenticated,service_role;

DO $migration$
DECLARE d text; anchor text;
BEGIN
  d:=pg_get_functiondef('public.wod_manual_schedule_v1(jsonb)'::regprocedure);
  IF md5(d)<>'5d6b4682fb28f8daeb6d8a800f6f0596' THEN RAISE EXCEPTION 'Unexpected group schedule'; END IF;
  d:=replace(d,'sets numeric; schedule integer[];','sets numeric; schedule integer[]; clock integer[];');
  anchor:=$sql$  ELSIF p_block->>'mechanic'='AMRAP' THEN$sql$;
  d:=replace(d,anchor,$sql$  ELSIF p_block->>'mechanic' IN ('EVERY_X_MINUTES','PROGRESSIVE_INTERVAL') THEN
    clock:=public.wod_group_clock_v1(p_block->>'mechanic',p);
    IF clock IS NULL THEN RETURN NULL; END IF;
    RETURN ARRAY[0,ceil(clock[2]::numeric/clock[1])::int];
$sql$||anchor);
  EXECUTE d;

  d:=pg_get_functiondef('public.wod_manual_group_cursor_v1(jsonb)'::regprocedure);
  IF md5(d)<>'829fd1a47fa93465680eea84484d9754' THEN RAISE EXCEPTION 'Unexpected group cursor'; END IF;
  d:=replace(d,$sql$    THEN public.jsonb_num(p_runtime,'manualStep')-1 END$sql$,
    $sql$    THEN public.jsonb_num(p_runtime,'manualStep')-1
    WHEN public.wod_group_clock_v1(p_runtime->>'mechanic',p_runtime->'parameters') IS NOT NULL
    THEN floor(public.jsonb_num(p_runtime,'elapsedSeconds')/
      (public.wod_group_clock_v1(p_runtime->>'mechanic',p_runtime->'parameters'))[1]) END$sql$);
  EXECUTE d;

  d:=pg_get_functiondef('public.wod_manual_occurrence_cutover_v1(jsonb,jsonb,text)'::regprocedure);
  IF md5(d)<>'b2219fb4ef833eb8acfc094112951cb8' THEN RAISE EXCEPTION 'Unexpected group cutover'; END IF;
  d:=replace(d,'target_pos int; matches int;','target_pos int; matches int; clock integer[];');
  d:=replace(d,'  cursor_value:=CASE',
    $sql$  clock:=public.wod_group_clock_v1(p_block->>'mechanic',p_runtime->'parameters');
  cursor_value:=CASE$sql$);
  d:=replace(d,$sql$    OR NOT public.wod_manual_prefix_matches_v1(p_block,schedule,p_runtime->'executionEvents',cursor_value::int)$sql$,
    $sql$    OR (clock IS NULL AND NOT public.wod_manual_prefix_matches_v1(p_block,schedule,p_runtime->'executionEvents',cursor_value::int))
    OR (clock IS NOT NULL AND coalesce(public.jsonb_num(p_runtime,'elapsedSeconds'),clock[2])>=clock[2])$sql$);
  d:=replace(d,'matches<>1 OR schedule[cursor_value::int+1]=target_pos',
    'matches<>1 OR (schedule[1]<>0 AND schedule[cursor_value::int+1]=target_pos)');
  EXECUTE d;

  d:=pg_get_functiondef('ugerod_private.apply_manual_wod_assignments_v1(uuid,jsonb,jsonb,jsonb,jsonb)'::regprocedure);
  IF md5(d)<>'0a0c6f57d178da9c03cc88c8e27f3ae1' THEN RAISE EXCEPTION 'Unexpected group completion'; END IF;
  d:=replace(d,'partial boolean; expected_context text;',
    'partial boolean; expected_context text; clock integer[]; timed boolean; explicit_reps numeric; observation text;');
  d:=replace(d,$sql$  elapsed:=public.jsonb_num(p_outcome,'elapsed_seconds');$sql$,
    $sql$  elapsed:=public.jsonb_num(p_outcome,'elapsed_seconds');
  clock:=public.wod_group_clock_v1(p_block->>'mechanic',p_block#>'{mechanic_json,parameters}');
  timed:=clock IS NOT NULL;$sql$);
  d:=replace(d,$sql$  confirmed:=CASE WHEN p_block->>'mechanic'='DECK'$sql$,
    $sql$  confirmed:=CASE WHEN timed THEN least(public.wod_manual_schedule_limit_v1(schedule)-1,floor(elapsed/clock[1]))
    WHEN p_block->>'mechanic'='DECK'$sql$);
  d:=replace(d,$sql$    OR NOT public.wod_manual_prefix_matches_v1(p_block,schedule,events,confirmed::int)$sql$,
    $sql$    OR (NOT timed AND NOT public.wod_manual_prefix_matches_v1(p_block,schedule,events,confirmed::int))
    OR (timed AND (elapsed>clock[2] OR
      (p_block->>'mechanic'='PROGRESSIVE_INTERVAL' AND p_outcome->>'finish_reason'='observed_failure'
        AND public.jsonb_num(p_outcome,'failed_stage') IS DISTINCT FROM confirmed+1)))$sql$);
  d:=replace(d,'    observed:=coalesce(', '    observed:=NOT timed AND coalesce(');
  d:=replace(d,$sql$    IF NOT observed AND measurement IS NOT NULL THEN$sql$,
    $sql$    IF timed AND measurement IS NOT NULL THEN
      explicit_reps:=ugerod_private.wod_progressive_partial_for_slot_v1(p_outcome,a.exercise_id,confirmed::int);
      IF explicit_reps IS NULL OR explicit_reps<=0 OR trunc(explicit_reps)<>explicit_reps
        OR public.jsonb_num(measurement,'session_total_reps') IS DISTINCT FROM explicit_reps
        OR public.jsonb_num(measurement,'wod_partial_progressive_stage') IS DISTINCT FROM confirmed+1
        OR NOT (confirmed>=a.first_slot AND confirmed<a.until_slot)
        OR (measurement ?| ARRAY['capability_reps','capability_duration_seconds','capability_distance_meters',
          'session_total_duration_seconds','session_total_distance_meters'])
      THEN RAISE EXCEPTION 'WOD_TIMED_GROUP_PARTIAL_EVIDENCE_REQUIRED'; END IF;
      partial:=true;
    ELSIF NOT observed AND measurement IS NOT NULL THEN$sql$);
  d:=replace(d,$sql$'observation',CASE WHEN observed THEN 'confirmed_manual' WHEN partial THEN 'partial_manual' ELSE 'unconfirmed_manual' END$sql$,
    $sql$'observation',CASE WHEN timed AND partial THEN 'partial_progressive' WHEN timed THEN 'timed_window_only'
        WHEN observed THEN 'confirmed_manual' WHEN partial THEN 'partial_manual' ELSE 'unconfirmed_manual' END$sql$);
  anchor:=$sql$      scope:=jsonb_build_object('version','wod-occurrences-v1','station_instance_id',payload->'session_exercise_id',$sql$;
  IF strpos(d,anchor)=0 THEN RAISE EXCEPTION 'Missing live occurrence scope'; END IF;
  d:=replace(d,anchor,$sql$      observation:=CASE WHEN not_reached THEN 'not_reached' ELSE 'current_assignment' END;
      IF timed AND NOT not_reached THEN
        explicit_reps:=ugerod_private.wod_progressive_partial_for_slot_v1(p_outcome,current_row.exercise_id,confirmed::int);
        IF public.jsonb_num(payload,'reps_completed') IS NOT NULL
          AND public.jsonb_num(payload,'reps_completed') IS DISTINCT FROM explicit_reps
        THEN RAISE EXCEPTION 'WOD_TIMED_GROUP_PARTIAL_EVIDENCE_REQUIRED'; END IF;
        IF NOT EXISTS(SELECT 1 FROM jsonb_each(payload) metric WHERE metric.key IN
          ('reps_completed','weight_kg','duration_seconds','distance_meters','rpe') AND metric.value<>'null'::jsonb)
          AND coalesce(nullif(payload->'performance_actual_json','null'),'{}')-
            ARRAY['execution_status_origin','execution_detail','protocol_finish_reason']='{}'::jsonb
        THEN
          observation:='timed_window_only';
          payload:=payload||jsonb_build_object('user_execution_status','adapted','status','completed');
        END IF;
      END IF;
$sql$||anchor);
  d:=replace(d,$sql$'observation',CASE WHEN not_reached THEN 'not_reached' ELSE 'current_assignment' END$sql$,
    $sql$'observation',observation$sql$);
  EXECUTE d;

  d:=pg_get_functiondef('public.complete_workout_session_v1_pre_block_filter(uuid,integer,integer,text,jsonb,jsonb)'::regprocedure);
  IF md5(d)<>'22193a2bcdd649126708a19ed5863b38' THEN RAISE EXCEPTION 'Unexpected locked closure'; END IF;
  d:=replace(d,$sql$      SELECT 1 FROM ugerod_private.wod_occurrence_assignments a WHERE a.archive_id=v_instance_id
    ) THEN$sql$,$sql$      SELECT 1 FROM ugerod_private.wod_occurrence_assignments a WHERE a.archive_id=v_instance_id
    ) OR (v_item#>>'{performance_actual_json,wod_occurrence_scope,observation}'='timed_window_only' AND EXISTS (
      SELECT 1 FROM ugerod_private.wod_occurrence_assignments a WHERE a.station_id=v_instance_id
    )) THEN$sql$);
  EXECUTE d;

  d:=pg_get_functiondef('public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure);
  IF md5(d)<>'e1d3d2089fca318d793c4d67ed332dd4' THEN RAISE EXCEPTION 'Unexpected group candidate'; END IF;
  anchor:=$sql$        or (v_final->>'mechanic'='REP_TARGET'$sql$;
  d:=replace(d,anchor,$sql$        or (v_final->>'mechanic' IN ('EVERY_X_MINUTES','PROGRESSIVE_INTERVAL') AND
          public.wod_group_clock_v1(v_final->>'mechanic',v_final#>'{c4_final,mechanic_json,parameters}')
          IS DISTINCT FROM public.wod_group_clock_v1(v_block->>'mechanic',v_block#>'{mechanic_json,parameters}'))
$sql$||anchor);
  EXECUTE d;
END $migration$;
