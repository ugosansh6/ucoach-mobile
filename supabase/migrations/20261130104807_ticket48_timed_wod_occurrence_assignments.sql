-- An assignment covers a range of ordinal schedule slots for one stable station.
-- Closed assignments are written under the same lock and transaction as Swap.
CREATE TABLE ugerod_private.wod_occurrence_assignments (
  station_id uuid NOT NULL REFERENCES public.workout_session_exercises(id) ON DELETE CASCADE,
  first_slot integer NOT NULL CHECK (first_slot >= 0),
  until_slot integer NOT NULL CHECK (until_slot > first_slot),
  archive_id uuid NOT NULL DEFAULT gen_random_uuid() UNIQUE,
  exercise_id text NOT NULL,
  exercise_name text NOT NULL,
  prescription jsonb NOT NULL CHECK (jsonb_typeof(prescription) = 'object'),
  selection_provenance text NOT NULL,
  PRIMARY KEY (station_id, until_slot)
);
ALTER TABLE ugerod_private.wod_occurrence_assignments ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON ugerod_private.wod_occurrence_assignments FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.wod_timed_occurrence_grid_v1(p_mechanic text, p_params jsonb, p_count integer)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SET search_path TO 'public' AS $$
DECLARE seconds numeric; cycles numeric; work numeric; rest numeric; odd numeric; even numeric; slot_order jsonb;
BEGIN
 IF p_count IS NULL OR p_count NOT BETWEEN 1 AND 32767 THEN RETURN NULL; END IF;
 IF p_mechanic='HIIT' THEN
   work:=public.jsonb_num(p_params,'work_seconds');
   rest:=public.jsonb_num(p_params,'rest_seconds');
   IF work IS NULL OR work<=0 OR trunc(work)<>work OR rest IS NULL OR rest<0 OR trunc(rest)<>rest
       OR public.jsonb_num(p_params,'exercise_count') IS DISTINCT FROM p_count::numeric THEN RETURN NULL; END IF;
   seconds:=work+rest;
   cycles:=public.jsonb_num(p_params,'rounds');
 ELSIF p_mechanic IN ('EMOM','ODD_EVEN') THEN
   seconds:=public.jsonb_num(p_params,'station_seconds');
   cycles:=public.jsonb_num(p_params,'cycles');
 ELSE RETURN NULL;
 END IF;
 IF seconds IS NULL OR seconds<=0 OR trunc(seconds)<>seconds OR cycles IS NULL OR cycles<=0
    OR trunc(cycles)<>cycles OR cycles*p_count>2147483647 THEN RETURN NULL; END IF;
 IF p_mechanic='ODD_EVEN' THEN
   odd:=public.jsonb_num(p_params,'odd_position');
   even:=public.jsonb_num(p_params,'even_position');
   IF p_count<>2 OR odd IS NULL OR even IS NULL OR odd NOT IN (1,2) OR even NOT IN (1,2) OR odd=even THEN RETURN NULL; END IF;
   slot_order:=jsonb_build_array(odd-1,even-1);
 ELSE
   SELECT jsonb_agg(i ORDER BY i) INTO slot_order FROM generate_series(0,p_count-1) i;
 END IF;
 RETURN jsonb_build_object('seconds',seconds,'slots',cycles*p_count,'order',slot_order);
END $$;

CREATE FUNCTION public.wod_timed_occurrence_cutover_v1(p_block jsonb,p_runtime jsonb,p_instance text)
RETURNS integer LANGUAGE plpgsql IMMUTABLE SET search_path TO 'public' AS $$
DECLARE n integer; pos integer; matches integer; phase integer; current_slot integer; slot_limit integer;
  seconds numeric; elapsed numeric; cutover bigint; grid jsonb;
BEGIN
 IF p_runtime->>'occurrenceVersion' IS DISTINCT FROM 'wod-occurrences-v1'
   OR jsonb_typeof(p_block->'exercises') IS DISTINCT FROM 'array'
   OR p_runtime->'parameters' IS DISTINCT FROM p_block#>'{mechanic_json,parameters}' THEN RETURN NULL; END IF;
 n:=jsonb_array_length(p_block->'exercises');
 grid:=public.wod_timed_occurrence_grid_v1(p_block->>'mechanic',p_runtime->'parameters',n);
 IF grid IS NULL THEN RETURN NULL; END IF;
 SELECT min(ord)::int-1,count(*) INTO pos,matches FROM jsonb_array_elements(p_block->'exercises') WITH ORDINALITY e(v,ord)
 WHERE e.v->>'session_exercise_id'=p_instance;
 IF matches<>1 THEN RETURN NULL; END IF;
 SELECT ord::int-1 INTO phase FROM jsonb_array_elements_text(grid->'order') WITH ORDINALITY g(v,ord) WHERE g.v=pos::text;
 seconds:=(grid->>'seconds')::numeric;
 slot_limit:=(grid->>'slots')::int;
 elapsed:=public.jsonb_num(p_runtime,'elapsedSeconds');
 IF elapsed IS NULL OR elapsed<0 OR elapsed>=slot_limit*seconds THEN RETURN NULL; END IF;
 current_slot:=floor(elapsed/seconds)::int;
 IF phase IS NULL OR phase=mod(current_slot,n) THEN RETURN NULL; END IF;
 cutover:=current_slot::bigint+mod(phase-mod(current_slot,n)+n,n);
 RETURN CASE WHEN cutover<slot_limit THEN cutover::int END;
END $$;

CREATE FUNCTION ugerod_private.record_timed_wod_assignment_v1(p_station uuid,p_block jsonb,p_runtime jsonb)
RETURNS void LANGUAGE plpgsql SET search_path TO 'public', 'ugerod_private', 'pg_temp' AS $$
DECLARE cutover integer; previous integer; row public.workout_session_exercises%rowtype; grid jsonb; n integer; phase integer;
BEGIN
 cutover:=public.wod_timed_occurrence_cutover_v1(p_block,p_runtime,p_station::text);
 IF cutover IS NULL THEN RETURN; END IF;
 SELECT * INTO STRICT row FROM public.workout_session_exercises WHERE id=p_station;
 SELECT coalesce(max(until_slot),0) INTO previous FROM ugerod_private.wod_occurrence_assignments WHERE station_id=p_station;
 IF cutover<previous THEN RAISE EXCEPTION 'WOD_OCCURRENCE_CHECKPOINT_MOVED_BACK'; END IF;
 n:=jsonb_array_length(p_block->'exercises');
 grid:=public.wod_timed_occurrence_grid_v1(p_block->>'mechanic',p_runtime->'parameters',n);
 SELECT ord::int-1 INTO STRICT phase FROM jsonb_array_elements_text(grid->'order') WITH ORDINALITY g(v,ord)
   WHERE g.v=(row.position-1)::text;
 -- A replacement/Undo before the same window adds no historical assignment.
 IF previous+mod(phase-mod(previous,n)+n,n)>=cutover THEN RETURN; END IF;
 INSERT INTO ugerod_private.wod_occurrence_assignments(station_id,first_slot,until_slot,exercise_id,exercise_name,prescription,selection_provenance)
 VALUES(p_station,previous,cutover,row.exercise_id,row.exercise_name,row.prescription_json,row.selection_provenance);
END $$;
REVOKE ALL ON FUNCTION ugerod_private.record_timed_wod_assignment_v1(uuid,jsonb,jsonb) FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION ugerod_private.apply_timed_wod_assignments_v1(p_session uuid,p_exercises jsonb,p_outcome jsonb)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO 'public', 'ugerod_private', 'pg_temp' AS $$
DECLARE s record; b jsonb; grid jsonb; n integer; elapsed numeric; reached integer; next_position integer;
  assignment record; phase integer; latest_start integer; first_visit integer; v jsonb; changed jsonb:='[]'; archive_rows jsonb:='[]';
  metadata jsonb; metrics text[]:=ARRAY['reps_completed','weight_kg','duration_seconds','distance_meters','rpe'];
BEGIN
 SELECT status, user_id, generated_workout, planning_context_json INTO STRICT s
 FROM public.workout_sessions WHERE id=p_session FOR UPDATE;
 IF auth.uid() IS NOT NULL AND auth.uid() IS DISTINCT FROM s.user_id THEN RAISE EXCEPTION 'Forbidden user' USING errcode='42501'; END IF;
 IF s.status NOT IN ('generated','in_progress') THEN RETURN p_exercises; END IF;
 IF NOT EXISTS(SELECT 1 FROM ugerod_private.wod_occurrence_assignments a
   JOIN public.workout_session_exercises w ON w.id=a.station_id WHERE w.session_id=p_session) THEN RETURN p_exercises; END IF;
 SELECT value INTO STRICT b FROM jsonb_array_elements(s.generated_workout->'blocks') WHERE value->>'block_key'='wod';
 n:=jsonb_array_length(b->'exercises');
 grid:=public.wod_timed_occurrence_grid_v1(b->>'mechanic',b#>'{mechanic_json,parameters}',n);
 elapsed:=public.jsonb_num(p_outcome,'elapsed_seconds');
 IF grid IS NULL OR p_outcome->>'mechanic_key' IS DISTINCT FROM b->>'mechanic' OR elapsed IS NULL OR elapsed<0
   OR elapsed<coalesce(public.jsonb_num(s.planning_context_json#>'{composer_player_progress_v1,progress,wodRuntime}','elapsedSeconds'),0)
 THEN RAISE EXCEPTION 'WOD_OCCURRENCE_COMPLETION_CLOCK_REQUIRED'; END IF;
 reached:=least((grid->>'slots')::numeric,ceil(elapsed/(grid->>'seconds')::numeric))::int;
 SELECT coalesce(max(position),0) INTO next_position FROM public.workout_session_exercises WHERE session_id=p_session AND block_key='wod';
 FOR assignment IN SELECT old.*,w.position FROM ugerod_private.wod_occurrence_assignments old
   JOIN public.workout_session_exercises w ON w.id=old.station_id WHERE w.session_id=p_session ORDER BY w.position,old.until_slot LOOP
   SELECT ord::int-1 INTO STRICT phase FROM jsonb_array_elements_text(grid->'order') WITH ORDINALITY g(v,ord)
     WHERE g.v=(assignment.position-1)::text;
   first_visit:=assignment.first_slot+mod(phase-mod(assignment.first_slot,n)+n,n);
   IF first_visit>=least(assignment.until_slot,reached) THEN RAISE EXCEPTION 'WOD_OCCURRENCE_PRIOR_RANGE_MISMATCH'; END IF;
   metadata:=jsonb_build_object('version','wod-occurrences-v1','station_instance_id',assignment.station_id,
     'first_slot',assignment.first_slot,'until_slot',assignment.until_slot,'observation','timed_window_only');
   next_position:=next_position+1;
   INSERT INTO public.workout_session_exercises(id,session_id,exercise_id,exercise_name,block_key,position,prescription,prescription_json,selection_provenance)
   VALUES(assignment.archive_id,p_session,assignment.exercise_id,assignment.exercise_name,'wod',next_position,public.c4_prescription_text(assignment.prescription),
     assignment.prescription||jsonb_build_object('wod_occurrence_scope',metadata),assignment.selection_provenance);
   -- This is historical timing context. It must not become a capacity observation.
   archive_rows:=archive_rows||jsonb_build_array(jsonb_build_object('session_exercise_id',assignment.archive_id,
     'user_execution_status','adapted','performance_actual_json',jsonb_build_object('wod_occurrence_scope',metadata,'execution_status_origin','PROTOCOL_RESULT','execution_detail','TIMED_WINDOW_ONLY')));
 END LOOP;
 FOR v IN SELECT value FROM jsonb_array_elements(p_exercises) LOOP
   SELECT max(a.until_slot) INTO latest_start FROM ugerod_private.wod_occurrence_assignments a
     JOIN public.workout_session_exercises w ON w.id=a.station_id
     WHERE a.station_id::text=v->>'session_exercise_id' AND w.session_id=p_session;
   IF latest_start IS NOT NULL THEN
     SELECT ord::int-1 INTO STRICT phase
     FROM jsonb_array_elements_text(grid->'order') WITH ORDINALITY g(value,ord)
     JOIN public.workout_session_exercises w ON g.value=(w.position-1)::text
     WHERE w.id::text=v->>'session_exercise_id' AND w.session_id=p_session;
     first_visit:=latest_start+mod(phase-mod(latest_start,n)+n,n);
     IF first_visit>=reached THEN
       IF EXISTS(SELECT 1 FROM jsonb_each(v) x WHERE x.key=ANY(metrics) AND x.value<>'null'::jsonb)
       THEN RAISE EXCEPTION 'WOD_OCCURRENCE_METRIC_BEFORE_FIRST_WINDOW'; END IF;
       v:=(v-'execution_reason_code')||jsonb_build_object('user_execution_status','not_completed','status','skipped');
     END IF;
     v:=jsonb_set(v,'{performance_actual_json}',coalesce(nullif(v->'performance_actual_json','null'),'{}'::jsonb)||
       jsonb_build_object('wod_occurrence_scope',jsonb_build_object('version','wod-occurrences-v1',
       'station_instance_id',v->'session_exercise_id','first_slot',latest_start,'until_slot',greatest(latest_start,reached),
       'observation',case when first_visit>=reached then 'not_reached' else 'current_assignment' end)),true);
   END IF;
   changed:=changed||jsonb_build_array(v);
 END LOOP;
 RETURN changed||archive_rows;
END $$;
REVOKE ALL ON FUNCTION ugerod_private.apply_timed_wod_assignments_v1(uuid,jsonb,jsonb) FROM PUBLIC, anon, authenticated, service_role;

DO $candidate$
DECLARE d text; a text;
BEGIN
 d:=pg_get_functiondef('public.composer_wod_future_station_v1(jsonb,jsonb,text)'::regprocedure);
 IF md5(d)<>'a5af2f9ecca3fc2c02873cae0f013f81' THEN RAISE EXCEPTION 'Unexpected future station definition'; END IF;
 d:=replace(d,'events jsonb;','events jsonb; occurrence_cutover integer;');
 a:=$p$ IF p_block->>'block_key' IS DISTINCT FROM 'wod'$p$;
 d:=replace(d,a,$p$ occurrence_cutover:=public.wod_timed_occurrence_cutover_v1(p_block,rt,p_instance);
$p$||a);
 d:=replace(d,$p$OR coalesce(p_block->>'mechanic','') NOT IN ('CHIPPER','REP_TARGET','EMOM')$p$,
   $p$OR (occurrence_cutover IS NULL AND coalesce(p_block->>'mechanic','') NOT IN ('CHIPPER','REP_TARGET','EMOM'))$p$);
 d:=replace(d,$p$ IF rt->>'mechanic'='EMOM' THEN$p$,$p$ IF occurrence_cutover IS NOT NULL THEN
   idx:=-1;
 ELSIF rt->>'mechanic'='EMOM' THEN$p$);
 d:=replace(d,$p$case when rt->>'mechanic'='EMOM' then -1 else idx-1 end$p$,
   $p$case when occurrence_cutover IS NOT NULL OR rt->>'mechanic'='EMOM' then -1 else idx-1 end$p$);
 d:=replace(d,$p$e->>'event_type'='WOD_STARTED')$p$,$p$(e->>'event_type'='WOD_STARTED' OR (occurrence_cutover IS NOT NULL AND e->>'event_type'='WOD_PLAYER_START')))$p$);
 d:=replace(d,$p$e->>'event_type'='WOD_FINISHED')$p$,$p$e->>'event_type' IN ('WOD_FINISHED','WOD_PLAYER_COMPLETE'))$p$);
 EXECUTE d;

 d:=pg_get_functiondef('public.c4_swap_session_exercise_v3_pre_provenance_roundtrip(uuid,uuid,text,text[],boolean)'::regprocedure);
 IF md5(d)<>'d7ede4d97f318b5101b32307656443c3' THEN RAISE EXCEPTION 'Unexpected Swap mutation definition'; END IF;
 a:=$p$      update public.workout_session_exercises set exercise_id=v_future_ex->>'exercise_id'$p$;
 IF strpos(d,a)=0 THEN RAISE EXCEPTION 'Occurrence assignment mutation anchor'; END IF;
 d:=replace(d,a,$p$      perform ugerod_private.record_timed_wod_assignment_v1(target.id,v_future_block,
        ws.planning_context_json#>'{composer_player_progress_v1,progress,wodRuntime}');
$p$||a);
 EXECUTE d;

 d:=pg_get_functiondef('public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure);
 IF md5(d)<>'e44db60b1732a50cff17b43f0ba86cd4' THEN RAISE EXCEPTION 'Unexpected WOD swap candidate definition'; END IF;
 a:=$p$        or (v_final->>'mechanic'='REP_TARGET'$p$;
 IF strpos(d,a)=0 THEN RAISE EXCEPTION 'Occurrence schedule guard anchor'; END IF;
 d:=replace(d,a,$p$        or (v_final->>'mechanic'='HIIT' and (
          v_final#>'{c4_final,mechanic_json,parameters,work_seconds}' is distinct from v_block#>'{mechanic_json,parameters,work_seconds}'
          or v_final#>'{c4_final,mechanic_json,parameters,rest_seconds}' is distinct from v_block#>'{mechanic_json,parameters,rest_seconds}'))
        or (v_final->>'mechanic' in ('ODD_EVEN','HIIT') and
          public.wod_timed_occurrence_grid_v1(v_final->>'mechanic',v_final#>'{c4_final,mechanic_json,parameters}',jsonb_array_length(v_final->'exercises'))
          is distinct from public.wod_timed_occurrence_grid_v1(v_block->>'mechanic',v_block#>'{mechanic_json,parameters}',jsonb_array_length(v_block->'exercises')))
$p$||a);
 EXECUTE d;

 d:=pg_get_functiondef('public.complete_workout_session_v3(uuid,integer,integer,text,jsonb,jsonb,text,text,text[],text)'::regprocedure);
 IF md5(d)<>'c5cc143fdf3dff77f691d785db353664' THEN RAISE EXCEPTION 'Unexpected completion definition'; END IF;
 a:=$p$  v_working:=public.gym_enrich_completion_payload_v1(p_session_id,p_exercises);$p$;
 IF strpos(d,a)=0 THEN RAISE EXCEPTION 'Occurrence completion anchor'; END IF;
 d:=replace(d,a,$p$  p_exercises:=ugerod_private.apply_timed_wod_assignments_v1(p_session_id,p_exercises,p_protocol_outcome);
$p$||a);
 EXECUTE d;

 -- All completion entry points share this locked validator. Old V2 clients
 -- remain compatible through V3. Direct V1 must never bypass materialization.
 d:=pg_get_functiondef('public.complete_workout_session_v1_pre_block_filter(uuid,integer,integer,text,jsonb,jsonb)'::regprocedure);
 IF md5(d)<>'d3ad2a3e38b6909958df20924bad0a56' THEN RAISE EXCEPTION 'Unexpected locked completion validator'; END IF;
 a:=$p$  select count(*) into v_total_instances$p$;
 IF strpos(d,a)=0 THEN RAISE EXCEPTION 'Occurrence closure guard anchor'; END IF;
 d:=replace(d,a,$p$  if v_session.status in ('generated','in_progress') and exists(
    select 1 from ugerod_private.wod_occurrence_assignments oa
    join public.workout_session_exercises w on w.id=oa.station_id
    where w.session_id=p_session_id and not exists(
      select 1 from public.workout_session_exercises archived where archived.id=oa.archive_id and archived.session_id=p_session_id)
  ) then raise exception 'WOD_OCCURRENCE_COMPLETION_REQUIRES_V2'; end if;

$p$||a);
 EXECUTE d;
END $candidate$;
