-- #48: one-leg L-sit practice; preserve dose and tests.
DO $guard$
DECLARE def text; patched text; anchor text:='  if v_objective <> ''TEST'' then';
BEGIN
 def:=pg_get_functiondef('public.c4_skill_contract_v1(uuid,text,text,integer,text,text,jsonb)'::regprocedure);
 IF md5(def)<>'deac1eb423ba08a737a27f5a749c9ded' THEN RAISE EXCEPTION 'Unexpected skill contract';END IF;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Unexpected anchor';END IF;
 patched:=replace(def,anchor,$patch$  -- #48: one-leg hold stays one timed unit per set; change leg between sets.
  -- Tests and historical evidence are not reinterpreted.
  if v_objective <> 'TEST' and p_exercise_id in ('EX474','EX481')
    and v_target_seconds is not null and v_target_reps is null and v_target_distance is null
    and coalesce(p_base_prescription->>'duration_semantics','total')='total'
    and not (p_base_prescription?'execution_side_mode') then
    v_patch:=v_patch||'{"duration_semantics":"total","execution_side_mode":"alternate_sets"}'::jsonb;
  end if;
  if v_objective <> 'TEST' then$patch$);
 EXECUTE patched;
END $guard$;

