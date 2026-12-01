-- #57.1: recompute mature protocol predictions before the existing workload/coherence guards.
-- No change to exercise prescriptions, learning thresholds, actuals, or policy values.
DO $patch$
DECLARE d text;
BEGIN
  d:=pg_get_functiondef('public.c4_apply_protocol_intelligence_v1(uuid,jsonb,text)'::regprocedure);
  if md5(d)<>'cc784acbe03ce05bc076302906323b65' then raise exception 'Unexpected definition: c4_apply_protocol_intelligence_v1'; end if;
  d:=replace(d,$before$  old_total_reps numeric;
  ratio numeric;
  action text:='CONTEXT_ONLY';
begin
  if state='MATURE' and metric is not null then
    if m='AMRAP' and metric_key='rounds_per_minute' then
      duration_min:=coalesce(nullif(params->>'duration_minutes','')::numeric,nullif(p_candidate#>>'{c4_final,mechanic_json,wod_budget_minutes}','')::numeric);
      old_expected:=nullif(params->>'expected_rounds','')::numeric;
      if duration_min is not null and duration_min>0 and old_expected is not null and old_expected>0 then
        new_expected:=greatest(1,round(metric*duration_min,1));
        params:=jsonb_set(params,'{expected_rounds}',to_jsonb(new_expected),true);
        r:=jsonb_set(r,'{c4_final,mechanic_json,parameters}',params,true);
        old_total_reps:=nullif(r#>>'{c4_final,predicted_volume,total_reps}','')::numeric;
        ratio:=new_expected/old_expected;
        if old_total_reps is not null then
          r:=jsonb_set(r,'{c4_final,predicted_volume,total_reps}',to_jsonb(round(old_total_reps*ratio,2)),true);
        end if;
        action:='CALIBRATE_AMRAP_EXPECTED_ROUNDS_FROM_REPEATABLE_PROTOCOL_RATE';
      end if;
    elsif m='PROGRESSIVE_INTERVAL' and metric_key='stage_equivalent' then
      old_expected:=nullif(params->>'expected_stage','')::numeric;
      if old_expected is not null and old_expected>0 then
        new_expected:=greatest(1,floor(metric));
        params:=jsonb_set(params,'{expected_stage}',to_jsonb(new_expected::int),true);
        r:=jsonb_set(r,'{c4_final,mechanic_json,parameters}',params,true);
        action:='CALIBRATE_PROGRESSIVE_EXPECTED_STAGE_FROM_REPEATABLE_PROTOCOL_BOUNDARY';
      end if;
    end if;
$before$,$after$  action text:='CONTEXT_ONLY';
  cfg3 jsonb;
  cfg4 jsonb;
  policy3 text:=coalesce(p_candidate#>>'{_ticket57_projection_policy,c3}','c3-sim-default');
  policy4 text:=coalesce(p_candidate#>>'{_ticket57_projection_policy,c4}','c4-final-default');
  ex jsonb;
  pres jsonb;
  unit_est jsonb;
  overlay jsonb;
  vol jsonb;
  whole jsonb;
  mj jsonb;
  ledger jsonb;
  active_each numeric:=0;
  transitions_each numeric:=0;
  reps_each numeric:=0;
  distance_each numeric:=0;
  hold_each numeric:=0;
  active_total numeric:=0;
  elapsed numeric;
  budget_seconds numeric;
  interval_seconds numeric;
  target_density numeric;
  target_util numeric;
  density numeric;
  density_fit numeric;
  duration_util numeric;
  duration_fit numeric;
  duration_status text;
  whole_fit numeric;
  stage_reps numeric;
  side_multiplier numeric;
  conflict text;
  updated_exercises jsonb;
begin
  -- Protocol memory calibrates predictions, never the prescribed station quantities.
  -- Reuse the C3 rate/side semantics and the existing C4 budget, reserve and round
  -- frontier. A historical rate inconsistent with the current compiler remains
  -- visible as context, not as a fabricated feasible projection.
  if state='MATURE' and metric is not null
     and coalesce((p_candidate#>>'{c4_final,feasible}')::boolean,false)
     and ((m='AMRAP' and metric_key='rounds_per_minute')
       or (m='PROGRESSIVE_INTERVAL' and metric_key='stage_equivalent')) then
    select config into cfg3 from public.session_engine_policy where policy_key=policy3;
    select config into cfg4 from public.session_engine_policy where policy_key=policy4;
    if cfg3 is null or cfg4 is null then raise exception 'Unknown protocol projection policy'; end if;
    mj:=coalesce(r#>'{c4_final,mechanic_json}','{}'::jsonb);
    vol:=coalesce(r#>'{c4_final,predicted_volume}','{}'::jsonb);
    whole:=coalesce(r#>'{c4_final,whole_wod_metrics}','{}'::jsonb);
    target_density:=coalesce((p_candidate#>>'{stimulus,density,score}')::numeric,50);
    budget_seconds:=nullif(mj->>'wod_budget_minutes','')::numeric*60;
    if m='AMRAP' then
      duration_min:=coalesce(nullif(params->>'duration_minutes','')::numeric,budget_seconds/60);
      old_expected:=nullif(params->>'expected_rounds','')::numeric;
      if duration_min is not null and duration_min>0 and old_expected is not null and old_expected>0 then
        new_expected:=greatest(1,round(metric*duration_min,1));
        for ex in select value from jsonb_array_elements(coalesce(r->'exercises','[]'::jsonb)) loop
          pres:=coalesce(ex->'prescription','{}'::jsonb);
          unit_est:=public.c3_unit_estimate(ex->>'exercise_id',pres,policy3);
          active_each:=active_each+coalesce((unit_est->>'estimated_active_work_seconds')::numeric,0);
          transitions_each:=transitions_each+coalesce((unit_est->>'estimated_transition_seconds')::numeric,0);
          reps_each:=reps_each+coalesce((unit_est->>'reps_total')::numeric,0);
          distance_each:=distance_each+coalesce((unit_est->>'distance_meters_total')::numeric,(unit_est->>'distance_meters')::numeric,0);
          hold_each:=hold_each+coalesce((unit_est->>'duration_seconds_total')::numeric,(unit_est->>'duration_seconds')::numeric,0);
        end loop;
        if active_each<=0 or new_expected*(active_each+transitions_each)>duration_min*60
           or new_expected>coalesce((cfg4#>>'{mechanic_defaults,max_final_rounds}')::numeric,20) then
          conflict:='HISTORY_ROUND_PROJECTION_EXCEEDS_CURRENT_COMPILED_BUDGET';
        else
          params:=jsonb_set(params,'{expected_rounds}',to_jsonb(new_expected),true);
          active_total:=active_each*new_expected;
          density:=least(100,active_total/(duration_min*60)*100);
          density_fit:=greatest(0,100-abs(density-target_density));
          whole_fit:=round(density_fit*coalesce((cfg3#>>'{whole_wod_fit_weights,density_fit}')::numeric,0.45)
            +coalesce((whole->>'local_fatigue_fit')::numeric,0)*coalesce((cfg3#>>'{whole_wod_fit_weights,local_fatigue_fit}')::numeric,0.30)
            +coalesce((whole->>'duration_fit')::numeric,0)*coalesce((cfg3#>>'{whole_wod_fit_weights,duration_fit}')::numeric,0.25),2);
          vol:=vol||jsonb_build_object('total_reps',round(reps_each*new_expected,2),
            'total_distance_meters',round(distance_each*new_expected,2),
            'total_hold_seconds',round(hold_each*new_expected,2),'active_work_seconds',round(active_total,2));
          whole:=whole||jsonb_build_object('density_percent',round(density,2),'density_fit',round(density_fit,2),'whole_wod_fit',whole_fit);
          if jsonb_typeof(whole->'primary_muscle_exposure_ledger')='array' then
            select coalesce(jsonb_agg(case when jsonb_typeof(x->'weighted_exposure_units')='number'
              then jsonb_set(x,'{weighted_exposure_units}',to_jsonb(round((x->>'weighted_exposure_units')::numeric*new_expected/old_expected,2)),true)
              else x end order by ord),'[]'::jsonb) into ledger
              from jsonb_array_elements(whole->'primary_muscle_exposure_ledger') with ordinality t(x,ord);
            whole:=jsonb_set(whole,'{primary_muscle_exposure_ledger}',ledger,true);
          end if;
          action:='CALIBRATE_AMRAP_EXPECTED_ROUNDS_FROM_REPEATABLE_PROTOCOL_RATE';
        end if;
      end if;
    elsif m='PROGRESSIVE_INTERVAL' then
      old_expected:=nullif(params->>'expected_stage','')::numeric;
      interval_seconds:=nullif(params->>'interval_seconds','')::numeric;
      if old_expected is not null and old_expected>0 and interval_seconds>0 and budget_seconds>0 then
        new_expected:=greatest(1,floor(metric));
        -- The original extended compiler has already calculated the maximum
        -- stage compatible with the reserve and budget. Memory cannot extend it.
        if new_expected>old_expected then
          conflict:='HISTORY_STAGE_PROJECTION_EXCEEDS_CURRENT_COMPILED_FRONTIER';
        else
          for ex in select value from jsonb_array_elements(coalesce(r->'exercises','[]'::jsonb)) loop
            pres:=coalesce(ex->'prescription','{}'::jsonb);
            overlay:=coalesce(pres->'mechanic_overlay','{}'::jsonb);
            unit_est:=public.c3_unit_estimate(ex->>'exercise_id',pres,policy3);
            if coalesce((unit_est->>'reps_total')::numeric,0)>0 then
              -- Same arithmetic sequence and per-side multiplier as the extended finalizer.
              stage_reps:=new_expected*coalesce((overlay->>'start_reps')::numeric,1)
                +new_expected*(new_expected-1)/2*coalesce((overlay->>'increment_reps')::numeric,1);
              side_multiplier:=case when pres->>'reps_semantics'='per_side' then 2 else 1 end;
              active_total:=active_total+stage_reps*side_multiplier
                *coalesce((unit_est->>'estimated_active_work_seconds')::numeric,0)
                /greatest(1,(unit_est->>'reps_total')::numeric);
            else
              active_total:=active_total+new_expected*coalesce((unit_est->>'estimated_active_work_seconds')::numeric,0);
            end if;
          end loop;
          params:=jsonb_set(params,'{expected_stage}',to_jsonb(new_expected::int),true);
          elapsed:=new_expected*interval_seconds+coalesce((params->>'overlay_baseline_seconds')::numeric,0);
          target_util:=coalesce((cfg3#>>array['mechanic_duration_target_percent',m])::numeric,85);
          duration_util:=elapsed/budget_seconds*100;
          density:=case when elapsed>0 then least(100,active_total/elapsed*100) else 0 end;
          density_fit:=greatest(0,100-abs(density-target_density));
          duration_fit:=greatest(0,100-abs(duration_util-target_util)*1.25);
          duration_status:=case when elapsed>budget_seconds*1.05 then 'OVERFILLED'
            when duration_util<greatest(0,target_util-20) then 'UNDERFILLED' else 'OK' end;
          vol:=vol||jsonb_build_object('active_work_seconds',round(active_total,2));
          mj:=mj||jsonb_build_object('predicted_elapsed_seconds',round(elapsed,2),
            'time_utilization_percent',round(duration_util,2),'duration_status',duration_status);
          whole:=whole||jsonb_build_object('density_percent',round(density,2),'density_fit',round(density_fit,2),
            'duration_fit',round(duration_fit,2),'duration_status',duration_status,
            'time_utilization_percent',round(duration_util,2),'whole_wod_fit',round(density_fit*0.55+duration_fit*0.45,2));
          action:='CALIBRATE_PROGRESSIVE_EXPECTED_STAGE_FROM_REPEATABLE_PROTOCOL_BOUNDARY';
        end if;
      end if;
    end if;
    if conflict is not null then
      ctx:=jsonb_set(ctx,'{projection_conflict}',jsonb_build_object('reason',conflict,
        'history_expected',new_expected,'compiled_expected',old_expected),true);
    elsif action<>'CONTEXT_ONLY' then
      mj:=jsonb_set(mj,'{parameters}',params,true);
      r:=jsonb_set(r,'{c4_final,mechanic_json}',mj,true);
      r:=jsonb_set(r,'{c4_final,predicted_volume}',vol,true);
      r:=jsonb_set(r,'{c4_final,whole_wod_metrics}',whole,true);
      -- The same expected-count metadata may exist on the station. No dose field
      -- is changed, and fixed parameters/overlays are preserved.
      select coalesce(jsonb_agg(
        case when m='AMRAP' and jsonb_typeof(x#>'{prescription,block_parameters,expected_rounds}')='number'
          then jsonb_set(x,'{prescription,block_parameters,expected_rounds}',params->'expected_rounds',true)
        when m='PROGRESSIVE_INTERVAL' and jsonb_typeof(x#>'{prescription,block_parameters,expected_stage}')='number'
          then jsonb_set(x,'{prescription,block_parameters,expected_stage}',params->'expected_stage',true)
        else x end order by ord),'[]'::jsonb) into updated_exercises
        from jsonb_array_elements(coalesce(r->'exercises','[]'::jsonb)) with ordinality t(x,ord);
      r:=jsonb_set(r,'{exercises}',updated_exercises,true);
    end if;
$after$);
  execute d;
  d:=pg_get_functiondef('public.c4_finalize_candidate(jsonb,jsonb,integer,integer,text,text)'::regprocedure);
  if md5(d)<>'679e46926c7dcc7540c5887a4a07ab68' then raise exception 'Unexpected definition: c4_finalize_candidate'; end if;
  d:=replace(d,$before$  r:=public.c4_apply_protocol_intelligence_v1(uid,r,intent);$before$,$after$  r:=public.c4_apply_protocol_intelligence_v1(uid,
    r||jsonb_build_object('_ticket57_projection_policy',jsonb_build_object('c3',p_c3_policy_key,'c4',p_c4_policy_key)),
    intent)-'_ticket57_projection_policy';$after$);
  execute d;
END $patch$;
