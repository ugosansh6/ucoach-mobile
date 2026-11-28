-- #48 P4 #52: actual routine storage and realization; all synthetic fixtures rolled back.
BEGIN;
DO $qa$
DECLARE a uuid:='00000000-0000-4000-8000-000000000048'; b uuid:='00000000-0000-4000-8000-000000000049'; rid uuid; e jsonb:='[{"name":"Side plank","exercise_id":"EX098","sets":3,"duration_seconds":30,"execution_side_mode":"successive","duration_semantics":"per_side","rest_between_sides_seconds":5},{"name":"Mouvement personnel","exercise_id":null,"sets":2,"reps":6,"execution_side_mode":"single_side","execution_side":"right","reps_semantics":"total"}]'; before_counts jsonb; after_counts jsonb; n int;
BEGIN
 INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at)
 VALUES(a,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-routine-a@example.invalid',now(),now()),(b,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-routine-b@example.invalid',now(),now());
 SELECT jsonb_build_array((select count(*) from public.workout_sessions where user_id=a),(select count(*) from public.exercise_logs where user_id=a),(select count(*) from public.user_exercise_capabilities where user_id=a),(select count(*) from public.user_training_plan_items where user_id=a)) INTO before_counts;
 PERFORM set_config('request.jwt.claim.sub',a::text,true);
 PERFORM set_config('role','authenticated',true);
 INSERT INTO public.user_routines(name,category,mechanic,parameters,planned_minutes,exercises)
 VALUES('QA latéralité','PHYSIO','SETS_REPS','{}',10,e) RETURNING id INTO rid;
 IF (select exercises from public.user_routines where id=rid) IS DISTINCT FROM e THEN RAISE EXCEPTION 'Side metadata lost';END IF;
 BEGIN UPDATE public.user_routines SET planned_minutes=1 WHERE id=rid; RAISE EXCEPTION 'Overlong hold accepted';EXCEPTION WHEN check_violation THEN null;END;
 BEGIN UPDATE public.user_routines SET exercises=jsonb_set(e,'{1,execution_side}','"both"') WHERE id=rid; RAISE EXCEPTION 'Invalid fixed side accepted';EXCEPTION WHEN check_violation THEN null;END;
 INSERT INTO public.user_routine_realizations(routine_id,local_date) VALUES(rid,current_date) ON CONFLICT DO NOTHING;
 INSERT INTO public.user_routine_realizations(routine_id,local_date) VALUES(rid,current_date) ON CONFLICT DO NOTHING;
 SELECT count(*) INTO n FROM public.user_routine_realizations WHERE routine_id=rid;
 IF n<>1 THEN RAISE EXCEPTION 'Duplicate realization';END IF;
 PERFORM set_config('request.jwt.claim.sub',b::text,true);
 IF EXISTS(SELECT 1 FROM public.user_routines WHERE id=rid) OR EXISTS(SELECT 1 FROM public.user_routine_realizations WHERE routine_id=rid) THEN RAISE EXCEPTION 'RLS leak';END IF;
 UPDATE public.user_routines SET name='Unauthorized' WHERE id=rid;
 GET DIAGNOSTICS n=ROW_COUNT;IF n<>0 THEN RAISE EXCEPTION 'Cross-account modification';END IF;
 BEGIN INSERT INTO public.user_routine_realizations(routine_id,local_date) VALUES(rid,current_date); RAISE EXCEPTION 'Cross-account realization accepted';EXCEPTION WHEN insufficient_privilege OR foreign_key_violation THEN null;END;
 PERFORM set_config('role','postgres',true);
 SELECT jsonb_build_array((select count(*) from public.workout_sessions where user_id=a),(select count(*) from public.exercise_logs where user_id=a),(select count(*) from public.user_exercise_capabilities where user_id=a),(select count(*) from public.user_training_plan_items where user_id=a)) INTO after_counts;
 IF before_counts IS DISTINCT FROM after_counts THEN RAISE EXCEPTION 'Routine contaminated sports engine';END IF;
END $qa$;
SELECT 'PASS real side routine persistence, strict budget, RLS, idempotent realization, zero new sports rows' AS result;
ROLLBACK;