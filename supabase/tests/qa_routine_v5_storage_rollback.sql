-- #48 P4.4/P4.5: actual new routine storage with existing ownership policies.
BEGIN;
DO $qa$
DECLARE a uuid:='00000000-0000-4000-8000-000000000048'; b uuid:='00000000-0000-4000-8000-000000000049'; rid uuid; f record; before_counts jsonb; after_counts jsonb; n int; checks int:=0;
BEGIN
 INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at)
 VALUES(a,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-routine-v5-a@example.invalid',now(),now()),(b,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-routine-v5-b@example.invalid',now(),now());
 SELECT jsonb_build_array((select count(*) from public.workout_sessions where user_id=a),(select count(*) from public.exercise_logs where user_id=a),(select count(*) from public.user_exercise_capabilities where user_id=a),(select count(*) from public.user_training_plan_items where user_id=a)) INTO before_counts;
 PERFORM set_config('request.jwt.claim.sub',a::text,true);
 PERFORM set_config('role','authenticated',true);
 FOR f IN SELECT * FROM (VALUES
 ('SETS_REPS','{}'::jsonb,10,'[{"name":"Déplacement","exercise_id":null,"sets":3,"distance_meters":20,"distance_semantics":"per_side","execution_side_mode":"successive","rest_between_sides_seconds":5},{"name":"L-Sit","exercise_id":"EX474","sets":3,"duration_seconds":20,"duration_semantics":"total","execution_side_mode":"alternate_sets"}]'::jsonb),
 ('CIRCUIT','{"rounds":3,"rest_seconds":20}'::jsonb,10,'[{"name":"Déplacement","exercise_id":null,"sets":1,"distance_meters":20,"distance_semantics":"total","execution_side_mode":"alternate_sets"}]'::jsonb),
 ('HIIT','{"rounds":3,"work_seconds":40,"rest_seconds":20}'::jsonb,3,'[{"name":"Maintien","exercise_id":null,"execution_side_mode":"single_side","execution_side":"right","duration_semantics":"total"}]'::jsonb),
 ('TABATA','{"blocks":1,"work_seconds":20,"rest_seconds":10}'::jsonb,4,'[{"name":"Side plank","exercise_id":"EX098","tabata_block":1,"execution_side_mode":"alternate_sets","duration_semantics":"total"},{"name":"Libre","exercise_id":null,"tabata_block":1}]'::jsonb)
 ) t(mechanic,parameters,minutes,exercises) LOOP
   INSERT INTO public.user_routines(name,category,mechanic,parameters,planned_minutes,exercises)
   VALUES('QA v5','PHYSIO',f.mechanic,f.parameters,f.minutes,f.exercises) RETURNING id INTO rid;
   IF (select exercises from public.user_routines where id=rid) IS DISTINCT FROM f.exercises THEN RAISE EXCEPTION 'Dose lost %',f.mechanic;END IF;
   INSERT INTO public.user_routine_realizations(routine_id,local_date) VALUES(rid,current_date) ON CONFLICT DO NOTHING;
   INSERT INTO public.user_routine_realizations(routine_id,local_date) VALUES(rid,current_date) ON CONFLICT DO NOTHING;
   SELECT count(*) INTO n FROM public.user_routine_realizations WHERE routine_id=rid;
   IF n<>1 THEN RAISE EXCEPTION 'Duplicate realization';END IF;
   PERFORM set_config('request.jwt.claim.sub',b::text,true);
   IF EXISTS(SELECT 1 FROM public.user_routines WHERE id=rid) OR EXISTS(SELECT 1 FROM public.user_routine_realizations WHERE routine_id=rid) THEN RAISE EXCEPTION 'RLS leak';END IF;
   UPDATE public.user_routines SET name='Unauthorized' WHERE id=rid;
   GET DIAGNOSTICS n=ROW_COUNT;IF n<>0 THEN RAISE EXCEPTION 'Cross-account modification';END IF;
   PERFORM set_config('request.jwt.claim.sub',a::text,true);
   checks:=checks+1;
 END LOOP;
 PERFORM set_config('role','postgres',true);
 SELECT jsonb_build_array((select count(*) from public.workout_sessions where user_id=a),(select count(*) from public.exercise_logs where user_id=a),(select count(*) from public.user_exercise_capabilities where user_id=a),(select count(*) from public.user_training_plan_items where user_id=a)) INTO after_counts;
 IF checks<>4 OR before_counts IS DISTINCT FROM after_counts THEN RAISE EXCEPTION 'Isolation or fixture count failure';END IF;
END $qa$;
SELECT 'PASS 4 actual routine formats, unchanged stored prescription, ownership, idempotent adherence, sports isolation' AS result;
ROLLBACK;