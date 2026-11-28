-- #48 P3: synthetic checkpoint contracts; all fixture rows rolled back.
BEGIN;
DO $qa$
DECLARE athlete uuid:='00000000-0000-4000-8000-000000000048'; sid uuid; eid uuid; r jsonb; pres jsonb; progress jsonb; key text; actual_rows jsonb; scope text; n int; checks int:=0; rejected boolean;
BEGIN
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(athlete,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-ticket48-p3@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(athlete,80,'advanced','PREMIUM') ON CONFLICT(id) DO NOTHING;
  PERFORM set_config('request.jwt.claim.sub',athlete::text,true);
  FOR scope IN SELECT unnest(ARRAY['distance_side','distance_total','hold_side','alternate_sets','reps_side','legacy']) LOOP
    pres:=case scope
      when 'distance_side' then '{"sets":3,"execution_target_distance_meters":20,"distance_semantics":"per_side"}'
      when 'distance_total' then '{"sets":3,"execution_target_distance_meters":20,"distance_semantics":"total"}'
      when 'hold_side' then '{"sets":3,"execution_target_duration_seconds":30,"duration_semantics":"per_side"}'
      when 'alternate_sets' then '{"sets":3,"execution_target_duration_seconds":20,"duration_semantics":"total","execution_side_mode":"alternate_sets"}'
      when 'reps_side' then '{"sets":3,"execution_target_reps":6,"reps_semantics":"per_side"}'
      else '{"sets":3,"execution_target_reps":6}' end::jsonb;
    INSERT INTO public.workout_sessions(user_id,status,started_at,generated_workout,mechanic_json,planning_context_json)
    VALUES(athlete,'in_progress',now(),'{"blocks":[{"block_key":"skill"}]}','{}','{"session_source":"W11_COMPOSER_DAY_J"}') RETURNING id INTO sid;
    INSERT INTO public.workout_session_exercises(session_id,exercise_id,exercise_name,block_key,prescription_json)
    VALUES(sid,'EX302','QA fixture','skill',pres) RETURNING id INTO eid;
    key:=public.composer_player_contract_key_v1((select generated_workout from public.workout_sessions where id=sid),'{}');
    n:=case when scope in ('distance_side','hold_side','reps_side') then 6 else 3 end;
    SELECT jsonb_agg(jsonb_build_object('set_index',case when n=6 then (i+1)/2 else i end,'side',case when n=6 or scope='alternate_sets' then case when i%2=1 then 'left' else 'right' end end,'distance_meters',case when scope like 'distance%' then 20 end,'duration_seconds',case when scope='hold_side' then 30 when scope='alternate_sets' then 20 end,'reps',case when scope in ('reps_side','legacy') then 6 end,'status','completed')) INTO actual_rows FROM generate_series(1,n) i;
    progress:=jsonb_build_object('version','composer-player-progress-v1','sessionId',sid,'exercises',jsonb_build_array(jsonb_build_object('sessionExerciseId',eid,'status','completed','userExecutionStatus','completed','performanceActualJson',jsonb_build_object('skill_sets',actual_rows))));
    r:=public.composer_player_progress_save_v1(sid,key,0,progress);
    IF r->>'status' IS DISTINCT FROM 'SAVED' OR public.composer_player_progress_read_v1(sid)->'progress' IS DISTINCT FROM progress THEN RAISE EXCEPTION 'Save/read failed % %',scope,r;END IF;
    IF public.composer_player_progress_save_v1(sid,key,0,progress)->>'status' IS DISTINCT FROM 'REVISION_CONFLICT' THEN RAISE EXCEPTION 'Revision guard failed';END IF;
    rejected:=false;
    BEGIN
      PERFORM public.composer_player_progress_save_v1(sid,key,1,jsonb_set(progress,'{exercises,0,performanceActualJson,skill_sets}',actual_rows||jsonb_build_array(actual_rows->0)));
    EXCEPTION WHEN raise_exception THEN
      IF SQLERRM<>'PROGRESS_EXCEEDS_PRESCRIBED_SETS' THEN RAISE;END IF; rejected:=true;
    END;
    IF NOT rejected THEN RAISE EXCEPTION 'Excess units accepted %',scope;END IF;
    PERFORM set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000049',true);
    rejected:=false;
    BEGIN PERFORM public.composer_player_progress_save_v1(sid,key,1,progress); EXCEPTION WHEN insufficient_privilege THEN rejected:=true;END;
    IF NOT rejected THEN RAISE EXCEPTION 'Foreign owner accepted';END IF;
    PERFORM set_config('request.jwt.claim.sub',athlete::text,true);
    IF (select prescription_json from public.workout_session_exercises where id=eid) IS DISTINCT FROM pres THEN RAISE EXCEPTION 'Dose mutated';END IF;
    checks:=checks+1;
    UPDATE public.workout_sessions SET status='completed' WHERE id=sid;
  END LOOP;
  IF checks<>6 THEN RAISE EXCEPTION 'Fixture count';END IF;
END $qa$;
SELECT 'PASS six checkpoint contracts, excess rejected, revision and owner guards, prescription untouched' AS result;
ROLLBACK;
