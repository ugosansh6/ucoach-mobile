-- Run against the installed migration or insert the candidate DDL after BEGIN.
BEGIN;
DO $qa$
DECLARE
  u uuid; sid uuid; item_id uuid; station uuid; equipment text[]; draft jsonb; compiled jsonb;
  started boolean; previous_id text:='EX153'; expected_id text; chosen_direction text;
  next_candidate jsonb; prefix text[]; extra_id text; before_session jsonb; before_rows jsonb; progress jsonb; runtime jsonb; player jsonb;
  availability jsonb; answer jsonb; result jsonb:='[]';
BEGIN
  SELECT array_agg(name) INTO equipment FROM public.equipment_catalog_v2;
  FOREACH started IN ARRAY ARRAY[false,true] LOOP
    u:=gen_random_uuid();
    PERFORM set_config('request.jwt.claim.sub','',true);
    INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at)
    VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
      'qa-selected-swap-'||u||'@example.invalid',now(),now());
    INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM')
    ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
    PERFORM set_config('request.jwt.claim.sub',u::text,true);
    draft:='{"version":"w11-composer-draft-v1","structure_stable":true,"wod_engine_version":"C4_COMPOSER_V2",
      "mechanic":{"key":"CIRCUIT"},"duration_minutes":45,"environment_code":"BOX","progression_intent":"MAINTAIN",
      "intent":{"key":"CONDITIONING","focus":"Conditioning"},"architecture":{"key":"qa-selected","blocks":[
      {"type":"WOD","minutes":12,"exercises":[{"id":"EX153"},{"id":"EX006"},{"id":"EX033"},{"id":"EX104"}]}]}}';
    INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,
      planned_focus,planned_progression_intent,planning_context_json)
    VALUES(u,0,current_date,'available',45,'Conditioning','MAINTAIN','{"w11":{}}') RETURNING id INTO item_id;
    PERFORM public.week_save_composer_draft_v1(u,item_id,draft);
    compiled:=public.week_compile_composer_day_j_v1(u,item_id,current_date,6,ARRAY['Aucune'],equipment,'BOX');
    IF compiled->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Compilation failed'; END IF;
    sid:=(compiled->>'session_id')::uuid;
    SELECT id INTO STRICT station FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=previous_id;
    IF started THEN
      PERFORM public.e_mark_session_started(sid,current_date);
      PERFORM public.mark_wod_revealed(sid);
      IF public.mark_wod_started(sid)->>'status' IS DISTINCT FROM 'WOD_STARTED' THEN RAISE EXCEPTION 'Start failed'; END IF;
      runtime:=jsonb_build_object('version','play-013-wod-player-v3','occurrenceVersion','wod-occurrences-v1',
        'mechanic','CIRCUIT','started',true,'paused',true,'finished',false,'elapsedSeconds',20,
        'parameters',(SELECT generated_workout#>'{blocks,0,mechanic_json,parameters}' FROM public.workout_sessions WHERE id=sid),
        'completedRounds',0,'manualStep',1,'currentItemIndex',0,'restRemaining',0,
        'executionEvents','[{"event_type":"WOD_STARTED","idempotency_key":"start"}]'::jsonb);
      progress:=jsonb_build_object('version','composer-player-progress-v1','sessionId',sid,'wodRuntime',runtime,
        'exercises',(SELECT jsonb_agg(jsonb_build_object('sessionExerciseId',id,'status','pending','userExecutionStatus','pending'))
          FROM public.workout_session_exercises WHERE session_id=sid));
      player:=public.composer_player_progress_read_v1(sid);
      IF public.composer_player_progress_save_v1(sid,player->>'contract_key',(player->>'revision')::int,progress)
          ->>'status' IS DISTINCT FROM 'SAVED' THEN RAISE EXCEPTION 'Checkpoint failed'; END IF;
    END IF;

    SELECT to_jsonb(ws) INTO before_session FROM public.workout_sessions ws WHERE id=sid;
    SELECT jsonb_agg(to_jsonb(w) ORDER BY id) INTO before_rows FROM public.workout_session_exercises w WHERE session_id=sid;
    SET LOCAL ROLE authenticated;
    availability:=public.get_workout_swap_availability_for_exercise_v1(station)->'item';
    SELECT direction, availability#>>ARRAY['directions',direction,'candidate_exercise_id'] INTO chosen_direction,expected_id
    FROM unnest(ARRAY['equivalent','easier','harder']) WITH ORDINALITY t(direction,ord)
    WHERE availability#>>ARRAY['directions',direction,'available']='true' ORDER BY ord LIMIT 1;
    IF expected_id IS NULL OR public.get_workout_swap_availability(sid)#>ARRAY['items',station::text] IS DISTINCT FROM availability
    THEN RAISE EXCEPTION 'Availability did not provide a matching candidate'; END IF;
    prefix:=ARRAY[previous_id,expected_id];
    next_candidate:=public.next_workout_swap_alternative_v1(station,previous_id,chosen_direction,prefix);
    IF next_candidate->>'status'='AVAILABLE' THEN
      extra_id:=next_candidate->>'candidate_exercise_id';
      IF extra_id=ANY(prefix) OR next_candidate->>'direction'<>chosen_direction THEN RAISE EXCEPTION 'Repeated candidate'; END IF;
      prefix:=ARRAY(SELECT jsonb_array_elements_text(next_candidate->'excluded_exercise_ids'));
    ELSE extra_id:=NULL; END IF;
    IF public.next_workout_swap_alternative_v1(station,'NOT_CURRENT',chosen_direction,prefix)->>'status'<>'SWAP_CANDIDATE_CHANGED' THEN RAISE EXCEPTION 'Stale browse accepted'; END IF;
    PERFORM set_config('request.jwt.claim.sub',gen_random_uuid()::text,true);
    BEGIN PERFORM public.next_workout_swap_alternative_v1(station,previous_id,chosen_direction,prefix); RAISE EXCEPTION 'Foreign browse accepted'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
    PERFORM set_config('request.jwt.claim.sub',u::text,true);
    answer:=public.confirm_workout_swap_candidate_v1(sid,station,previous_id,previous_id,chosen_direction,ARRAY[previous_id],false);
    IF answer->>'status' IS DISTINCT FROM 'SWAP_CANDIDATE_CHANGED' OR answer->>'mutated' IS DISTINCT FROM 'false'
    THEN RAISE EXCEPTION 'Wrong displayed ID was accepted: %',answer; END IF;
    answer:=public.confirm_workout_swap_candidate_v1(sid,station,previous_id,expected_id,chosen_direction,
      ARRAY[previous_id,expected_id],false);
    IF answer->>'status' IS DISTINCT FROM 'SWAP_CANDIDATE_CHANGED' THEN RAISE EXCEPTION 'Excluded candidate applied: %',answer; END IF;
    PERFORM set_config('request.jwt.claim.sub',gen_random_uuid()::text,true);
    answer:=public.confirm_workout_swap_candidate_v1(sid,station,previous_id,expected_id,chosen_direction,ARRAY[previous_id],false);
    IF answer->>'status' IS DISTINCT FROM 'SESSION_EXERCISE_NOT_FOUND' THEN RAISE EXCEPTION 'Other owner gained access'; END IF;
    PERFORM set_config('request.jwt.claim.sub',u::text,true);
    RESET ROLE;
    IF (SELECT to_jsonb(ws) FROM public.workout_sessions ws WHERE id=sid) IS DISTINCT FROM before_session
      OR (SELECT jsonb_agg(to_jsonb(w) ORDER BY id) FROM public.workout_session_exercises w WHERE session_id=sid) IS DISTINCT FROM before_rows
      OR EXISTS(SELECT 1 FROM public.workout_session_swap_history WHERE session_id=sid)
    THEN RAISE EXCEPTION 'Refusal rewrote a prescription, checkpoint or Swap history'; END IF;

    SET LOCAL ROLE authenticated;
    IF extra_id IS NOT NULL THEN
      answer:=public.confirm_workout_swap_candidate_v1(sid,station,previous_id,extra_id,chosen_direction,prefix,false);
      IF answer->>'status' IS DISTINCT FROM 'APPLIED' OR answer->>'new_exercise_id' IS DISTINCT FROM extra_id THEN RAISE EXCEPTION 'Extra candidate cannot apply %',answer; END IF;
      answer:=public.confirm_workout_swap_candidate_v1(sid,station,extra_id,previous_id,'equivalent',ARRAY[extra_id],true);
      IF answer->>'status' IS DISTINCT FROM 'APPLIED' THEN RAISE EXCEPTION 'Extra undo failed %',answer; END IF;
    END IF;
    answer:=public.confirm_workout_swap_candidate_v1(sid,station,previous_id,expected_id,chosen_direction,ARRAY[previous_id],false);
    IF answer->>'status' IS DISTINCT FROM 'APPLIED' OR answer->>'new_exercise_id' IS DISTINCT FROM expected_id
    THEN RAISE EXCEPTION 'Displayed candidate did not apply: %',answer; END IF;
    answer:=public.confirm_workout_swap_candidate_v1(sid,station,previous_id,expected_id,chosen_direction,ARRAY[previous_id],false);
    IF answer->>'status' IS DISTINCT FROM 'SWAP_CANDIDATE_CHANGED' THEN RAISE EXCEPTION 'Duplicate old selection applied: %',answer; END IF;
    availability:=public.get_workout_swap_availability_for_exercise_v1(station)->'item';
    IF availability->>'undo_exercise_id' IS DISTINCT FROM previous_id THEN RAISE EXCEPTION 'Undo identity lost'; END IF;
    answer:=public.confirm_workout_swap_candidate_v1(sid,station,expected_id,previous_id,'equivalent',ARRAY[expected_id],true);
    IF answer->>'status' IS DISTINCT FROM 'APPLIED' OR answer->>'new_exercise_id' IS DISTINCT FROM previous_id
    THEN RAISE EXCEPTION 'Displayed Undo did not apply: %',answer; END IF;
    IF started AND public.composer_player_progress_read_v1(sid)#>'{progress,wodRuntime}' IS DISTINCT FROM runtime
    THEN RAISE EXCEPTION 'Selected Swap or Undo changed the live runtime'; END IF;
    RESET ROLE;
    result:=result||jsonb_build_array(jsonb_build_object('status','PASS','started',started,'candidate',expected_id,'extra',extra_id));
  END LOOP;
  PERFORM set_config('qa.selected_swap_result',result::text,true);
END $qa$;
SELECT current_setting('qa.selected_swap_result')::jsonb AS report;
ROLLBACK;
