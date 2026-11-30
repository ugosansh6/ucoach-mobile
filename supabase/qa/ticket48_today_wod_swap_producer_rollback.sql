-- #48: real Today producer -> shared checkpoint -> Swap -> Undo -> closure.
-- Execute only in an authorized synthetic QA environment. Uses the same
-- rollback-only fixture provisioning as ticket48_preparation_producers_checkpoint_rollback.sql.
-- The mechanic and stations come from the real generator; do not forge
-- Composer provenance or replace the generated WOD with a test block.
-- Complementary Composer coverage: ticket48_deferred_group_occurrences_rollback.sql,
-- ticket48_manual_wod_occurrence_assignments_rollback.sql and the timed WOD recipes.
BEGIN;
SET LOCAL statement_timeout='120s';
DO $qa$
DECLARE
  u uuid:=gen_random_uuid(); first_session uuid:=gen_random_uuid(); first_instance uuid:=gen_random_uuid();
  equipment text[]:=ARRAY['Tapis','Élastiques']; inventory jsonb; generated jsonb; sid uuid;
  b jsonb; after_b jsonb; params jsonb; mechanic text; source text;
  player jsonb; rt jsonb; progress jsonb; saved jsonb; after_save jsonb; revision int;
  target record; target_id uuid; original_id text; candidate_id text; direction text; selected_direction text;
  candidate jsonb; availability jsonb; bulk jsonb; change jsonb; reverted jsonb;
  other_rows jsonb; other_blocks jsonb; events jsonb; payload jsonb; manifest jsonb; outcome jsonb; final jsonb;
BEGIN
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at)
  VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
    'qa-shared-wod-today-'||u::text||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight) VALUES(u,80) ON CONFLICT DO NOTHING;
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  -- Reuse the previously qualified Today generation fixture, including
  -- same-day generation after a completed first session.
  INSERT INTO public.workout_sessions(id,user_id,status,duration_minutes,readiness,focus,target_region,
    generated_at,generation_local_date,planned_environment_code,progression_intent,generated_workout)
  VALUES(first_session,u,'generated',45,'6','Strength','Core',now(),current_date,'HOME','MAINTAIN','{}');
  INSERT INTO public.workout_session_exercises(id,session_id,exercise_id,exercise_name,block_key,position,
    status,prescription_json,expected_outcome_json,user_execution_status)
  VALUES(first_instance,first_session,'EX087','Hollow Hold','skill',1,'pending',
    '{"duration_seconds":30}','{"duration_seconds":30}','pending');
  PERFORM public.e_mark_session_started(first_session,current_date);
  final:=public.complete_workout_session_v2(first_session,10,3,'Synthetic first session',
    jsonb_build_array(jsonb_build_object('session_exercise_id',first_instance,'exercise_id','EX087',
      'user_execution_status','completed','duration_seconds',30)),NULL);
  IF final->>'status' IS DISTINCT FROM 'COMPLETED' THEN RAISE EXCEPTION 'First completion failed'; END IF;
  inventory:=public.resolve_user_equipment_inventory(u,equipment,'c4-final-default');
  generated:=public.d_generate_adaptive_session_v3(p_user_id=>u,p_focus_override=>'Strength',
    p_duration_minutes=>90,p_readiness=>'normal',p_target_region_override=>'Full Body',
    p_zone_terms=>'{}'::text[],p_inventory=>inventory,p_available_equipment=>equipment,
    p_candidate_count=>3,p_anchor_date=>current_date,p_environment_code=>'HOME');
  IF generated->>'status' IS DISTINCT FROM 'generated' OR generated->>'session_id' IS NULL
    OR generated->>'session_id'=first_session::text
  THEN RAISE EXCEPTION 'Real Today generation failed: %',generated->>'status'; END IF;
  sid:=(generated->>'session_id')::uuid;
  SELECT planning_context_json->>'session_source' INTO source FROM public.workout_sessions WHERE id=sid;
  IF source='W11_COMPOSER_DAY_J' THEN RAISE EXCEPTION 'Not a Today producer'; END IF;
  SELECT value INTO STRICT b FROM public.workout_sessions ws
    CROSS JOIN LATERAL jsonb_array_elements(ws.generated_workout->'blocks')
    WHERE ws.id=sid AND value->>'block_key'='wod';
  mechanic:=b->>'mechanic'; params:=b#>'{mechanic_json,parameters}';
  IF mechanic IS NULL OR jsonb_typeof(params) IS DISTINCT FROM 'object'
    OR jsonb_typeof(b->'exercises') IS DISTINCT FROM 'array'
  THEN RAISE EXCEPTION 'Today WOD has no executable persisted contract'; END IF;
  IF public.e_mark_session_started(sid,current_date)->>'status' IS DISTINCT FROM 'IN_PROGRESS'
  THEN RAISE EXCEPTION 'Today start failed'; END IF;
  PERFORM public.mark_wod_revealed(sid);
  IF public.mark_wod_started(sid)->>'status' IS DISTINCT FROM 'WOD_STARTED'
  THEN RAISE EXCEPTION 'Today WOD start failed'; END IF;
  player:=public.composer_player_progress_read_v1(sid);
  IF player->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Today checkpoint unavailable'; END IF;
  events:=jsonb_build_array(jsonb_build_object('event_type','WOD_STARTED','idempotency_key','qa-today-start',
    'payload',jsonb_build_object('elapsed_seconds',0)));
  rt:=jsonb_build_object('version','play-013-wod-player-v3','occurrenceVersion','wod-occurrences-v1',
    'mechanic',mechanic,'parameters',params,'started',true,'paused',true,'finished',false,'elapsedSeconds',1,
    'currentItemIndex',0,'completedRounds',0,'manualStep',1,'restRemaining',0,'executionEvents',events);
  progress:=jsonb_build_object('version','composer-player-progress-v1','sessionId',sid,'wodRuntime',rt,
    'exercises',(SELECT jsonb_agg(jsonb_build_object('sessionExerciseId',id,'status','pending',
      'userExecutionStatus','pending') ORDER BY id) FROM public.workout_session_exercises WHERE session_id=sid));
  saved:=public.composer_player_progress_save_v1(sid,player->>'contract_key',(player->>'revision')::int,progress);
  IF saved->>'status' IS DISTINCT FROM 'SAVED' THEN RAISE EXCEPTION 'Today checkpoint save failed'; END IF;
  revision:=(saved->>'revision')::int;
  -- Test only a station which the shared occurrence authority and the C4
  -- directional solver both qualify; no fixture-specific forced candidate.
  FOR target IN SELECT id,exercise_id FROM public.workout_session_exercises
    WHERE session_id=sid AND block_key='wod' ORDER BY position
  LOOP
    CONTINUE WHEN NOT public.composer_wod_future_station_v1(b,progress,target.id::text);
    FOREACH direction IN ARRAY ARRAY['equivalent','easier','harder'] LOOP
      candidate:=public.c4_wod_swap_candidate_v3(u,target.id,direction,ARRAY[]::text[],NULL);
      IF candidate->>'status'='AVAILABLE' AND candidate->>'future_station_swap'='true' THEN
        target_id:=target.id; original_id:=target.exercise_id; candidate_id:=candidate->>'new_exercise_id';
        selected_direction:=direction; EXIT;
      END IF;
    END LOOP;
    EXIT WHEN target_id IS NOT NULL;
  END LOOP;
  IF target_id IS NULL THEN RAISE EXCEPTION 'No qualified future Today station in generated %',mechanic; END IF;
  availability:=public.get_workout_swap_availability_for_exercise_v1(target_id)->'item';
  bulk:=public.get_workout_swap_availability(sid)#>ARRAY['items',target_id::text];
  IF availability#>>ARRAY['directions',selected_direction,'candidate_exercise_id'] IS DISTINCT FROM candidate_id
    OR availability#>>ARRAY['directions',selected_direction,'available'] IS DISTINCT FROM 'true'
    OR bulk IS DISTINCT FROM availability
  THEN RAISE EXCEPTION 'Today availability routes disagree'; END IF;
  SELECT jsonb_agg(to_jsonb(w) ORDER BY w.id) INTO other_rows FROM public.workout_session_exercises w
    WHERE w.session_id=sid AND w.id<>target_id;
  SELECT coalesce(jsonb_agg(value ORDER BY ord),'[]') INTO other_blocks
    FROM public.workout_sessions ws CROSS JOIN LATERAL jsonb_array_elements(ws.generated_workout->'blocks')
      WITH ORDINALITY t(value,ord) WHERE ws.id=sid AND value->>'block_key'<>'wod';
  change:=public.c4_swap_session_exercise_v3(u,target_id,selected_direction,ARRAY[]::text[],false);
  after_save:=public.composer_player_progress_read_v1(sid);
  SELECT value INTO STRICT after_b FROM public.workout_sessions ws
    CROSS JOIN LATERAL jsonb_array_elements(ws.generated_workout->'blocks')
    WHERE ws.id=sid AND value->>'block_key'='wod';
  IF change->>'status' IS DISTINCT FROM 'APPLIED' OR change->>'new_exercise_id' IS DISTINCT FROM candidate_id
    OR change->>'full_wod_resimulated' IS DISTINCT FROM 'false'
    OR after_save->>'status' IS DISTINCT FROM 'READY' OR (after_save->>'revision')::int IS DISTINCT FROM revision+1
    OR after_save#>'{progress,wodRuntime}' IS DISTINCT FROM rt
    OR after_b-'exercises' IS DISTINCT FROM b-'exercises'
    OR (SELECT jsonb_agg(to_jsonb(w) ORDER BY w.id) FROM public.workout_session_exercises w
        WHERE w.session_id=sid AND w.id<>target_id) IS DISTINCT FROM other_rows
    OR (SELECT coalesce(jsonb_agg(value ORDER BY ord),'[]') FROM public.workout_sessions ws
        CROSS JOIN LATERAL jsonb_array_elements(ws.generated_workout->'blocks') WITH ORDINALITY t(value,ord)
        WHERE ws.id=sid AND value->>'block_key'<>'wod') IS DISTINCT FROM other_blocks
  THEN RAISE EXCEPTION 'Today Swap changed the protocol, another station or checkpoint'; END IF;
  availability:=public.get_workout_swap_availability_for_exercise_v1(target_id)->'item';
  IF availability->>'can_undo' IS DISTINCT FROM 'true'
    OR availability->>'undo_exercise_id' IS DISTINCT FROM original_id
  THEN RAISE EXCEPTION 'Today Undo unavailable after Swap'; END IF;
  reverted:=public.c4_swap_session_exercise_v3(u,target_id,'equivalent',ARRAY[]::text[],true);
  after_save:=public.composer_player_progress_read_v1(sid);
  IF reverted->>'status' IS DISTINCT FROM 'APPLIED' OR reverted->>'new_exercise_id' IS DISTINCT FROM original_id
    OR after_save->>'status' IS DISTINCT FROM 'READY' OR (after_save->>'revision')::int IS DISTINCT FROM revision+2
    OR after_save#>'{progress,wodRuntime}' IS DISTINCT FROM rt
    OR (SELECT jsonb_agg(to_jsonb(w) ORDER BY w.id) FROM public.workout_session_exercises w
        WHERE w.session_id=sid AND w.id<>target_id) IS DISTINCT FROM other_rows
  THEN RAISE EXCEPTION 'Today Undo lost the checkpoint or another station'; END IF;
  -- Stop before the replacement ever becomes effective. The manifest is
  -- derived from persisted assignment scopes, not from invented measures.
  SELECT jsonb_agg(jsonb_build_object('session_exercise_id',w.id,'archive_ids',
    (SELECT jsonb_agg(s->'archive_id' ORDER BY ord) FROM
      jsonb_array_elements(w.prescription_json->'wod_occurrence_assignments') WITH ORDINALITY t(s,ord)))
    ORDER BY w.position) INTO manifest FROM public.workout_session_exercises w
    WHERE w.session_id=sid AND w.block_key='wod'
      AND jsonb_typeof(w.prescription_json->'wod_occurrence_assignments')='array'
      AND jsonb_array_length(w.prescription_json->'wod_occurrence_assignments')>0;
  outcome:=jsonb_strip_nulls(jsonb_build_object('mechanic_key',mechanic,'elapsed_seconds',1,
    'finish_reason','manual_stop','rounds_completed',0,'last_completed_stage',0,'steps_completed',0,
    'cards_completed',0,'set_stations_completed',0,'items_completed',0,'execution_events',events,
    'exercise_actuals','[]'::jsonb,'manual_occurrence_scopes',manifest));
  SELECT jsonb_agg(jsonb_build_object('session_exercise_id',id,'exercise_id',exercise_id,
    'user_execution_status','not_completed') ORDER BY position,id) INTO payload
    FROM public.workout_session_exercises WHERE session_id=sid;
  final:=public.complete_workout_session_v2(sid,6,3,NULL,payload,outcome);
  IF final->>'status' IS DISTINCT FROM 'COMPLETED'
    OR public.composer_player_progress_read_v1(sid)->>'closed' IS DISTINCT FROM 'true'
    OR NOT EXISTS(SELECT 1 FROM public.exercise_logs WHERE session_id=sid AND session_exercise_id=target_id
      AND exercise_id=original_id AND reps_completed IS NULL AND NOT capability_eligible)
    OR EXISTS(SELECT 1 FROM public.exercise_logs WHERE session_id=sid AND session_exercise_id=target_id
      AND exercise_id=candidate_id)
  THEN RAISE EXCEPTION 'Today closure assigned an unperformed replacement or invented evidence'; END IF;
  IF public.complete_workout_session_v2(sid,6,3,NULL,payload,outcome)->>'status' IS DISTINCT FROM 'ALREADY_COMPLETED'
  THEN RAISE EXCEPTION 'Today closure replay not idempotent'; END IF;
  PERFORM set_config('qa.today_wod_swap_report',jsonb_build_object('status','PASS','mechanic',mechanic,
    'direction',selected_direction,'producer','TODAY','checkpoint_revisions',jsonb_build_array(revision,revision+1,revision+2),
    'availability_parity',true,'other_stations_preserved',true,'undo_before_activation',true,'closure_idempotent',true)::text,true);
END $qa$;
SELECT current_setting('qa.today_wod_swap_report')::jsonb report;
ROLLBACK;
