BEGIN;
DO $qa$
DECLARE hold jsonb:='{"name":"Side plank","exercise_id":"EX098","sets":3,"duration_seconds":30,"execution_side_mode":"successive","duration_semantics":"per_side","rest_between_sides_seconds":5}'; single jsonb; alt jsonb;
BEGIN
 single:=(hold-ARRAY['rest_between_sides_seconds'])||'{"execution_side_mode":"single_side","execution_side":"right","duration_semantics":"total"}';
 alt:='{"name":"Alterné","exercise_id":null,"sets":3,"reps":6,"reps_semantics":"per_side","execution_side_mode":"alternating"}';
 IF NOT public.routine_configuration_valid_v4('SETS_REPS','{}',jsonb_build_array(hold),2) OR public.routine_configuration_valid_v4('SETS_REPS','{}',jsonb_build_array(hold),1) THEN RAISE EXCEPTION 'Time budget mismatch';END IF;
 IF NOT public.routine_configuration_valid_v4('SETS_REPS','{}',jsonb_build_array(single),1) OR NOT public.routine_configuration_valid_v4('SETS_REPS','{}',jsonb_build_array(alt),1) THEN RAISE EXCEPTION 'Valid modes refused';END IF;
 IF public.routine_configuration_valid_v4('SETS_REPS','{}',jsonb_build_array(hold||'{"execution_side_mode":"single_side","execution_side":"left"}'),10) OR public.routine_configuration_valid_v4('SETS_REPS','{}',jsonb_build_array(hold||'{"execution_side_mode":"alternating"}'),10) THEN RAISE EXCEPTION 'Invalid mode accepted';END IF;
 IF NOT public.routine_configuration_valid_v4('CIRCUIT','{"rounds":2,"rest_seconds":15}',jsonb_build_array(hold||'{"sets":1}'),2) OR public.routine_configuration_valid_v4('CIRCUIT','{"rounds":2,"rest_seconds":15}',jsonb_build_array(hold||'{"sets":2}'),10) THEN RAISE EXCEPTION 'Circuit mismatch';END IF;
 IF public.routine_configuration_valid_v4('TABATA','{"blocks":1,"work_seconds":20,"rest_seconds":10}',jsonb_build_array(hold||'{"tabata_block":1}'),4) OR NOT public.routine_configuration_valid_v4('TABATA','{"blocks":1,"work_seconds":20,"rest_seconds":10}','[{"name":"Libre","exercise_id":null,"tabata_block":1}]',4) THEN RAISE EXCEPTION 'Fixed format changed';END IF;
 IF EXISTS(select 1 from public.user_routines where public.routine_configuration_valid_v4(mechanic,parameters,exercises,planned_minutes) is distinct from public.routine_configuration_valid_v3(mechanic,parameters,exercises,planned_minutes)) THEN RAISE EXCEPTION 'Legacy changed';END IF;
END $qa$;
SELECT 'PASS routine v4 scope, budget, circuit, fixed intervals, all existing rows' AS result;
ROLLBACK;