BEGIN;
DO $qa$
DECLARE d jsonb:='{"name":"Déplacement","exercise_id":null,"sets":3,"distance_meters":20,"distance_semantics":"per_side","execution_side_mode":"successive","rest_between_sides_seconds":30}'; a jsonb; i jsonb:='{"name":"Planche","exercise_id":"EX098","tabata_block":1,"execution_side_mode":"alternate_sets","duration_semantics":"total"}';
BEGIN
 IF NOT public.routine_configuration_valid_v5('SETS_REPS','{}',jsonb_build_array(d),1) THEN RAISE EXCEPTION 'Distance rejected';END IF;
 IF public.routine_configuration_valid_v5('SETS_REPS','{}',jsonb_build_array(d||'{"rest_between_sides_seconds":90}'),1) OR public.routine_configuration_valid_v5('SETS_REPS','{}',jsonb_build_array(d||'{"reps":4}'),10) THEN RAISE EXCEPTION 'Bad distance accepted';END IF;
 a:=(d-ARRAY['rest_between_sides_seconds'])||'{"execution_side_mode":"alternate_sets","distance_semantics":"total"}';
 IF NOT public.routine_configuration_valid_v5('SETS_REPS','{}',jsonb_build_array(a),1) OR public.routine_configuration_valid_v5('SETS_REPS','{}',jsonb_build_array(a||'{"distance_semantics":"per_side"}'),1) THEN RAISE EXCEPTION 'Alternate set scope';END IF;
 IF NOT public.routine_configuration_valid_v5('TABATA','{"blocks":1,"work_seconds":20,"rest_seconds":10}',jsonb_build_array(i),4) OR public.routine_configuration_valid_v5('TABATA','{"blocks":1,"work_seconds":20,"rest_seconds":10}',jsonb_build_array(i||'{"execution_side_mode":"successive","duration_semantics":"per_side"}'),4) THEN RAISE EXCEPTION 'Fixed cycle scope';END IF;
 IF NOT public.routine_configuration_valid_v5('HIIT','{"rounds":2,"work_seconds":40,"rest_seconds":20}',jsonb_build_array((i-'tabata_block')||'{"execution_side_mode":"single_side","execution_side":"right"}'),2) OR public.routine_configuration_valid_v5('HIIT','{"rounds":2,"work_seconds":40,"rest_seconds":20}',jsonb_build_array((i-'tabata_block')||'{"execution_side_mode":"single_side","execution_side":"both"}'),2) THEN RAISE EXCEPTION 'HIIT side scope';END IF;
 IF public.routine_configuration_valid_v5('TABATA','{"blocks":1,"work_seconds":20,"rest_seconds":10}',jsonb_build_array(i||'{"rest_between_sides_seconds":5}'),4) THEN RAISE EXCEPTION 'Extra rest accepted';END IF;
 IF EXISTS(select 1 from public.user_routines where not public.routine_configuration_valid_v5(mechanic,parameters,exercises,planned_minutes)) THEN RAISE EXCEPTION 'Existing routine incompatible';END IF;
END $qa$;
SELECT 'PASS routine v5 distance, alternate series, fixed side intervals, limits, legacy' AS result;
ROLLBACK;