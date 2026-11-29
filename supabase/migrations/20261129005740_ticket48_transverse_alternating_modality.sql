-- #48: approved alternating movement modalities independent of workout mechanic.
-- Preserve the solver's physical repetition quantity and existing eligibility.
DO $guard$
DECLARE def text; patched text;
BEGIN
 def:=pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure);
 IF md5(def)<>'b910cc8e6a15de79fb74b12579794492' THEN RAISE EXCEPTION 'Unexpected C2 source';END IF;
 patched:=replace(def,$old$  -- Approved continuous alternating preparation; retain the exact total dose.
  -- No new modes in fixed intervals or WOD mechanics.
  if upper(p_mechanic_key)='WARMUP' and p_exercise_id in ('EX166','EX518','EXW008')
    and r->>'reps_semantics'='total' and r?'reps_min' and r?'reps_max'
    and not (r?'duration_seconds_min' or r?'distance_meters_min') then
    r:=r||'{"execution_side_mode":"alternating"}'::jsonb;
  end if;
$old$,'');
 patched:=replace(patched,$old$  -- #48: preserve total repetitions, specify alternating Step-up only in supported manual WOD mechanics.
  if upper(p_mechanic_key) in ('AMRAP','FOR_TIME','CIRCUIT') and p_exercise_id in ('EX153','EX517')
     and r->>'reps_semantics'='total' and r?'reps_min' and r?'reps_max'
     and not (r?'duration_seconds_min' or r?'distance_meters_min') then
    r:=r||'{"execution_side_mode":"alternating"}'::jsonb;
  end if;
$old$,$new$  -- #48: reviewed movement modality, independent of mechanic.
  -- Do not infer the execution mode from anatomical movement_side.
  if p_exercise_id in ('EX153','EX517','EX166','EX518','EXW008')
     and r->>'reps_semantics'='total' and r?'reps_min' and r?'reps_max'
     and not (r?'duration_seconds_min' or r?'distance_meters_min') then
    r:=r||'{"execution_side_mode":"alternating"}'::jsonb;
  end if;
$new$);
 IF patched=def OR patched LIKE '%only in supported manual WOD%' OR patched LIKE '%Approved continuous alternating preparation%' THEN RAISE EXCEPTION 'Anchor mismatch';END IF;
 EXECUTE patched;
END $guard$;

