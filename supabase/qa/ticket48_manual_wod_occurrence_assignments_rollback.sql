-- Real compilation, scoped Swap/Undo and canonical completion. No fixture writes survive.
BEGIN;
DO $qa$
DECLARE
  circuit boolean:=coalesce(current_setting('qa.manual_circuit',true),'')='on';
  enabled boolean:=CASE WHEN circuit THEN to_regprocedure('public.wod_manual_next_slot_v1(integer[],integer,integer)') IS NOT NULL
    ELSE to_regprocedure('public.wod_manual_occurrence_cutover_v1(jsonb,jsonb,text)') IS NOT NULL END;
  late boolean:=coalesce(current_setting('qa.manual_late_undo',true),'')='on';
  mechanic text; u uuid; item uuid; draft jsonb; compiled jsonb; sid uuid; equipment text[];
  block jsonb; params jsonb; schedule int[]; target record; position_after int; later_position int; boundary int;
  player jsonb; runtime jsonb; progress jsonb; events jsonb; candidate jsonb; direction text; swapped jsonb;
  scopes jsonb; manifest jsonb; payload jsonb; outcome jsonb; actuals jsonb; old_scope jsonb; other_before jsonb;
  final jsonb; n int; elapsed int; covered boolean:=false; report jsonb:='[]'; undo_scopes jsonb;
BEGIN
  SELECT array_agg(name) INTO equipment FROM public.equipment_catalog_v2;
  FOREACH mechanic IN ARRAY (CASE WHEN circuit THEN ARRAY['CIRCUIT']
    ELSE ARRAY['SETS_REPS','DECK','DECK','DECK','DECK','DECK','DECK'] END) LOOP
    IF mechanic='DECK' AND covered THEN CONTINUE; END IF;
    u:=gen_random_uuid();
    PERFORM set_config('request.jwt.claim.sub','',true);
    INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at)
    VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
      'qa-manual-assign-'||u||'@example.invalid',now(),now());
    INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM')
      ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
    PERFORM set_config('request.jwt.claim.sub',u::text,true);
    draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'wod_engine_version','C4_COMPOSER_V2',
      'mechanic',jsonb_build_object('key',mechanic),'duration_minutes',45,'environment_code','BOX','progression_intent','MAINTAIN',
      'intent',jsonb_build_object('key','CONDITIONING','focus','Conditioning'),
      'architecture',jsonb_build_object('key','qa-manual-occurrence','blocks',jsonb_build_array(
        jsonb_build_object('type','WOD','minutes',CASE WHEN late AND mechanic='SETS_REPS' THEN 18 ELSE 12 END,
          'exercises',CASE WHEN mechanic='DECK'
          THEN '[{"id":"EX006"},{"id":"EX033"},{"id":"EX153"},{"id":"EX104"}]'::jsonb
          ELSE '[{"id":"EX006"},{"id":"EX033"},{"id":"EX153"}]'::jsonb END))));
    INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,
      planned_focus,planned_progression_intent,planning_context_json)
    VALUES(u,0,current_date,'available',45,'Conditioning','MAINTAIN','{"w11":{}}') RETURNING id INTO item;
    PERFORM public.week_save_composer_draft_v1(u,item,draft);
    compiled:=public.week_compile_composer_day_j_v1(u,item,current_date,6,ARRAY['Aucune'],equipment,'BOX');
    IF compiled->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Compile failed for %',mechanic; END IF;
    sid:=(compiled->>'session_id')::uuid;
    SELECT generated_workout#>'{blocks,0}' INTO STRICT block FROM public.workout_sessions WHERE id=sid;
    SELECT id,position,exercise_id INTO STRICT target FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id='EX153';
    params:=block#>'{mechanic_json,parameters}';
    IF mechanic='DECK' THEN
      SELECT array_agg((value->>'suit_index')::int ORDER BY ord) INTO schedule
      FROM jsonb_array_elements(params->'deck_order') WITH ORDINALITY c(value,ord);
    ELSIF circuit THEN
      schedule:=array_fill(0,ARRAY[(params->>'rounds')::int]);
      IF coalesce((params->>'rest_between_rounds_seconds')::int,0)<=0 OR cardinality(schedule)<3
      THEN RAISE EXCEPTION 'Fixture requires a real recovery and at least three rounds: %',params; END IF;
    ELSE
      SELECT array_agg(mod(i,3)+1 ORDER BY i) INTO schedule FROM generate_series(0,(params->>'sets')::int*3-1) i;
    END IF;
    IF circuit THEN
      position_after:=2;
      later_position:=3;
      boundary:=1;
    ELSE
      SELECT min(i) INTO position_after FROM generate_subscripts(schedule,1) i
        WHERE i>array_position(schedule,target.position) AND schedule[i]<>target.position
        AND array_position(schedule,target.position,i+1) IS NOT NULL;
      boundary:=array_position(schedule,target.position,position_after+1)-1;
    END IF;
    IF position_after IS NULL AND mechanic='DECK' THEN CONTINUE; END IF;
    IF position_after IS NULL THEN RAISE EXCEPTION 'No valid synthetic cursor for %',mechanic; END IF;
    IF late AND NOT circuit THEN
      SELECT min(i) INTO later_position FROM generate_subscripts(schedule,1) i
        WHERE i>boundary+1 AND schedule[i]<>target.position AND array_position(schedule,target.position,i+1) IS NOT NULL;
      IF later_position IS NULL AND mechanic='DECK' THEN CONTINUE; END IF;
      IF later_position IS NULL THEN RAISE EXCEPTION 'No valid synthetic late-Undo cursor'; END IF;
    END IF;

    PERFORM public.e_mark_session_started(sid,current_date);
    PERFORM public.mark_wod_revealed(sid);
    IF public.mark_wod_started(sid)->>'status' IS DISTINCT FROM 'WOD_STARTED' THEN RAISE EXCEPTION 'WOD start failed'; END IF;
    runtime:=jsonb_build_object('version','play-013-wod-player-v3','occurrenceVersion','wod-occurrences-v1',
      'mechanic',mechanic,'started',true,'paused',true,'finished',false,'elapsedSeconds',59,'parameters',params,
      'currentItemIndex',case when mechanic='DECK' then position_after-1 else 0 end,
      'manualStep',case when mechanic='DECK' or circuit then 1 else position_after end,
      'completedRounds',case when circuit then position_after-1 else 0 end,
      'restRemaining',case when circuit then (params->>'rest_between_rounds_seconds')::int else 0 end);
    SELECT '[{"event_type":"WOD_STARTED"}]'::jsonb||jsonb_agg(jsonb_build_object(
      'event_type',case when circuit then 'ROUND_COMPLETED' when mechanic='DECK' then 'CARD_COMPLETED' else 'SET_COMPLETED' end,
      'idempotency_key','qa-occurrence-'||(i-1),'payload',jsonb_build_object('occurrence',
        jsonb_build_object('version','wod-occurrences-v1','ordinal',i-1,'stations',stations))) ORDER BY i)
    INTO events FROM generate_series(1,position_after-1) i
    CROSS JOIN LATERAL (SELECT jsonb_agg(jsonb_build_object('exercise_id',w.exercise_id,'session_exercise_id',w.id) ORDER BY w.position) stations
      FROM public.workout_session_exercises w WHERE w.session_id=sid AND schedule[i] IN (0,w.position)) stable;
    runtime:=runtime||jsonb_build_object('executionEvents',events);
    player:=public.composer_player_progress_read_v1(sid);
    progress:=jsonb_build_object('version','composer-player-progress-v1','sessionId',sid,'wodRuntime',runtime,
      'exercises',(SELECT jsonb_agg(jsonb_build_object('sessionExerciseId',id,'status','pending','userExecutionStatus','pending'))
        FROM public.workout_session_exercises WHERE session_id=sid));
    IF public.composer_player_progress_save_v1(sid,player->>'contract_key',(player->>'revision')::int,progress)->>'status' IS DISTINCT FROM 'SAVED'
    THEN RAISE EXCEPTION 'Checkpoint failed'; END IF;
    IF public.composer_wod_future_station_v1(block,progress,target.id::text) IS DISTINCT FROM enabled
    THEN RAISE EXCEPTION 'Unexpected decision for %',mechanic; END IF;
    IF circuit AND to_regprocedure('public.wod_manual_schedule_limit_v1(integer[])') IS NOT NULL AND
      public.wod_manual_occurrence_cutover_v1(block,jsonb_set(runtime,'{restRemaining}','0'),target.id::text)
      IS DISTINCT FROM position_after THEN RAISE EXCEPTION 'An active circuit round was not retained'; END IF;
    FOREACH direction IN ARRAY ARRAY['equivalent','easier','harder'] LOOP
      candidate:=public.c4_wod_swap_candidate_v3(u,target.id,direction,ARRAY[]::text[],NULL);
      EXIT WHEN candidate->>'status'='AVAILABLE';
    END LOOP;
    IF NOT enabled THEN
      IF candidate->>'reason' IS DISTINCT FROM 'WOD_SWAP_REALIZED_BLOCK_PROTECTED' THEN RAISE EXCEPTION 'Expected baseline refusal'; END IF;
      report:=report||jsonb_build_array(jsonb_build_object('mechanic',mechanic,'status','BASELINE_PROTECTED'));
      IF mechanic='DECK' OR circuit THEN covered:=true; END IF;
      CONTINUE;
    END IF;
    IF candidate->>'status' IS DISTINCT FROM 'AVAILABLE' AND mechanic='DECK' THEN CONTINUE; END IF;
    IF candidate->>'status' IS DISTINCT FROM 'AVAILABLE' THEN RAISE EXCEPTION 'Missing candidate for %',mechanic; END IF;
    SELECT jsonb_agg(to_jsonb(w) ORDER BY position) INTO other_before FROM public.workout_session_exercises w
      WHERE w.session_id=sid AND id<>target.id;
    swapped:=public.c4_swap_session_exercise_v3(u,target.id,direction,ARRAY[]::text[],false);
    SELECT prescription_json->'wod_occurrence_assignments' INTO scopes FROM public.workout_session_exercises WHERE id=target.id;
    old_scope:=scopes->0;
    IF swapped->>'status' IS DISTINCT FROM 'APPLIED' OR jsonb_array_length(scopes) IS DISTINCT FROM 1
      OR old_scope->>'exercise_id' IS DISTINCT FROM target.exercise_id OR (old_scope->>'until_slot')::int<>boundary
      OR public.composer_player_progress_read_v1(sid)#>'{progress,wodRuntime}' IS DISTINCT FROM runtime
      OR (SELECT jsonb_agg(to_jsonb(w) ORDER BY position) FROM public.workout_session_exercises w
        WHERE w.session_id=sid AND id<>target.id) IS DISTINCT FROM other_before
      OR (SELECT generated_workout#>'{blocks,0,mechanic_json,parameters}' FROM public.workout_sessions WHERE id=sid)
        IS DISTINCT FROM params
    THEN RAISE EXCEPTION 'Swap lost the live contract or previous range for %',mechanic; END IF;
    elapsed:=59;
    IF late THEN
      -- Confirm the substitute's first real visit before Undo.
      SELECT events||jsonb_agg(jsonb_build_object(
        'event_type',case when circuit then 'ROUND_COMPLETED' when mechanic='DECK' then 'CARD_COMPLETED' else 'SET_COMPLETED' end,
        'idempotency_key','qa-occurrence-'||(i-1),'payload',jsonb_build_object('occurrence',
          jsonb_build_object('version','wod-occurrences-v1','ordinal',i-1,'stations',stations))) ORDER BY i)
      INTO events FROM generate_series(position_after,later_position-1) i
      CROSS JOIN LATERAL (SELECT jsonb_agg(jsonb_build_object('exercise_id',w.exercise_id,'session_exercise_id',w.id) ORDER BY w.position) stations
        FROM public.workout_session_exercises w WHERE w.session_id=sid AND schedule[i] IN (0,w.position)) stable;
      position_after:=later_position;
      elapsed:=111;
      runtime:=runtime||jsonb_build_object('elapsedSeconds',elapsed,'executionEvents',events,
        'currentItemIndex',case when mechanic='DECK' then position_after-1 else 0 end,
        'manualStep',case when mechanic='DECK' or circuit then 1 else position_after end,
        'completedRounds',case when circuit then position_after-1 else 0 end);
      player:=public.composer_player_progress_read_v1(sid);
      progress:=jsonb_set(player->'progress','{wodRuntime}',runtime);
      IF public.composer_player_progress_save_v1(sid,player->>'contract_key',(player->>'revision')::int,progress)->>'status'
        IS DISTINCT FROM 'SAVED' THEN RAISE EXCEPTION 'Late-Undo checkpoint failed'; END IF;
    END IF;
    IF public.c4_swap_session_exercise_v3(u,target.id,direction,ARRAY[]::text[],true)->>'status' IS DISTINCT FROM 'APPLIED'
    THEN RAISE EXCEPTION 'Undo failed for % late %',mechanic,late; END IF;
    SELECT prescription_json->'wod_occurrence_assignments' INTO undo_scopes
    FROM public.workout_session_exercises WHERE id=target.id;
    IF undo_scopes->0 IS DISTINCT FROM old_scope OR jsonb_array_length(undo_scopes) IS DISTINCT FROM (CASE WHEN late THEN 2 ELSE 1 END)
      OR (late AND undo_scopes#>>'{1,exercise_id}' IS DISTINCT FROM swapped->>'new_exercise_id')
    THEN RAISE EXCEPTION 'Undo lost or duplicated a confirmed range for %',mechanic; END IF;

    -- Finish before the next visit. EX153 is current again after Undo, but the
    -- earlier reps must remain associated with the closed assignment alone.
    n:=position_after-1;
    SELECT jsonb_build_array(jsonb_build_object('session_exercise_id',target.id,'archive_ids',jsonb_agg(value->'archive_id' ORDER BY ord)))
    INTO manifest FROM jsonb_array_elements(undo_scopes) WITH ORDINALITY q(value,ord);
    actuals:=jsonb_build_array(jsonb_build_object('session_exercise_id',old_scope->'archive_id',
      'exercise_id',target.exercise_id,'session_total_reps',8,'capability_reps',8));
    IF late THEN actuals:=actuals||jsonb_build_array(jsonb_build_object('session_exercise_id',undo_scopes#>'{1,archive_id}',
      'exercise_id',undo_scopes#>>'{1,exercise_id}','session_total_reps',5,'capability_reps',5)); END IF;
    outcome:=jsonb_build_object('mechanic_key',mechanic,'elapsed_seconds',elapsed,'finish_reason','manual_stop',
      'execution_events',events,'manual_occurrence_scopes',manifest,'exercise_actuals',actuals,
      case when circuit then 'rounds_completed' when mechanic='DECK' then 'cards_completed' else 'set_stations_completed' end,n);
    SELECT jsonb_agg(jsonb_build_object('session_exercise_id',id,'exercise_id',exercise_id,'user_execution_status','not_completed'))
    INTO payload FROM public.workout_session_exercises WHERE session_id=sid;
    BEGIN
      PERFORM public.complete_workout_session_v2(sid,6,3,NULL,payload,outcome-'manual_occurrence_scopes');
      RAISE EXCEPTION 'Legacy payload bypassed assignment manifest';
    EXCEPTION WHEN raise_exception THEN
      IF SQLERRM<>'WOD_MANUAL_OCCURRENCE_ASSIGNMENT_CHANGED' THEN RAISE; END IF;
    END;
    final:=public.complete_workout_session_v2(sid,6,3,NULL,payload,outcome);
    IF final->>'status' IS DISTINCT FROM 'COMPLETED'
      OR NOT EXISTS(SELECT 1 FROM public.exercise_logs WHERE session_id=sid
        AND session_exercise_id=(old_scope->>'archive_id')::uuid AND exercise_id=target.exercise_id AND reps_completed=8
        AND actual_json#>>'{wod_occurrence_scope,observation}'='confirmed_manual')
      OR NOT EXISTS(SELECT 1 FROM public.exercise_logs WHERE session_id=sid
        AND session_exercise_id=target.id AND reps_completed IS NULL AND user_execution_status='not_completed')
      OR (late AND NOT EXISTS(SELECT 1 FROM public.exercise_logs WHERE session_id=sid
        AND session_exercise_id=(undo_scopes#>>'{1,archive_id}')::uuid AND exercise_id=swapped->>'new_exercise_id' AND reps_completed=5))
    THEN RAISE EXCEPTION 'Closure mixed the confirmed and future ranges for %',mechanic; END IF;
    IF public.complete_workout_session_v2(sid,6,3,NULL,payload,outcome)->>'status' IS DISTINCT FROM 'ALREADY_COMPLETED'
    THEN RAISE EXCEPTION 'Closure retry changed the outcome'; END IF;
    report:=report||jsonb_build_array(jsonb_build_object('mechanic',mechanic,'late_undo',late,'status','PASS'));
    IF mechanic='DECK' OR circuit THEN covered:=true; END IF;
  END LOOP;
  IF NOT covered THEN RAISE EXCEPTION 'No compiled Deck fixture supplied a safe target with two visits'; END IF;
  PERFORM set_config('qa.manual_assignment_report',report::text,true);
END $qa$;
SELECT current_setting('qa.manual_assignment_report')::jsonb AS report;
ROLLBACK;
