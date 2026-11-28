-- #48: explicit per-side duration/distance estimates and physical volume.
-- Preserve per-side unit values, add total fields only for explicit per_side.
-- No catalogue change and no new per-side prescription producer.
DO $guard$
BEGIN
 IF md5(pg_get_functiondef('c3_simulate_candidate_wod_raw(jsonb,jsonb,integer,integer,text)'::regprocedure)) IS DISTINCT FROM '2970a5ae9d5b5b357c5ab6fdf9becd69'
 OR md5(pg_get_functiondef('c3_unit_estimate(text,jsonb,text)'::regprocedure)) IS DISTINCT FROM '2e7cf627b721cc5af2cd0b0c21b83cfa'
 OR md5(pg_get_functiondef('c4_finalize_candidate_v15_base(jsonb,jsonb,integer,integer,text,text)'::regprocedure)) IS DISTINCT FROM '7795600227b37deacd3155845895fc39'
 OR md5(pg_get_functiondef('week_composer_manual_series_preview_v1(jsonb,jsonb)'::regprocedure)) IS DISTINCT FROM '066d357c61dece204e04ba36239bea09'
 OR md5(pg_get_functiondef('week_composer_manual_unit_v1(text,jsonb)'::regprocedure)) IS DISTINCT FROM '3e08ecffeba37ec5c7a55238b4330e60' THEN RAISE EXCEPTION 'Ticket48: unexpected source definition'; END IF;
END $guard$;
CREATE OR REPLACE FUNCTION public.c3_simulate_candidate_wod_raw(p_candidate jsonb, p_stimulus jsonb, p_total_duration_minutes integer, p_exact_wod_minutes integer DEFAULT NULL::integer, p_policy_key text DEFAULT 'c3-sim-default'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_cfg jsonb;
  v_mechanic text := upper(coalesce(p_candidate->>'mechanic',''));
  v_exercises jsonb := coalesce(p_candidate->'exercises','[]'::jsonb);
  v_n int := jsonb_array_length(v_exercises);
  v_wod_min int;
  v_wod_sec numeric;
  v_round_active numeric := 0;
  v_round_transition numeric := 0;
  v_round_sec numeric := 0;
  v_total_active numeric := 0;
  v_predicted_sec numeric := 0;
  v_rest_sec numeric := 0;
  v_rounds numeric := 0;
  v_rounds_low numeric := 0;
  v_rounds_high numeric := 0;
  v_cycles int := 0;
  v_sets int := 0;
  v_rungs int := 0;
  v_stage int := 0;
  v_density numeric := 0;
  v_total_reps numeric := 0;
  v_total_distance numeric := 0;
  v_total_isometric numeric := 0;
  v_fatigue_units numeric := 0;
  v_max_station_work numeric := 0;
  v_min_station_rest numeric := 60;
  v_status text := 'OK';
  v_reasons jsonb := '[]'::jsonb;
  v_units jsonb := '[]'::jsonb;
  v_unit jsonb;
  v_ex jsonb;
  v_pres jsonb;
  v_multiplier numeric := 1;
  v_emom_max numeric;
  v_emom_min_rest numeric;
  v_amrap_sustain numeric;
  v_amrap_low numeric;
  v_for_time_fraction numeric;
  v_circuit_rest numeric;
  v_strength_rest numeric;
  v_strength_max_sets int;
  v_progressive_interval numeric;
  v_progressive_reserve numeric;
  v_increment_seconds numeric := 0;
  v_base_progressive_work numeric := 0;
  v_muscle_total numeric := 0;
  v_max_muscle numeric := 0;
  v_max_muscle_share numeric := 0;
  v_local_fatigue_index numeric := 0;
  v_target_density numeric := coalesce((p_stimulus#>>'{density,score}')::numeric,50);
  v_target_local_fatigue numeric := coalesce((p_stimulus#>>'{local_fatigue,score}')::numeric,50);
  v_density_fit numeric := 0;
  v_local_fatigue_fit numeric := 0;
  v_whole_wod_fit numeric := 0;
  rec record;
begin
  if v_n=0 then
    return jsonb_build_object('status','NO_EXERCISES','feasible',false);
  end if;

  select config into v_cfg from public.session_engine_policy where policy_key=p_policy_key;
  if v_cfg is null then raise exception 'Unknown C3 policy %',p_policy_key; end if;

  v_wod_min := public.c3_wod_budget_minutes(p_total_duration_minutes,p_exact_wod_minutes,p_policy_key);
  v_wod_sec := v_wod_min*60;

  v_emom_max := coalesce((v_cfg#>>'{operational_assumptions,emom_max_work_seconds}')::numeric,50);
  v_emom_min_rest := coalesce((v_cfg#>>'{operational_assumptions,emom_min_rest_seconds}')::numeric,10);
  v_amrap_sustain := coalesce((v_cfg#>>'{operational_assumptions,amrap_sustainable_fraction}')::numeric,0.90);
  v_amrap_low := coalesce((v_cfg#>>'{operational_assumptions,amrap_low_fraction}')::numeric,0.80);
  v_for_time_fraction := coalesce((v_cfg#>>'{operational_assumptions,for_time_target_fraction_of_cap}')::numeric,0.75);
  v_circuit_rest := coalesce((v_cfg#>>'{operational_assumptions,circuit_round_rest_seconds}')::numeric,45);
  v_strength_rest := coalesce((v_cfg#>>'{operational_assumptions,strength_rest_seconds}')::numeric,75);
  v_strength_max_sets := coalesce((v_cfg#>>'{operational_assumptions,strength_max_sets}')::int,4);
  v_progressive_interval := coalesce((v_cfg#>>'{operational_assumptions,progressive_interval_seconds}')::numeric,60);
  v_progressive_reserve := coalesce((v_cfg#>>'{operational_assumptions,progressive_stop_reserve_seconds}')::numeric,8);

  for v_ex in select value from jsonb_array_elements(v_exercises)
  loop
    v_pres := coalesce(v_ex->'prescription','{}'::jsonb);
    v_unit := public.c3_unit_estimate(v_ex->>'exercise_id',v_pres,p_policy_key);
    v_units := v_units || jsonb_build_array(v_unit);
    v_round_active := v_round_active + coalesce((v_unit->>'estimated_active_work_seconds')::numeric,0);
    v_round_transition := v_round_transition + coalesce((v_unit->>'estimated_transition_seconds')::numeric,0);
    v_fatigue_units := v_fatigue_units + coalesce((v_unit->>'fatigue_score')::numeric,3);
    v_max_station_work := greatest(v_max_station_work,coalesce((v_unit->>'estimated_active_work_seconds')::numeric,0));
    v_min_station_rest := least(v_min_station_rest,60-coalesce((v_unit->>'estimated_active_work_seconds')::numeric,0));
    if nullif(v_unit->>'reps_total','') is not null then
      v_increment_seconds := v_increment_seconds + greatest(0.8,coalesce((v_unit->>'estimated_active_work_seconds')::numeric,0)/greatest(1,(v_unit->>'reps_total')::numeric));
    end if;
  end loop;

  v_round_sec := greatest(1,v_round_active+v_round_transition);

  case v_mechanic
    when 'AMRAP' then
      v_rounds := greatest(1,floor(v_wod_sec/v_round_sec*v_amrap_sustain));
      v_rounds_low := greatest(1,floor(v_wod_sec/v_round_sec*v_amrap_low));
      v_rounds_high := greatest(v_rounds,floor(v_wod_sec/v_round_sec));
      v_total_active := v_round_active*v_rounds;
      v_predicted_sec := v_wod_sec;
      v_rest_sec := greatest(0,v_wod_sec-v_total_active-v_round_transition*v_rounds);

    when 'EMOM' then
      v_cycles := floor(v_wod_min/greatest(1,v_n));
      if v_cycles<1 then
        v_status:='INFEASIBLE';
        v_reasons:=v_reasons||jsonb_build_array('emom_cycle_longer_than_wod');
      end if;
      if v_max_station_work>v_emom_max or v_min_station_rest<v_emom_min_rest then
        v_status:='INFEASIBLE';
        v_reasons:=v_reasons||jsonb_build_array('emom_insufficient_rest_margin');
      end if;
      v_rounds:=greatest(0,v_cycles);
      v_total_active:=v_round_active*v_rounds;
      v_predicted_sec:=greatest(0,v_cycles)*v_n*60;
      v_rest_sec:=greatest(0,v_predicted_sec-v_total_active);

    when 'FOR_TIME' then
      v_rounds := greatest(1,least(6,round((v_wod_sec*v_for_time_fraction)/v_round_sec)));
      v_predicted_sec := v_round_sec*v_rounds;
      v_total_active := v_round_active*v_rounds;
      v_rest_sec := greatest(0,v_predicted_sec-v_total_active-v_round_transition*v_rounds);
      if v_predicted_sec>v_wod_sec then
        v_status:='INFEASIBLE';
        v_reasons:=v_reasons||jsonb_build_array('predicted_for_time_exceeds_cap');
      end if;

    when 'CIRCUIT' then
      v_rounds := greatest(1,floor((v_wod_sec+v_circuit_rest)/(v_round_sec+v_circuit_rest)));
      v_predicted_sec := least(v_wod_sec,v_rounds*v_round_sec+greatest(0,v_rounds-1)*v_circuit_rest);
      v_total_active := v_round_active*v_rounds;
      v_rest_sec := greatest(0,v_predicted_sec-v_total_active-v_round_transition*v_rounds);

    when 'STRENGTH' then
      v_sets := greatest(1,least(v_strength_max_sets,floor(v_wod_sec/greatest(1,v_round_sec+v_n*v_strength_rest))));
      v_rounds := v_sets;
      v_predicted_sec := v_sets*v_round_sec + greatest(0,v_sets-1)*v_n*v_strength_rest;
      v_total_active := v_round_active*v_sets;
      v_rest_sec := greatest(0,v_predicted_sec-v_total_active-v_round_transition*v_sets);
      if v_sets<2 then
        v_status:='INFEASIBLE';
        v_reasons:=v_reasons||jsonb_build_array('strength_block_cannot_fit_two_quality_sets');
      end if;

    when 'LADDER' then
      v_rungs := greatest(3,least(7,floor(v_wod_sec/v_round_sec)));
      v_rounds := v_rungs;
      v_multiplier := (v_rungs+1)/2.0;
      v_predicted_sec := least(v_wod_sec,v_round_sec*v_multiplier);
      v_total_active := v_round_active*v_multiplier;
      v_rest_sec := greatest(0,v_predicted_sec-v_total_active);

    when 'PYRAMID' then
      v_rungs := 5;
      v_multiplier := 3.8;
      if v_round_sec*v_multiplier>v_wod_sec then
        v_rungs:=3;
        v_multiplier:=2.4;
      end if;
      v_rounds:=v_rungs;
      v_predicted_sec:=v_round_sec*v_multiplier;
      v_total_active:=v_round_active*v_multiplier;
      v_rest_sec:=greatest(0,v_predicted_sec-v_total_active);
      if v_predicted_sec>v_wod_sec then
        v_status:='INFEASIBLE';
        v_reasons:=v_reasons||jsonb_build_array('pyramid_volume_exceeds_wod_budget');
      end if;

    when 'PROGRESSIVE_INTERVAL' then
      v_base_progressive_work := v_round_active+v_round_transition;
      if v_base_progressive_work>v_progressive_interval-v_progressive_reserve then
        v_status:='INFEASIBLE';
        v_reasons:=v_reasons||jsonb_build_array('progressive_interval_start_does_not_fit');
        v_stage:=0;
      else
        v_stage := least(v_wod_min, greatest(1, floor((v_progressive_interval-v_progressive_reserve-v_base_progressive_work)/greatest(1,v_increment_seconds))+1));
      end if;
      v_rounds:=v_stage;
      v_predicted_sec:=least(v_wod_sec,v_stage*v_progressive_interval);
      v_total_active:=case when v_stage>0 then v_stage*v_round_active + greatest(0,v_stage-1)*v_stage/2.0*v_increment_seconds else 0 end;
      v_rest_sec:=greatest(0,v_predicted_sec-v_total_active);

    else
      v_status:='UNSUPPORTED_MECHANIC';
      v_reasons:=v_reasons||jsonb_build_array('unsupported_mechanic:'||v_mechanic);
      v_predicted_sec:=0;
      v_total_active:=0;
      v_rounds:=0;
  end case;

  -- Aggregate predicted volume using the execution multiplier of the mechanic.
  v_multiplier := case
    when v_mechanic='LADDER' then greatest(1,(v_rungs+1)/2.0)
    when v_mechanic='PYRAMID' then case when v_rungs=5 then 3.8 else 2.4 end
    when v_mechanic='PROGRESSIVE_INTERVAL' then greatest(0,v_stage)
    else greatest(0,v_rounds)
  end;

  select
    coalesce(sum(coalesce(nullif(u->>'reps_total','')::numeric,0)*v_multiplier),0),
    coalesce(sum(coalesce(nullif(u->>'distance_meters_total','')::numeric,nullif(u->>'distance_meters','')::numeric,0)*v_multiplier),0),
    coalesce(sum(coalesce(nullif(u->>'duration_seconds_total','')::numeric,nullif(u->>'duration_seconds','')::numeric,0)*v_multiplier),0)
  into v_total_reps,v_total_distance,v_total_isometric
  from jsonb_array_elements(v_units) u;

  -- Local fatigue concentration: share of weighted primary-muscle exposure carried by the most-loaded primary muscle.
  with unit_rows as (
    select u,
           coalesce((u->>'fatigue_score')::numeric,3)*v_multiplier as weighted
    from jsonb_array_elements(v_units) u
  ), muscle_rows as (
    select m.value#>>'{}' as muscle_id, ur.weighted
    from unit_rows ur
    cross join lateral jsonb_array_elements(coalesce(ur.u->'primary_muscles','[]'::jsonb)) m
  ), agg as (
    select muscle_id,sum(weighted) w from muscle_rows group by muscle_id
  )
  select coalesce(sum(w),0),coalesce(max(w),0) into v_muscle_total,v_max_muscle from agg;

  v_max_muscle_share := case when v_muscle_total>0 then v_max_muscle/v_muscle_total else 0 end;
  v_local_fatigue_index := least(100,round(v_max_muscle_share*100,2));
  v_density := case when v_predicted_sec>0 then least(100,round(v_total_active/v_predicted_sec*100,2)) else 0 end;
  v_density_fit := greatest(0,100-abs(v_density-v_target_density));
  v_local_fatigue_fit := greatest(0,100-abs(v_local_fatigue_index-v_target_local_fatigue));
  v_whole_wod_fit := round(v_density_fit*0.60+v_local_fatigue_fit*0.40,2);

  if v_status='OK' and v_mechanic in ('AMRAP','CIRCUIT','FOR_TIME','LADDER','PYRAMID') and v_round_sec>v_wod_sec then
    v_status:='INFEASIBLE';
    v_reasons:=v_reasons||jsonb_build_array('single_round_exceeds_wod_budget');
  end if;

  return jsonb_build_object(
    'version','c3-whole-wod-v1',
    'simulation_only',true,
    'mechanic',v_mechanic,
    'status',v_status,
    'feasible',v_status='OK',
    'reasons',v_reasons,
    'wod_budget_minutes',v_wod_min,
    'wod_budget_source',case when p_exact_wod_minutes is null then 'derived_default' else 'exact_input' end,
    'per_exercise_units',v_units,
    'round_model',jsonb_build_object(
      'exercise_count',v_n,
      'active_work_seconds',round(v_round_active,2),
      'transition_seconds',round(v_round_transition,2),
      'round_seconds',round(v_round_sec,2)
    ),
    'mechanic_projection',jsonb_strip_nulls(jsonb_build_object(
      'expected_rounds_or_sets',round(v_rounds,2),
      'rounds_low',case when v_mechanic='AMRAP' then v_rounds_low else null end,
      'rounds_high',case when v_mechanic='AMRAP' then v_rounds_high else null end,
      'emom_cycles',case when v_mechanic='EMOM' then v_cycles else null end,
      'emom_max_station_work_seconds',case when v_mechanic='EMOM' then round(v_max_station_work,2) else null end,
      'emom_min_station_rest_seconds',case when v_mechanic='EMOM' then round(v_min_station_rest,2) else null end,
      'for_time_cap_seconds',case when v_mechanic='FOR_TIME' then v_wod_sec else null end,
      'ladder_or_pyramid_rungs',case when v_mechanic in ('LADDER','PYRAMID') then v_rungs else null end,
      'progressive_expected_stage',case when v_mechanic='PROGRESSIVE_INTERVAL' then v_stage else null end,
      'progressive_stop_rule',case when v_mechanic='PROGRESSIVE_INTERVAL' then 'stop before interval work exceeds interval minus reserve' else null end,
      'predicted_elapsed_seconds',round(v_predicted_sec,2),
      'predicted_active_work_seconds',round(v_total_active,2),
      'predicted_rest_or_slack_seconds',round(v_rest_sec,2)
    )),
    'predicted_volume',jsonb_build_object(
      'total_reps',round(v_total_reps,2),
      'total_distance_meters',round(v_total_distance,2),
      'total_prescribed_hold_seconds',round(v_total_isometric,2),
      'active_work_seconds',round(v_total_active,2)
    ),
    'whole_wod_metrics',jsonb_build_object(
      'density_percent',round(v_density,2),
      'target_density_score',v_target_density,
      'density_fit',round(v_density_fit,2),
      'max_primary_muscle_share',round(v_max_muscle_share,3),
      'local_fatigue_concentration_index',round(v_local_fatigue_index,2),
      'target_local_fatigue_score',v_target_local_fatigue,
      'local_fatigue_fit',round(v_local_fatigue_fit,2),
      'whole_wod_fit',v_whole_wod_fit
    )
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.c3_unit_estimate(p_exercise_id text, p_prescription jsonb, p_policy_key text DEFAULT 'c3-sim-default'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_cfg jsonb;
  e record;
  v_type text;
  v_reps_min numeric;
  v_reps_max numeric;
  v_reps_each numeric;
  v_reps_total numeric;
  v_duration_min numeric;
  v_duration_max numeric;
  v_duration numeric;
  v_distance_min numeric;
  v_distance_max numeric;
  v_distance numeric;
  v_rate jsonb;
  v_sec_per_rep numeric;
  v_speed numeric;
  v_work_seconds numeric;
  v_transition_seconds numeric;
  v_primary_muscles text[];
  v_basis text;
begin
  select config into v_cfg from public.session_engine_policy where policy_key=p_policy_key;
  if v_cfg is null then raise exception 'Unknown C3 policy %',p_policy_key; end if;

  select id,prescription_type,tracking_modes,movement_side,fatigue_score,transition_cost,technical_complexity,movement_pattern,exercise_family,body_region
  into e from public.exercises where id=p_exercise_id;
  if not found then raise exception 'Unknown exercise %',p_exercise_id; end if;

  v_type := coalesce(p_prescription->>'prescription_type',e.prescription_type,'reps_standard');
  v_reps_min := nullif(p_prescription->>'reps_min','')::numeric;
  v_reps_max := nullif(p_prescription->>'reps_max','')::numeric;
  v_duration_min := nullif(p_prescription->>'duration_seconds_min','')::numeric;
  v_duration_max := nullif(p_prescription->>'duration_seconds_max','')::numeric;
  v_distance_min := nullif(p_prescription->>'distance_meters_min','')::numeric;
  v_distance_max := nullif(p_prescription->>'distance_meters_max','')::numeric;

  if v_reps_min is not null or v_reps_max is not null then
    v_reps_each := (coalesce(v_reps_min,v_reps_max)+coalesce(v_reps_max,v_reps_min))/2.0;
    v_reps_total := case when coalesce(p_prescription->>'reps_semantics','total')='per_side' then v_reps_each*2 else v_reps_each end;
  end if;

  if v_duration_min is not null or v_duration_max is not null then
    v_duration := (coalesce(v_duration_min,v_duration_max)+coalesce(v_duration_max,v_duration_min))/2.0;
  end if;

  if v_distance_min is not null or v_distance_max is not null then
    v_distance := (coalesce(v_distance_min,v_distance_max)+coalesce(v_distance_max,v_distance_min))/2.0;
  end if;

  v_rate := public.c3_resolve_work_rate(p_exercise_id,v_type,auth.uid());
  if v_rate->>'metric'='seconds_per_rep' then v_sec_per_rep := (v_rate->>'value')::numeric; end if;
  if v_rate->>'metric'='meters_per_second' then v_speed := (v_rate->>'value')::numeric; end if;

  v_work_seconds := case
    when v_duration is not null then v_duration * case when p_prescription->>'duration_semantics'='per_side' then 2 else 1 end
    when v_distance is not null then v_distance * case when p_prescription->>'distance_semantics'='per_side' then 2 else 1 end / greatest(0.1,coalesce(v_speed,2.0))
    when v_reps_total is not null then v_reps_total*coalesce(v_sec_per_rep,2.5)
    else 20
  end;

  v_basis := case
    when v_duration is not null then 'prescribed_time'
    when v_distance is not null then coalesce(v_rate->>'source','prescription_type_default')
    when v_reps_total is not null then coalesce(v_rate->>'source','prescription_type_default')
    else 'fallback_20_seconds' end;

  v_transition_seconds := greatest(0,coalesce(e.transition_cost,1)) * coalesce((v_cfg#>>'{operational_assumptions,transition_seconds_per_cost_point}')::numeric,3.0);

  select coalesce(array_agg(em.muscle_id order by em.muscle_id),'{}'::text[])
  into v_primary_muscles
  from public.exercise_muscles em
  where em.exercise_id=p_exercise_id and em.priority='primary';

  return jsonb_strip_nulls(jsonb_build_object(
    'exercise_id',p_exercise_id,
    'prescription_type',v_type,
    'reps_each',round(v_reps_each,2),
    'reps_total',round(v_reps_total,2),
    'duration_seconds',round(v_duration,2),
    'distance_meters',round(v_distance,2),
    'duration_seconds_total',case when p_prescription->>'duration_semantics'='per_side' then round(v_duration*2,2) end,
    'distance_meters_total',case when p_prescription->>'distance_semantics'='per_side' then round(v_distance*2,2) end,
    'estimated_active_work_seconds',round(v_work_seconds,2),
    'estimated_transition_seconds',round(v_transition_seconds,2),
    'fatigue_score',coalesce(e.fatigue_score,3),
    'technical_complexity',coalesce(e.technical_complexity,3),
    'movement_pattern',e.movement_pattern,
    'exercise_family',e.exercise_family,
    'body_region',e.body_region,
    'primary_muscles',to_jsonb(v_primary_muscles),
    'estimate_basis',v_basis,
    'work_rate_resolution',v_rate,
    'work_rate_version','a3-hierarchical-v1'
  ));
end;
$function$;

CREATE OR REPLACE FUNCTION public.c4_finalize_candidate_v15_base(p_candidate jsonb, p_stimulus jsonb, p_total_duration_minutes integer, p_exact_wod_minutes integer DEFAULT NULL::integer, p_c4_policy_key text DEFAULT 'c4-final-default'::text, p_c3_policy_key text DEFAULT 'c3-sim-default'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_cfg jsonb;
  v_c3_cfg jsonb;
  v_sim jsonb;
  v_mechanic text := upper(coalesce(p_candidate->>'mechanic',''));
  v_n int := jsonb_array_length(coalesce(p_candidate->'exercises','[]'::jsonb));
  v_wod_min int;
  v_wod_sec numeric;
  v_round_active numeric;
  v_round_transition numeric;
  v_round_sec numeric;
  v_target_util numeric;
  v_target_sec numeric;
  v_elapsed numeric := 0;
  v_active numeric := 0;
  v_rest numeric := 0;
  v_units jsonb;
  v_rounds numeric := 0;
  v_sets numeric := 0;
  v_cycles numeric := 0;
  v_rungs int := 0;
  v_pyramid_cycles int := 0;
  v_stage int := 0;
  v_multiplier numeric := 0;
  v_tri numeric := 0;
  v_total_reps numeric := 0;
  v_total_distance numeric := 0;
  v_total_holds numeric := 0;
  v_base_reps numeric := 0;
  v_base_distance numeric := 0;
  v_base_holds numeric := 0;
  v_rep_exercises int := 0;
  v_increment_seconds numeric := 0;
  v_interval numeric;
  v_reserve numeric;
  v_stage_work numeric;
  v_rest_per_round numeric;
  v_strength_rest numeric;
  v_strength_max_sets int;
  v_max_rounds int;
  v_density numeric := 0;
  v_target_density numeric := coalesce((p_stimulus#>>'{density,score}')::numeric,50);
  v_local_index numeric := 0;
  v_target_local numeric := coalesce((p_stimulus#>>'{local_fatigue,score}')::numeric,50);
  v_density_fit numeric := 0;
  v_local_fit numeric := 0;
  v_duration_util numeric := 0;
  v_duration_fit numeric := 0;
  v_whole_fit numeric := 0;
  v_under_tol numeric;
  v_over numeric;
  v_duration_status text := 'OK';
  v_status text := 'OK';
  v_reasons jsonb := '[]'::jsonb;
  v_mechanic_json jsonb;
  v_final_exercises jsonb := '[]'::jsonb;
  v_ex jsonb;
  v_pres jsonb;
  v_overlay jsonb;
  v_seq_sum numeric := 9;
  i int;
begin
  select config into v_cfg from public.session_engine_policy where policy_key=p_c4_policy_key;
  select config into v_c3_cfg from public.session_engine_policy where policy_key=p_c3_policy_key;
  if v_cfg is null then raise exception 'Unknown C4 policy %',p_c4_policy_key; end if;
  if v_c3_cfg is null then raise exception 'Unknown C3 policy %',p_c3_policy_key; end if;

  if coalesce((p_candidate#>>'{c4_preparation,mechanic_compatible}')::boolean,true)=false then
    return p_candidate || jsonb_build_object(
      'c4_final',jsonb_build_object('status','INCOMPATIBLE_MECHANIC','feasible',false,'reasons',p_candidate#>'{c4_preparation,reasons}')
    );
  end if;

  v_sim := public.c3_simulate_candidate_wod(p_candidate,p_stimulus,p_total_duration_minutes,p_exact_wod_minutes,p_c3_policy_key);
  v_wod_min := public.c3_wod_budget_minutes(p_total_duration_minutes,p_exact_wod_minutes,p_c3_policy_key);
  v_wod_sec := v_wod_min*60;
  v_round_active := coalesce((v_sim#>>'{round_model,active_work_seconds}')::numeric,0);
  v_round_transition := coalesce((v_sim#>>'{round_model,transition_seconds}')::numeric,0);
  v_round_sec := greatest(1,v_round_active+v_round_transition);
  v_units := coalesce(v_sim->'per_exercise_units','[]'::jsonb);
  v_target_util := coalesce((v_c3_cfg#>>array['mechanic_duration_target_percent',v_mechanic])::numeric,85);
  v_target_sec := v_wod_sec*v_target_util/100.0;
  v_max_rounds := coalesce((v_cfg#>>'{mechanic_defaults,max_final_rounds}')::int,20);
  v_under_tol := coalesce((v_cfg#>>'{quality_gate,duration_underfill_tolerance_percent}')::numeric,20);
  v_over := coalesce((v_cfg#>>'{quality_gate,duration_overfill_percent}')::numeric,105);
  v_strength_rest := coalesce((v_c3_cfg#>>'{operational_assumptions,strength_rest_seconds}')::numeric,75);
  v_strength_max_sets := coalesce((v_cfg#>>'{mechanic_defaults,strength_max_sets}')::int,5);

  select
    coalesce(sum(coalesce(nullif(u->>'reps_total','')::numeric,0)),0),
    coalesce(sum(coalesce(nullif(u->>'distance_meters_total','')::numeric,nullif(u->>'distance_meters','')::numeric,0)),0),
    coalesce(sum(coalesce(nullif(u->>'duration_seconds_total','')::numeric,nullif(u->>'duration_seconds','')::numeric,0)),0),
    count(*) filter (where nullif(u->>'reps_total','') is not null),
    coalesce(sum(case when nullif(u->>'reps_total','') is not null then
      coalesce((u->>'estimated_active_work_seconds')::numeric,0)/greatest(1,(u->>'reps_total')::numeric)
      else 0 end),0)
  into v_base_reps,v_base_distance,v_base_holds,v_rep_exercises,v_increment_seconds
  from jsonb_array_elements(v_units) u;

  case v_mechanic
    when 'AMRAP' then
      v_rounds := greatest(1,least(v_max_rounds,coalesce((v_sim#>>'{mechanic_projection,expected_rounds_or_sets}')::numeric,1)));
      v_elapsed := v_wod_sec;
      v_active := least(v_elapsed,v_round_active*v_rounds);
      v_rest := greatest(0,v_elapsed-v_active-v_round_transition*v_rounds);
      v_multiplier := v_rounds;

    when 'EMOM' then
      v_cycles := floor(v_wod_min/greatest(1,v_n));
      v_rounds := v_cycles;
      v_elapsed := v_cycles*v_n*60;
      v_active := v_round_active*v_cycles;
      v_rest := greatest(0,v_elapsed-v_active);
      v_multiplier := v_cycles;
      if v_cycles<1 then v_status:='INFEASIBLE'; v_reasons:=v_reasons||jsonb_build_array('EMOM_NO_COMPLETE_CYCLE'); end if;
      if coalesce((v_sim#>>'{mechanic_projection,emom_min_station_rest_seconds}')::numeric,0) < coalesce((v_c3_cfg#>>'{operational_assumptions,emom_min_rest_seconds}')::numeric,10) then
        v_status:='INFEASIBLE'; v_reasons:=v_reasons||jsonb_build_array('EMOM_REST_MARGIN');
      end if;

    when 'FOR_TIME' then
      v_rounds := greatest(1,least(v_max_rounds,floor(v_target_sec/v_round_sec)));
      v_elapsed := v_round_sec*v_rounds;
      v_active := v_round_active*v_rounds;
      v_rest := greatest(0,v_elapsed-v_active-v_round_transition*v_rounds);
      v_multiplier := v_rounds;
      if v_elapsed>v_wod_sec then v_status:='INFEASIBLE'; v_reasons:=v_reasons||jsonb_build_array('FOR_TIME_EXCEEDS_CAP'); end if;

    when 'CIRCUIT' then
      v_rest_per_round := coalesce((v_c3_cfg#>>'{operational_assumptions,circuit_round_rest_seconds}')::numeric,45);
      v_rounds := greatest(1,least(v_max_rounds,floor((v_target_sec+v_rest_per_round)/(v_round_sec+v_rest_per_round))));
      v_elapsed := v_rounds*v_round_sec + greatest(0,v_rounds-1)*v_rest_per_round;
      v_active := v_round_active*v_rounds;
      v_rest := greatest(0,v_elapsed-v_active-v_round_transition*v_rounds);
      v_multiplier := v_rounds;

    when 'STRENGTH' then
      v_sets := 0;
      for i in 2..v_strength_max_sets loop
        if i*v_round_sec + greatest(0,i*v_n-1)*v_strength_rest <= v_target_sec then v_sets:=i; end if;
      end loop;
      if v_sets<2 then
        v_status:='INFEASIBLE'; v_reasons:=v_reasons||jsonb_build_array('STRENGTH_LT_2_SETS');
      else
        v_rounds := v_sets;
        v_elapsed := v_sets*v_round_sec + greatest(0,v_sets*v_n-1)*v_strength_rest;
        v_active := v_round_active*v_sets;
        v_rest := greatest(0,v_elapsed-v_active-v_round_transition*v_sets);
        v_multiplier := v_sets;
      end if;

    when 'LADDER' then
      for i in 3..coalesce((v_cfg#>>'{mechanic_defaults,ladder_max_rungs}')::int,12) loop
        v_tri := i*(i+1)/2.0;
        if v_round_active*v_tri + v_round_transition*i <= v_target_sec then v_rungs:=i; end if;
      end loop;
      if v_rungs<3 then
        v_status:='INFEASIBLE'; v_reasons:=v_reasons||jsonb_build_array('LADDER_LT_3_RUNGS');
      else
        v_tri := v_rungs*(v_rungs+1)/2.0;
        v_elapsed := v_round_active*v_tri + v_round_transition*v_rungs;
        v_active := v_round_active*v_tri;
        v_rest := greatest(0,v_elapsed-v_active);
        v_multiplier := v_tri;
      end if;

    when 'PYRAMID' then
      v_seq_sum := 9;
      v_pyramid_cycles := greatest(1,least(coalesce((v_cfg#>>'{mechanic_defaults,pyramid_max_cycles}')::int,3),
        floor(v_target_sec/greatest(1,v_round_active*v_seq_sum+v_round_transition*5))));
      v_elapsed := v_pyramid_cycles*(v_round_active*v_seq_sum+v_round_transition*5);
      v_active := v_pyramid_cycles*v_round_active*v_seq_sum;
      v_rest := greatest(0,v_elapsed-v_active);
      v_multiplier := v_pyramid_cycles*v_seq_sum;
      if v_elapsed>v_wod_sec then v_status:='INFEASIBLE'; v_reasons:=v_reasons||jsonb_build_array('PYRAMID_EXCEEDS_BUDGET'); end if;

    when 'PROGRESSIVE_INTERVAL' then
      v_interval := coalesce((v_cfg#>>'{mechanic_defaults,progressive_interval_seconds}')::numeric,60);
      v_reserve := coalesce((v_cfg#>>'{mechanic_defaults,progressive_reserve_seconds}')::numeric,8);
      v_stage := 0;
      for i in 1..v_wod_min loop
        v_stage_work := v_round_active + (i-1)*v_increment_seconds + v_round_transition;
        if v_stage_work <= v_interval-v_reserve then v_stage:=i; else exit; end if;
      end loop;
      if v_stage<1 then
        v_status:='INFEASIBLE'; v_reasons:=v_reasons||jsonb_build_array('PROGRESSIVE_START_DOES_NOT_FIT');
      else
        v_elapsed := v_stage*v_interval;
        v_active := v_stage*v_round_active + (v_stage-1)*v_stage/2.0*v_increment_seconds;
        v_rest := greatest(0,v_elapsed-v_active-v_round_transition*v_stage);
        v_multiplier := v_stage;
      end if;

    else
      v_status:='UNSUPPORTED_MECHANIC';
      v_reasons:=v_reasons||jsonb_build_array('UNSUPPORTED_MECHANIC:'||v_mechanic);
  end case;

  if v_mechanic='PROGRESSIVE_INTERVAL' then
    v_total_reps := v_base_reps*v_stage + v_rep_exercises*(v_stage-1)*v_stage/2.0;
    v_total_distance := 0;
    v_total_holds := 0;
  else
    v_total_reps := v_base_reps*v_multiplier;
    v_total_distance := v_base_distance*v_multiplier;
    v_total_holds := v_base_holds*v_multiplier;
  end if;

  v_density := case when v_elapsed>0 then least(100,v_active/v_elapsed*100) else 0 end;
  v_local_index := coalesce((v_sim#>>'{whole_wod_metrics,max_primary_muscle_share}')::numeric,0)*100;
  v_density_fit := greatest(0,100-abs(v_density-v_target_density));
  v_local_fit := greatest(0,100-abs(v_local_index-v_target_local));
  v_duration_util := case when v_wod_sec>0 then v_elapsed/v_wod_sec*100 else 0 end;
  v_duration_fit := greatest(0,100-abs(v_duration_util-v_target_util)*1.25);
  v_whole_fit := round(
    v_density_fit*coalesce((v_c3_cfg#>>'{whole_wod_fit_weights,density_fit}')::numeric,0.45)+
    v_local_fit*coalesce((v_c3_cfg#>>'{whole_wod_fit_weights,local_fatigue_fit}')::numeric,0.30)+
    v_duration_fit*coalesce((v_c3_cfg#>>'{whole_wod_fit_weights,duration_fit}')::numeric,0.25),2
  );

  if v_duration_util < greatest(0,v_target_util-v_under_tol) then v_duration_status:='UNDERFILLED'; end if;
  if v_duration_util > v_over then v_duration_status:='OVERFILLED'; end if;
  if v_status='OK' and v_duration_status='OVERFILLED' then
    v_status:='INFEASIBLE'; v_reasons:=v_reasons||jsonb_build_array('FINAL_DURATION_OVERFILLED');
  end if;

  v_overlay := case v_mechanic
    when 'AMRAP' then jsonb_build_object('duration_minutes',v_wod_min,'expected_rounds',round(v_rounds,1))
    when 'EMOM' then jsonb_build_object('duration_minutes',round(v_elapsed/60.0,1),'cycles',v_cycles,'station_seconds',60)
    when 'FOR_TIME' then jsonb_build_object('rounds',v_rounds,'cap_seconds',v_wod_sec)
    when 'CIRCUIT' then jsonb_build_object('rounds',v_rounds,'rest_between_rounds_seconds',v_rest_per_round)
    when 'STRENGTH' then jsonb_build_object('sets',v_sets,'rest_between_exercises_seconds',v_strength_rest)
    when 'LADDER' then jsonb_build_object('rungs',v_rungs,'start_reps',coalesce((v_cfg#>>'{mechanic_defaults,ladder_start_reps}')::int,2),'increment_reps',coalesce((v_cfg#>>'{mechanic_defaults,ladder_increment_reps}')::int,2))
    when 'PYRAMID' then jsonb_build_object('cycles',v_pyramid_cycles,'base_reps',coalesce((v_cfg#>>'{mechanic_defaults,pyramid_base_reps}')::int,4),'multipliers',v_cfg#>'{mechanic_defaults,pyramid_multipliers}')
    when 'PROGRESSIVE_INTERVAL' then jsonb_build_object('expected_stage',v_stage,'start_reps',coalesce((v_cfg#>>'{mechanic_defaults,progressive_start_reps}')::int,3),'increment_reps',coalesce((v_cfg#>>'{mechanic_defaults,progressive_increment_reps}')::int,1),'interval_seconds',v_interval,'stop_reserve_seconds',v_reserve)
    else '{}'::jsonb
  end;

  for v_ex in select value from jsonb_array_elements(coalesce(p_candidate->'exercises','[]'::jsonb))
  loop
    v_pres := coalesce(v_ex->'prescription','{}'::jsonb) || jsonb_build_object(
      'c4_solver_version','c4-final-v1.5',
      'block_mechanic',v_mechanic,
      'block_parameters',v_overlay,
      'target_rpe_min',p_stimulus#>>'{rpe_target,min}',
      'target_rpe_max',p_stimulus#>>'{rpe_target,max}'
    );
    v_final_exercises := v_final_exercises || jsonb_build_array(jsonb_set(v_ex,'{prescription}',v_pres,true));
  end loop;

  v_mechanic_json := jsonb_build_object(
    'mechanic_key',v_mechanic,
    'parameters',v_overlay,
    'wod_budget_minutes',v_wod_min,
    'predicted_elapsed_seconds',round(v_elapsed,2),
    'time_utilization_percent',round(v_duration_util,2),
    'duration_status',v_duration_status
  );

  return jsonb_set(p_candidate,'{exercises}',v_final_exercises,true) || jsonb_build_object(
    'c4_final',jsonb_build_object(
      'version','c4-final-v1.5',
      'status',v_status,
      'feasible',v_status='OK',
      'reasons',v_reasons,
      'mechanic_json',v_mechanic_json,
      'predicted_volume',jsonb_build_object(
        'total_reps',round(v_total_reps,2),
        'total_distance_meters',round(v_total_distance,2),
        'total_hold_seconds',round(v_total_holds,2),
        'active_work_seconds',round(v_active,2)
      ),
      'whole_wod_metrics',jsonb_build_object(
        'density_percent',round(v_density,2),
        'density_fit',round(v_density_fit,2),
        'local_fatigue_concentration_index',round(v_local_index,2),
        'local_fatigue_fit',round(v_local_fit,2),
        'duration_fit',round(v_duration_fit,2),
        'duration_status',v_duration_status,
        'time_utilization_percent',round(v_duration_util,2),
        'whole_wod_fit',v_whole_fit,
        'primary_muscle_exposure_ledger',v_sim#>'{whole_wod_metrics,primary_muscle_exposure_ledger}'
      )
    )
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.week_composer_manual_series_preview_v1(p_block jsonb, p_authored jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE output jsonb:='[]'; x jsonb; e jsonb; pres jsonb; u jsonb; elapsed numeric:=0; sets int; edited boolean:=false; t jsonb;
BEGIN
 FOR x IN SELECT value FROM jsonb_array_elements(p_block->'exercises') LOOP
  SELECT value->'manual_dose' INTO e FROM jsonb_array_elements(p_authored->'exercises') WHERE value->>'id'=x->>'id';
  pres:=public.week_composer_manual_exercise_v1(x->>'id',coalesce(x->'prescription_json','{}')||(x-'prescription_json'),e,p_block->>'type',null);
  IF coalesce(e,'{}')<>'{}' OR coalesce(pres->'manual_dose','{}')<>'{}' OR pres->>'duration_semantics'='per_side' OR pres->>'distance_semantics'='per_side' OR (pres->>'reps_semantics'='per_side' AND coalesce((pres->>'rest_between_sides_seconds')::numeric,0)>0) THEN
   edited:=true;
   x:=x||jsonb_strip_nulls(jsonb_build_object('sets',pres->'sets','reps',coalesce(pres->'execution_target_reps',pres->'reps'),'duration_seconds',coalesce(pres->'execution_target_duration_seconds',pres->'duration_seconds'),'rest_seconds',pres->'rest_seconds','duration_semantics',pres->'duration_semantics','distance_meters',coalesce(pres->'execution_target_distance_meters',pres->'distance_meters'),'distance_semantics',pres->'distance_semantics','prescription_json',pres));
  END IF;
  u:=public.week_composer_manual_unit_v1(x->>'id',pres);sets:=coalesce((pres->>'sets')::int,1);
  elapsed:=elapsed+sets*((u->>'estimated_active_work_seconds')::numeric+(u->>'estimated_transition_seconds')::numeric)+greatest(0,sets-1)*coalesce((pres->>'rest_between_sets_seconds')::numeric,(pres->>'rest_seconds')::numeric,0)
   +case when ((u->>'reps_total')::numeric>0 AND pres->>'reps_semantics'='per_side') OR ((u->>'duration_seconds')::numeric>0 AND pres->>'duration_semantics'='per_side') OR ((u->>'distance_meters')::numeric>0 AND pres->>'distance_semantics'='per_side') then sets*greatest(0,coalesce((pres->>'rest_between_sides_seconds')::numeric,0)) else 0 end;
  output:=output||jsonb_build_array(x);
 END LOOP;
 IF NOT edited THEN RETURN p_block; END IF;
 t:=(coalesce(nullif(p_block->'time','null'::jsonb),'{}')-ARRAY['components','utilization_percent'])||jsonb_build_object('budget_minutes',p_block->'minutes','recommended_seconds',coalesce(p_block#>'{time,recommended_seconds}',p_block#>'{time,prescribed_seconds}'),'prescribed_seconds',ceil(elapsed),'manual_estimate',true,'utilization_percent',round(elapsed/greatest(1,(p_block->>'minutes')::numeric*60)*100,2));
 RETURN p_block||jsonb_build_object('exercises',output,'time',t);
END $function$;

CREATE OR REPLACE FUNCTION public.week_composer_manual_unit_v1(p_id text, p_pres jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE r jsonb:=p_pres; n numeric; u jsonb;
BEGIN
 n:=coalesce((r->>'execution_target_reps')::numeric,(r->>'reps')::numeric,(r->>'reps_min')::numeric);
 IF n>0 THEN r:=(r-ARRAY['duration_seconds_min','duration_seconds_max','distance_meters_min','distance_meters_max'])||jsonb_build_object('reps_min',n,'reps_max',n);
 ELSE
  n:=coalesce((r->>'execution_target_duration_seconds')::numeric,(r->>'duration_seconds')::numeric,(r->>'duration_seconds_min')::numeric);
  IF n>0 THEN r:=r||jsonb_build_object('duration_seconds_min',n,'duration_seconds_max',n);
  ELSE n:=coalesce((r->>'execution_target_distance_meters')::numeric,(r->>'distance_meters')::numeric,(r->>'distance_meters_min')::numeric);IF n>0 THEN r:=r||jsonb_build_object('distance_meters_min',n,'distance_meters_max',n);END IF; END IF;
 END IF;
 u:=public.c3_unit_estimate(p_id,r,'c3-sim-default');

 RETURN u;
END $function$;
