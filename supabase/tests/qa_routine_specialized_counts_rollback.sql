BEGIN;
DO $qa$
DECLARE f record; e jsonb; a uuid:='00000000-0000-4000-8000-000000000048'; rid uuid; n int:=0;
BEGIN
 INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(a,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-routine-count@example.invalid',now(),now());
 PERFORM set_config('request.jwt.claim.sub',a::text,true);
 PERFORM set_config('role','authenticated',true);
 FOR f IN SELECT * FROM (VALUES ('EX583','barreaux'),('EX583','traversées'),('EXW011','cycles'),('EX432','pas'),('EXW026','pas')) t(id,unit) LOOP
   e:=jsonb_build_object('name','QA count','exercise_id',f.id,'sets',3,'execution_target_count',6,'count_unit',f.unit);
   IF NOT public.routine_configuration_valid_v6('SETS_REPS','{}',jsonb_build_array(e),10)
     OR NOT public.routine_configuration_valid_v6('CIRCUIT','{"rounds":3,"rest_seconds":10}',jsonb_build_array(e||'{"sets":1}'),10) THEN RAISE EXCEPTION 'Valid count refused';END IF;
   IF public.routine_configuration_valid_v6('SETS_REPS','{}',jsonb_build_array(e||'{"count_unit":"invalid"}'),10)
     OR public.routine_configuration_valid_v6('SETS_REPS','{}',jsonb_build_array(e||'{"reps":6}'),10)
     OR public.routine_configuration_valid_v6('SETS_REPS','{}',jsonb_build_array(e||'{"execution_side_mode":"successive"}'),10)
     OR public.routine_configuration_valid_v6('HIIT','{"rounds":3,"work_seconds":20,"rest_seconds":10}',jsonb_build_array(e),10) THEN RAISE EXCEPTION 'Invalid count accepted';END IF;
   INSERT INTO public.user_routines(name,category,mechanic,parameters,planned_minutes,exercises) VALUES('QA count','MOBILITY','SETS_REPS','{}',10,jsonb_build_array(e)) RETURNING id INTO rid;
   IF (select exercises from public.user_routines where id=rid) IS DISTINCT FROM jsonb_build_array(e) THEN RAISE EXCEPTION 'Stored count changed';END IF;
   n:=n+1;
 END LOOP;
 PERFORM set_config('role','postgres',true);
 IF n<>5 OR EXISTS(SELECT 1 FROM public.user_routines WHERE user_id<>a AND NOT public.routine_configuration_valid_v6(mechanic,parameters,exercises,planned_minutes)) THEN RAISE EXCEPTION 'Legacy regression';END IF;
END $qa$;
SELECT 'PASS 5 count storage cases, valid formats, invalid scope/unit guards and historical rows' AS result;
ROLLBACK;