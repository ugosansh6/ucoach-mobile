-- Replay the same real Composer sequence against the protected baseline or
-- the candidate. All generated sessions and execution events roll back.
BEGIN;
DO $qa$
DECLARE
  enabled boolean:=to_regprocedure('public.wod_manual_unvisited_station_v1(jsonb,jsonb,text)') IS NOT NULL;
  mechanic text; u uuid; equipment text[]; draft jsonb; item uuid; compiled jsonb; exercise_count integer; chosen jsonb;
  sid uuid; block jsonb; params jsonb; player jsonb; progress jsonb; rt jsonb;
  schedule integer[]; confirmed record; target record; active_id uuid;
  events jsonb; saved jsonb; candidate jsonb; change jsonb; undo jsonb; completion jsonb; payload jsonb;
  other_rows jsonb; report jsonb:='[]'; invalid_progress jsonb; deck_covered boolean:=false;
BEGIN
  SELECT array_agg(name) INTO equipment FROM public.equipment_catalog_v2;
  -- Deck compilation draws a real order keyed by the new session. Select a
  -- fixture with a completed card and EX153 still strictly in the future.
  FOREACH mechanic IN ARRAY ARRAY['SETS_REPS','DECK','DECK','DECK','DECK','DECK','DECK'] LOOP
    IF mechanic='DECK' AND deck_covered THEN CONTINUE; END IF;
    u:=gen_random_uuid();
    PERFORM set_config('request.jwt.claim.sub','',true);
    INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at)
      VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
        'qa-manual-wod-'||u||'@example.invalid',now(),now());
    INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM')
      ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
    PERFORM set_config('request.jwt.claim.sub',u::text,true);
    SELECT greatest(3,least(4,(value#>>'{contract,target_exercises}')::int)) INTO STRICT exercise_count
    FROM jsonb_array_elements(public.week_composer_mechanic_catalog_v2(u)->'options')
    WHERE value->>'key'=mechanic AND value->>'variant_key' IS NULL AND value#>>'{contract,found}'='true';
    SELECT jsonb_agg(jsonb_build_object('id',id) ORDER BY ord) INTO chosen
    FROM unnest((ARRAY['EX006','EX033','EX153','EX104'])[1:exercise_count]) WITH ORDINALITY e(id,ord);
    draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,
      'wod_engine_version','C4_COMPOSER_V2','mechanic',jsonb_build_object('key',mechanic),
      'duration_minutes',45,'environment_code','BOX','progression_intent','MAINTAIN',
      'intent',jsonb_build_object('key','CONDITIONING','focus','Conditioning'),
      'architecture',jsonb_build_object('key','qa-manual-wod','blocks',jsonb_build_array(
        jsonb_build_object('type','WOD','minutes',12,'exercises',chosen))));
    INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,
      planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json)
      VALUES(u,0,current_date,'available',45,'Conditioning','MAINTAIN','{"w11":{}}') RETURNING id INTO item;
    PERFORM public.week_save_composer_draft_v1(u,item,draft);
    compiled:=public.week_compile_composer_day_j_v1(u,item,current_date,6,ARRAY['Aucune'],equipment,'BOX');
    IF compiled->>'status' IS DISTINCT FROM 'READY' THEN
      RAISE EXCEPTION 'Invalid fixture for %: %',mechanic,compiled->>'reason';
    END IF;
    sid:=(compiled->>'session_id')::uuid;
    SELECT generated_workout#>'{blocks,0}' INTO STRICT block FROM public.workout_sessions WHERE id=sid;
    params:=block#>'{mechanic_json,parameters}';
    IF mechanic='DECK' THEN
      SELECT array_agg((value->>'suit_index')::int ORDER BY ord) INTO schedule
      FROM jsonb_array_elements(params->'deck_order') WITH ORDINALITY c(value,ord);
      IF coalesce(array_position(schedule,3),0)<=2 THEN CONTINUE; END IF;
    ELSE
      SELECT array_agg(i ORDER BY i) INTO schedule FROM generate_series(1,exercise_count) i;
    END IF;
    SELECT id,exercise_id INTO STRICT confirmed FROM public.workout_session_exercises
      WHERE session_id=sid AND block_key='wod' AND position=schedule[1];
    events:=jsonb_build_array(jsonb_build_object('event_type','WOD_STARTED','idempotency_key','qa-wod-start'),
      jsonb_build_object('event_type',case when mechanic='DECK' then 'CARD_COMPLETED' else 'SET_COMPLETED' end,
        'idempotency_key','qa-occurrence-0','payload',jsonb_build_object(
          'occurrence',jsonb_build_object('version','wod-occurrences-v1','ordinal',0,'stations',jsonb_build_array(
            jsonb_build_object('session_exercise_id',confirmed.id,'exercise_id',confirmed.exercise_id))))));
    IF public.e_mark_session_started(sid,current_date)->>'status' IS DISTINCT FROM 'IN_PROGRESS' THEN RAISE EXCEPTION 'Start failed'; END IF;
    PERFORM public.mark_wod_revealed(sid);
    IF public.mark_wod_started(sid)->>'status' IS DISTINCT FROM 'WOD_STARTED' THEN RAISE EXCEPTION 'WOD start failed'; END IF;
    player:=public.composer_player_progress_read_v1(sid);
    rt:=jsonb_build_object('version','play-013-wod-player-v3','occurrenceVersion','wod-occurrences-v1',
      'mechanic',mechanic,'started',true,'paused',true,'finished',false,'elapsedSeconds',59,
      'currentItemIndex',case when mechanic='DECK' then 1 else 0 end,
      'manualStep',case when mechanic='DECK' then 1 else 2 end,'parameters',params,'executionEvents',events);
    progress:=jsonb_build_object('version','composer-player-progress-v1','sessionId',sid,'wodRuntime',rt,
      'exercises',(SELECT jsonb_agg(jsonb_build_object('sessionExerciseId',id,'status','pending','userExecutionStatus','pending'))
        FROM public.workout_session_exercises WHERE session_id=sid));
    saved:=public.composer_player_progress_save_v1(sid,player->>'contract_key',(player->>'revision')::int,progress);
    IF saved->>'status' IS DISTINCT FROM 'SAVED' THEN RAISE EXCEPTION 'Checkpoint failed'; END IF;
    SELECT id INTO STRICT active_id FROM public.workout_session_exercises
      WHERE session_id=sid AND block_key='wod' AND position=schedule[2];
    IF public.composer_wod_future_station_v1(block,progress,active_id::text)
    THEN RAISE EXCEPTION 'Active station accepted'; END IF;
    candidate:=NULL;
    FOR target IN SELECT id,exercise_id FROM public.workout_session_exercises
      WHERE session_id=sid AND block_key='wod' AND array_position(schedule,position)>2
      ORDER BY (exercise_id='EX153') DESC,position
    LOOP
      IF public.composer_wod_future_station_v1(block,progress,target.id::text) IS DISTINCT FROM enabled
      THEN RAISE EXCEPTION 'Unexpected unvisited decision for %',mechanic; END IF;
      invalid_progress:=jsonb_set(progress,'{wodRuntime,executionEvents,1,payload,occurrence,stations,0,exercise_id}','"invalid"');
      IF public.composer_wod_future_station_v1(block,invalid_progress,target.id::text)
      THEN RAISE EXCEPTION 'Mismatched exercise accepted for %',mechanic; END IF;
      candidate:=public.c4_wod_swap_candidate_v3(u,target.id,'equivalent',ARRAY[]::text[],NULL);
      EXIT WHEN candidate->>'status'='AVAILABLE';
    END LOOP;
    IF NOT enabled THEN
      IF candidate->>'reason' IS DISTINCT FROM 'WOD_SWAP_REALIZED_BLOCK_PROTECTED' THEN RAISE EXCEPTION 'Baseline changed %',mechanic; END IF;
      report:=report||jsonb_build_array(jsonb_build_object('mechanic',mechanic,'status','BASELINE_PROTECTED'));
      IF mechanic='DECK' THEN deck_covered:=true; END IF;
      CONTINUE;
    END IF;
    IF candidate->>'status' IS DISTINCT FROM 'AVAILABLE' THEN
      RAISE EXCEPTION 'No C4 candidate for %: %',mechanic,candidate->>'reason';
    END IF;
    SELECT jsonb_agg(to_jsonb(w) ORDER BY w.position) INTO other_rows FROM public.workout_session_exercises w
      WHERE w.session_id=sid AND w.id<>target.id;
    change:=public.c4_swap_session_exercise_v3(u,target.id,'equivalent',ARRAY[]::text[],false);
    IF change->>'status' IS DISTINCT FROM 'APPLIED'
      OR change->>'new_exercise_id' IS DISTINCT FROM candidate->>'new_exercise_id'
      OR change->>'full_wod_resimulated' IS DISTINCT FROM 'false'
      OR (SELECT generated_workout#>'{blocks,0,mechanic_json,parameters}' FROM public.workout_sessions WHERE id=sid)
        IS DISTINCT FROM params
      OR (SELECT jsonb_agg(to_jsonb(w) ORDER BY w.position) FROM public.workout_session_exercises w
          WHERE w.session_id=sid AND w.id<>target.id) IS DISTINCT FROM other_rows
      OR public.composer_player_progress_read_v1(sid)#>'{progress,wodRuntime}' IS DISTINCT FROM rt
    THEN RAISE EXCEPTION 'Swap changed the live sequence or evidence on %: %',mechanic,change->>'status'; END IF;
    undo:=public.c4_swap_session_exercise_v3(u,target.id,'equivalent',ARRAY[]::text[],true);
    IF undo->>'status' IS DISTINCT FROM 'APPLIED' OR undo->>'new_exercise_id' IS DISTINCT FROM target.exercise_id
      OR public.composer_player_progress_read_v1(sid)#>'{progress,wodRuntime}' IS DISTINCT FROM rt
    THEN RAISE EXCEPTION 'Undo lost original exercise or checkpoint on %',mechanic; END IF;
    SELECT jsonb_agg(jsonb_build_object('session_exercise_id',w.id,'exercise_id',w.exercise_id,
      'user_execution_status',case when w.id=confirmed.id then 'completed' else 'not_completed' end))
    INTO payload FROM public.workout_session_exercises w WHERE w.session_id=sid;
    completion:=public.complete_workout_session_v2(sid,6,3,NULL,payload,
      jsonb_build_object('mechanic_key',mechanic,'elapsed_seconds',59,'finish_reason','manual_stop',
        'execution_events',events));
    IF completion->>'status' IS DISTINCT FROM 'COMPLETED' OR NOT EXISTS(
      SELECT 1 FROM public.session_execution_events
      WHERE session_id=sid AND idempotency_key='qa-occurrence-0'
        AND payload_json->'occurrence'=events#>'{1,payload,occurrence}'
    ) OR NOT EXISTS(SELECT 1 FROM public.exercise_logs
      WHERE session_id=sid AND session_exercise_id=confirmed.id AND exercise_id=confirmed.exercise_id
        AND user_execution_status='completed')
    THEN RAISE EXCEPTION 'Closing % lost the original confirmation',mechanic; END IF;
    report:=report||jsonb_build_array(jsonb_build_object('mechanic',mechanic,'status','PASS'));
    IF mechanic='DECK' THEN deck_covered:=true; END IF;
  END LOOP;
  IF NOT deck_covered THEN RAISE EXCEPTION 'No compiled Deck fixture with an unvisited target'; END IF;
  PERFORM set_config('qa.manual_wod_report',report::text,true);
END $qa$;
SELECT current_setting('qa.manual_wod_report')::jsonb AS report;
ROLLBACK;
