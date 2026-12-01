-- #57.1: honor exact target-only prescriptions in the existing estimator and label.
-- No changes to solver ranges, specialized mechanics, preparation or historical records.
DO $patch$
DECLARE d text;
BEGIN
  d:=pg_get_functiondef('public.c3_unit_estimate(text,jsonb,text)'::regprocedure);
  if md5(d)<>'4366d9d9acbbe1356ad950d33012362e' then raise exception 'Unexpected definition: c3_unit_estimate'; end if;
  d:=replace(d,$before$v_reps_min is not null or v_reps_max is not null then$before$,$after$v_reps_min is not null or v_reps_max is not null
     or (v_use_target and not (p_prescription ? 'execution_target_count')
       and jsonb_typeof(p_prescription->'execution_target_reps')='number'
       and (p_prescription->>'execution_target_reps')::numeric>0) then$after$);
  d:=replace(d,$before$v_duration_min is not null or v_duration_max is not null then$before$,$after$v_duration_min is not null or v_duration_max is not null
     or (v_use_target and not (p_prescription ? 'execution_target_count')
       and jsonb_typeof(p_prescription->'execution_target_duration_seconds')='number'
       and (p_prescription->>'execution_target_duration_seconds')::numeric>0) then$after$);
  d:=replace(d,$before$v_distance_min is not null or v_distance_max is not null then$before$,$after$v_distance_min is not null or v_distance_max is not null
     or (v_use_target and not (p_prescription ? 'execution_target_count')
       and jsonb_typeof(p_prescription->'execution_target_distance_meters')='number'
       and (p_prescription->>'execution_target_distance_meters')::numeric>0) then$after$);
  execute d;
  d:=pg_get_functiondef('public.c4_prescription_text(jsonb)'::regprocedure);
  if md5(d)<>'8c1670e7e560f8e54b0f6078080d3cb1' then raise exception 'Unexpected definition: c4_prescription_text'; end if;
  d:=replace(d,$before$begin
  a:=coalesce$before$,$after$begin
  -- Display-only normalization for a compiled exact target without solver bounds.
  -- Do not reinterpret a specialized count, fixed mechanic, or preparation prescription.
  if upper(coalesce(p->>'block_mechanic',p->>'mechanic','')) in ('AMRAP','EMOM','FOR_TIME','CIRCUIT','STRENGTH','SETS_REPS','EVERY_X_MINUTES','ODD_EVEN')
    and p->>'execution_target_version'='m7.2-execution-target-v1'
    and not (p ? 'preparation_execution_version' or p ? 'target_range_max' or p ? 'execution_target_count')
    and not (p ?| array['reps_min','reps_max','duration_seconds_min','duration_seconds_max','distance_meters_min','distance_meters_max']) then
    if jsonb_typeof(p->'execution_target_reps')='number' and (p->>'execution_target_reps')::numeric>0 then
      p:=p||jsonb_build_object('reps_min',p->'execution_target_reps','reps_max',p->'execution_target_reps');
    elsif jsonb_typeof(p->'execution_target_duration_seconds')='number' and (p->>'execution_target_duration_seconds')::numeric>0 then
      p:=p||jsonb_build_object('duration_seconds_min',p->'execution_target_duration_seconds','duration_seconds_max',p->'execution_target_duration_seconds');
    elsif jsonb_typeof(p->'execution_target_distance_meters')='number' and (p->>'execution_target_distance_meters')::numeric>0 then
      p:=p||jsonb_build_object('distance_meters_min',p->'execution_target_distance_meters','distance_meters_max',p->'execution_target_distance_meters');
    end if;
  end if;
  a:=coalesce$after$);
  execute d;
END $patch$;
DO $qa$
DECLARE q record; p jsonb; u jsonb; ref jsonb; c jsonb; f jsonb; s jsonb;
BEGIN
 FOR q IN SELECT * FROM (VALUES
 ('EX511','duration_seconds',13,'13 sec','total'),
 ('EX098','duration_seconds',14,'14 sec','per_side'),
 ('EX311','distance_meters',237,'237 m','total'),
 ('EX006','reps',7,'7 reps par côté','per_side')
 ) x(id,unit,n,label,scope) LOOP
   p:=jsonb_build_object('mechanic','SETS_REPS','execution_target_'||q.unit,q.n,
     case q.unit when 'duration_seconds' then 'duration_semantics' when 'distance_meters' then 'distance_semantics' else 'reps_semantics' end,q.scope);
   p:=public.m72_execution_target_prescription(p);
   u:=public.c3_unit_estimate(q.id,p,'c3-sim-default');
   ref:=public.c3_unit_estimate(q.id,p||jsonb_build_object(q.unit||'_min',q.n,q.unit||'_max',q.n),'c3-sim-default');
   IF u IS DISTINCT FROM ref OR public.c4_prescription_text(p) IS DISTINCT FROM q.label
   THEN RAISE EXCEPTION 'Exact scalar-only contract mismatch: %, %, %',q,p,u; END IF;
 END LOOP;
 c:='{"mechanic":"EMOM","exercises":[{"exercise_id":"EX511","prescription":{"execution_target_duration_seconds":51}}]}';
 s:=public.c3_simulate_candidate_wod_raw(c,'{}',45,8,'c3-sim-default');
 f:=public.c4_finalize_candidate_pre_m84(c,'{}',45,8,'c4-final-default','c3-sim-default');
 IF s->>'status' IS DISTINCT FROM 'INFEASIBLE' OR (s#>>'{mechanic_projection,emom_max_station_work_seconds}')::numeric IS DISTINCT FROM 51::numeric
    OR f#>>'{c4_final,feasible}' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'Target-only EMOM guard failed: %, %',s,f; END IF;
 -- No change to a fixed mechanic's own scheduling basis or preparation ranges.
 u:=public.c3_unit_estimate('EX511','{"execution_target_duration_seconds":13,"mechanic":"HIIT"}','c3-sim-default');
 IF u->>'estimate_basis' IS DISTINCT FROM 'fallback_20_seconds' THEN RAISE EXCEPTION 'Fixed mechanic unexpectedly reinterpreted'; END IF;
 u:=public.c3_unit_estimate('EX511','{"execution_target_duration_seconds":13,"duration_seconds_min":12,"duration_seconds_max":13,"preparation_execution_version":"preparation-execution-v1"}','c3-sim-default');
 IF (u->>'duration_seconds')::numeric IS DISTINCT FROM 12.5::numeric THEN RAISE EXCEPTION 'Preparation range changed'; END IF;
 u:=public.c3_unit_estimate('EX432','{"execution_target_count":16,"count_unit":"pas","count_semantics":"total","execution_target_reps":8}','c3-sim-default');
 IF u->>'count_total' IS DISTINCT FROM '16.00' OR u?'reps_total' THEN RAISE EXCEPTION 'Count unexpectedly reinterpreted: %',u; END IF;
END $qa$;
