-- A zero in the manual schedule means that the whole set of stations shares
-- the ordinal. The confirmed round is closed before the recovery begins.
CREATE FUNCTION public.wod_manual_next_slot_v1(p_schedule integer[],p_position integer,p_start integer)
RETURNS integer LANGUAGE sql IMMUTABLE SET search_path TO 'public' AS $$
  SELECT array_position(p_schedule,CASE WHEN p_schedule[1]=0 THEN 0 ELSE p_position END,p_start+1)-1
$$;

DO $migration$
DECLARE d text; anchor text;
BEGIN
  d:=pg_get_functiondef('public.wod_manual_schedule_v1(jsonb)'::regprocedure);
  IF md5(d)<>'c8e3cdd80401eef3ffd30f9e3d16e800' THEN RAISE EXCEPTION 'Unexpected manual schedule'; END IF;
  anchor:=$sql$  ELSIF p_block->>'mechanic' IN ('SETS_REPS','STRENGTH') THEN$sql$;
  d:=replace(d,anchor,$sql$  ELSIF p_block->>'mechanic'='CIRCUIT' THEN
    sets:=public.jsonb_num(p,'rounds');
    IF sets IS NULL OR trunc(sets)<>sets OR sets NOT BETWEEN 1 AND 32767 THEN RETURN NULL; END IF;
    schedule:=array_fill(0,ARRAY[sets::int]);
$sql$||anchor);
  EXECUTE d;

  d:=pg_get_functiondef('public.wod_manual_prefix_matches_v1(jsonb,integer[],jsonb,integer)'::regprocedure);
  IF md5(d)<>'61dab43920b4a9c4e758d6d7ea66bc5a' THEN RAISE EXCEPTION 'Unexpected manual confirmations'; END IF;
  d:=replace(d,$sql$THEN 'CARD_COMPLETED' ELSE 'SET_COMPLETED' END$sql$,
    $sql$THEN 'CARD_COMPLETED' WHEN p_block->>'mechanic'='CIRCUIT' THEN 'ROUND_COMPLETED' ELSE 'SET_COMPLETED' END$sql$);
  d:=overlay(d placing $sql$  SELECT coalesce(jsonb_agg(jsonb_build_object('version','wod-occurrences-v1','ordinal',i-1,
    'stations',station_assignments.stations) ORDER BY i),'[]')
  INTO expected
  FROM generate_series(1,p_confirmed) i
  CROSS JOIN LATERAL (
    SELECT jsonb_agg(jsonb_build_object('session_exercise_id',e->>'session_exercise_id',
      'exercise_id',coalesce(old.exercise_id,e->>'exercise_id',e->>'id')) ORDER BY ord) AS stations
    FROM jsonb_array_elements(p_block->'exercises') WITH ORDINALITY b(e,ord)
    LEFT JOIN LATERAL (
      SELECT scope->>'exercise_id' AS exercise_id
      FROM jsonb_array_elements(coalesce(e#>'{prescription_json,wod_occurrence_assignments}','[]')) scope
      WHERE i-1>=(scope->>'first_slot')::int AND i-1<(scope->>'until_slot')::int
    ) old ON true
    WHERE p_schedule[i] IN (0,ord)
  ) station_assignments;
$sql$ from strpos(d,'  SELECT coalesce(jsonb_agg(jsonb_build_object')
      for strpos(d,'  RETURN actual=expected;')-strpos(d,'  SELECT coalesce(jsonb_agg(jsonb_build_object'));
  EXECUTE d;

  d:=pg_get_functiondef('public.wod_manual_occurrence_cutover_v1(jsonb,jsonb,text)'::regprocedure);
  IF md5(d)<>'83519db646aebbf923fa04f1bdf8aaff' THEN RAISE EXCEPTION 'Unexpected manual cutover'; END IF;
  d:=replace(d,$sql$    ELSE public.jsonb_num(p_runtime,'manualStep')-1 END;$sql$,
    $sql$    WHEN p_block->>'mechanic'='CIRCUIT' THEN public.jsonb_num(p_runtime,'completedRounds')
    ELSE public.jsonb_num(p_runtime,'manualStep')-1 END;$sql$);
  anchor:=$sql$  RETURN array_position(schedule,target_pos,cursor_value::int+2)-1;$sql$;
  d:=replace(d,anchor,$sql$  IF p_block->>'mechanic'='CIRCUIT' THEN
    IF cursor_value<1 OR public.jsonb_num(p_runtime,'restRemaining') IS NULL
      OR public.jsonb_num(p_runtime,'restRemaining')<=0
      OR public.jsonb_num(p_runtime,'restRemaining')>
        coalesce(public.jsonb_num(p_runtime->'parameters','rest_between_rounds_seconds'),0)
    THEN RETURN NULL; END IF;
    RETURN cursor_value::int;
  END IF;
  RETURN public.wod_manual_next_slot_v1(schedule,target_pos,cursor_value::int+1);$sql$);
  EXECUTE d;

  d:=pg_get_functiondef('ugerod_private.record_manual_wod_assignment_v1(uuid,jsonb,jsonb)'::regprocedure);
  IF md5(d)<>'999ebcec620827f87d90472bb991f8bb' THEN RAISE EXCEPTION 'Unexpected assignment recorder'; END IF;
  d:=replace(d,'array_position(public.wod_manual_schedule_v1(p_block),row.position,last_cutover+1)-1',
    'public.wod_manual_next_slot_v1(public.wod_manual_schedule_v1(p_block),row.position,last_cutover)');
  EXECUTE d;

  d:=pg_get_functiondef('ugerod_private.apply_manual_wod_assignments_v1(uuid,jsonb,jsonb,jsonb,jsonb)'::regprocedure);
  IF md5(d)<>'6f6398402e49948e81e1ceb72e1164c4' THEN RAISE EXCEPTION 'Unexpected manual assignment closure'; END IF;
  d:=replace(d,$sql$    ELSE public.jsonb_num(p_outcome,'set_stations_completed') END;$sql$,
    $sql$    WHEN p_block->>'mechanic'='CIRCUIT' THEN public.jsonb_num(p_outcome,'rounds_completed')
    ELSE public.jsonb_num(p_outcome,'set_stations_completed') END;$sql$);
  d:=replace(d,$sql$    ELSE public.jsonb_num(p_checkpoint,'manualStep')-1 END;$sql$,
    $sql$    WHEN p_block->>'mechanic'='CIRCUIT' THEN public.jsonb_num(p_checkpoint,'completedRounds')
    ELSE public.jsonb_num(p_checkpoint,'manualStep')-1 END;$sql$);
  d:=replace(d,'array_position(schedule,a.position,a.first_slot+1)-1',
    'public.wod_manual_next_slot_v1(schedule,a.position,a.first_slot)');
  d:=replace(d,$sql$not_reached:=coalesce(array_position(schedule,current_row.position,current_row.first_slot+1)-1,cardinality(schedule))>confirmed;$sql$,
    $sql$not_reached:=coalesce(public.wod_manual_next_slot_v1(schedule,current_row.position,current_row.first_slot),cardinality(schedule))>confirmed
        OR (p_block->>'mechanic'='CIRCUIT' AND current_row.first_slot=confirmed
          AND confirmed=baseline AND coalesce(public.jsonb_num(p_checkpoint,'restRemaining'),0)>0);$sql$);
  EXECUTE d;

  d:=pg_get_functiondef('ugerod_private.apply_timed_wod_assignments_v1(uuid,jsonb,jsonb)'::regprocedure);
  IF md5(d)<>'add269a93fa0f789e93c42f05f057886' THEN RAISE EXCEPTION 'Unexpected assignment closure router'; END IF;
  d:=replace(d,$sql$IF b->>'mechanic' IN ('DECK','SETS_REPS','STRENGTH') THEN$sql$,
    $sql$IF b->>'mechanic' IN ('CIRCUIT','DECK','SETS_REPS','STRENGTH') THEN$sql$);
  EXECUTE d;

  d:=pg_get_functiondef('public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure);
  IF md5(d)<>'49553531f0228ba6fbc5f596f45a98b3' THEN RAISE EXCEPTION 'Unexpected future station candidate'; END IF;
  anchor:=$sql$        or (v_final->>'mechanic'='REP_TARGET'$sql$;
  d:=replace(d,anchor,$sql$        or (v_final->>'mechanic'='CIRCUIT' and (
          v_final#>'{c4_final,mechanic_json,parameters,rounds}' is distinct from v_block#>'{mechanic_json,parameters,rounds}'
          or v_final#>'{c4_final,mechanic_json,parameters,rest_between_rounds_seconds}' is distinct from
             v_block#>'{mechanic_json,parameters,rest_between_rounds_seconds}'))
$sql$||anchor);
  d:=replace(d,$sql$-ARRAY['block_parameters'] is distinct from (v_base->'exercises'->((ord-1)::int)->'prescription')-ARRAY['block_parameters']$sql$,
    $sql$-ARRAY['block_parameters','wod_occurrence_assignments'] is distinct from
          (v_base->'exercises'->((ord-1)::int)->'prescription')-ARRAY['block_parameters','wod_occurrence_assignments']$sql$);
  EXECUTE d;
END $migration$;
