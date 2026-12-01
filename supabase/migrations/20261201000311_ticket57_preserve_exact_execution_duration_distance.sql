-- C3 has already simulated the solver range when C4 adds the execution target.
-- A single exact value should survive that projection. Ranges, explicit doses
-- and the existing lower bound keep their current handling.
DO $migration$
DECLARE
  definition text:=pg_get_functiondef('public.m72_execution_target_prescription(jsonb)'::regprocedure);
  previous text:='v_target:=round(((v_min+v_max)/2.0)/5.0)*5.0;';
  exact_or_existing text:=$body$v_target:=CASE WHEN v_min=v_max AND trunc(v_min)=v_min THEN v_min
        ELSE round(((v_min+v_max)/2.0)/5.0)*5.0 END;$body$;
BEGIN
  IF md5(definition)<>'51320f99257fb49ee5dbdd1db711cfff'
    OR length(definition)-length(replace(definition,previous,''))<>2*length(previous)
  THEN RAISE EXCEPTION 'Unexpected existing execution target definition'; END IF;

  EXECUTE replace(definition,previous,exact_or_existing);
END $migration$;
