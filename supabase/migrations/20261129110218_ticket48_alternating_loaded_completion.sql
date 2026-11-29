-- #48: retain explicit series measurement semantics through the real completion path.
DO $guard$
DECLARE def text; anchor text; patched text;
BEGIN
 def:=pg_get_functiondef('public.gym_normalize_set_actuals_v1(jsonb)'::regprocedure);
 anchor:=$a$    'side',case when s->>'side' IN ('left','right') then s->>'side' else null end,$a$;
 IF md5(def)<>'fcf97e1f623982c79a096f6312e9d3c8' OR (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Unexpected normalization source'; END IF;
 EXECUTE replace(def,anchor,anchor||$a$
    -- Do not promote repaired legacy data to explicit alternating evidence.
    'execution_side_mode',case when s->>'execution_side_mode'='alternating'
      and jsonb_typeof(s->'set_index')='number' and (s->>'set_index')::numeric=trunc((s->>'set_index')::numeric)
      and (s->>'set_index')::numeric>0 and s->>'side' is null
      and (not (s?'reps') or s->'reps'='null'::jsonb or jsonb_typeof(s->'reps')='number')
      then 'alternating' else null end,
    'reps_semantics',case when s->>'execution_side_mode'='alternating' and s->>'reps_semantics'='total'
      and jsonb_typeof(s->'reps')='number' then 'total' else null end,
    'load_scope',case when s->>'load_scope' in ('per_implement','single_implement','total_external')
      and jsonb_typeof(s->'load_kg')='number' and (s->>'load_kg')::numeric>=0 then s->>'load_scope' else null end,$a$);
 def:=pg_get_functiondef('public.gym_enrich_completion_payload_v1(uuid,jsonb)'::regprocedure);
 anchor:=$a$      if v_rep_set is not null and jsonb_typeof(v_rep_set)='object' then$a$;
 IF md5(def)<>'85bdf46dfedb83d24660c5c243e36f7a' OR (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Unexpected enrichment source'; END IF;
 EXECUTE replace(def,anchor,$a$      -- Alternating history stays cumulative; the adapter qualifies a per-set reference.
      if v_wse.prescription_json->>'execution_side_mode'='alternating' then
        v_actual:=v_actual||jsonb_build_object('capability_observation_unit','confirmed_series_pending_comparison');
      elsif v_rep_set is not null and jsonb_typeof(v_rep_set)='object' then$a$);
END $guard$;

