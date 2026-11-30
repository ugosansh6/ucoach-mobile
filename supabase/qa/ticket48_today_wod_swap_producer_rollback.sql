-- #48: real Today producer -> shared checkpoint -> Swap -> Undo -> closure.
-- Execute only in an authorized synthetic QA environment. Uses the same
-- rollback-only fixture provisioning as ticket48_preparation_producers_checkpoint_rollback.sql.
-- The mechanic and stations come from the real generator; do not forge
-- Composer provenance or replace the generated WOD with a test block.
-- By default use a fully equipped synthetic Box profile. Run with
-- qa.today_wod_environment='HOME' to exercise a restricted inventory.
-- qa.today_wod_confirmed='on' tests a previously confirmed FOR_TIME round
-- (qa.today_wod_focus='Conditioning') or CIRCUIT round ('General Fitness').
-- qa.today_wod_select_candidate='on' exercises the direct candidate contract.
-- Complementary Composer coverage: ticket48_deferred_group_occurrences_rollback.sql,
-- ticket48_manual_wod_occurrence_assignments_rollback.sql and the timed WOD recipes.
BEGIN;
SET LOCAL statement_timeout='120s';
DO $qa$
DECLARE
  u uuid:=gen_random_uuid(); first_session uuid:=gen_random_uuid(); first_instance uuid:=gen_random_uuid();
  environment text:=coalesce(nullif(current_setting('qa.today_wod_environment',true),''),'BOX');
  focus text:=coalesce(nullif(current_setting('qa.today_wod_focus',true),''),'Strength');
  confirmed_rounds int:=CASE WHEN current_setting('qa.today_wod_confirmed',true)='on' THEN 1 ELSE 0 END;
  confirm_candidate boolean:=current_setting('qa.today_wod_select_candidate',true)='on';
  elapsed int:=CASE WHEN confirmed_rounds=1 THEN 50 ELSE 1 END;
  equipment text[]:=ARRAY['Tapis','Élastiques']; inventory jsonb; generated jsonb; sid uuid;
  b jsonb; after_b jsonb; params jsonb; mechanic text; source text;
  player jsonb; rt jsonb; progress jsonb; saved jsonb; after_save jsonb; revision int;
  target record; target_id uuid; original_id text; candidate_id text; direction text; selected_direction text;
  candidate jsonb; availability jsonb; bulk jsonb; change jsonb; reverted jsonb;
  other_rows jsonb; other_blocks jsonb; events jsonb; payload jsonb; manifest jsonb; outcome jsonb; final jsonb;
  decisions jsonb:='[]'; prescription jsonb; actuals jsonb:='[]'; original_archive uuid; reps int;
BEGIN
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at)
  VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
    'qa-shared-wod-today-'||u::text||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight) VALUES(u,80) ON CONFLICT DO NOTHING;
  IF environment='BOX' THEN
    SELECT array_agg(name ORDER BY name) INTO equipment FROM public.equipment_catalog_v2;
    UPDATE public.profiles SET weight=80,experience='advanced',subscription_tier='PREMIUM' WHERE id=u;
  ELSIF environment<>'HOME' THEN
    RAISE EXCEPTION 'Unsupported Today fixture environment: %',environment;
  END IF;
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  -- Reuse the previously qualified Today generation fixture, including
  -- same-day generation after a completed first session.
  INSERT INTO public.workout_sessions(id,user_id,status,duration_minutes,readiness,focus,target_region,
    generated_at,generation_local_date,planned_environment_code,progression_intent,generated_workout)
  VALUES(first_session,u,'generated',45,'6','Strength','Core',now(),current_date,environment,'MAINTAIN','{}');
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
  generated:=public.d_generate_adaptive_session_v3(p_user_id=>u,p_focus_override=>focus,
    p_duration_minutes=>90,p_readiness=>'normal',p_target_region_override=>'Full Body',
    p_zone_terms=>'{}'::text[],p_inventory=>inventory,p_available_equipment=>equipment,
    p_candidate_count=>3,p_anchor_date=>current_date,p_environment_code=>environment);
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
  IF confirmed_rounds=1 THEN
    IF mechanic NOT IN ('FOR_TIME','CIRCUIT') THEN
      RAISE EXCEPTION 'A confirmed-round fixture requires a round mechanic, got %',mechanic;
    END IF;
    events:=events||jsonb_build_array(jsonb_build_object('event_type','ROUND_COMPLETED','idempotency_key','qa-today-round-0',
      'payload',jsonb_build_object('occurrence',jsonb_build_object('version','wod-occurrences-v1','ordinal',0,'stations',
        (SELECT jsonb_agg(jsonb_build_object('session_exercise_id',id,'exercise_id',exercise_id) ORDER BY position)
         FROM public.workout_session_exercises WHERE session_id=sid AND block_key='wod')))));
  END IF;
  rt:=jsonb_build_object('version','play-013-wod-player-v3','occurrenceVersion','wod-occurrences-v1',
    'mechanic',mechanic,'parameters',params,'started',true,'paused',true,'finished',false,'elapsedSeconds',elapsed,
    'currentItemIndex',0,'completedRounds',confirmed_rounds,'manualStep',1,'restRemaining',0,'executionEvents',events);
  progress:=jsonb_build_object('version','composer-player-progress-v1','sessionId',sid,'wodRuntime',rt,
    'exercises',(SELECT jsonb_agg(jsonb_build_object('sessionExerciseId',id,'status','pending',
      'userExecutionStatus','pending') ORDER BY id) FROM public.workout_session_exercises WHERE session_id=sid));
  saved:=public.composer_player_progress_save_v1(sid,player->>'contract_key',(player->>'revision')::int,progress);
  IF saved->>'status' IS DISTINCT FROM 'SAVED' THEN RAISE EXCEPTION 'Today checkpoint save failed'; END IF;
  revision:=(saved->>'revision')::int;
  -- Test only a station which the shared occurrence authority and the C4
  -- directional solver both qualify; no fixture-specific forced candidate.
  FOR target IN SELECT id,exercise_id,prescription_json FROM public.workout_session_exercises
    WHERE session_id=sid AND block_key='wod' ORDER BY position
  LOOP
    CONTINUE WHEN confirmed_rounds=1 AND (coalesce(target.prescription_json->>'reps_semantics','total')<>'total'
      OR coalesce(public.jsonb_num(target.prescription_json,'execution_target_reps'),
        public.jsonb_num(target.prescription_json,'reps_min'),0)<=0);
    CONTINUE WHEN NOT public.composer_wod_future_station_v1(b,progress,target.id::text);
    FOREACH direction IN ARRAY ARRAY['equivalent','easier','harder'] LOOP
      candidate:=public.c4_wod_swap_candidate_v3(u,target.id,direction,ARRAY[]::text[],NULL);
      decisions:=decisions||jsonb_build_array(jsonb_build_object('exercise',target.exercise_id,
        'direction',direction,'status',candidate->>'status','reason',candidate->>'reason'));
      IF candidate->>'status'='AVAILABLE' AND candidate->>'future_station_swap'='true' THEN
        target_id:=target.id; original_id:=target.exercise_id; candidate_id:=candidate->>'new_exercise_id';
        selected_direction:=direction; prescription:=target.prescription_json; EXIT;
      END IF;
    END LOOP;
    EXIT WHEN target_id IS NOT NULL;
  END LOOP;
  IF target_id IS NULL THEN
    IF environment<>'HOME' OR decisions='[]'::jsonb THEN
      RAISE EXCEPTION 'No qualified future Today station in generated % / %: %',environment,mechanic,decisions;
    END IF;
    bulk:=public.get_workout_swap_availability(sid)->'items';
    IF bulk IS NULL OR EXISTS (SELECT 1 FROM public.workout_session_exercises w
      WHERE w.session_id=sid AND w.block_key='wod'
        AND (bulk#>>ARRAY[w.id::text,'available'] IS DISTINCT FROM 'false'
          OR public.get_workout_swap_availability_for_exercise_v1(w.id)->'item' IS DISTINCT FROM bulk->(w.id::text)))
    THEN RAISE EXCEPTION 'Today restricted inventory availability disagrees with the engine'; END IF;
    PERFORM set_config('qa.today_wod_swap_report',jsonb_build_object('status','NO_SAFE_CANDIDATE_CONFIRMED',
      'mechanic',mechanic,'producer','TODAY','focus',focus,'environment',environment)::text,true);
    RETURN;
  END IF;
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
  change:=CASE WHEN confirm_candidate THEN public.confirm_workout_swap_candidate_v1(
    sid,target_id,original_id,candidate_id,selected_direction,ARRAY[original_id],false)
    ELSE public.c4_swap_session_exercise_v3(u,target_id,selected_direction,ARRAY[]::text[],false) END;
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
  reverted:=CASE WHEN confirm_candidate THEN public.confirm_workout_swap_candidate_v1(
    sid,target_id,candidate_id,original_id,'equivalent',ARRAY[candidate_id],true)
    ELSE public.c4_swap_session_exercise_v3(u,target_id,'equivalent',ARRAY[]::text[],true) END;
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
  IF confirmed_rounds=1 THEN
    original_archive:=(SELECT (prescription_json#>>'{wod_occurrence_assignments,0,archive_id}')::uuid
      FROM public.workout_session_exercises WHERE id=target_id);
    reps:=coalesce(public.jsonb_num(prescription,'execution_target_reps'),public.jsonb_num(prescription,'reps_min'));
    IF original_archive IS NULL THEN RAISE EXCEPTION 'Today lost the confirmed range'; END IF;
    actuals:=jsonb_build_array(jsonb_build_object('session_exercise_id',original_archive,'exercise_id',original_id,
      'session_total_reps',reps,'capability_reps',reps));
  END IF;
  outcome:=jsonb_strip_nulls(jsonb_build_object('mechanic_key',mechanic,'elapsed_seconds',elapsed,
    'finish_reason','manual_stop','rounds_completed',confirmed_rounds,'last_completed_stage',0,'steps_completed',0,
    'cards_completed',0,'set_stations_completed',0,'items_completed',0,'execution_events',events,
    'exercise_actuals',actuals,'manual_occurrence_scopes',manifest));
  SELECT jsonb_agg(jsonb_build_object('session_exercise_id',id,'exercise_id',exercise_id,
    'user_execution_status','not_completed') ORDER BY position,id) INTO payload
    FROM public.workout_session_exercises WHERE session_id=sid;
  final:=public.complete_workout_session_v2(sid,6,3,NULL,payload,outcome);
  IF final->>'status' IS DISTINCT FROM 'COMPLETED'
    OR public.composer_player_progress_read_v1(sid)->>'closed' IS DISTINCT FROM 'true'
    OR NOT EXISTS(SELECT 1 FROM public.exercise_logs WHERE session_id=sid AND session_exercise_id=target_id
      AND exercise_id=original_id AND reps_completed IS NULL AND NOT capability_eligible)
    OR EXISTS(SELECT 1 FROM public.exercise_logs WHERE session_id=sid AND exercise_id=candidate_id
      AND session_exercise_id IN (target_id,original_archive))
    OR (confirmed_rounds=1 AND NOT EXISTS(SELECT 1 FROM public.exercise_logs WHERE session_id=sid
      AND session_exercise_id=original_archive AND exercise_id=original_id AND reps_completed=reps
      AND actual_json#>>'{wod_occurrence_scope,observation}'='confirmed_manual'))
  THEN RAISE EXCEPTION 'Today closure assigned an unperformed replacement or invented evidence'; END IF;
  IF public.complete_workout_session_v2(sid,6,3,NULL,payload,outcome)->>'status' IS DISTINCT FROM 'ALREADY_COMPLETED'
  THEN RAISE EXCEPTION 'Today closure replay not idempotent'; END IF;
  PERFORM set_config('qa.today_wod_swap_report',jsonb_build_object('status','PASS','mechanic',mechanic,
    'direction',selected_direction,'producer','TODAY','focus',focus,'environment',environment,
    'confirmed_rounds',confirmed_rounds,'original_reps_preserved',reps,
    'checkpoint_revisions',jsonb_build_array(revision,revision+1,revision+2),
    'availability_parity',true,'other_stations_preserved',true,'undo_before_activation',true,'closure_idempotent',true)::text,true);
END $qa$;
SELECT current_setting('qa.today_wod_swap_report')::jsonb report;
ROLLBACK;
