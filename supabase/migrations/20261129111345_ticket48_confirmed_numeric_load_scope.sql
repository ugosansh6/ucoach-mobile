-- #48: transport the explicit scope of a confirmed numeric load; preserve weight and capacity thresholds.
DO $guard$
DECLARE def text; anchor text:='  -- A unique explicit catalogue scope is an input contract, not a confirmed load.';
BEGIN
 def:=pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure);
 IF md5(def)<>'53f012ccee7e00ff283cd67cc9e74243' OR (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Unexpected C2 source';END IF;
 EXECUTE replace(def,anchor,$scope$  -- A confirmed resolution already identifies the actual implement and scope.
  if not (r?'load_scope') and jsonb_typeof(r->'load_kg')='number'
    and r#>>'{load_resolution,confirmed}'='true'
    and r#>'{load_resolution,load_kg}'=r->'load_kg'
    and r#>>'{load_resolution,load_scope}' in ('per_implement','single_implement','total_external') then
    r:=r||jsonb_build_object('load_scope',r#>'{load_resolution,load_scope}');
  end if;
  -- A unique explicit catalogue scope is an input contract, not a confirmed load.$scope$);
END $guard$;

