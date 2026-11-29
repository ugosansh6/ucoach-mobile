-- #48: propagate explicit catalogue load scope even if numeric load is unconfirmed.
DO $guard$
DECLARE def text; patched text; anchor text:='  return r;';
BEGIN
 def:=pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure);
 IF md5(def)<>'817a89935f6eae9cede48e998eeebda8' OR (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Unexpected C2 source';END IF;
 patched:=replace(def,'  v_band jsonb;','  v_band jsonb; v_declared_load_scope text;');
 patched:=replace(patched,anchor,$body$  -- A unique explicit catalogue scope is an input contract, not a confirmed load.
  if not (r?'load_scope') and not (r?'load_kg') and coalesce(r->'tracking_modes','[]'::jsonb)?'load' then
    select min(els.load_scope) into v_declared_load_scope
    from public.exercise_load_semantics els where els.exercise_id=p_exercise_id
    having count(*)=1;
    if v_declared_load_scope in ('per_implement','single_implement','total_external') then
      r:=r||jsonb_build_object('load_scope',v_declared_load_scope);
    end if;
  end if;
  return r;$body$);
 IF patched=def OR patched NOT LIKE '%v_declared_load_scope text;%' THEN RAISE EXCEPTION 'Unexpected C2 anchors';END IF;
 EXECUTE patched;
 def:=pg_get_functiondef('public.week_compile_composer_day_j_v1(uuid,uuid,date,integer,text[],text[],text)'::regprocedure);
 anchor:='      -- Numeric loads only from confirmed engine prescriptions (never inferred).';
 IF md5(def)<>'fd0d06403417f5376ee790050e4f9110' OR (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Unexpected Composer source';END IF;
 EXECUTE replace(def,anchor,$body$      -- Preserve explicit unit in structured strength even without confirmed kg.
      if v_type='STRENGTH' and v_solver->>'load_scope' in ('per_implement','single_implement','total_external') then
        v_pres:=v_pres||jsonb_build_object('load_scope',v_solver->'load_scope');
      end if;
      -- Numeric loads only from confirmed engine prescriptions (never inferred).$body$);
END $guard$;

