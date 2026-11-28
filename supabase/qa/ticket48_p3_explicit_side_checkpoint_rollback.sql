BEGIN;
DO $qa$
DECLARE athlete uuid:='00000000-0000-4000-8000-000000000048'; sid uuid; eid uuid; r jsonb; pres jsonb; progress jsonb; key text; actual_rows jsonb; mode text; rejected boolean; checks int:=0;
BEGIN
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(athlete,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-ticket48-p3@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(athlete,80,'advanced','PREMIUM') ON CONFLICT(id) DO NOTHING;
  PERFORM set_config('request.jwt.claim.sub',athlete::text,true);
  FOR mode IN SELECT unnest(ARRAY['alternating','single_side','alternate_sets']) LOOP
    pres:=case mode
      when 'alternating' then '{"sets":3,"execution_target_reps":6,"reps_semantics":"per_side","execution_side_mode":"alternating"}'
      when 'single_side' then '{"sets":3,"execution_target_duration_seconds":20,"duration_semantics":"total","execution_side_mode":"single_side","execution_side":"right"}'
      else '{"sets":3,"execution_target_duration_seconds":20,"duration_semantics":"total","execution_side_mode":"alternate_sets"}' end::jsonb;
    INSERT INTO public.workout_sessions(user_id,status,started_at,generated_workout,mechanic_json,planning_context_json)
    VALUES(athlete,'in_progress',now(),'{"blocks":[{"block_key":"skill"}]}','{}','{"session_source":"W11_COMPOSER_DAY_J"}') RETURNING id INTO sid;
    INSERT INTO public.workout_session_exercises(session_id,exercise_id,exercise_name,block_key,prescription_json)
    VALUES(sid,'EX302','QA fixture','skill',pres) RETURNING id INTO eid;
    key:=public.composer_player_contract_key_v1((select generated_workout from public.workout_sessions where id=sid),'{}');
    SELECT jsonb_agg(jsonb_build_object('set_index',i,'side',case when mode='alternating' then null when mode='single_side' then 'right' when i%2=1 then 'left' else 'right' end,'reps',case when mode='alternating' then 12 end,'duration_seconds',case when mode<>'alternating' then 20 end,'status','completed')) INTO actual_rows FROM generate_series(1,3) i;
    progress:=jsonb_build_object('version','composer-player-progress-v1','sessionId',sid,'exercises',jsonb_build_array(jsonb_build_object('sessionExerciseId',eid,'status','completed','userExecutionStatus','completed','performanceActualJson',jsonb_build_object('skill_sets',actual_rows))));
    r:=public.composer_player_progress_save_v1(sid,key,0,progress);
    IF r->>'status' IS DISTINCT FROM 'SAVED' OR public.composer_player_progress_read_v1(sid)->'progress' IS DISTINCT FROM progress THEN RAISE EXCEPTION 'Save/read failed % %',mode,r;END IF;
    rejected:=false;
    BEGIN
      PERFORM public.composer_player_progress_save_v1(sid,key,1,jsonb_set(progress,'{exercises,0,performanceActualJson,skill_sets}',actual_rows||jsonb_build_array(actual_rows->0)));
    EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'PROGRESS_EXCEEDS_PRESCRIBED_SETS' THEN RAISE;END IF; rejected:=true;END;
    IF NOT rejected THEN RAISE EXCEPTION 'Excess units accepted';END IF;
    rejected:=false;
    BEGIN
      PERFORM public.composer_player_progress_save_v1(sid,key,1,jsonb_set(progress,'{exercises,0,performanceActualJson,skill_sets,1,set_index}','1'));
    EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'INVALID_PROGRESS_SIDE_SET' THEN RAISE;END IF; rejected:=true;END;
    IF NOT rejected THEN RAISE EXCEPTION 'Duplicate set accepted';END IF;
    rejected:=false;
    BEGIN
      PERFORM public.composer_player_progress_save_v1(sid,key,1,jsonb_set(progress,'{exercises,0,performanceActualJson,skill_sets,0,side}',case when mode='single_side' then '"left"' else '"right"' end::jsonb));
    EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'INVALID_PROGRESS_SIDE' THEN RAISE;END IF; rejected:=true;END;
    IF NOT rejected THEN RAISE EXCEPTION 'Incorrect side accepted';END IF;
    IF (select prescription_json from public.workout_session_exercises where id=eid) IS DISTINCT FROM pres THEN RAISE EXCEPTION 'Dose mutated';END IF;
    checks:=checks+1;
    UPDATE public.workout_sessions SET status='completed' WHERE id=sid;
  END LOOP;
  INSERT INTO public.workout_sessions(user_id,status,started_at,generated_workout,mechanic_json,planning_context_json)
    VALUES(athlete,'in_progress',now(),'{"blocks":[{"block_key":"wod"}]}','{}','{"session_source":"W11_COMPOSER_DAY_J"}') RETURNING id INTO sid;
  INSERT INTO public.workout_session_exercises(session_id,exercise_id,exercise_name,block_key,prescription_json)
    VALUES(sid,'EX098','QA hold','wod','{"execution_target_duration_seconds":30,"duration_semantics":"per_side"}') RETURNING id INTO eid;
  key:=public.composer_player_contract_key_v1((select generated_workout from public.workout_sessions where id=sid),'{}');
  progress:=jsonb_build_object('version','composer-player-progress-v1','sessionId',sid,'wodRuntime',
    jsonb_build_object('started',true,'elapsedSeconds',45,'holdTimers',jsonb_build_object('context','AMRAP:0:1:0:','entries',jsonb_build_object(eid::text||':left','{"seconds":30,"offset":30,"startAt":null,"completedAt":30}'::jsonb,eid::text||':right','{"seconds":30,"offset":0,"startAt":40,"completedAt":null}'::jsonb))),
    'exercises',jsonb_build_array(jsonb_build_object('sessionExerciseId',eid,'status','pending','userExecutionStatus','pending')));
  r:=public.composer_player_progress_save_v1(sid,key,0,progress);
  IF r->>'status' IS DISTINCT FROM 'SAVED' OR public.composer_player_progress_read_v1(sid)->'progress' IS DISTINCT FROM progress THEN RAISE EXCEPTION 'WOD timer checkpoint failed';END IF;
  IF public.composer_player_progress_save_v1(sid,key,0,progress)->>'status' IS DISTINCT FROM 'REVISION_CONFLICT' THEN RAISE EXCEPTION 'Revision guard failed';END IF;
  IF checks<>3 THEN RAISE EXCEPTION 'Fixture count';END IF;
END $qa$;
SELECT 'PASS 3 explicit single-unit modes, duplicate/incorrect side/excess refused, WOD hold checkpoint saved and restored; rollback' AS result;
ROLLBACK;