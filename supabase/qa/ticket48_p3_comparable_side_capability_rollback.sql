BEGIN;
DO $qa$
DECLARE
 u uuid:='00000000-0000-4000-8000-000000000048'; sid uuid; eid uuid; lid bigint; f record; out jsonb; n int:=0;
BEGIN
 INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-ticket48-side-coach@example.invalid',now(),now());
 INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO NOTHING;
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 INSERT INTO public.workout_sessions(user_id,status,started_at,wod_revealed_at,wod_started_at,generated_workout,mechanic_json,planning_context_json)
 VALUES(u,'in_progress',now(),now(),now(),'{"blocks":[{"block_key":"skill"},{"block_key":"wod"}]}','{"mechanic":"AMRAP"}','{"session_source":"W11_COMPOSER_DAY_J"}') RETURNING id INTO sid;
 FOR f IN SELECT * FROM (VALUES ('alternating_even','EX422','skill','{"sets":2,"execution_target_reps":6,"reps_semantics":"per_side","execution_side_mode":"alternating"}'::jsonb,'{"reps":26,"skill_sets":[{"set_index":1,"side":null,"reps":12,"reps_semantics":"total","execution_side_mode":"alternating","status":"completed"},{"set_index":2,"side":null,"reps":14,"reps_semantics":"total","execution_side_mode":"alternating","status":"completed"}]}'::jsonb,6::numeric,null::text,'reps'),
('alternating_odd','EX422','skill','{"sets":1,"execution_target_reps":6,"reps_semantics":"per_side","execution_side_mode":"alternating"}'::jsonb,'{"reps":11,"skill_sets":[{"set_index":1,"side":null,"reps":11,"reps_semantics":"total","execution_side_mode":"alternating","status":"completed"}]}'::jsonb,null::numeric,'SIDE_MODE_NOT_COMPARABLE'::text,'reps'),
('alternating_total','EX009','strength','{"sets":2,"execution_target_reps":6,"reps_semantics":"total","execution_side_mode":"alternating"}'::jsonb,'{"reps":22,"gym_sets":[{"set_index":1,"side":null,"reps":10,"reps_semantics":"total","execution_side_mode":"alternating","status":"completed"},{"set_index":2,"side":null,"reps":12,"reps_semantics":"total","execution_side_mode":"alternating","status":"completed"}]}'::jsonb,10::numeric,null::text,'reps'),
('successive_time','EX098','skill','{"sets":2,"execution_target_duration_seconds":30,"duration_semantics":"per_side","execution_side_mode":"successive"}'::jsonb,'{"duration_seconds":115,"skill_sets":[{"set_index":1,"side":"left","duration_seconds":30,"status":"completed"},{"set_index":1,"side":"right","duration_seconds":25,"status":"completed"},{"set_index":2,"side":"left","duration_seconds":30,"status":"completed"},{"set_index":2,"side":"right","duration_seconds":30,"status":"completed"}]}'::jsonb,25::numeric,null::text,'duration_seconds'),
('successive_missing','EX098','skill','{"sets":1,"execution_target_duration_seconds":30,"duration_semantics":"per_side","execution_side_mode":"successive"}'::jsonb,'{"duration_seconds":30,"skill_sets":[{"set_index":1,"side":"left","duration_seconds":30,"status":"completed"}]}'::jsonb,null::numeric,'SIDE_MODE_NOT_COMPARABLE'::text,'duration_seconds'),
('successive_duplicate','EX043','skill','{"sets":1,"execution_target_reps":6,"reps_semantics":"per_side","execution_side_mode":"successive"}'::jsonb,'{"reps":12,"skill_sets":[{"set_index":1,"side":"left","reps":6,"status":"completed"},{"set_index":1,"side":"left","reps":6,"status":"completed"}]}'::jsonb,null::numeric,'SIDE_MODE_NOT_COMPARABLE'::text,'reps'),
('fixed','EX098','skill','{"sets":2,"execution_target_duration_seconds":30,"duration_semantics":"total","execution_side_mode":"single_side","execution_side":"right"}'::jsonb,'{"duration_seconds":60}'::jsonb,null::numeric,'SIDE_SPECIFIC_HISTORY_ONLY'::text,'duration_seconds'),
('alternating_sets','EX474','strength','{"sets":3,"execution_target_duration_seconds":20,"duration_semantics":"total","execution_side_mode":"alternate_sets"}'::jsonb,'{"duration_seconds":60}'::jsonb,null::numeric,'SIDE_SPECIFIC_HISTORY_ONLY'::text,'duration_seconds'),
('partial_wod','EX043','wod','{"execution_target_reps":6,"reps_semantics":"per_side"}'::jsonb,'{"reps":6,"wod_partial_side_only":true,"wod_partial_sides":{"sides":["left"]}}'::jsonb,null::numeric,'PARTIAL_SIDE_HISTORY_ONLY'::text,'reps'),
('legacy_wod','EX043','wod','{"execution_target_reps":6,"reps_semantics":"per_side"}'::jsonb,'{"reps":36,"capability_reps":6,"capability_observation_unit":"per_round"}'::jsonb,6::numeric,null::text,'reps'),
('scope_mismatch','EX043','skill','{"sets":1,"execution_target_reps":6,"reps_semantics":"total","execution_side_mode":"alternating"}'::jsonb,'{"reps":12,"skill_sets":[{"set_index":1,"side":null,"reps":12,"reps_semantics":"total","execution_side_mode":"alternating","status":"completed"}]}'::jsonb,null::numeric,'SIDE_MODE_NOT_COMPARABLE'::text,'reps')
 ) t(case_id,ex,block,pres,actual,expected,reason,metric) LOOP
  n:=n+1;
  INSERT INTO public.workout_session_exercises(session_id,exercise_id,exercise_name,block_key,position,prescription_json)
  VALUES(sid,f.ex,f.case_id,f.block,n,f.pres) RETURNING id INTO eid;
  INSERT INTO public.exercise_logs(user_id,session_id,session_exercise_id,exercise_id,prescription_json,actual_json,user_execution_status,status,capability_eligible)
  VALUES(u,sid,eid,f.ex,f.pres,f.actual,'completed','completed',true) RETURNING id INTO lid;
  out:=public.build_capability_observation_inputs(lid);
  IF f.reason IS NOT NULL THEN
    IF out->>'excluded' IS DISTINCT FROM 'true' OR out->>'exclusion_reason' IS DISTINCT FROM f.reason OR out->'updates' IS DISTINCT FROM '[]'::jsonb THEN RAISE EXCEPTION 'Expected exclusion %: %',f.case_id,out;END IF;
  ELSE
    IF out->>'excluded' IS DISTINCT FROM 'false' OR jsonb_array_length(out->'updates')<>2 OR public.jsonb_num(out->'actual',f.metric) IS DISTINCT FROM f.expected THEN RAISE EXCEPTION 'Comparable unit mismatch %: %',f.case_id,out;END IF;
  END IF;
  IF (select actual_json from public.exercise_logs where id=lid) IS DISTINCT FROM f.actual THEN RAISE EXCEPTION 'History mutated';END IF;
 END LOOP;
 IF n<>11 THEN RAISE EXCEPTION 'Fixture count';END IF;
END $qa$;
SELECT 'PASS 11 side capability observations: comparable units, unsafe exclusions, unchanged history' AS result;
ROLLBACK;