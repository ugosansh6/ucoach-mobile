-- #48: direction is not anatomical laterality. Preserve physical repetition volume.
DO $guard$
DECLARE def text; patched text; anchor text;
BEGIN
 def:=pg_get_functiondef('public.exercise_repetition_execution_contract_v1(text)'::regprocedure);
 IF md5(def)<>'52034321dba52c79967bef292d17a3f5' THEN RAISE EXCEPTION 'Unexpected modality contract';END IF;
 patched:=replace(def,$x$  ELSE '{}'::jsonb END$x$,$x$  WHEN p_id IN ('EXW034','EXW039') THEN '{"direction_semantics":"total","execution_directions":["clockwise","counterclockwise"],"direction_instruction":"Répartir les répétitions dans les deux sens."}'::jsonb
  WHEN p_id='EXW035' THEN '{"direction_semantics":"total","execution_directions":["forward","backward"],"direction_instruction":"Répartir les répétitions vers l’avant et vers l’arrière."}'::jsonb
  ELSE '{}'::jsonb END$x$);
 IF patched=def THEN RAISE EXCEPTION 'Direction contract anchor';END IF; EXECUTE patched;

 def:=pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure);
 IF md5(def)<>'eb51262876023989b9eb54b09fac17be' THEN RAISE EXCEPTION 'Unexpected C2';END IF;
 anchor:='  -- A confirmed resolution';
 patched:=replace(def,anchor,$x$  -- Only qualified Composer preparation. Old per-side numbers already count two physical doses in C3.
  if upper(p_mechanic_key)='WARMUP' and p_stimulus->>'preparation_context'='composer_mobility_v1'
    and v_repetition_contract->>'direction_semantics'='total'
    and r->>'reps_semantics'='per_side' and jsonb_typeof(r->'reps_min')='number' and jsonb_typeof(r->'reps_max')='number'
    and not (r?'duration_seconds_min' or r?'distance_meters_min') then
    r:=r||v_repetition_contract||jsonb_build_object('reps_semantics','total','reps_min',(r->>'reps_min')::numeric*2,'reps_max',(r->>'reps_max')::numeric*2);
  end if;
$x$||anchor);
 IF patched=def THEN RAISE EXCEPTION 'C2 direction anchor';END IF; EXECUTE patched;

 def:=pg_get_functiondef('public.week_compile_composer_day_j_v1(uuid,uuid,date,integer,text[],text[],text)'::regprocedure);
 IF md5(def)<>'f4913f3bcff5b582c269aa685620e6fc' THEN RAISE EXCEPTION 'Unexpected compiler';END IF;
 anchor:='      -- Preserve explicit unit in structured strength';
 patched:=replace(def,anchor,$x$      if v_type='WARMUP' and v_solver->>'direction_semantics'='total' and v_pres->>'reps_semantics'='total' then
        v_pres:=(v_pres||jsonb_build_object('direction_semantics','total','execution_directions',v_solver->'execution_directions','direction_instruction',v_solver->'direction_instruction','text',(v_pres->>'text')||' au total · '||(v_solver->>'direction_instruction')))-ARRAY['target_rpe_min','target_rpe_max','target_duration_minutes'];
      end if;
$x$||anchor);
 IF patched=def THEN RAISE EXCEPTION 'Compiler direction anchor';END IF; EXECUTE patched;

 def:=pg_get_functiondef('public.week_composer_prescription_preview_v1(uuid,jsonb,text[])'::regprocedure);
 IF md5(def)<>'fd0680096f3ad939d2fd7779feb88248' THEN RAISE EXCEPTION 'Unexpected preview';END IF;
 anchor:=$x$'rest_between_sides_seconds',sol->'rest_between_sides_seconds')) ELSE '{}'::jsonb END);$x$;
 patched:=replace(def,anchor,$x$'rest_between_sides_seconds',sol->'rest_between_sides_seconds')) ELSE '{}'::jsonb END
       || CASE WHEN k='WARMUP' AND sol->>'direction_semantics'='total' THEN jsonb_build_object('direction_semantics','total','execution_directions',sol->'execution_directions','direction_instruction',sol->'direction_instruction') ELSE '{}'::jsonb END);$x$);
 IF patched=def THEN RAISE EXCEPTION 'Preview direction anchor';END IF; EXECUTE patched;

 def:=pg_get_functiondef('public.week_personal_program_prescription_v1(text,jsonb,text)'::regprocedure);
 IF md5(def)<>'9699942dc7f9dd712b2e6f0f8b693d6f' THEN RAISE EXCEPTION 'Unexpected authored contract';END IF;
 anchor:=$x$ IF p_id in ('EX474','EX481') AND mode='time' THEN$x$;
 patched:=replace(def,anchor,$x$ IF mode='reps' AND v_repetition_contract->>'direction_semantics'='total' AND r->>'reps_semantics'='total' THEN
  r:=r||v_repetition_contract;
  label:=label||' au total · '||(v_repetition_contract->>'direction_instruction');
 END IF;
$x$||anchor);
 IF patched=def THEN RAISE EXCEPTION 'Authored direction anchor';END IF; EXECUTE patched;
 def:=pg_get_functiondef('public.c4_non_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure);
 IF md5(def)<>'27d91278d32993a08573fbcc91948f2c' THEN RAISE EXCEPTION 'Unexpected warmup swap';END IF;
 anchor:=$x$v_pres:=v_pres||jsonb_build_object('text',public.c4_prescription_text(v_pres)||case when v_pres->>'duration_semantics'='per_side' or v_pres->>'distance_semantics'='per_side' then ' par côté' else '' end);$x$;
 patched:=replace(def,anchor,$x$v_pres:=v_pres||jsonb_build_object('text',public.c4_prescription_text(v_pres)||case when v_pres->>'direction_semantics'='total' then ' au total · '||(v_pres->>'direction_instruction') when v_pres->>'duration_semantics'='per_side' or v_pres->>'distance_semantics'='per_side' then ' par côté' else '' end);$x$);
 IF patched=def THEN RAISE EXCEPTION 'Swap direction anchor';END IF; EXECUTE patched;
END $guard$;

