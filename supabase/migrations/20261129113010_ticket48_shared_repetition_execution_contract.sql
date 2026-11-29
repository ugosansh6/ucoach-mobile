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

