-- The live station remains an execution instance. Closed assignments refer to
-- the old prescription and to a separate history instance materialized at finish.
CREATE FUNCTION public.wod_manual_schedule_v1(p_block jsonb)
RETURNS integer[] LANGUAGE plpgsql IMMUTABLE SET search_path TO 'public' AS $$
DECLARE p jsonb:=p_block#>'{mechanic_json,parameters}'; n integer; sets numeric; schedule integer[];
BEGIN
  IF jsonb_typeof(p_block->'exercises') IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
  n:=jsonb_array_length(p_block->'exercises');
  IF n=0 THEN RETURN NULL; END IF;
  IF p_block->>'mechanic'='DECK' THEN
    IF jsonb_typeof(p->'deck_order') IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
    SELECT array_agg(CASE WHEN suit BETWEEN 1 AND n AND trunc(suit)=suit THEN suit::int END ORDER BY ord)
    INTO schedule FROM jsonb_array_elements(p->'deck_order') WITH ORDINALITY card(value,ord)
    CROSS JOIN LATERAL (SELECT public.jsonb_num(card.value,'suit_index') AS suit) parsed;
  ELSIF p_block->>'mechanic' IN ('SETS_REPS','STRENGTH') THEN
    sets:=public.jsonb_num(p,'sets');
    IF sets IS NULL OR trunc(sets)<>sets OR sets*n NOT BETWEEN 1 AND 32767 THEN RETURN NULL; END IF;
    SELECT array_agg(mod(i,n)+1 ORDER BY i) INTO schedule FROM generate_series(0,(sets*n)::int-1) i;
  END IF;
  IF array_position(schedule,NULL) IS NOT NULL THEN RETURN NULL; END IF;
  RETURN schedule;
END $$;

CREATE FUNCTION public.wod_manual_prefix_matches_v1(p_block jsonb,p_schedule integer[],p_events jsonb,p_confirmed integer)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path TO 'public' AS $$
DECLARE actual jsonb; expected jsonb;
BEGIN
  IF p_schedule IS NULL OR p_confirmed IS NULL OR p_confirmed NOT BETWEEN 0 AND cardinality(p_schedule)
    OR jsonb_typeof(p_events) IS DISTINCT FROM 'array' THEN RETURN false; END IF;
  SELECT coalesce(jsonb_agg(e.value#>'{payload,occurrence}' ORDER BY e.ord),'[]') INTO actual
  FROM jsonb_array_elements(p_events) WITH ORDINALITY e(value,ord)
  WHERE e.value->>'event_type'=CASE WHEN p_block->>'mechanic'='DECK' THEN 'CARD_COMPLETED' ELSE 'SET_COMPLETED' END;
  SELECT coalesce(jsonb_agg(jsonb_build_object('version','wod-occurrences-v1','ordinal',i-1,
    'stations',jsonb_build_array(jsonb_build_object('session_exercise_id',e->>'session_exercise_id',
      'exercise_id',coalesce(old.exercise_id,e->>'exercise_id',e->>'id')))) ORDER BY i),'[]')
  INTO expected
  FROM generate_series(1,p_confirmed) i
  CROSS JOIN LATERAL (SELECT p_block->'exercises'->(p_schedule[i]-1) AS e) station
  LEFT JOIN LATERAL (
    SELECT scope->>'exercise_id' AS exercise_id
    FROM jsonb_array_elements(coalesce(e#>'{prescription_json,wod_occurrence_assignments}','[]')) scope
    WHERE i-1>=(scope->>'first_slot')::int AND i-1<(scope->>'until_slot')::int
  ) old ON true;
  RETURN actual=expected;
END $$;

CREATE FUNCTION public.wod_manual_occurrence_cutover_v1(p_block jsonb,p_runtime jsonb,p_instance text)
RETURNS integer LANGUAGE plpgsql IMMUTABLE SET search_path TO 'public' AS $$
DECLARE cursor_value numeric; schedule integer[]; target_pos int; matches int;
BEGIN
  IF p_runtime->>'occurrenceVersion' IS DISTINCT FROM 'wod-occurrences-v1'
    OR p_runtime->>'mechanic' IS DISTINCT FROM p_block->>'mechanic'
    OR p_runtime->'parameters' IS DISTINCT FROM p_block#>'{mechanic_json,parameters}'
  THEN RETURN NULL; END IF;
  schedule:=public.wod_manual_schedule_v1(p_block);
  IF schedule IS NULL THEN RETURN NULL; END IF;
  cursor_value:=CASE WHEN p_block->>'mechanic'='DECK' THEN public.jsonb_num(p_runtime,'currentItemIndex')
    ELSE public.jsonb_num(p_runtime,'manualStep')-1 END;
  IF cursor_value IS NULL OR cursor_value<0 OR cursor_value>=cardinality(schedule) OR trunc(cursor_value)<>cursor_value
    OR NOT public.wod_manual_prefix_matches_v1(p_block,schedule,p_runtime->'executionEvents',cursor_value::int)
  THEN RETURN NULL; END IF;
  SELECT min(ord)::int,count(*) INTO target_pos,matches
  FROM jsonb_array_elements(p_block->'exercises') WITH ORDINALITY e(value,ord)
  WHERE e.value->>'session_exercise_id'=p_instance;
  IF matches<>1 OR schedule[cursor_value::int+1]=target_pos THEN RETURN NULL; END IF;
  RETURN array_position(schedule,target_pos,cursor_value::int+2)-1;
END $$;

CREATE FUNCTION ugerod_private.record_manual_wod_assignment_v1(p_station uuid,p_block jsonb,p_runtime jsonb)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO 'public','ugerod_private','pg_temp' AS $$
DECLARE cutover int; last_cutover int; row public.workout_session_exercises%rowtype; scopes jsonb;
BEGIN
  cutover:=public.wod_manual_occurrence_cutover_v1(p_block,p_runtime,p_station::text);
  IF cutover IS NULL THEN RETURN '{}'::jsonb; END IF;
  SELECT * INTO STRICT row FROM public.workout_session_exercises WHERE id=p_station;
  SELECT coalesce(max(until_slot),0) INTO last_cutover FROM ugerod_private.wod_occurrence_assignments WHERE station_id=p_station;
  IF cutover<last_cutover THEN RAISE EXCEPTION 'WOD_OCCURRENCE_CHECKPOINT_MOVED_BACK'; END IF;
  -- Cutover is the first future slot. The same station must have appeared in
  -- the completely confirmed prefix to justify writing a historical assignment.
  IF array_position(public.wod_manual_schedule_v1(p_block),row.position,last_cutover+1)-1<cutover THEN
    INSERT INTO ugerod_private.wod_occurrence_assignments(station_id,first_slot,until_slot,
      exercise_id,exercise_name,prescription,selection_provenance)
    VALUES(p_station,last_cutover,cutover,row.exercise_id,row.exercise_name,
      row.prescription_json-'wod_occurrence_assignments',row.selection_provenance);
  END IF;
  SELECT jsonb_agg(jsonb_build_object('archive_id',archive_id,'exercise_id',exercise_id,
    'first_slot',first_slot,'until_slot',until_slot,'prescription',prescription) ORDER BY until_slot)
  INTO scopes FROM ugerod_private.wod_occurrence_assignments WHERE station_id=p_station;
  RETURN CASE WHEN scopes IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('wod_occurrence_assignments',scopes) END;
END $$;
REVOKE ALL ON FUNCTION ugerod_private.record_manual_wod_assignment_v1(uuid,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION ugerod_private.apply_manual_wod_assignments_v1(
  p_session uuid,p_block jsonb,p_checkpoint jsonb,p_exercises jsonb,p_outcome jsonb
) RETURNS jsonb LANGUAGE plpgsql SET search_path TO 'public','ugerod_private','pg_temp' AS $$
DECLARE schedule integer[]; confirmed numeric; baseline numeric; manifest jsonb; events jsonb;
  elapsed numeric; next_position int; a record; current_row record; payload jsonb; measurement jsonb;
  count_matches integer; scope jsonb; changed jsonb:='[]'; archive_rows jsonb:='[]';
  not_reached boolean;
BEGIN
  schedule:=public.wod_manual_schedule_v1(p_block);
  elapsed:=public.jsonb_num(p_outcome,'elapsed_seconds');
  confirmed:=CASE WHEN p_block->>'mechanic'='DECK' THEN public.jsonb_num(p_outcome,'cards_completed')
    ELSE public.jsonb_num(p_outcome,'set_stations_completed') END;
  baseline:=CASE WHEN p_block->>'mechanic'='DECK' THEN public.jsonb_num(p_checkpoint,'currentItemIndex')
    ELSE public.jsonb_num(p_checkpoint,'manualStep')-1 END;
  events:=p_outcome->'execution_events';
  IF p_outcome->>'mechanic_key' IS DISTINCT FROM p_block->>'mechanic'
    OR elapsed IS NULL OR elapsed<coalesce(public.jsonb_num(p_checkpoint,'elapsedSeconds'),0)
    OR confirmed IS NULL OR trunc(confirmed)<>confirmed OR confirmed<coalesce(baseline,0)
    OR confirmed NOT BETWEEN 0 AND cardinality(schedule)
    OR NOT public.wod_manual_prefix_matches_v1(p_block,schedule,events,confirmed::int)
  THEN RAISE EXCEPTION 'WOD_MANUAL_OCCURRENCE_CONFIRMATION_REQUIRED'; END IF;
  SELECT jsonb_agg(jsonb_build_object('session_exercise_id',station_id,'archive_ids',ids) ORDER BY pos)
  INTO manifest FROM (
    SELECT station_id,w.position pos,jsonb_agg(oa.archive_id ORDER BY oa.until_slot) ids
    FROM ugerod_private.wod_occurrence_assignments oa
    JOIN public.workout_session_exercises w ON w.id=oa.station_id AND w.session_id=p_session
    GROUP BY station_id,w.position
  ) stations;
  IF p_outcome->'manual_occurrence_scopes' IS DISTINCT FROM manifest
  THEN RAISE EXCEPTION 'WOD_MANUAL_OCCURRENCE_ASSIGNMENT_CHANGED'; END IF;

  SELECT coalesce(max(position),0) INTO next_position FROM public.workout_session_exercises WHERE session_id=p_session AND block_key='wod';
  FOR a IN SELECT oa.*,w.position FROM ugerod_private.wod_occurrence_assignments oa
    JOIN public.workout_session_exercises w ON w.id=oa.station_id AND w.session_id=p_session ORDER BY w.position,oa.until_slot LOOP
    IF coalesce(array_position(schedule,a.position,a.first_slot+1)-1,cardinality(schedule))>=least(a.until_slot,confirmed)
    THEN RAISE EXCEPTION 'WOD_OCCURRENCE_PRIOR_RANGE_MISMATCH'; END IF;
    SELECT count(*),jsonb_agg(x)->0 INTO count_matches,measurement
    FROM jsonb_array_elements(coalesce(p_outcome->'exercise_actuals','[]')) x
    WHERE x->>'session_exercise_id'=a.archive_id::text;
    IF count_matches>1 OR (count_matches=1 AND measurement->>'exercise_id' IS DISTINCT FROM a.exercise_id)
    THEN RAISE EXCEPTION 'WOD_OCCURRENCE_EXERCISE_CHANGED'; END IF;
    scope:=jsonb_build_object('version','wod-occurrences-v1','station_instance_id',a.station_id,
      'first_slot',a.first_slot,'until_slot',a.until_slot,'observation','confirmed_manual');
    next_position:=next_position+1;
    INSERT INTO public.workout_session_exercises(id,session_id,exercise_id,exercise_name,block_key,position,
      prescription,prescription_json,selection_provenance)
    VALUES(a.archive_id,p_session,a.exercise_id,a.exercise_name,'wod',next_position,
      public.c4_prescription_text(a.prescription),a.prescription||jsonb_build_object('wod_occurrence_scope',scope),a.selection_provenance);
    archive_rows:=archive_rows||jsonb_build_array(jsonb_build_object('session_exercise_id',a.archive_id,
      'exercise_id',a.exercise_id,'user_execution_status','completed',
      'reps_completed',measurement->'session_total_reps','duration_seconds',measurement->'session_total_duration_seconds',
      'distance_meters',measurement->'session_total_distance_meters',
      'performance_actual_json',coalesce(measurement,'{}')||jsonb_build_object('wod_occurrence_scope',scope)));
  END LOOP;

  FOR payload IN SELECT value FROM jsonb_array_elements(p_exercises) LOOP
    SELECT w.exercise_id,w.position,max(oa.until_slot) AS first_slot INTO current_row
    FROM ugerod_private.wod_occurrence_assignments oa JOIN public.workout_session_exercises w ON w.id=oa.station_id
    WHERE w.id::text=payload->>'session_exercise_id' AND w.session_id=p_session GROUP BY w.exercise_id,w.position;
    IF FOUND THEN
      IF payload->>'exercise_id' IS DISTINCT FROM current_row.exercise_id
      THEN RAISE EXCEPTION 'WOD_OCCURRENCE_EXERCISE_CHANGED'; END IF;
      not_reached:=coalesce(array_position(schedule,current_row.position,current_row.first_slot+1)-1,cardinality(schedule))>confirmed;
      IF not_reached THEN
        IF EXISTS(SELECT 1 FROM jsonb_each(payload) metric WHERE metric.key IN
          ('reps_completed','weight_kg','duration_seconds','distance_meters','rpe') AND metric.value<>'null'::jsonb)
          OR coalesce(nullif(payload->'performance_actual_json','null'),'{}')-
            ARRAY['execution_status_origin','execution_detail','protocol_finish_reason']<>'{}'::jsonb
          OR (jsonb_typeof(payload->'actual_attempts')='array' AND payload->'actual_attempts'<>'[]'::jsonb)
        THEN RAISE EXCEPTION 'WOD_OCCURRENCE_METRIC_BEFORE_FIRST_WINDOW'; END IF;
        payload:=(payload-'execution_reason_code')||jsonb_build_object('status','skipped','user_execution_status','not_completed');
      END IF;
      scope:=jsonb_build_object('version','wod-occurrences-v1','station_instance_id',payload->'session_exercise_id',
        'first_slot',current_row.first_slot,'until_slot',greatest(current_row.first_slot,confirmed),
        'observation',CASE WHEN not_reached THEN 'not_reached' ELSE 'current_assignment' END);
      payload:=payload||jsonb_build_object('performance_actual_json',
        coalesce(nullif(payload->'performance_actual_json','null'),'{}')||jsonb_build_object('wod_occurrence_scope',scope));
    END IF;
    changed:=changed||jsonb_build_array(payload);
  END LOOP;
  RETURN changed||archive_rows;
END $$;
REVOKE ALL ON FUNCTION ugerod_private.apply_manual_wod_assignments_v1(uuid,jsonb,jsonb,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;

DO $migration$
DECLARE d text; anchor text;
BEGIN
  d:=pg_get_functiondef('public.composer_wod_future_station_v1(jsonb,jsonb,text)'::regprocedure);
  IF md5(d)<>'31401e4835d84a25745d0fed72f19e99' THEN RAISE EXCEPTION 'Unexpected future station validator'; END IF;
  d:=replace(d,'manual_unvisited','manual_future');
  d:=replace(d,'public.wod_manual_future_station_v1(p_block,rt,p_instance)',
    'public.wod_manual_occurrence_cutover_v1(p_block,rt,p_instance) IS NOT NULL');
  EXECUTE d;

  d:=pg_get_functiondef('public.c4_swap_session_exercise_v3_pre_provenance_roundtrip(uuid,uuid,text,text[],boolean)'::regprocedure);
  IF md5(d)<>'1b4e95109b39ea6e3f1bdd66068209c0' THEN RAISE EXCEPTION 'Unexpected Swap mutation'; END IF;
  anchor:=$sql$      select coalesce(jsonb_build_object('source','user_exercise_coach_state'$sql$;
  IF strpos(d,anchor)=0 THEN RAISE EXCEPTION 'Missing assignment capture before mutation'; END IF;
  d:=replace(d,anchor,$sql$      v_pres:=(v_pres-'wod_occurrence_assignments')||ugerod_private.record_manual_wod_assignment_v1(
        target.id,v_future_block,ws.planning_context_json#>'{composer_player_progress_v1,progress,wodRuntime}');
$sql$||anchor);
  EXECUTE d;

  d:=pg_get_functiondef('ugerod_private.apply_timed_wod_assignments_v1(uuid,jsonb,jsonb)'::regprocedure);
  IF md5(d)<>'fd8d0193a607391aad39e54ed6e8e310' THEN RAISE EXCEPTION 'Unexpected assignment completion'; END IF;
  anchor:=$sql$ n:=jsonb_array_length(b->'exercises');$sql$;
  IF strpos(d,anchor)=0 THEN RAISE EXCEPTION 'Missing scoped completion routing'; END IF;
  d:=replace(d,anchor,$sql$ IF b->>'mechanic' IN ('DECK','SETS_REPS','STRENGTH') THEN
   RETURN ugerod_private.apply_manual_wod_assignments_v1(p_session,b,
     s.planning_context_json#>'{composer_player_progress_v1,progress,wodRuntime}',p_exercises,p_outcome);
 END IF;
$sql$||anchor);
  EXECUTE d;
END $migration$;
