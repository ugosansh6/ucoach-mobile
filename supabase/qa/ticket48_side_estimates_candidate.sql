-- #48, candidate ONLY, no public function replacement. Run on DEV.
DO $qa$
DECLARE
  src text;
  candidate text;
  f record;
  old_c3 jsonb; old_composer jsonb; new_c3 jsonb; new_composer jsonb;
  checked int:=0;
  baseline_checked int:=0;
BEGIN
  src:=pg_get_functiondef('public.c3_unit_estimate(text,jsonb,text)'::regprocedure);
  candidate:=replace(src,'FUNCTION public.c3_unit_estimate(','FUNCTION pg_temp.ticket48_c3_unit_estimate(');
  IF candidate=src OR position('when v_duration is not null then v_duration' in candidate)=0 OR position('when v_distance is not null then v_distance/greatest(0.1,coalesce(v_speed,2.0))' in candidate)=0 THEN
    RAISE EXCEPTION 'C3 definition changed; review candidate';
  END IF;
  candidate:=replace(candidate,'when v_duration is not null then v_duration','when v_duration is not null then v_duration * case when p_prescription->>''duration_semantics''=''per_side'' then 2 else 1 end');
  candidate:=replace(candidate,'when v_distance is not null then v_distance/greatest(0.1,coalesce(v_speed,2.0))','when v_distance is not null then v_distance * case when p_prescription->>''distance_semantics''=''per_side'' then 2 else 1 end / greatest(0.1,coalesce(v_speed,2.0))');
  EXECUTE candidate;
  src:=pg_get_functiondef('public.week_composer_manual_unit_v1(text,jsonb)'::regprocedure);
  candidate:=replace(src,'FUNCTION public.week_composer_manual_unit_v1(','FUNCTION pg_temp.ticket48_composer_unit(');
  IF candidate=src OR position('public.c3_unit_estimate(p_id,r,''c3-sim-default'')' in candidate)=0 OR position('IF p_pres->>''duration_semantics''=''per_side'' AND (u->>''duration_seconds'')::numeric>0 THEN u:=jsonb_set(u,''{estimated_active_work_seconds}'',to_jsonb((u->>''estimated_active_work_seconds'')::numeric*2));END IF;' in candidate)=0 THEN
    RAISE EXCEPTION 'Composer definition changed; review candidate';
  END IF;
  candidate:=replace(candidate,'public.c3_unit_estimate(p_id,r,''c3-sim-default'')','pg_temp.ticket48_c3_unit_estimate(p_id,r,''c3-sim-default'')');
  candidate:=replace(candidate,'IF p_pres->>''duration_semantics''=''per_side'' AND (u->>''duration_seconds'')::numeric>0 THEN u:=jsonb_set(u,''{estimated_active_work_seconds}'',to_jsonb((u->>''estimated_active_work_seconds'')::numeric*2));END IF;','');
  EXECUTE candidate;
  FOR f IN SELECT * FROM (VALUES
    ('EX043','{"reps_min":6,"reps_max":6,"reps_semantics":"total"}'::jsonb,1,1),
    ('EX043','{"reps_min":6,"reps_max":6,"reps_semantics":"per_side"}',1,1),
    ('EX098','{"duration_seconds_min":30,"duration_seconds_max":30,"duration_semantics":"total"}',1,1),
    ('EX098','{"duration_seconds_min":30,"duration_seconds_max":30,"duration_semantics":"per_side"}',2,1),
    ('EX302','{"distance_meters_min":20,"distance_meters_max":20,"distance_semantics":"total"}',1,1),
    ('EX302','{"distance_meters_min":20,"distance_meters_max":20,"distance_semantics":"per_side"}',2,2)
  ) AS t(id,pres,c3_factor,composer_factor) LOOP
    old_c3:=public.c3_unit_estimate(f.id,f.pres,'c3-sim-default');
    old_composer:=public.week_composer_manual_unit_v1(f.id,f.pres);
    new_c3:=pg_temp.ticket48_c3_unit_estimate(f.id,f.pres,'c3-sim-default');
    new_composer:=pg_temp.ticket48_composer_unit(f.id,f.pres);
    IF (new_c3->>'estimated_active_work_seconds')::numeric<>(old_c3->>'estimated_active_work_seconds')::numeric*f.c3_factor
      OR (new_composer->>'estimated_active_work_seconds')::numeric<>(old_composer->>'estimated_active_work_seconds')::numeric*f.composer_factor
      OR new_c3-'estimated_active_work_seconds'<>old_c3-'estimated_active_work_seconds'
      OR new_composer-'estimated_active_work_seconds'<>old_composer-'estimated_active_work_seconds' THEN
      RAISE EXCEPTION 'Explicit dose fixture failed: % %',f.id,f.pres;
    END IF;
    checked:=checked+1;
  END LOOP;
  FOR f IN SELECT e.id,p.pres FROM public.exercises e CROSS JOIN (VALUES
    ('{"reps_min":6,"reps_max":6}'::jsonb),
    ('{"duration_seconds_min":30,"duration_seconds_max":30}'),
    ('{"distance_meters_min":20,"distance_meters_max":20}'),
    ('{"reps_min":6,"reps_max":6,"reps_semantics":"total"}'),
    ('{"duration_seconds_min":30,"duration_seconds_max":30,"duration_semantics":"total"}'),
    ('{"distance_meters_min":20,"distance_meters_max":20,"distance_semantics":"total"}')
  ) p(pres) LOOP
    IF pg_temp.ticket48_c3_unit_estimate(f.id,f.pres,'c3-sim-default') IS DISTINCT FROM public.c3_unit_estimate(f.id,f.pres,'c3-sim-default')
      OR pg_temp.ticket48_composer_unit(f.id,f.pres) IS DISTINCT FROM public.week_composer_manual_unit_v1(f.id,f.pres) THEN
      RAISE EXCEPTION 'Baseline changed: % %',f.id,f.pres;
    END IF;
    baseline_checked:=baseline_checked+1;
  END LOOP;
  IF checked<>6 OR baseline_checked<>2136 THEN RAISE EXCEPTION 'Unexpected fixture count % %',checked,baseline_checked; END IF;
  DROP FUNCTION pg_temp.ticket48_composer_unit(text,jsonb);
  DROP FUNCTION pg_temp.ticket48_c3_unit_estimate(text,jsonb,text);
  RAISE NOTICE 'PASS % explicit cases and % unchanged catalogue dose fixtures',checked,baseline_checked;
END $qa$;
SELECT 'PASS candidate C3 + Composer; 6 explicit cases + 2136 unchanged fixtures; no production function replaced' AS result;
