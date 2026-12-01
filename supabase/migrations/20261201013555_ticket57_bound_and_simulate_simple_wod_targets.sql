-- #57.1 lot A: bounded existing projection and same dose in simple automatic WOD simulation.
-- No changes to C2, thresholds, protocol overlays, preparation ranges or authored data.
DO $patch$
DECLARE d text;
BEGIN
  d:=pg_get_functiondef('public.m72_execution_target_prescription(jsonb)'::regprocedure);
  if md5(d)<>'ec872630becb39d9be5f472fd358b6ef' then raise exception 'Unexpected definition: m72_execution_target_prescription'; end if;
  d:=replace(d,$before$      v:=jsonb_set(v,'{execution_target_reps}',to_jsonb(greatest(1,v_target)::int),true);$before$,$after$      -- Preserve existing granularity if feasible, otherwise use nearest admissible integer.
      -- Contradictory legacy floors are preserved here, then refused by the automatic simple WOD guard.
      if floor(v_max)>=greatest(1,ceil(v_min)) then
        v_target:=greatest(ceil(v_min),least(floor(v_max),greatest(1,v_target)));
      end if;
      v:=jsonb_set(v,'{execution_target_reps}',to_jsonb(greatest(1,v_target)::int),true);$after$);
  d:=replace(d,$before$      v:=jsonb_set(v,'{execution_target_duration_seconds}',to_jsonb(greatest(5,v_target)::int),true);$before$,$after$      -- Preserve existing granularity if feasible, otherwise use nearest admissible integer.
      -- Contradictory legacy floors are preserved here, then refused by the automatic simple WOD guard.
      if floor(v_max)>=greatest(5,ceil(v_min)) then
        v_target:=greatest(ceil(v_min),least(floor(v_max),greatest(5,v_target)));
      end if;
      v:=jsonb_set(v,'{execution_target_duration_seconds}',to_jsonb(greatest(5,v_target)::int),true);$after$);
  d:=replace(d,$before$      v:=jsonb_set(v,'{execution_target_distance_meters}',to_jsonb(greatest(5,v_target)::int),true);$before$,$after$      -- Preserve existing granularity if feasible, otherwise use nearest admissible integer.
      -- Contradictory legacy floors are preserved here, then refused by the automatic simple WOD guard.
      if floor(v_max)>=greatest(5,ceil(v_min)) then
        v_target:=greatest(ceil(v_min),least(floor(v_max),greatest(5,v_target)));
      end if;
      v:=jsonb_set(v,'{execution_target_distance_meters}',to_jsonb(greatest(5,v_target)::int),true);$after$);
  execute d;
  d:=pg_get_functiondef('public.c3_unit_estimate(text,jsonb,text)'::regprocedure);
  if md5(d)<>'4d1872841e077df93a16936b4d3c6408' then raise exception 'Unexpected definition: c3_unit_estimate'; end if;
  d:=replace(d,$before$  v_basis text;
begin$before$,$after$  v_basis text;
  v_use_target boolean:=upper(coalesce(p_prescription->>'block_mechanic',p_prescription->>'mechanic','')) in ('','AMRAP','EMOM','FOR_TIME','CIRCUIT','STRENGTH','SETS_REPS','EVERY_X_MINUTES','ODD_EVEN')
    and not (p_prescription ? 'preparation_execution_version' or p_prescription ? 'target_range_max');
begin$after$);
  d:=replace(d,$before$    v_reps_each := (coalesce(v_reps_min,v_reps_max)+coalesce(v_reps_max,v_reps_min))/2.0;$before$,$after$    v_reps_each := case when v_use_target and not v_is_step_count and jsonb_typeof(p_prescription->'execution_target_reps')='number'
      and (p_prescription->>'execution_target_reps')::numeric>0
      then (p_prescription->>'execution_target_reps')::numeric
      else (coalesce(v_reps_min,v_reps_max)+coalesce(v_reps_max,v_reps_min))/2.0 end;$after$);
  d:=replace(d,$before$    v_duration := (coalesce(v_duration_min,v_duration_max)+coalesce(v_duration_max,v_duration_min))/2.0;$before$,$after$    v_duration := case when v_use_target and jsonb_typeof(p_prescription->'execution_target_duration_seconds')='number'
      and (p_prescription->>'execution_target_duration_seconds')::numeric>0
      then (p_prescription->>'execution_target_duration_seconds')::numeric
      else (coalesce(v_duration_min,v_duration_max)+coalesce(v_duration_max,v_duration_min))/2.0 end;$after$);
  d:=replace(d,$before$    v_distance := (coalesce(v_distance_min,v_distance_max)+coalesce(v_distance_max,v_distance_min))/2.0;$before$,$after$    v_distance := case when v_use_target and jsonb_typeof(p_prescription->'execution_target_distance_meters')='number'
      and (p_prescription->>'execution_target_distance_meters')::numeric>0
      then (p_prescription->>'execution_target_distance_meters')::numeric
      else (coalesce(v_distance_min,v_distance_max)+coalesce(v_distance_max,v_distance_min))/2.0 end;$after$);
  execute d;
  d:=pg_get_functiondef('public.c3_simulate_candidate_wod_raw(jsonb,jsonb,integer,integer,text)'::regprocedure);
  if md5(d)<>'1ba4ab66fc5f31bf140a428bb17215ce' then raise exception 'Unexpected definition: c3_simulate_candidate_wod_raw'; end if;
  d:=replace(d,$before$    v_pres := coalesce(v_ex->'prescription','{}'::jsonb);
    v_unit := public.c3_unit_estimate$before$,$after$    v_pres := coalesce(v_ex->'prescription','{}'::jsonb);
    -- Project the same target as C4 without changing the original solver range.
    if v_mechanic in ('AMRAP','EMOM','FOR_TIME','CIRCUIT','STRENGTH','SETS_REPS','EVERY_X_MINUTES','ODD_EVEN')
      and not (v_pres ? 'preparation_execution_version' or v_pres ? 'target_range_max') then
      v_pres:=public.m72_execution_target_prescription(v_pres)||jsonb_build_object('block_mechanic',v_mechanic);
    end if;
    v_unit := public.c3_unit_estimate$after$);
  execute d;
  d:=pg_get_functiondef('public.c4_finalize_candidate_extended(jsonb,jsonb,integer,integer,text,text)'::regprocedure);
  if md5(d)<>'d29535e066a4a314726bf7bb43eacb03' then raise exception 'Unexpected definition: c4_finalize_candidate_extended'; end if;
  d:=replace(d,$before$    v_unit:=public.c3_unit_estimate(v_ex->>'exercise_id',coalesce(v_ex->'prescription','{}'::jsonb),p_c3_policy_key);$before$,$after$    v_unit:=public.c3_unit_estimate(v_ex->>'exercise_id',
      case when v_mechanic in ('EVERY_X_MINUTES','ODD_EVEN')
        and not (coalesce(v_ex->'prescription','{}'::jsonb) ? 'preparation_execution_version' or coalesce(v_ex->'prescription','{}'::jsonb) ? 'target_range_max')
      then public.m72_execution_target_prescription(coalesce(v_ex->'prescription','{}'::jsonb))||jsonb_build_object('block_mechanic',v_mechanic)
      else coalesce(v_ex->'prescription','{}'::jsonb) end,p_c3_policy_key);$after$);
  execute d;
  d:=pg_get_functiondef('public.c4_finalize_candidate_pre_m84(jsonb,jsonb,integer,integer,text,text)'::regprocedure);
  if md5(d)<>'89d04c04a1d4a0807f3caa1a694f6234' then raise exception 'Unexpected definition: c4_finalize_candidate_pre_m84'; end if;
  d:=replace(d,$before$  if jsonb_array_length(v_exercises)>0 then$before$,$after$  -- Refuse impossible automatic simple doses rather than silently widening bounds.
  -- Existing explicit targets and floor rules are not rewritten.
  if upper(coalesce(v_result->>'mechanic','')) in ('AMRAP','EMOM','FOR_TIME','CIRCUIT','STRENGTH','SETS_REPS','EVERY_X_MINUTES','ODD_EVEN')
    and coalesce((v_result#>>'{c4_final,feasible}')::boolean,false)
    and exists (
      select 1
      from jsonb_array_elements(coalesce(v_result->'exercises','[]'::jsonb)) with ordinality a(x,ord)
      join jsonb_array_elements(v_exercises) with ordinality b(y,ord) using(ord)
      cross join (values
        ('reps_min','reps_max','execution_target_reps'),
        ('duration_seconds_min','duration_seconds_max','execution_target_duration_seconds'),
        ('distance_meters_min','distance_meters_max','execution_target_distance_meters')
      ) k(lo,hi,tgt)
      where nullif(a.x#>>array['prescription',k.tgt],'') is null
        and jsonb_typeof(a.x#>array['prescription',k.lo])='number'
        and jsonb_typeof(a.x#>array['prescription',k.hi])='number'
        and jsonb_typeof(b.y#>array['prescription',k.tgt])='number'
        and ((b.y#>>array['prescription',k.tgt])::numeric<(a.x#>>array['prescription',k.lo])::numeric
          or (b.y#>>array['prescription',k.tgt])::numeric>(a.x#>>array['prescription',k.hi])::numeric)
    ) then
    v_result:=jsonb_set(v_result,'{c4_final,feasible}','false'::jsonb,true);
    v_result:=jsonb_set(v_result,'{c4_final,status}',to_jsonb('EXECUTION_TARGET_BOUNDS_CONFLICT'::text),true);
    v_result:=jsonb_set(v_result,'{c4_final,reasons}',coalesce(v_result#>'{c4_final,reasons}','[]'::jsonb)||jsonb_build_array('EXECUTION_TARGET_BOUNDS_CONFLICT'),true);
  end if;

  if jsonb_array_length(v_exercises)>0 then$after$);
  execute d;
  d:=pg_get_functiondef('public.c4_prescription_text(jsonb)'::regprocedure);
  if md5(d)<>'a49ce731b72365dc23c7c9cb93f454ed' then raise exception 'Unexpected definition: c4_prescription_text'; end if;
  d:=replace(d,$before$  if p ? 'reps_min' or p ? 'reps_max' then$before$,$after$  -- A compiled simple WOD has a chosen target. Unselected ranges and sequences keep their labels.
  if upper(coalesce(p->>'block_mechanic',p->>'mechanic','')) in ('AMRAP','EMOM','FOR_TIME','CIRCUIT','STRENGTH','SETS_REPS','EVERY_X_MINUTES','ODD_EVEN')
    and p->>'execution_target_version'='m7.2-execution-target-v1'
    and not (p ? 'preparation_execution_version' or p ? 'target_range_max') then
    if (p ? 'reps_min' or p ? 'reps_max') and jsonb_typeof(p->'execution_target_reps')='number' then a:=p->>'execution_target_reps';b:=a;
    elsif (p ? 'duration_seconds_min' or p ? 'duration_seconds_max') and jsonb_typeof(p->'execution_target_duration_seconds')='number' then a:=p->>'execution_target_duration_seconds';b:=a;
    elsif (p ? 'distance_meters_min' or p ? 'distance_meters_max') and jsonb_typeof(p->'execution_target_distance_meters')='number' then a:=p->>'execution_target_distance_meters';b:=a; end if;
  end if;
  if p ? 'reps_min' or p ? 'reps_max' then$after$);
  execute d;
END $patch$;
-- Atomic QA: failure rolls back every function change.
DO $qa$
DECLARE q record; p jsonb; u jsonb; c jsonb; f jsonb; s jsonb; n numeric; active numeric; m text;
BEGIN
  FOR q IN SELECT * FROM (VALUES
    ('EX511','{"duration_seconds_min":14,"duration_seconds_max":14}'::jsonb,'execution_target_duration_seconds','duration_seconds',14,14),
    ('EX511','{"duration_seconds_min":12,"duration_seconds_max":13}'::jsonb,'execution_target_duration_seconds','duration_seconds',13,13),
    ('EX511','{"duration_seconds_min":22,"duration_seconds_max":27}'::jsonb,'execution_target_duration_seconds','duration_seconds',25,25),
    ('EX511','{"duration_seconds_min":20,"duration_seconds_max":30,"execution_target_duration_seconds":23}'::jsonb,'execution_target_duration_seconds','duration_seconds',23,23),
    ('EX311','{"distance_meters_min":236,"distance_meters_max":237}'::jsonb,'execution_target_distance_meters','distance_meters',236,236),
    ('EX098','{"duration_seconds_min":14,"duration_seconds_max":14,"duration_semantics":"per_side"}'::jsonb,'execution_target_duration_seconds','duration_seconds_total',14,28),
    ('EX511','{"duration_seconds_min":3,"duration_seconds_max":3}'::jsonb,'execution_target_duration_seconds','duration_seconds',5,5),
    ('EX006','{"reps_min":5,"reps_max":6,"reps_semantics":"per_side"}'::jsonb,'execution_target_reps','reps_total',6,12),
    ('EX511','{"duration_seconds_min":14,"duration_seconds_max":14,"execution_target_duration_seconds":23}'::jsonb,'execution_target_duration_seconds','duration_seconds',23,23)
  ) z(id,pres,metric,unit,target,estimated) LOOP
    p:=public.m72_execution_target_prescription(q.pres);
    u:=public.c3_unit_estimate(q.id,p,'c3-sim-default');
    IF p->q.metric IS DISTINCT FROM to_jsonb(q.target) OR (u->>q.unit)::numeric IS DISTINCT FROM q.estimated::numeric OR NOT (p @> q.pres)
    THEN RAISE EXCEPTION '57.1 projection/estimate mismatch: %, %, %',q,p,u; END IF;
  END LOOP;
  u:=public.c3_unit_estimate('EX511','{"duration_seconds_min":12,"duration_seconds_max":13}','c3-sim-default');
  IF (u->>'duration_seconds')::numeric IS DISTINCT FROM 12.5::numeric THEN RAISE EXCEPTION 'Free range changed'; END IF;
  u:=public.c3_unit_estimate('EX511','{"duration_seconds_min":12,"duration_seconds_max":13,"execution_target_duration_seconds":13,"preparation_execution_version":"preparation-execution-v1"}','c3-sim-default');
  IF (u->>'duration_seconds')::numeric IS DISTINCT FROM 12.5::numeric THEN RAISE EXCEPTION 'Preparation range changed'; END IF;
  c:='{"mechanic":"EMOM","exercises":[{"exercise_id":"EX511","prescription":{"duration_seconds_min":49,"duration_seconds_max":51,"execution_target_duration_seconds":51}}]}';
  s:=public.c3_simulate_candidate_wod_raw(c,'{}',45,8,'c3-sim-default');
  f:=public.c4_finalize_candidate_pre_m84(c,'{}',45,8,'c4-final-default','c3-sim-default');
  IF s->>'status' IS DISTINCT FROM 'INFEASIBLE' OR (s#>>'{mechanic_projection,emom_max_station_work_seconds}')::numeric IS DISTINCT FROM 51::numeric
    OR f#>>'{c4_final,feasible}' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'EMOM guard failed: %, %',s,f; END IF;
  FOR m IN SELECT unnest(array['SETS_REPS','AMRAP','FOR_TIME','CIRCUIT','EMOM','EVERY_X_MINUTES','ODD_EVEN']) LOOP
    c:=jsonb_build_object('mechanic',m,'exercises',jsonb_build_array(
      jsonb_build_object('exercise_id','EX511','prescription','{"duration_seconds_min":12,"duration_seconds_max":13}'::jsonb||jsonb_build_object('mechanic',m)),
      jsonb_build_object('exercise_id','EX006','prescription','{"reps_min":5,"reps_max":6}'::jsonb||jsonb_build_object('mechanic',m))));
    f:=public.c4_finalize_candidate_pre_m84(c,'{"density":{"score":50},"local_fatigue":{"score":50}}',45,8,'c4-final-default','c3-sim-default');
    IF f#>>'{c4_final,feasible}' IS DISTINCT FROM 'true'
      OR f#>>'{exercises,0,prescription,execution_target_duration_seconds}' IS DISTINCT FROM '13'
      OR f#>>'{exercises,1,prescription,execution_target_reps}' IS DISTINCT FROM '6' THEN RAISE EXCEPTION 'Simple WOD contract failed %: %',m,f; END IF;
    n:=coalesce((f#>>'{c4_final,mechanic_json,parameters,sets}')::numeric,
      (f#>>'{c4_final,mechanic_json,parameters,rounds}')::numeric,
      (f#>>'{c4_final,mechanic_json,parameters,cycles}')::numeric,
      (f#>>'{c4_final,mechanic_json,parameters,expected_rounds}')::numeric);
    SELECT sum((public.c3_unit_estimate(x->>'exercise_id',x->'prescription','c3-sim-default')->>'estimated_active_work_seconds')::numeric)
      INTO active FROM jsonb_array_elements(f->'exercises') x;
    IF n IS NULL OR (f#>>'{c4_final,predicted_volume,active_work_seconds}')::numeric IS DISTINCT FROM round(active*n,2)
      OR public.c4_prescription_text(f#>'{exercises,0,prescription}') IS DISTINCT FROM '13 sec'
    THEN RAISE EXCEPTION 'Simple WOD dose/label mismatch %: %, active %, cycles %',m,f,active,n; END IF;
  END LOOP;
  c:='{"mechanic":"SETS_REPS","exercises":[{"exercise_id":"EX511","prescription":{"duration_seconds_min":3,"duration_seconds_max":3}},{"exercise_id":"EX006","prescription":{"reps_min":6,"reps_max":6}}]}';
  f:=public.c4_finalize_candidate_pre_m84(c,'{}',45,8,'c4-final-default','c3-sim-default');
  IF f#>>'{c4_final,feasible}' IS DISTINCT FROM 'false' OR NOT (f#>'{c4_final,reasons}' @> '["EXECUTION_TARGET_BOUNDS_CONFLICT"]'::jsonb)
  THEN RAISE EXCEPTION 'Contradictory legacy floor must refuse automatic candidate: %',f; END IF;
END $qa$;
