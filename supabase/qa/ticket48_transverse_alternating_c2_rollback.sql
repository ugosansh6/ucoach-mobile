BEGIN;
DO $qa$
DECLARE def text; patched text; s record; n int:=0; altered int:=0; x jsonb; e jsonb; u uuid:='00000000-0000-4000-8000-000000000048'; report jsonb:='{}';
BEGIN
 def:=pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure);
 IF md5(def)<>'b910cc8e6a15de79fb74b12579794492' THEN RAISE EXCEPTION 'Unexpected C2 source';END IF;
 CREATE TEMP TABLE t48_baseline ON COMMIT DROP AS
 SELECT ex.id,mm.mechanic,public.c2_solver_prescription(u,ex.id,'{}',mm.mechanic,'MAINTAIN','[]') dose
 FROM public.exercises ex CROSS JOIN (SELECT DISTINCT mechanic_key mechanic FROM public.workout_mechanic_composition_contracts WHERE active UNION SELECT unnest(ARRAY['WARMUP','SKILL','STRENGTH','TABATA'])) mm;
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
 FOR s IN SELECT * FROM t48_baseline LOOP
  x:=public.c2_solver_prescription(u,s.id,'{}',s.mechanic,'MAINTAIN','[]');
  e:=s.dose;
  IF s.id IN ('EX153','EX517','EX166','EX518','EXW008') AND e->>'reps_semantics'='total' AND e?'reps_min' AND e?'reps_max' AND NOT(e?'duration_seconds_min' OR e?'distance_meters_min') THEN
   e:=e||'{"execution_side_mode":"alternating"}'::jsonb;
  END IF;
  IF x IS DISTINCT FROM e THEN RAISE EXCEPTION 'Unexpected delta % %',s.id,s.mechanic;END IF;
  IF x IS DISTINCT FROM s.dose THEN
   IF public.c3_unit_estimate(s.id,x,'c3-sim-default') IS DISTINCT FROM public.c3_unit_estimate(s.id,s.dose,'c3-sim-default') THEN RAISE EXCEPTION 'C3 change % %',s.id,s.mechanic;END IF;
   altered:=altered+1;
  END IF;
  n:=n+1;
 END LOOP;
 PERFORM set_config('qa.report',jsonb_build_object('checked',n,'changed',altered,'unchanged',n-altered,'mechanics',(SELECT count(DISTINCT mechanic) FROM t48_baseline),'source_after',md5(pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure)))::text,true);
END $qa$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;
