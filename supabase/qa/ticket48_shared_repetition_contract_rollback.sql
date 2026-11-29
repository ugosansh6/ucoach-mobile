BEGIN;
CREATE TEMP TABLE qa_auto ON COMMIT DROP AS SELECT e.id,m.mechanic,public.c2_solver_prescription(NULL,e.id,'{}',m.mechanic,'MAINTAIN','[]') old FROM public.exercises e CROSS JOIN (SELECT DISTINCT mechanic_key mechanic FROM public.workout_mechanic_composition_contracts WHERE active UNION SELECT unnest(ARRAY['WARMUP','SKILL','STRENGTH','TABATA'])) m;
CREATE TEMP TABLE qa_manual(id text,mode text,block text,dose jsonb,old jsonb) ON COMMIT DROP;
DO $baseline$
DECLARE e record; b text; m text; d jsonb; r jsonb;
BEGIN
 FOR e IN SELECT id,tracking_modes,warmup_eligible FROM public.exercises LOOP
  FOR b IN SELECT unnest(ARRAY['STRENGTH','WARMUP']) LOOP
   FOR m IN SELECT unnest(ARRAY['reps','time']) LOOP
    IF (b='WARMUP' AND NOT e.warmup_eligible) OR NOT (m=ANY(e.tracking_modes)) OR (m='reps' AND e.id='EX583') THEN CONTINUE;END IF;
    d:=jsonb_build_object('sets',3,'rest_seconds',30,'target',7,'mode',m);
    r:=public.week_personal_program_prescription_v1(e.id,d,b);
    INSERT INTO qa_manual VALUES(e.id,m,b,d,r);
   END LOOP;
  END LOOP;
 END LOOP;
END $baseline$;
-- #48: one reviewed repetition modality contract shared by automatic and authored prescriptions.
CREATE FUNCTION public.exercise_repetition_execution_contract_v1(p_id text)
RETURNS jsonb LANGUAGE sql IMMUTABLE SET search_path TO 'public' AS $$
 SELECT CASE
  WHEN p_id IN ('EX153','EX517','EX166','EX518','EXW008') THEN '{"mode":"alternating","automatic_scope":"total","solver_input_scope":"total"}'::jsonb
  WHEN p_id IN ('EX586','EX587') THEN '{"mode":"alternating","automatic_scope":"per_side","solver_input_scope":"per_side","authored_scope_choice":true}'::jsonb
  WHEN p_id='EX588' THEN '{"mode":"alternating","automatic_scope":"per_side","solver_input_scope":"total","authored_scope_choice":true}'::jsonb
  ELSE '{}'::jsonb END
$$;
DO $guard$
DECLARE def text; patched text; a text; b text; v_start int; v_end int;
BEGIN
 def:=pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure);
 IF md5(def)<>'a83791dc86ec656c83cc40ae5c57744d' THEN RAISE EXCEPTION 'Unexpected C2 source';END IF;
 patched:=replace(def,'  v_band jsonb; v_declared_load_scope text;','  v_band jsonb; v_declared_load_scope text; v_repetition_contract jsonb;');
 v_start:=strpos(patched,'  -- #48: reviewed movement modality');v_end:=strpos(patched,'  -- A confirmed resolution');
 IF v_start<=0 OR v_end<=v_start THEN RAISE EXCEPTION 'C2 modality anchors'; END IF;
 patched:=substring(patched from 1 for v_start-1)||$rule$  -- Modality and dose are independent. Automatic scope is an explicit reviewed catalogue rule.
  v_repetition_contract:=public.exercise_repetition_execution_contract_v1(p_exercise_id);
  if v_repetition_contract->>'mode'='alternating'
    and r->>'reps_semantics'=v_repetition_contract->>'solver_input_scope'
    and r?'reps_min' and r?'reps_max'
    and (v_repetition_contract->>'solver_input_scope'='per_side' or not (r?'duration_seconds_min' or r?'distance_meters_min')) then
    r:=r||jsonb_build_object('execution_side_mode','alternating','reps_semantics',v_repetition_contract->>'automatic_scope');
  end if;
$rule$||substring(patched from v_end);
 v_start:=strpos(patched,'  if p_exercise_id in (''EX586'',''EX587'')');v_end:=strpos(patched,'  return r;');
 IF v_start<=0 OR v_end<=v_start OR patched NOT LIKE '%v_repetition_contract jsonb;%' THEN RAISE EXCEPTION 'C2 final anchors';END IF;
 patched:=substring(patched from 1 for v_start-1)||substring(patched from v_end);
 EXECUTE patched;
 def:=pg_get_functiondef('public.week_personal_program_prescription_v1(text,jsonb,text)'::regprocedure);
 IF md5(def)<>'e7ad9961565de52d98fd6fb2cc2012f0' THEN RAISE EXCEPTION 'Unexpected authored source'; END IF;
 patched:=replace(def,'trans numeric; label text;','trans numeric; label text; v_repetition_contract jsonb; v_load_scope text;');
 a:=' IF p_block=''WARMUP'' AND (NOT e.warmup_eligible';
 IF (length(def)-length(replace(def,a,'')))/length(a)<>1 THEN RAISE EXCEPTION 'Authored scope anchor';END IF;
 patched:=replace(patched,a,$rule$ v_repetition_contract:=public.exercise_repetition_execution_contract_v1(p_id);
 -- The manual target remains total unless the author explicitly selects per-side on a new variant.
 IF mode='reps' AND v_repetition_contract->>'authored_scope_choice'='true' THEN
  v_default_side:=CASE WHEN p_dose->'per_side'='true'::jsonb THEN 'per_side' ELSE 'total' END;
 END IF;
 IF p_block='WARMUP' AND (NOT e.warmup_eligible$rule$);
 a:=' IF p_id in (''EX474'',''EX481'') AND mode=''time'' THEN';
 IF (length(def)-length(replace(def,a,'')))/length(a)<>1 THEN RAISE EXCEPTION 'Authored modality anchor';END IF;
 patched:=replace(patched,a,$rule$ IF mode='reps' AND v_repetition_contract->>'mode'='alternating' THEN
  r:=r||jsonb_build_object('execution_side_mode','alternating');
  IF NOT coalesce(sides,false) THEN label:=label||' au total'; END IF;
  label:=label||' · alterner les côtés';
  IF 'load'=ANY(e.tracking_modes) THEN
   SELECT min(s.load_scope) INTO v_load_scope FROM public.exercise_load_semantics s WHERE s.exercise_id=p_id HAVING count(*)=1;
   IF v_load_scope IN ('per_implement','single_implement','total_external') THEN r:=r||jsonb_build_object('load_scope',v_load_scope); END IF;
  END IF;
 END IF;
 IF p_id in ('EX474','EX481') AND mode='time' THEN$rule$);
 IF patched=def OR patched NOT LIKE '%v_repetition_contract jsonb;%' THEN RAISE EXCEPTION 'Authored anchors';END IF;
 EXECUTE patched;
END $guard$;

DO $test$
DECLARE x record; r jsonb; expected jsonb; mode jsonb; n int:=0; changed int:=0; v text; s jsonb; pairs int:=0; report jsonb:='[]';
BEGIN
 IF EXISTS(SELECT 1 FROM qa_auto a WHERE old IS DISTINCT FROM public.c2_solver_prescription(NULL,a.id,'{}',a.mechanic,'MAINTAIN','[]')) THEN RAISE EXCEPTION 'Automatic dose drift';END IF;
 FOR x IN SELECT * FROM qa_manual LOOP
  r:=public.week_personal_program_prescription_v1(x.id,x.dose,x.block);expected:=x.old;
  mode:=public.exercise_repetition_execution_contract_v1(x.id);
  IF x.mode='reps' AND mode->>'mode'='alternating' THEN
   expected:=expected||jsonb_build_object('execution_side_mode','alternating','text',(expected->>'text')||CASE WHEN expected->>'reps_semantics'='total' THEN ' au total' ELSE '' END||' · alterner les côtés');
   IF x.id IN ('EX586','EX587') THEN expected:=expected||'{"load_scope":"per_implement"}'::jsonb;END IF;
   changed:=changed+1;
  END IF;
  IF r IS DISTINCT FROM expected THEN RAISE EXCEPTION 'Manual dose drift % % % %',x.id,x.block,x.old,r;END IF;
  n:=n+1;
 END LOOP;
 FOR v IN SELECT unnest(ARRAY['EX586','EX587','EX588']) LOOP
  FOR x IN SELECT * FROM (VALUES (true,'per_side'),(false,'total')) t(per_side,scope) LOOP
   r:=public.week_personal_program_prescription_v1(v,jsonb_build_object('sets',3,'rest_seconds',30,'target',7,'mode','reps','per_side',x.per_side),CASE WHEN v='EX588' THEN 'WARMUP' ELSE 'STRENGTH' END);
   IF NOT r @> jsonb_build_object('reps_semantics',x.scope,'execution_target_reps',7,'execution_side_mode','alternating') THEN RAISE EXCEPTION 'Explicit author scope lost % %',v,r;END IF;
   s:=public.c3_unit_estimate(v,r,'c3-sim-default');
   IF (s->>'reps_total')::numeric IS DISTINCT FROM (CASE WHEN x.per_side THEN 14 ELSE 7 END)::numeric THEN RAISE EXCEPTION 'Physical volume wrong';END IF;
   pairs:=pairs+1;
  END LOOP;
 END LOOP;
 PERFORM set_config('qa.report',jsonb_build_object('auto_unchanged',(SELECT count(*) FROM qa_auto),'manual_checked',n,'manual_annotations',changed,'explicit_scope_checks',pairs)::text,true);
END $test$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;