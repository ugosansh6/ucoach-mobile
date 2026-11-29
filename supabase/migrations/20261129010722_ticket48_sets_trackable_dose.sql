-- #48: series are a structure; support existing trackable rep/time/distance doses.
-- Keep C2/C3/C4 calculation, role, equipment and safety unchanged.
DO $guard$
DECLARE def text; patched text;
BEGIN
 def:=pg_get_functiondef('public.c4_exercise_mechanic_profile_pre_deck_adaptive_v1(uuid,text,text,text,text,text)'::regprocedure);
 IF md5(def)<>'ac5c89bef820ec91c4b5f82bbd571ad3' THEN RAISE EXCEPTION 'Unexpected profile';END IF;
 patched:=replace(def,$old$  if v_mechanic='SETS_REPS' and not ('reps'=any(coalesce(e.tracking_modes,'{}'::text[]))) then
    v_compatible:=false;
    v_reasons:=v_reasons||jsonb_build_array('SETS_REPS_REQUIRES_REP_BASED_EXERCISE');
  end if;$old$,$new$  -- A series can prescribe repetitions, time or distance. Keep all other eligibility gates.
  if v_mechanic='SETS_REPS' and not (coalesce(e.tracking_modes,'{}'::text[]) && ARRAY['reps','time','distance']::text[]) then
    v_compatible:=false;
    v_reasons:=v_reasons||jsonb_build_array('SETS_REPS_REQUIRES_TRACKABLE_DOSE');
  end if;$new$);
 IF patched=def THEN RAISE EXCEPTION 'anchor';END IF; EXECUTE patched;
END $guard$;

