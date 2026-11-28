-- #48: Rep Target allocations are physical totals, not per-side quantities.
-- Keep all existing signatures, invoker rights and allocation policy.
DO $guard$
BEGIN
 IF md5(pg_get_functiondef('public.c4_finalize_rep_target_candidate_m41(jsonb,jsonb,integer,integer,text,text)'::regprocedure)) <> 'be28aa87a290dc2ac147fa2cd856e856' OR md5(pg_get_functiondef('public.week_composer_manual_wod_v1(jsonb,jsonb)'::regprocedure)) <> '364183f0b452772a2a92dcd3a21e21bc' THEN RAISE EXCEPTION 'Ticket48: unexpected source definition'; END IF;
END $guard$;
CREATE OR REPLACE FUNCTION public.c4_finalize_rep_target_candidate_m41(p_candidate jsonb, p_stimulus jsonb, p_total_duration_minutes integer, p_exact_wod_minutes integer DEFAULT NULL::integer, p_c4_policy_key text DEFAULT 'c4-final-default'::text, p_c3_policy_key text DEFAULT 'c3-sim-default'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_cfg jsonb; v_c3_cfg jsonb;
  v_exercises jsonb:=coalesce(p_candidate->'exercises','[]'::jsonb);
  v_final jsonb:='[]'::jsonb; v_ex jsonb; v_unit jsonb; v_pres jsonb; e record;
  v_wod_min int; v_wod_sec numeric; v_target_util numeric; v_target_sec numeric;
  v_factor numeric:=coalesce(nullif(p_candidate#>>'{c4_volume_context,volume_factor}','')::numeric,1);
  v_ctx jsonb:=coalesce(p_candidate->'c4_volume_context','{}'::jsonb);
  v_weight_sum numeric:=0; v_weight numeric:=1; v_share_sec numeric; v_spr numeric;
  v_base_reps numeric; v_target_reps numeric; v_cap_reps numeric; v_new_reps numeric;
  v_total_reps numeric:=0; v_active numeric:=0; v_transition numeric:=0; v_elapsed numeric:=0;
  v_util numeric:=0; v_density numeric:=0; v_duration_fit numeric:=0; v_density_fit numeric:=0; v_whole_fit numeric:=0;
  v_status text:='OK'; v_duration_status text:='OK'; v_reasons jsonb:='[]'::jsonb; v_cap_count int:=0;
  v_pattern_count int:=1; v_pattern_factor numeric:=1;
begin
  select config into v_cfg from public.session_engine_policy where policy_key=p_c4_policy_key;
  select config into v_c3_cfg from public.session_engine_policy where policy_key=p_c3_policy_key;
  if v_cfg is null or v_c3_cfg is null then raise exception 'Unknown session engine policy'; end if;

  if coalesce((p_candidate#>>'{c4_preparation,mechanic_compatible}')::boolean,true)=false then
    return p_candidate||jsonb_build_object('c4_final',jsonb_build_object(
      'version','c4-rep-target-m4.1-v1.1','status','INCOMPATIBLE_MECHANIC','feasible',false,
      'reasons',coalesce(p_candidate#>'{c4_preparation,reasons}','[]'::jsonb)));
  end if;

  v_wod_min:=public.c3_wod_budget_minutes(p_total_duration_minutes,p_exact_wod_minutes,p_c3_policy_key);
  v_wod_sec:=v_wod_min*60;
  v_target_util:=coalesce((v_c3_cfg#>>'{mechanic_duration_target_percent,REP_TARGET}')::numeric,75);
  v_target_sec:=v_wod_sec*v_target_util/100.0;

  for v_ex in select value from jsonb_array_elements(v_exercises) loop
    select prescription_type,tracking_modes,movement_pattern,joint_impact,fatigue_score,technical_complexity
    into e from public.exercises where id=v_ex->>'exercise_id';
    v_weight:=1;
    if e.movement_pattern='Jump' or coalesce(e.joint_impact,0)>=4 then v_weight:=v_weight*0.55; end if;
    if 'load'=any(coalesce(e.tracking_modes,'{}'::text[])) then v_weight:=v_weight*0.72; end if;
    if coalesce(e.prescription_type,'')='reps_heavy' then v_weight:=v_weight*0.68; end if;
    if coalesce(e.prescription_type,'')='reps_unilateral' then v_weight:=v_weight*0.85; end if;
    if coalesce(e.prescription_type,'')='metabolic_high' then v_weight:=v_weight*1.15; end if;
    if coalesce(e.fatigue_score,0)>=4 then v_weight:=v_weight*0.82; end if;
    if coalesce(e.technical_complexity,0)>=4 then v_weight:=v_weight*0.85; end if;
    v_weight_sum:=v_weight_sum+greatest(0.20,v_weight);
  end loop;
  v_weight_sum:=greatest(0.20,v_weight_sum);

  for v_ex in select value from jsonb_array_elements(v_exercises) loop
    select prescription_type,tracking_modes,movement_pattern,joint_impact,fatigue_score,technical_complexity
    into e from public.exercises where id=v_ex->>'exercise_id';
    v_pres:=coalesce(v_ex->'prescription','{}'::jsonb);
    v_unit:=public.c3_unit_estimate(v_ex->>'exercise_id',v_pres,p_c3_policy_key);
    v_base_reps:=greatest(1,coalesce(nullif(v_unit->>'reps_total','')::numeric,1));
    v_spr:=greatest(0.2,coalesce((v_unit->>'estimated_active_work_seconds')::numeric,1)/v_base_reps);

    select count(*) into v_pattern_count
    from jsonb_array_elements(v_exercises) z
    join public.exercises ez on ez.id=z->>'exercise_id'
    where ez.movement_pattern=e.movement_pattern;
    v_pattern_factor:=case when v_pattern_count<=1 then 1 else greatest(0.65,1-0.20*(v_pattern_count-1)) end;

    v_weight:=1;
    if e.movement_pattern='Jump' or coalesce(e.joint_impact,0)>=4 then v_weight:=v_weight*0.55; end if;
    if 'load'=any(coalesce(e.tracking_modes,'{}'::text[])) then v_weight:=v_weight*0.72; end if;
    if coalesce(e.prescription_type,'')='reps_heavy' then v_weight:=v_weight*0.68; end if;
    if coalesce(e.prescription_type,'')='reps_unilateral' then v_weight:=v_weight*0.85; end if;
    if coalesce(e.prescription_type,'')='metabolic_high' then v_weight:=v_weight*1.15; end if;
    if coalesce(e.fatigue_score,0)>=4 then v_weight:=v_weight*0.82; end if;
    if coalesce(e.technical_complexity,0)>=4 then v_weight:=v_weight*0.85; end if;
    v_weight:=greatest(0.20,v_weight);

    v_share_sec:=v_target_sec*(v_weight/v_weight_sum);
    v_target_reps:=greatest(v_base_reps,floor(v_share_sec/v_spr));
    v_cap_reps:=case
      when e.movement_pattern='Jump' or coalesce(e.joint_impact,0)>=4 then 50
      when 'load'=any(coalesce(e.tracking_modes,'{}'::text[])) then 50
      when coalesce(e.prescription_type,'')='reps_heavy' then 36
      when coalesce(e.prescription_type,'')='reps_unilateral' then 80
      when e.movement_pattern in ('Push Vertical','PushVertical') then 75
      when e.movement_pattern in ('Pull Vertical','PullVertical') then 70
      when e.movement_pattern in ('Push Horizontal','PushHorizontal','Pull Horizontal','PullHorizontal') then 90
      when e.movement_pattern in ('Rotation','Anti-Rotation','Core') then 100
      when coalesce(e.prescription_type,'')='metabolic_high' or e.movement_pattern='Conditioning' then 150
      when e.movement_pattern='Locomotion' then 120
      else 110
    end;
    v_cap_reps:=greatest(v_base_reps,round(v_cap_reps*v_factor*v_pattern_factor));
    if v_target_reps>v_cap_reps then v_cap_count:=v_cap_count+1; end if;
    v_new_reps:=least(v_target_reps,v_cap_reps);

    v_pres:=v_pres||jsonb_build_object(
      'reps_min',v_new_reps,'reps_max',v_new_reps,'reps_semantics','total',
      'execution_target_reps',v_new_reps,
      'mechanic_overlay',jsonb_build_object(
        'type','rep_target','target_reps',v_new_reps,'athlete_relative_rep_cap',v_cap_reps,
        'allocation_weight',round(v_weight,3),'athlete_volume_factor',round(v_factor,3),
        'same_pattern_exercise_count',v_pattern_count,'same_pattern_factor',round(v_pattern_factor,3))
    );
    if v_pres ? 'reps' then v_pres:=jsonb_set(v_pres,'{reps}',to_jsonb(v_new_reps),true); end if;
    v_final:=v_final||jsonb_build_array(jsonb_set(v_ex,'{prescription}',v_pres,true));
    v_active:=v_active+v_new_reps*v_spr;
    v_total_reps:=v_total_reps+v_new_reps;
    v_transition:=v_transition+coalesce((v_unit->>'estimated_transition_seconds')::numeric,0);
  end loop;

  v_elapsed:=v_active+v_transition;
  v_util:=case when v_wod_sec>0 then v_elapsed/v_wod_sec*100 else 0 end;
  v_duration_status:=case when v_util>105 then 'OVERFILLED' when v_util<greatest(0,v_target_util-20) then 'UNDERFILLED' else 'OK' end;
  if v_duration_status='OVERFILLED' then v_status:='INFEASIBLE';v_reasons:=v_reasons||jsonb_build_array('FINAL_DURATION_OVERFILLED'); end if;
  v_density:=case when v_elapsed>0 then least(100,v_active/v_elapsed*100) else 0 end;
  v_duration_fit:=greatest(0,100-abs(v_util-v_target_util)*1.25);
  v_density_fit:=greatest(0,100-abs(v_density-coalesce((p_stimulus#>>'{density,score}')::numeric,50)));
  v_whole_fit:=round(v_density_fit*0.55+v_duration_fit*0.45,2);

  return jsonb_set(p_candidate,'{exercises}',v_final,true)||jsonb_build_object(
    'c4_final',jsonb_build_object(
      'version','c4-rep-target-m4.1-v1.1','status',v_status,'feasible',v_status='OK','reasons',v_reasons,
      'mechanic_json',jsonb_build_object(
        'mechanic_key','REP_TARGET','parameters',jsonb_build_object(
          'total_rep_target',round(v_total_reps,0),'allocation','athlete_relative_risk_and_pattern_weighted_time',
          'athlete_volume_context',v_ctx,'exercise_caps_applied',v_cap_count),
        'wod_budget_minutes',v_wod_min,'predicted_elapsed_seconds',round(v_elapsed,2),
        'time_utilization_percent',round(v_util,2),'duration_status',v_duration_status),
      'predicted_volume',jsonb_build_object('active_work_seconds',round(v_active,2),'total_reps',round(v_total_reps,0)),
      'whole_wod_metrics',jsonb_build_object(
        'density_percent',round(v_density,2),'density_fit',round(v_density_fit,2),
        'local_fatigue_concentration_index',50,'local_fatigue_fit',50,
        'duration_fit',round(v_duration_fit,2),'duration_status',v_duration_status,
        'time_utilization_percent',round(v_util,2),'whole_wod_fit',v_whole_fit,
        'primary_muscle_exposure_ledger','[]'::jsonb)
    )
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.week_composer_manual_wod_v1(p_plan jsonb, p_block jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE m text:=p_plan->>'mechanic'; params jsonb:=p_plan->'parameters'; original jsonb:=params; changes jsonb:=coalesce(p_block->'manual_parameters','{}'); candidate jsonb:=p_plan->'candidate'; x jsonb; e jsonb; pres jsonb; u jsonb; output jsonb:='[]'; schedule jsonb:='[]'; k text; v jsonb; n int; stage_count int; base numeric; inc numeric; rep_total numeric:=0; unit_active numeric; unit_trans numeric; total_active numeric:=0; total_trans numeric:=0; projected numeric:=0; elapsed numeric; station numeric; max_unit numeric:=0; count_ex int; time jsonb; stage_delta numeric:=0;
BEGIN
 IF p_plan->>'status'<>'READY' THEN RETURN p_plan; END IF;
 IF changes='{}' AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(p_block->'exercises') a WHERE coalesce(a->'manual_dose','{}')<>'{}') THEN RETURN p_plan; END IF;
 IF jsonb_typeof(changes) IS DISTINCT FROM 'object' OR m='DECK' THEN RAISE EXCEPTION 'COMPOSER_MANUAL_UNSUPPORTED_MECHANIC'; END IF;
 count_ex:=jsonb_array_length(candidate->'exercises');
 FOR k,v IN SELECT key,value FROM jsonb_each(changes) LOOP
  IF (k='rounds' AND m IN ('CIRCUIT','FOR_TIME','HIIT')) OR (k='cycles' AND m IN ('EMOM','PYRAMID','ODD_EVEN','EVERY_X_MINUTES'))
   OR (k='sets' AND m='SETS_REPS') OR (k='rungs' AND m IN ('LADDER','COUPLET')) THEN n:=public.week_composer_manual_integer_v1(v,1,100);
  ELSIF k='duration_minutes' AND m='AMRAP' THEN n:=public.week_composer_manual_integer_v1(v,1,180);
  ELSIF (k='cap_seconds' AND m='FOR_TIME') OR (k='time_limit_seconds' AND m='PROGRESSIVE_INTERVAL') THEN n:=public.week_composer_manual_integer_v1(v,60,10800);
  ELSIF (k='rest_between_rounds_seconds' AND m='CIRCUIT') OR (k='rest_between_exercises_seconds' AND m='SETS_REPS') THEN n:=public.week_composer_manual_integer_v1(v,0,1800);
  ELSE RAISE EXCEPTION 'COMPOSER_MANUAL_UNSUPPORTED_PARAMETER_%',k; END IF;
  IF NOT(params?k) THEN RAISE EXCEPTION 'COMPOSER_MANUAL_MISSING_PARAMETER_%',k;END IF;
  params:=jsonb_set(params,ARRAY[k],to_jsonb(n));
 END LOOP;
 IF m='EMOM' THEN params:=params||jsonb_build_object('duration_minutes',(params->>'cycles')::int*count_ex*(params->>'station_seconds')::numeric/60); END IF;
 FOR x IN SELECT value FROM jsonb_array_elements(candidate->'exercises') LOOP
  SELECT value->'manual_dose' INTO e FROM jsonb_array_elements(p_block->'exercises') WHERE value->>'id'=x->>'exercise_id';
  pres:=public.week_composer_manual_exercise_v1(x->>'exercise_id',x->'prescription',e,'WOD',m);
  IF m='HIIT' THEN pres:=jsonb_set(pres,'{mechanic_overlay,rounds}',params->'rounds',true); END IF;
  IF m IN ('LADDER','COUPLET','PYRAMID','PROGRESSIVE_INTERVAL') THEN
   base:=coalesce((pres#>>'{mechanic_overlay,base_reps}')::numeric,(pres#>>'{mechanic_overlay,start_reps}')::numeric);
   IF base IS NULL OR base<1 THEN RAISE EXCEPTION 'COMPOSER_MANUAL_PROGRESSION_MISSING';END IF;
   u:=public.week_composer_manual_unit_v1(x->>'exercise_id',pres||jsonb_build_object('reps_min',base,'reps_max',base,'execution_target_reps',base,'reps',base));
  ELSE u:=public.week_composer_manual_unit_v1(x->>'exercise_id',pres);END IF;
  unit_active:=(u->>'estimated_active_work_seconds')::numeric;unit_trans:=(u->>'estimated_transition_seconds')::numeric;
  total_active:=total_active+unit_active;total_trans:=total_trans+unit_trans;max_unit:=greatest(max_unit,unit_active+unit_trans);
  IF m='REP_TARGET' THEN rep_total:=rep_total+coalesce((u->>'reps_total')::numeric,0);END IF;
  IF m='PROGRESSIVE_INTERVAL' THEN stage_delta:=stage_delta+unit_active*coalesce((pres#>>'{mechanic_overlay,increment_reps}')::numeric,1)/base; END IF;
  IF m IN ('LADDER','COUPLET') THEN
   stage_count:=(params->>'rungs')::int;inc:=coalesce((pres#>>'{mechanic_overlay,increment_reps}')::numeric,1);
   projected:=projected+unit_active*(stage_count*base+inc*stage_count*(stage_count-1)/2)/base+unit_trans*stage_count;
   IF m='COUPLET' THEN
    pres:=jsonb_set(pres,'{mechanic_overlay}',(pres->'mechanic_overlay')-'first_stage_reps',true);
    schedule:=schedule||jsonb_build_array(jsonb_build_object('exercise_id',x->>'exercise_id','base_reps',base,'increment_reps',inc,'first_stage_reps',CASE WHEN params->>'sequence_direction'='descending' THEN base+(stage_count-1)*inc ELSE base END,'last_stage_reps',CASE WHEN params->>'sequence_direction'='descending' THEN base ELSE base+(stage_count-1)*inc END));
   END IF;
  END IF;
  output:=output||jsonb_build_array(jsonb_set(x,'{prescription}',pres,true));
 END LOOP;
 CASE m
 WHEN 'AMRAP' THEN elapsed:=(params->>'duration_minutes')::numeric*60;params:=params||jsonb_build_object('expected_rounds',greatest(1,floor(elapsed/greatest(1,total_active+total_trans))));
 WHEN 'CIRCUIT' THEN n:=(params->>'rounds')::int;elapsed:=n*(total_active+total_trans)+greatest(0,n-1)*coalesce((params->>'rest_between_rounds_seconds')::numeric,0);
 WHEN 'FOR_TIME' THEN elapsed:=(params->>'rounds')::int*(total_active+total_trans);
 WHEN 'SETS_REPS' THEN n:=(params->>'sets')::int;elapsed:=n*(total_active+total_trans)+greatest(0,n*count_ex-1)*coalesce((params->>'rest_between_exercises_seconds')::numeric,0);
 WHEN 'EMOM' THEN station:=(params->>'station_seconds')::numeric;IF max_unit>station THEN RAISE EXCEPTION 'COMPOSER_MANUAL_INTERVAL_TOO_SHORT';END IF;elapsed:=(params->>'duration_minutes')::numeric*60;
 WHEN 'ODD_EVEN' THEN station:=(params->>'station_seconds')::numeric;IF max_unit>station THEN RAISE EXCEPTION 'COMPOSER_MANUAL_INTERVAL_TOO_SHORT';END IF;elapsed:=(params->>'cycles')::numeric*2*station;
 WHEN 'EVERY_X_MINUTES' THEN station:=(params->>'interval_seconds')::numeric;IF total_active+total_trans>station THEN RAISE EXCEPTION 'COMPOSER_MANUAL_INTERVAL_TOO_SHORT';END IF;elapsed:=(params->>'cycles')::numeric*station;
 WHEN 'HIIT' THEN elapsed:=(params->>'rounds')::numeric*count_ex*((params->>'work_seconds')::numeric+(params->>'rest_seconds')::numeric);
 WHEN 'PYRAMID' THEN elapsed:=(params->>'cycles')::numeric*(total_active*(SELECT sum(value::numeric) FROM jsonb_array_elements_text(params->'multipliers'))+total_trans*jsonb_array_length(params->'multipliers'));
 WHEN 'LADDER' THEN elapsed:=projected;params:=params||jsonb_build_object('planned_execution_minutes',ceil(elapsed/60));
 WHEN 'COUPLET' THEN elapsed:=projected;params:=params||jsonb_build_object('per_exercise_schedule',schedule);
 WHEN 'CHIPPER' THEN elapsed:=total_active+total_trans;
 WHEN 'REP_TARGET' THEN elapsed:=total_active+total_trans;params:=params||jsonb_build_object('total_rep_target',rep_total);
 WHEN 'PROGRESSIVE_INTERVAL' THEN
  station:=(params->>'interval_seconds')::numeric;IF total_active+total_trans>station THEN RAISE EXCEPTION 'COMPOSER_MANUAL_INTERVAL_TOO_SHORT';END IF;
  stage_count:=greatest(1,least(floor((params->>'time_limit_seconds')::numeric/station),1+floor(greatest(0,station-total_active-total_trans)/greatest(0.01,stage_delta))));
  elapsed:=stage_count*station; params:=params||jsonb_build_object('expected_stage',stage_count);
 ELSE RAISE EXCEPTION 'COMPOSER_MANUAL_UNSUPPORTED_MECHANIC';END CASE;
 IF elapsed IS NULL OR elapsed<=0 THEN RAISE EXCEPTION 'COMPOSER_MANUAL_INVALID_ESTIMATE';END IF;
 SELECT jsonb_agg(jsonb_set(value,'{prescription,block_parameters}',params,true) ORDER BY ordinality) INTO output FROM jsonb_array_elements(output) WITH ORDINALITY;
 candidate:=jsonb_set(candidate,'{exercises}',output);
 time:=coalesce(p_plan->'time','{}')||jsonb_build_object('prescribed_seconds',ceil(elapsed),'manual_estimate',true,'advisories',coalesce(p_plan#>'{time,advisories}','[]')||'["USER_MANUAL_DOSE"]'::jsonb||CASE WHEN elapsed>(p_block->>'minutes')::numeric*60 THEN '["MANUAL_DURATION_EXCEEDS_BUDGET"]'::jsonb ELSE '[]'::jsonb END);
 RETURN p_plan||jsonb_build_object('candidate',candidate,'parameters',params,'time',time,'manual_parameters',changes,'recommended_parameters',original);
END $function$;
