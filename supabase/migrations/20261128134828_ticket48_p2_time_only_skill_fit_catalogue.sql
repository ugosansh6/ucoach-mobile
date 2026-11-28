-- #48 P2: time-only C2 fallback, Skill fit, safe V6 metadata.
-- No stored sessions, exercise identifiers, prescriptions types or tracking modes changed.
DO $guard$
BEGIN
 IF md5(pg_get_functiondef('c2_solver_prescription_pre_band_resistance_v1(uuid,text,jsonb,text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '7bfc895d997eea3e3e55492e62cd8e84' OR md5(pg_get_functiondef('skill_curriculum_duration_fit_v1(text,text,jsonb,integer,integer)'::regprocedure)) IS DISTINCT FROM '9b931f711849117d975d8f9bc0107c10' THEN RAISE EXCEPTION 'Ticket48: unexpected source definition'; END IF;
 IF (SELECT count(*) FROM public.exercises WHERE id='EX_C03' AND movement_side IS NULL)<>1 OR (SELECT count(*) FROM public.exercises WHERE id IN ('EX045','EX081','EX101','EX134','EX149','EX150','EX460','EX461','EX462','EX465','EX511','EXW040') AND movement_side='Bilateral')<>12 THEN RAISE EXCEPTION 'Ticket48: catalogue precondition changed'; END IF;
END $guard$;
CREATE OR REPLACE FUNCTION public.c2_solver_prescription_pre_band_resistance_v1(p_user_id uuid, p_exercise_id text, p_stimulus jsonb, p_mechanic_key text, p_progression_intent text DEFAULT NULL::text, p_inventory jsonb DEFAULT '[]'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  e record;
  s record;
  c record;
  v_reps_min int;
  v_reps_max int;
  v_time_min int;
  v_time_max int;
  v_distance_min int;
  v_distance_max int;
  v_rpe_min numeric:=coalesce((p_stimulus#>>'{rpe_target,min}')::numeric,6);
  v_rpe_max numeric:=coalesce((p_stimulus#>>'{rpe_target,max}')::numeric,8);
  v_density numeric:=coalesce((p_stimulus#>>'{density,score}')::numeric,50);
  v_intent text:=upper(coalesce(nullif(trim(p_progression_intent),''),'MAINTAIN'));
  v_progress_axis text:='none';
  v_load_strategy text:='not_applicable';
  v_load jsonb:='{}'::jsonb;
  v_numeric_load numeric:=null;
  v_cap_mature boolean:=false;
  v_cap_source text:='generic_catalog_default';
  v_fraction numeric:=public.c2_intent_repeatable_fraction_v1(p_progression_intent);
  v_upper_fraction numeric;
  v_repeat numeric;
  v_frontier_distance numeric;
  v_family text;
  v_cap_ctx jsonb:='{}'::jsonb;
  v_frontier jsonb:='[]'::jsonb;
  v_frontier_load numeric:=null;
begin
  select id,prescription_type,tracking_modes,movement_side,technical_complexity
  into e
  from public.exercises
  where id=p_exercise_id;
  if not found then raise exception 'Unknown exercise %',p_exercise_id; end if;

  select * into s
  from public.user_exercise_coach_state
  where user_id=p_user_id and exercise_id=p_exercise_id;

  select * into c
  from public.user_exercise_capabilities
  where user_id=p_user_id and exercise_id=p_exercise_id;

  v_family:=public.capability_family_from_tracking(e.tracking_modes,e.prescription_type);
  v_cap_ctx:=public.c2_capability_read_context_v1(p_user_id,p_exercise_id,v_family,'repeatable',now());
  v_cap_mature:=coalesce((v_cap_ctx->>'mature')::boolean,false);
  v_upper_fraction:=least(0.90,v_fraction+0.08);

  case coalesce(e.prescription_type,'reps_standard')
    when 'reps_heavy' then v_reps_min:=4;v_reps_max:=8;
    when 'metabolic_high' then v_reps_min:=12;v_reps_max:=16;
    when 'reps_unilateral' then v_reps_min:=8;v_reps_max:=12;
    when 'isometric' then
      if v_density>=70 then v_time_min:=20;v_time_max:=30; else v_time_min:=30;v_time_max:=40; end if;
    when 'erg_row' then
      if upper(p_mechanic_key) in ('AMRAP','FOR_TIME','PROGRESSIVE_INTERVAL','CHIPPER') then v_distance_min:=200;v_distance_max:=400; else v_distance_min:=150;v_distance_max:=300; end if;
    when 'erg_bike' then
      if upper(p_mechanic_key) in ('AMRAP','FOR_TIME','PROGRESSIVE_INTERVAL','CHIPPER') then v_distance_min:=400;v_distance_max:=800; else v_distance_min:=300;v_distance_max:=600; end if;
    when 'distance' then
      if upper(p_mechanic_key) in ('AMRAP','FOR_TIME','PROGRESSIVE_INTERVAL','CHIPPER') then v_distance_min:=20;v_distance_max:=40; else v_distance_min:=15;v_distance_max:=30; end if;
    else
      if upper(p_mechanic_key) in ('STRENGTH','SETS_REPS') then v_reps_min:=5;v_reps_max:=8;
      elsif v_density>=70 then v_reps_min:=8;v_reps_max:=12;
      else v_reps_min:=6;v_reps_max:=10;
      end if;
  end case;

  -- Time-only legacy types: reuse existing curriculum fallback, bounded 10–30s.
  if e.prescription_type in ('time','time_hold')
    and 'time'=any(e.tracking_modes) and not ('reps'=any(e.tracking_modes))
    and not ('distance'=any(e.tracking_modes))
  then
    v_time_min:=greatest(10,least(30,round((v_reps_min+v_reps_max)/2.0)::int*2));
    v_time_max:=v_time_min;
    v_reps_min:=null; v_reps_max:=null;
  end if;

  if v_cap_mature then
    if v_family='reps' then
      v_repeat:=nullif(c.reps_envelope#>>'{repeatable,repeatable_reps}','')::numeric;
      if v_repeat is not null and v_repeat>0 then
        v_reps_min:=greatest(1,floor(v_repeat*v_fraction)::int);
        v_reps_max:=greatest(v_reps_min,ceil(v_repeat*v_upper_fraction)::int);
        v_cap_source:='mature_reps_envelope_repeatable';
      end if;

    elsif v_family='load_reps' then
      v_load:=public.c4_resolve_numeric_load(p_exercise_id,p_inventory,c.load_envelope);
      if coalesce((v_load->>'confirmed')::boolean,false) then
        v_numeric_load:=nullif(v_load->>'load_kg','')::numeric;
        v_load_strategy:='confirmed_numeric_load';
        v_frontier:=case
          when jsonb_typeof(coalesce(c.load_envelope#>'{repeatable,frontier}','[]'::jsonb))='array'
            then coalesce(c.load_envelope#>'{repeatable,frontier}','[]'::jsonb)
          else '[]'::jsonb
        end;
        select max(nullif(x->>'reps','')::numeric)
        into v_repeat
        from jsonb_array_elements(v_frontier) x
        where nullif(x->>'load_kg','')::numeric is not null
          and abs(nullif(x->>'load_kg','')::numeric - v_numeric_load) <= 0.001;
        if v_repeat is not null and v_repeat>0 then
          v_reps_min:=greatest(1,floor(v_repeat*v_fraction)::int);
          v_reps_max:=greatest(v_reps_min,ceil(v_repeat*v_upper_fraction)::int);
          v_cap_source:='mature_load_reps_repeatable_frontier_at_confirmed_load';
        else
          v_cap_source:='mature_load_reps_confirmed_load_generic_reps';
        end if;
      else
        v_cap_source:='mature_load_reps_without_repeat_confirmed_numeric_load';
      end if;

    elsif v_family='time' then
      v_repeat:=nullif(c.time_envelope#>>'{repeatable,repeatable_seconds}','')::numeric;
      if v_repeat is not null and v_repeat>0 then
        v_time_min:=greatest(5,floor(v_repeat*v_fraction/5)*5)::int;
        v_time_max:=greatest(v_time_min,ceil(v_repeat*v_upper_fraction/5)*5)::int;
        v_cap_source:='mature_time_envelope_repeatable';
      end if;

    elsif v_family='pace' then
      v_frontier:=case
        when jsonb_typeof(coalesce(c.pace_envelope#>'{repeatable,frontier}','[]'::jsonb))='array'
          then coalesce(c.pace_envelope#>'{repeatable,frontier}','[]'::jsonb)
        else '[]'::jsonb
      end;
      select nullif(x->>'distance_meters','')::numeric
      into v_frontier_distance
      from jsonb_array_elements(v_frontier) x
      where nullif(x->>'distance_meters','') is not null
      order by nullif(x->>'distance_meters','')::numeric desc,
               nullif(x->>'pace_mps','')::numeric desc nulls last
      limit 1;
      if v_frontier_distance is not null and v_frontier_distance>0 then
        v_distance_min:=greatest(5,floor(v_frontier_distance*v_fraction/5)*5)::int;
        v_distance_max:=greatest(v_distance_min,ceil(v_frontier_distance*v_upper_fraction/5)*5)::int;
        v_cap_source:='mature_pace_distance_frontier_repeatable';
      end if;

    elsif v_family='loaded_distance' then
      v_load:=public.c4_resolve_numeric_load(p_exercise_id,p_inventory,c.distance_envelope);
      if coalesce((v_load->>'confirmed')::boolean,false) then
        v_numeric_load:=nullif(v_load->>'load_kg','')::numeric;
        v_load_strategy:='confirmed_numeric_load';
        v_frontier:=case
          when jsonb_typeof(coalesce(c.distance_envelope#>'{repeatable,frontier}','[]'::jsonb))='array'
            then coalesce(c.distance_envelope#>'{repeatable,frontier}','[]'::jsonb)
          else '[]'::jsonb
        end;
        select nullif(x->>'distance_meters','')::numeric,
               nullif(x->>'load_kg','')::numeric
        into v_frontier_distance,v_frontier_load
        from jsonb_array_elements(v_frontier) x
        where nullif(x->>'distance_meters','') is not null
          and nullif(x->>'load_kg','')::numeric is not null
          and abs(nullif(x->>'load_kg','')::numeric - v_numeric_load) <= 0.001
        order by nullif(x->>'distance_meters','')::numeric desc,
                 nullif(x->>'pace_mps','')::numeric desc nulls last
        limit 1;
        if v_frontier_distance is not null and v_frontier_distance>0 then
          v_distance_min:=greatest(5,floor(v_frontier_distance*v_fraction/5)*5)::int;
          v_distance_max:=greatest(v_distance_min,ceil(v_frontier_distance*v_upper_fraction/5)*5)::int;
          v_cap_source:='mature_loaded_distance_frontier_at_confirmed_load';
        else
          v_cap_source:='mature_loaded_distance_confirmed_load_generic_distance';
        end if;
      else
        v_cap_source:='mature_loaded_distance_without_repeat_confirmed_numeric_load';
      end if;
    end if;
  end if;

  if 'load'=any(coalesce(e.tracking_modes,'{}'::text[])) and v_load_strategy='not_applicable' then
    if v_family='loaded_distance' and c.user_id is not null then
      v_load:=public.c4_resolve_numeric_load(p_exercise_id,p_inventory,c.distance_envelope);
    elsif c.user_id is not null then
      v_load:=public.c4_resolve_numeric_load(p_exercise_id,p_inventory,c.load_envelope);
    end if;
    if coalesce((v_load->>'confirmed')::boolean,false) then
      v_numeric_load:=nullif(v_load->>'load_kg','')::numeric;
      v_load_strategy:='confirmed_numeric_load';
    elsif exists(
      select 1
      from jsonb_array_elements(case when jsonb_typeof(coalesce(p_inventory,'[]'::jsonb))='array' then p_inventory else '[]'::jsonb end) x
      where nullif(x->>'load_kg','') is not null or nullif(x->>'max_load_kg','') is not null
    ) then
      v_load_strategy:='inventory_known_capability_unconfirmed';
    else
      v_load_strategy:='no_numeric_load_without_confirmed_inventory_and_capability';
    end if;
  end if;

  if v_intent='PROGRESS' and coalesce(s.recommendation,'') in ('PROGRESS_POSSIBLE','PROGRESS_RECOMMENDED') then
    if v_family='load_reps' then v_progress_axis:='reps_at_confirmed_load';
    elsif v_family='loaded_distance' then v_progress_axis:='distance_at_confirmed_load';
    elsif v_family='reps' then v_progress_axis:='reps';
    elsif v_family='time' then v_progress_axis:='time';
    elsif v_family='pace' then v_progress_axis:='distance';
    end if;
  elsif v_intent='RECALIBRATE' then
    v_progress_axis:='recalibration_only';
  end if;

  return jsonb_strip_nulls(jsonb_build_object(
    'solver_version','c2-prescription-v3-p1c',
    'simulation_only',true,
    'mechanic',upper(p_mechanic_key),
    'prescription_type',e.prescription_type,
    'tracking_modes',e.tracking_modes,
    'capability_family',v_family,
    'reps_min',v_reps_min,
    'reps_max',v_reps_max,
    'reps_semantics',case when e.prescription_type='reps_unilateral' then 'per_side' else 'total' end,
    'duration_seconds_min',v_time_min,
    'duration_seconds_max',v_time_max,
    'distance_meters_min',v_distance_min,
    'distance_meters_max',v_distance_max,
    'load_kg',v_numeric_load,
    'load_strategy',v_load_strategy,
    'load_resolution',case when 'load'=any(coalesce(e.tracking_modes,'{}'::text[])) then v_load else null end,
    'target_rpe_min',v_rpe_min,
    'target_rpe_max',v_rpe_max,
    'capability_source',v_cap_source,
    'capability_mature',v_cap_mature,
    'capability_confidence',nullif(v_cap_ctx->>'confidence','')::numeric,
    'capability_freshness',nullif(v_cap_ctx->>'freshness','')::numeric,
    'valid_evidence_count',nullif(v_cap_ctx->>'valid_evidence_count','')::int,
    'capability_read_context',v_cap_ctx,
    'progression_intent',v_intent,
    'intent_repeatable_fraction',v_fraction,
    'intent_upper_fraction',v_upper_fraction,
    'progression_axis',v_progress_axis,
    'progression_budget_rule','at_most_one_axis',
    'load_progression_rule','never_exceed_repeat_confirmed_numeric_load_outside_explicit_test',
    'unresolved_fields',jsonb_build_array('rounds','cap','whole_wod_density','whole_wod_volume')
  ));
end;
$function$;
CREATE OR REPLACE FUNCTION public.skill_curriculum_duration_fit_v1(p_exercise_id text, p_role text, p_current jsonb, p_allocated_duration_seconds integer, p_lesson_count integer DEFAULT 1)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare
  r jsonb := coalesce(p_current,'{}'::jsonb);
  v_role text := upper(coalesce(p_role,p_current->>'curriculum_role','FOUNDATION'));
  v_alloc integer := greatest(60,coalesce(p_allocated_duration_seconds,60));
  v_lesson_count integer := greatest(1,coalesce(p_lesson_count,1));
  v_original_sets integer := greatest(1,coalesce(nullif(p_current->>'sets','')::integer,1));
  v_sets integer;
  v_max_sets integer;
  v_rest integer := greatest(30,least(coalesce(nullif(p_current->>'rest_between_sets_seconds','')::integer,60),90));
  v_setup integer;
  v_buffer integer;
  v_fit_limit integer;
  v_predicted integer := 0;
  v_original_units integer := 0;
  v_units integer := 0;
  v_capped_units integer := 0;
  v_min_units integer := 1;
  v_seconds_per_unit integer := 3;
  v_side_multiplier integer := case when p_current->>'reps_semantics'='per_side' then 2 else 1 end;
  v_time_multiplier integer := case when p_current->>'duration_semantics'='per_side' then 2 else 1 end;
  v_time_side_rest integer := case when p_current->>'duration_semantics'='per_side' then greatest(0,coalesce(nullif(p_current->>'rest_between_sides_seconds','')::integer,0)) else 0 end;
  v_is_time boolean := false;
  v_is_attempts boolean := false;
  v_is_slow_technical boolean := false;
  v_descriptor text;
  v_adjusted boolean := false;
  v_status text := 'FIT';
begin
  v_descriptor := lower(concat_ws(' ',
    coalesce(p_exercise_id,''),
    coalesce(r->>'prescription_type',''),
    coalesce(r->>'curriculum_prescription_kind',''),
    coalesce(r->>'curriculum_stage',''),
    coalesce(r->>'curriculum_learning_objective',''),
    coalesce(r->>'curriculum_coach_focus','')
  ));

  v_is_time := coalesce(r->>'prescription_type','') in ('time_hold','isometric_hold')
    or (
      jsonb_typeof(r->'tracking_modes')='array'
      and (r->'tracking_modes') ? 'time'
      and not ((r->'tracking_modes') ? 'reps')
    );
  v_is_attempts := r ? 'quality_attempts_min' or r ? 'quality_attempts_max';
  -- Slow eccentric work needs more time per repetition. Generic coaching words
  -- such as "contrôlé" must not classify every technical movement as eccentric.
  v_is_slow_technical := v_descriptor ~ '(négat|negat|eccentr|descente|tempo)';

  v_setup := case when v_role='TARGET' then 20 else 15 end;
  v_buffer := greatest(10,floor(v_alloc*0.10)::integer);
  v_fit_limit := greatest(30,v_alloc-v_buffer);

  v_max_sets := case
    when v_is_attempts then 1
    -- Short timed holds remain inexpensive enough to repeat three times.
    -- Rep-based supporting drills are capped at two sets in a 3+ drill lesson.
    when v_lesson_count>=3
      and v_role in ('FOUNDATION','COMPANION','TRANSFER')
      and not v_is_time then 2
    else 3
  end;
  v_sets := greatest(1,least(v_original_sets,v_max_sets));

  if v_is_time then
    v_original_units := coalesce(
      nullif(r->>'execution_target_duration_seconds','')::integer,
      nullif(r->>'duration_seconds_max','')::integer,
      nullif(r->>'duration_seconds_min','')::integer,
      case
        when nullif(r->>'execution_target_reps','') is not null
          then greatest(10,least((r->>'execution_target_reps')::integer*2,30))
        else 20
      end
    );
    v_units := greatest(10,least(v_original_units,45));
    v_capped_units := v_units;
    v_min_units := 10;

    v_predicted := v_setup + v_sets*(v_units*v_time_multiplier+v_time_side_rest) + greatest(0,v_sets-1)*v_rest;
    while v_predicted>v_fit_limit and v_units>v_min_units loop
      v_units := greatest(v_min_units,v_units-5);
      v_predicted := v_setup + v_sets*(v_units*v_time_multiplier+v_time_side_rest) + greatest(0,v_sets-1)*v_rest;
    end loop;
    while v_predicted>v_fit_limit and v_sets>1 loop
      v_sets := v_sets-1;
      v_predicted := v_setup + v_sets*(v_units*v_time_multiplier+v_time_side_rest) + greatest(0,v_sets-1)*v_rest;
    end loop;
    while v_units<v_capped_units
      and v_setup + v_sets*(least(v_capped_units,v_units+5)*v_time_multiplier+v_time_side_rest) + greatest(0,v_sets-1)*v_rest<=v_fit_limit
    loop
      v_units := least(v_capped_units,v_units+5);
      v_predicted := v_setup + v_sets*(v_units*v_time_multiplier+v_time_side_rest) + greatest(0,v_sets-1)*v_rest;
    end loop;

    r := (r
      - 'execution_target_reps'
      - 'reps_min'
      - 'reps_max'
      - 'reps_semantics'
      - 'quality_attempts_min'
      - 'quality_attempts_max')
      || jsonb_build_object(
        'sets',v_sets,
        'execution_target_duration_seconds',v_units,
        'duration_seconds_min',v_units,
        'duration_seconds_max',v_units,
        'prescription_type','time_hold',
        'text',format('%s · %s sec',case when v_sets=1 then '1 série' else v_sets||' séries' end,v_units)
      );
  elsif v_is_attempts then
    v_original_units := greatest(1,coalesce(
      nullif(r->>'quality_attempts_max','')::integer,
      nullif(r->>'quality_attempts_min','')::integer,
      6
    ));
    v_units := v_original_units;
    v_capped_units := v_units;
    v_min_units := greatest(1,least(coalesce(nullif(r->>'quality_attempts_min','')::integer,3),v_units));
    v_seconds_per_unit := 10;
    v_sets := 1;
    v_predicted := v_setup + v_units*v_seconds_per_unit;
    while v_predicted>v_fit_limit and v_units>v_min_units loop
      v_units := v_units-1;
      v_predicted := v_setup + v_units*v_seconds_per_unit;
    end loop;

    r := (r
      - 'execution_target_reps'
      - 'reps_min'
      - 'reps_max'
      - 'reps_semantics'
      - 'execution_target_duration_seconds'
      - 'duration_seconds_min'
      - 'duration_seconds_max')
      || jsonb_build_object(
        'sets',1,
        'quality_attempts_min',least(v_min_units,v_units),
        'quality_attempts_max',v_units,
        'text',format('%s–%s tentatives propres',least(v_min_units,v_units),v_units)
      );
  else
    v_original_units := greatest(1,coalesce(
      nullif(r->>'execution_target_reps','')::integer,
      case
        when nullif(r->>'reps_min','') is not null and nullif(r->>'reps_max','') is not null
          then round(((r->>'reps_min')::numeric+(r->>'reps_max')::numeric)/2)::integer
        else null
      end,
      nullif(r->>'reps_max','')::integer,
      nullif(r->>'reps_min','')::integer,
      6
    ));
    v_units := least(v_original_units,case
      when coalesce((r->>'capability_mature')::boolean,false) then 8
      when v_role='TARGET' then 6
      when v_role='EXPLORATION' then 4
      else 5
    end);
    v_min_units := case when v_role='TARGET' then 3 else 3 end;
    v_units := greatest(v_min_units,v_units);
    v_capped_units := v_units;
    v_seconds_per_unit := case
      when v_is_slow_technical then 6
      when upper(coalesce(r->>'curriculum_prescription_kind',''))='CONTROL_REPS' then 4
      else 3
    end;

    v_predicted := v_setup + v_sets*v_units*v_seconds_per_unit*v_side_multiplier + greatest(0,v_sets-1)*v_rest;
    while v_predicted>v_fit_limit and v_units>v_min_units loop
      v_units := v_units-1;
      v_predicted := v_setup + v_sets*v_units*v_seconds_per_unit*v_side_multiplier + greatest(0,v_sets-1)*v_rest;
    end loop;
    while v_predicted>v_fit_limit and v_sets>1 loop
      v_sets := v_sets-1;
      v_predicted := v_setup + v_sets*v_units*v_seconds_per_unit*v_side_multiplier + greatest(0,v_sets-1)*v_rest;
    end loop;
    while v_units<v_capped_units
      and v_setup + v_sets*(v_units+1)*v_seconds_per_unit*v_side_multiplier + greatest(0,v_sets-1)*v_rest<=v_fit_limit
    loop
      v_units := v_units+1;
      v_predicted := v_setup + v_sets*v_units*v_seconds_per_unit*v_side_multiplier + greatest(0,v_sets-1)*v_rest;
    end loop;

    r := (r
      - 'execution_target_duration_seconds'
      - 'duration_seconds_min'
      - 'duration_seconds_max'
      - 'quality_attempts_min'
      - 'quality_attempts_max')
      || jsonb_build_object(
        'sets',v_sets,
        'execution_target_reps',v_units,
        'reps_min',v_units,
        'reps_max',v_units,
        'reps_semantics',coalesce(nullif(r->>'reps_semantics',''),'total'),
        'text',format('%s · %s reps%s',case when v_sets=1 then '1 série' else v_sets||' séries' end,v_units,case when v_side_multiplier=2 then ' / côté' else '' end),
        'estimated_seconds_per_rep',v_seconds_per_unit
      );
  end if;

  if v_predicted>v_fit_limit then
    v_status := 'MINIMUM_VOLUME_OVER_BUDGET';
  end if;
  v_adjusted := v_sets<>v_original_sets
    or v_units<>v_original_units
    or (v_is_time and nullif(p_current->>'execution_target_duration_seconds','') is null);

  return r || jsonb_build_object(
    'allocated_duration_seconds',v_alloc,
    'target_duration_minutes',ceil(v_alloc/60.0)::integer,
    'rest_between_sets_seconds',v_rest,
    'predicted_elapsed_seconds',v_predicted,
    'duration_fit_status',v_status,
    'duration_fit_adjusted',v_adjusted,
    'duration_fit_version','skill-duration-fit-v1',
    'duration_fit_buffer_seconds',v_buffer,
    'duration_fit_setup_seconds',v_setup,
    'duration_fit_limit_seconds',v_fit_limit,
    'duration_fit_includes_rest',true,
    'duration_fit_includes_setup',true,
    'duration_fit_semantic',case when v_is_time then 'TIME' when v_is_attempts then 'QUALITY_ATTEMPTS' else 'REPS' end
  );
end;
$function$;
UPDATE public.exercises SET movement_side='Bilateral' WHERE id='EX_C03' AND movement_side IS NULL;
UPDATE public.exercises SET movement_side='Alternating' WHERE id IN ('EX045','EX081','EX101','EX134','EX149','EX150','EX460','EX461','EX462','EX465','EX511','EXW040') AND movement_side='Bilateral';
