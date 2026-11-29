-- #48 P4 complementary activation: alternating total Step-up, only AMRAP/FOR_TIME/CIRCUIT.
-- Keep existing ID, physical dose, C3 cost, capacity family, and all other mechanics.
DO $guard$
DECLARE def text; anchor text:='  return r;'; patched text;
BEGIN
  def:=pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure);
  IF md5(def) IS DISTINCT FROM 'd1bca86b6e071a4e30560f0a426931a3' THEN
    RAISE EXCEPTION 'Unexpected source definition for #48 Step-up activation';
  END IF;
  IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN
    RAISE EXCEPTION 'Unexpected return anchor';
  END IF;
  patched:=replace(def,anchor,$patch$  -- #48: preserve total repetitions, specify alternating Step-up only in supported manual WOD mechanics.
  if upper(p_mechanic_key) in ('AMRAP','FOR_TIME','CIRCUIT') and p_exercise_id in ('EX153','EX517')
     and r->>'reps_semantics'='total' and r?'reps_min' and r?'reps_max'
     and not (r?'duration_seconds_min' or r?'distance_meters_min') then
    r:=r||'{"execution_side_mode":"alternating"}'::jsonb;
  end if;
  return r;$patch$);
  EXECUTE patched;
END $guard$;
