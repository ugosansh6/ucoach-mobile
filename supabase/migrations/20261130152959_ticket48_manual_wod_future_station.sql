-- Manual sequences share the paused future-station mutation. A player cursor
-- alone cannot prove that the station was never performed.
CREATE FUNCTION public.wod_manual_unvisited_station_v1(p_block jsonb, p_runtime jsonb, p_instance text)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path TO 'public' AS $$
DECLARE exercises jsonb:=p_block->'exercises'; params jsonb:=p_runtime->'parameters';
  event_type text; n integer; cursor_value numeric; sets numeric; schedule integer[];
  target_pos integer; matches integer; prefix jsonb; expected jsonb;
BEGIN
  IF p_runtime->>'occurrenceVersion' IS DISTINCT FROM 'wod-occurrences-v1'
    OR p_runtime->>'mechanic' IS DISTINCT FROM p_block->>'mechanic'
    OR params IS DISTINCT FROM p_block#>'{mechanic_json,parameters}'
    OR jsonb_typeof(exercises) IS DISTINCT FROM 'array'
    OR jsonb_typeof(p_runtime->'executionEvents') IS DISTINCT FROM 'array'
  THEN RETURN false; END IF;
  n:=jsonb_array_length(exercises);
  IF n=0 THEN RETURN false; END IF;
  IF p_runtime->>'mechanic'='DECK' THEN
    IF jsonb_typeof(params->'deck_order') IS DISTINCT FROM 'array' THEN RETURN false; END IF;
    cursor_value:=public.jsonb_num(p_runtime,'currentItemIndex');
    event_type:='CARD_COMPLETED';
    SELECT array_agg(CASE WHEN suit BETWEEN 1 AND n AND trunc(suit)=suit THEN suit::int END ORDER BY ord)
    INTO schedule
    FROM jsonb_array_elements(params->'deck_order') WITH ORDINALITY card(value,ord)
    CROSS JOIN LATERAL (SELECT public.jsonb_num(card.value,'suit_index') AS suit) parsed;
  ELSIF p_runtime->>'mechanic' IN ('SETS_REPS','STRENGTH') THEN
    sets:=public.jsonb_num(params,'sets');
    IF sets IS NULL OR trunc(sets)<>sets OR sets*n NOT BETWEEN 1 AND 32767 THEN RETURN false; END IF;
    cursor_value:=public.jsonb_num(p_runtime,'manualStep')-1;
    event_type:='SET_COMPLETED';
    SELECT array_agg(mod(i,n)+1 ORDER BY i) INTO schedule FROM generate_series(0,(sets*n)::int-1) i;
  ELSE
    RETURN false;
  END IF;

  SELECT min(ord)::int,count(*) INTO target_pos,matches
  FROM jsonb_array_elements(exercises) WITH ORDINALITY e(value,ord)
  WHERE e.value->>'session_exercise_id'=p_instance;
  IF matches<>1 OR schedule IS NULL OR array_position(schedule,NULL) IS NOT NULL
    OR cursor_value IS NULL OR trunc(cursor_value)<>cursor_value
    OR cursor_value<0 OR cursor_value>=cardinality(schedule)
    OR coalesce(array_position(schedule,target_pos),0)<=cursor_value+1
  THEN RETURN false; END IF;

  SELECT coalesce(jsonb_agg(e.value#>'{payload,occurrence}' ORDER BY e.ord),'[]') INTO prefix
  FROM jsonb_array_elements(p_runtime->'executionEvents') WITH ORDINALITY e(value,ord)
  WHERE e.value->>'event_type'=event_type;
  SELECT coalesce(jsonb_agg(jsonb_build_object('version','wod-occurrences-v1','ordinal',i-1,
      'stations',jsonb_build_array(jsonb_build_object(
        'session_exercise_id',exercise->>'session_exercise_id',
        'exercise_id',coalesce(exercise->>'exercise_id',exercise->>'id')))) ORDER BY i),'[]') INTO expected
  FROM generate_series(1,cursor_value::int) i
  CROSS JOIN LATERAL (SELECT exercises->(schedule[i]-1) AS exercise) slot;
  RETURN prefix=expected;
END $$;

DO $migration$
DECLARE d text; anchor text;
BEGIN
  d:=pg_get_functiondef('public.composer_wod_future_station_v1(jsonb,jsonb,text)'::regprocedure);
  IF md5(d)<>'e34b6e5a7144a5730a4221aa444c0fa0' THEN RAISE EXCEPTION 'Unexpected future station validator'; END IF;
  d:=replace(d,'occurrence_cutover integer;','occurrence_cutover integer; manual_unvisited boolean;');
  anchor:=$sql$ occurrence_cutover:=public.wod_timed_occurrence_cutover_v1(p_block,rt,p_instance);$sql$;
  d:=replace(d,anchor,anchor||$sql$
 manual_unvisited:=public.wod_manual_unvisited_station_v1(p_block,rt,p_instance);$sql$);
  d:=replace(d,'(occurrence_cutover IS NULL AND coalesce','(occurrence_cutover IS NULL AND NOT manual_unvisited AND coalesce');
  d:=replace(d,$sql$OR (rt->>'currentItemIndex')::numeric>=jsonb_array_length(p_block->'exercises')$sql$,
    $sql$OR (NOT manual_unvisited AND (rt->>'currentItemIndex')::numeric>=jsonb_array_length(p_block->'exercises'))$sql$);
  d:=replace(d,'IF occurrence_cutover IS NOT NULL THEN','IF occurrence_cutover IS NOT NULL OR manual_unvisited THEN');
  d:=replace(d,'case when occurrence_cutover IS NOT NULL OR','case when manual_unvisited OR occurrence_cutover IS NOT NULL OR');
  EXECUTE d;

  d:=pg_get_functiondef('public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure);
  IF md5(d)<>'1b1d4f927a5f5a0e9fc07bded8d01623' THEN RAISE EXCEPTION 'Unexpected future station candidate'; END IF;
  anchor:=$sql$        or (v_final->>'mechanic'='REP_TARGET'$sql$;
  IF strpos(d,anchor)=0 THEN RAISE EXCEPTION 'Missing candidate schedule guard'; END IF;
  d:=replace(d,anchor,$sql$        or (v_final->>'mechanic'='DECK' and (
          select public.c4_build_deck_plan_v2(ws.id,
            (v_final#>>'{c4_final,mechanic_json,parameters,cards}')::int,
            array_agg(public.c4_deck_exercise_rep_cap_v1(
              p_user_id,e->>'exercise_id',ws.readiness,ws.progression_intent) order by ord))->'deck_order'
          from jsonb_array_elements(v_final->'exercises') with ordinality as x(e,ord)
        ) is distinct from v_block#>'{mechanic_json,parameters,deck_order}')
        or (v_final->>'mechanic' in ('STRENGTH','SETS_REPS') and
          (v_final#>'{c4_final,mechanic_json,parameters,sets}' is distinct from v_block#>'{mechanic_json,parameters,sets}'
            or v_final#>'{c4_final,mechanic_json,parameters,rest_between_exercises_seconds}' is distinct from
               v_block#>'{mechanic_json,parameters,rest_between_exercises_seconds}'))
$sql$||anchor);
  EXECUTE d;
END $migration$;
