-- #48 approved Composer warm-up mobility scope only.
DO $guard$ BEGIN IF md5(pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '1c1def814b26ac0f7aa3e8f79acd3235' OR md5(pg_get_functiondef('public.week_compile_composer_day_j_v1(uuid,uuid,date,integer,text[],text[],text)'::regprocedure)) IS DISTINCT FROM 'd6e323e4aac8dc70d9b7eed866855cb7' OR md5(pg_get_functiondef('public.week_compile_composer_outdoor_day_j_v1(uuid,uuid,date,integer,text[],text[],text,jsonb)'::regprocedure)) IS DISTINCT FROM '5a3fc953480de20069e19e066260d932' OR md5(pg_get_functiondef('public.week_composer_prescription_preview_v1(uuid,jsonb,text[])'::regprocedure)) IS DISTINCT FROM 'c5bc11c12efd31aa1f2707b212e075ce' THEN RAISE EXCEPTION 'Unexpected source definition'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.c2_solver_prescription(p_user_id uuid, p_exercise_id text, p_stimulus jsonb, p_mechanic_key text, p_progression_intent text DEFAULT NULL::text, p_inventory jsonb DEFAULT '[]'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  r jsonb;
  v_band jsonb;
  v_readiness text:=coalesce(p_stimulus#>>'{readiness,band}',p_stimulus#>>'{readiness,raw}','normal');
begin
  r:=public.c2_solver_prescription_pre_band_resistance_v1(p_user_id,p_exercise_id,p_stimulus,p_mechanic_key,p_progression_intent,p_inventory);
  v_band:=public.c2_band_resistance_prescription_v1(p_exercise_id,p_inventory,v_readiness,p_progression_intent,p_mechanic_key);
  if v_band<>'{}'::jsonb then r:=r||v_band; end if;
  -- Approved continuous alternating preparation; retain the exact total dose.
  -- No new modes in fixed intervals or WOD mechanics.
  if upper(p_mechanic_key)='WARMUP' and p_exercise_id in ('EX166','EX518','EXW008')
    and r->>'reps_semantics'='total' and r?'reps_min' and r?'reps_max'
    and not (r?'duration_seconds_min' or r?'distance_meters_min') then
    r:=r||'{"execution_side_mode":"alternating"}'::jsonb;
  end if;
  -- Straddle dynamic: convert the old per-side range to physical total, not a reduction.
  if upper(p_mechanic_key)='WARMUP' and p_exercise_id='EXW032'
    and r->>'reps_semantics'='per_side' and r?'reps_min' and r?'reps_max'
    and not (r?'duration_seconds_min' or r?'distance_meters_min') then
    r:=r||jsonb_build_object('reps_min',(r->>'reps_min')::numeric*2,'reps_max',(r->>'reps_max')::numeric*2,'reps_semantics','total');
  end if;
  -- Explicit Composer preparation context only; no Today or WOD changes.
  if upper(p_mechanic_key)='WARMUP' and p_stimulus->>'preparation_context'='composer_mobility_v1'
      and p_exercise_id in ('EX161','EX163','EX519','EX520') then
    if p_exercise_id in ('EX161','EX163') and r->>'reps_semantics'='total'
        and r?'reps_min' and r?'reps_max' then
      r:=(r-ARRAY['reps_min','reps_max','reps_semantics','capability_read_context'])
        ||jsonb_build_object('duration_seconds_min',10,'duration_seconds_max',10,
          'prescription_type','time_hold','tracking_modes','["time"]'::jsonb,
          'capability_family','time','capability_source','mobility_warmup_time_budget',
          'capability_mature',false,'valid_evidence_count',0,'capability_confidence',0,'capability_freshness',0);
      r:=r||'{"duration_semantics":"per_side","execution_side_mode":"successive","mobility_warmup_contract":"v1"}'::jsonb;
    elsif p_exercise_id in ('EX519','EX520') and r?'duration_seconds_min' and r?'duration_seconds_max'
        and coalesce(r->>'duration_semantics','total')='total' then
      r:=(r-ARRAY['reps_semantics'])||jsonb_build_object(
        'duration_seconds_min',floor(least(40,greatest(10,(r->>'duration_seconds_min')::numeric))/2),
        'duration_seconds_max',floor(least(40,greatest(10,(r->>'duration_seconds_max')::numeric))/2),
        'duration_semantics','per_side','execution_side_mode','successive','mobility_warmup_contract','v1');
    end if;
  end if;
  return r;
end;
$function$;

CREATE OR REPLACE FUNCTION public.week_compile_composer_day_j_v1(p_user_id uuid, p_plan_item_id uuid, p_local_date date, p_readiness integer, p_pain_zones text[], p_available_equipment text[], p_environment_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_item public.user_training_plan_items%rowtype;
  v_draft jsonb; v_program_preview jsonb;
  v_blocks jsonb;
  v_b jsonb;
  v_e jsonb;
  v_ex public.exercises%rowtype;
  v_inventory jsonb;
  v_mechanic text;
  v_env text;
  v_focus text;
  v_region text;
  v_intent text;
  v_duration integer;
  v_minutes integer;
  v_wod_minutes integer;
  v_total_minutes integer := 0;
  v_count integer;
  v_cycles integer;
  v_sets integer;
  v_rounds integer;
  v_rest integer;
  v_reps integer;
  v_reps_max integer;
  v_work integer;
  v_work_seconds integer;
  v_estimated_round_seconds integer;
  v_block_key text;
  v_type text;
  v_pres jsonb;
  v_solver jsonb;
  v_strength_plan jsonb;
  v_wod_plan jsonb;
  v_deck_plan jsonb;
  v_deck_caps numeric[];
  v_shared_wod boolean;
  v_skill_plan jsonb;
  v_cardio_plan jsonb;
  v_params jsonb;
  v_ejson jsonb;
  v_out_blocks jsonb := '[]'::jsonb;
  v_out_exercises jsonb;
  v_ids text[] := '{}';
  v_block_ids text[] := '{}';
  v_keys text[] := '{}';
  v_id text;
  v_session_id uuid;
  v_exercise_instance_id uuid;
  v_active uuid;
  v_existing_status text;
  v_existing_source text;
  v_block_idx integer := 0;
  v_item_idx integer;
  v_wod_mechanic text;
  v_wod_params jsonb;
  v_pres_text text;
  v_rep_time integer;
  v_max_station integer;
  v_ctx jsonb;
  v_result jsonb;
  v_expected_stimulus jsonb;
begin
  if auth.uid() is not null and auth.uid() <> p_user_id then
    raise exception 'Forbidden user' using errcode='42501';
  end if;
  if p_user_id is null or p_plan_item_id is null or p_local_date is null then
    raise exception 'Missing Composer identity/date';
  end if;
  if p_readiness is null or p_readiness not between 1 and 10 then
    raise exception 'READINESS_REQUIRED';
  end if;
  if p_pain_zones is null or cardinality(p_pain_zones)=0 then
    raise exception 'PAIN_CHECK_REQUIRED';
  end if;
  if p_available_equipment is null then
    raise exception 'EQUIPMENT_CONFIRMATION_REQUIRED';
  end if;
  if p_local_date < current_date-1 or p_local_date > current_date+1 then
    raise exception 'DAY_J_ONLY';
  end if;

  -- Serialize same-day Composer and standard generation.
  perform pg_advisory_xact_lock(hashtextextended('ugerod:environment-generation:'||p_user_id::text||':'||p_local_date::text,0));
  perform pg_advisory_xact_lock(hashtextextended('ugerod:adaptive-generation:'||p_user_id::text||':'||p_local_date::text,0));
  select * into v_item
  from public.user_training_plan_items
  where id=p_plan_item_id and user_id=p_user_id
  for update;
  if not found or v_item.recommended_date is distinct from p_local_date then
    raise exception 'COMPOSER_DAY_MISMATCH';
  end if;
  if v_item.session_id is not null then
    select status,planning_context_json->>'session_source'
      into v_existing_status,v_existing_source
    from public.workout_sessions
    where id=v_item.session_id and user_id=p_user_id;
    if v_existing_source='W11_COMPOSER_DAY_J' then
      return jsonb_build_object('status','ALREADY_READY','session_id',v_item.session_id,
        'session_status',v_existing_status,'plan_item_id',v_item.id,'idempotent',true);
    end if;
    raise exception 'PLAN_ITEM_ALREADY_BOUND_TO_ANOTHER_SESSION';
  end if;
  if v_item.status not in ('available','claimed') then
    raise exception 'PLAN_ITEM_NOT_EDITABLE';
  end if;
  select id into v_active from public.workout_sessions
  where user_id=p_user_id and generation_local_date=p_local_date and status in ('generated','in_progress')
  order by generated_at desc limit 1;
  if v_active is not null then
    return jsonb_build_object('status','OTHER_SESSION_ACTIVE','session_id',v_active,
      'plan_item_id',v_item.id,'idempotent',false);
  end if;

  v_draft:=v_item.planning_context_json #> '{w11,composer_draft}';
  if jsonb_typeof(v_draft)<>'object' or coalesce(v_draft->>'version','')<>'w11-composer-draft-v1' then
    raise exception 'COMPOSER_DRAFT_NOT_FOUND';
  end if;
  if coalesce((v_draft->>'structure_stable')::boolean,false)<>true then
    raise exception 'UNSTABLE_COMPOSITION';
  end if;
  v_shared_wod:=coalesce(v_draft->>'wod_engine_version','')='C4_COMPOSER_V2';
  v_blocks:=v_draft #> '{architecture,blocks}';
  if jsonb_typeof(v_blocks)<>'array' or jsonb_array_length(v_blocks) not between 1 and 6 then
    raise exception 'COMPOSER_BLOCKS_INVALID';
  end if;
  v_duration:=nullif(v_draft->>'duration_minutes','')::integer;
  if v_duration is null or v_duration not between 15 and 180 then
    raise exception 'COMPOSER_DURATION_INVALID';
  end if;
  v_env:=upper(coalesce(v_draft->>'environment_code',''));
  if v_env not in ('HOME','BOX','GYM','OUTDOOR')
     or v_env<>upper(coalesce(p_environment_code,'')) then
    raise exception 'ENVIRONMENT_CHANGED_REQUIRES_RECOMPOSITION';
  end if;
  -- Outdoor needs the same explicit terrain gate as the standard generator.
  if v_env='OUTDOOR' and nullif(v_item.planning_context_json #>> '{w11,future_context,surface_code}','') is null then
    raise exception 'OUTDOOR_SURFACE_REQUIRED';
  end if;
  v_region:=nullif(v_draft->>'target_region','');
  v_focus:=coalesce(nullif(v_draft#>>'{intent,focus}',''),'General Fitness');
  v_intent:=coalesce(nullif(v_item.planned_progression_intent,''),'MAINTAIN');
  v_inventory:=public.resolve_user_equipment_inventory(p_user_id,p_available_equipment,'c4-final-default');
  v_mechanic:=upper(coalesce(v_draft#>>'{mechanic,key}',''));
  IF v_draft->>'personal_program_version'='PERSONAL_PROGRAM_V1' THEN v_program_preview:=public.week_personal_program_preview_v1(p_user_id,v_draft,p_available_equipment); END IF;
  if exists(select 1 from jsonb_array_elements(v_blocks) b where upper(b->>'type')='WOD') then
    if not v_shared_wod and (v_mechanic not in ('AMRAP','EMOM','FOR_TIME','CIRCUIT','HIIT')
       or not exists(select 1 from public.workout_mechanics m where m.mechanic_key=v_mechanic
          and m.active and m.mechanic_kind='core' and m.manual_free_eligible)) then
      raise exception 'COMPOSER_MECHANIC_NOT_EXECUTABLE_%',v_mechanic;
    end if;
  end if;

  -- Preflight the entire user-selected structure before creating anything.
  for v_b in select value from jsonb_array_elements(v_blocks) loop
    v_block_ids:='{}'; -- separate uniqueness per authored block
    v_type:=upper(coalesce(v_b->>'type',''));
    IF v_type<>'WOD' AND coalesce(v_b->'manual_parameters','{}')<>'{}' THEN RAISE EXCEPTION 'COMPOSER_MANUAL_UNSUPPORTED_BLOCK'; END IF;
    IF (v_type NOT IN ('SKILL','STRENGTH','WOD') OR (v_type='SKILL' AND public.week_composer_preferences_v1(v_draft)->>'skill_target_path_key' IS NOT NULL) OR (v_type='WOD' AND NOT v_shared_wod))
      AND (coalesce(v_b->'manual_parameters','{}')<>'{}' OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_b->'exercises') q WHERE coalesce(q->'manual_dose','{}')<>'{}'))
    THEN RAISE EXCEPTION 'COMPOSER_MANUAL_UNSUPPORTED_BLOCK'; END IF;
    if v_type not in ('WARMUP','TABATA','STRENGTH','SKILL','WOD','CARDIO') then
      raise exception 'COMPOSER_UNSUPPORTED_BLOCK_%',v_type;
    end if;
    if v_type=any(v_keys) then raise exception 'COMPOSER_DUPLICATE_BLOCK_%',v_type; end if;
    v_keys:=array_append(v_keys,v_type);
    v_minutes:=nullif(v_b->>'minutes','')::integer;
    if v_minutes is null or v_minutes<2 or v_minutes>90 then
      raise exception 'COMPOSER_INVALID_BLOCK_DURATION_%',v_type;
    end if;
    if v_type='TABATA' and v_minutes<>4 then
      raise exception 'TABATA_MUST_BE_4_MINUTES';
    end if;
    v_total_minutes:=v_total_minutes+v_minutes;
    if jsonb_typeof(v_b->'exercises')<>'array' or jsonb_array_length(v_b->'exercises')=0
       or jsonb_array_length(v_b->'exercises')>8 then
      raise exception 'COMPOSER_BLOCK_EXERCISES_INVALID_%',v_type;
    end if;
    if v_type='WOD' and v_mechanic='EMOM'
       and v_minutes<jsonb_array_length(v_b->'exercises') then
      raise exception 'EMOM_TOO_SHORT_FOR_STATIONS';
    end if;
    for v_e in select value from jsonb_array_elements(v_b->'exercises') loop
      v_id:=v_e->>'id';
      if v_id is null or v_id=any(v_block_ids) then
        raise exception 'COMPOSER_DUPLICATE_OR_MISSING_EXERCISE_%',coalesce(v_id,'null');
      end if;
      v_block_ids:=array_append(v_block_ids,v_id);
      v_ids:=array_append(v_ids,v_id);
      select * into v_ex from public.exercises where id=v_id;
      if not found then raise exception 'COMPOSER_UNKNOWN_EXERCISE_%',v_id; end if;
      if not public.exercise_environment_eligible_v1(v_id,v_env)
        or not public.exercise_safe_for_zones(v_id,public.normalize_body_zone_ids(p_pain_zones))
        or not public.exercise_equipment_compatible(v_id,v_inventory) then
        raise exception 'COMPOSER_EXERCISE_INCOMPATIBLE_%',v_id;
      end if;
      if v_type='WARMUP' and not coalesce(v_ex.warmup_eligible,false) then
        raise exception 'COMPOSER_NOT_WARMUP_ELIGIBLE_%',v_id;
      end if;
      if v_type='TABATA' and not coalesce(v_ex.tabata_eligible,false) then
        raise exception 'COMPOSER_NOT_TABATA_ELIGIBLE_%',v_id;
      end if;
    end loop;
  end loop;
  if v_total_minutes>v_duration then
    raise exception 'COMPOSER_TIME_BUDGET_EXCEEDED';
  end if;

  -- Store the selected workload as an explicit user-authored expected-stimulus
  -- contract; the generic C4 target policy may not support every Composer focus.
  begin
    v_expected_stimulus:=public.build_session_stimulus_target(v_focus,v_duration,
      p_readiness::text,v_region,v_intent,'c4-final-default');
  exception when others then
    v_expected_stimulus:=jsonb_build_object(
      'stimulus_model_status','USER_AUTHORED_NOT_AUTO_DERIVED');
  end;
  v_expected_stimulus:=coalesce(v_expected_stimulus,'{}'::jsonb)||
    jsonb_build_object('source','W11_COMPOSER_DAY_J','user_authored',true,
      'focus',v_focus,'duration_minutes',v_duration,'readiness',p_readiness,
      'target_region',v_region,'progression_intent',v_intent,
      'auto_generation_used',false);

  -- A single transaction owns both the session and every exercise; any failed
  -- dose, compatibility or density check rolls everything back.
  v_session_id:=gen_random_uuid();
  insert into public.workout_sessions (
    id,user_id,status,duration_minutes,target_region,readiness,focus,
    available_equipment,injured_zones,generated_at,progression_intent,
    generated_workout,planning_context_json,expected_stimulus_json,quality_gate_json,generation_local_date,
    planned_environment_code,planned_environment_source,planned_environment_selected_at,planned_surface_code
  ) values (
    v_session_id,p_user_id,'generated',v_duration,v_region,p_readiness::text,v_focus,
    p_available_equipment,p_pain_zones,now(),v_intent,
    jsonb_build_object('version','w11-composer-player-v1','blocks','[]'::jsonb),
    jsonb_build_object('session_source','W11_COMPOSER_DAY_J','plan_item_id',v_item.id,
      'composer_draft',v_draft,'user_block_order_preserved',true,'day_j_readiness',p_readiness),
    v_expected_stimulus,
    jsonb_build_object('source','w11-composer-finalizer-v1','pass',true,
      'user_exercise_choices_preserved',true,'time_budget_minutes',v_duration),
    p_local_date,v_env,'USER_COMPOSER',now(),
    nullif(v_item.planning_context_json #>> '{w11,future_context,surface_code}','')
  );

  for v_b in select value from jsonb_array_elements(v_blocks) loop
    v_block_idx:=v_block_idx+1;
    v_type:=upper(v_b->>'type');
    v_minutes:=(v_b->>'minutes')::integer;
    v_count:=jsonb_array_length(v_b->'exercises');
    v_block_key:=case v_type when 'WARMUP' then 'warm_up'
      when 'TABATA' then 'tabata' when 'STRENGTH' then 'strength'
      when 'SKILL' then 'skill' else 'wod' end;
    v_params:='{}'::jsonb;
    v_rounds:=null;
    v_rest:=null;
    v_wod_minutes:=v_minutes;
    v_wod_plan:=null;
    v_skill_plan:=null;
    if v_type='CARDIO' then
      v_cardio_plan:=public.week_composer_cardio_authority_v1(p_user_id,public.week_composer_outdoor_context_v1(v_draft)||jsonb_build_object('focus',v_focus,'session_minutes',v_duration,
        'block_minutes',v_minutes,'environment_code',v_env,'equipment_names',to_jsonb(p_available_equipment),
        'pain_zones',to_jsonb(p_pain_zones),'readiness',p_readiness::text,'target_region',v_region,
        'progression_intent',v_intent,'exercises',v_b->'exercises'));
      if v_cardio_plan->>'status'<>'READY' then raise exception 'COMPOSER_CARDIO_RECOMPOSITION_REQUIRED_%',v_cardio_plan->>'reason'; end if;
      v_out_exercises:='[]'; v_item_idx:=0;
      for v_e in select value from jsonb_array_elements(v_cardio_plan#>'{block,exercises}') loop
        v_item_idx:=v_item_idx+1; v_exercise_instance_id:=gen_random_uuid();
        insert into public.workout_session_exercises(id,session_id,exercise_id,exercise_name,block_key,position,prescription,prescription_json,status,user_execution_status,expected_outcome_json,selection_provenance)
          values(v_exercise_instance_id,v_session_id,v_e->>'exercise_id',v_e->>'name','cardio',v_item_idx,
            v_e#>>'{prescription,text}',v_e->'prescription','pending','pending',v_e->'prescription','USER_SELECTED');
        v_out_exercises:=v_out_exercises||jsonb_build_array(v_e||jsonb_build_object('session_exercise_id',v_exercise_instance_id));
      end loop;
      v_out_blocks:=v_out_blocks||jsonb_build_array((v_cardio_plan->'block')||jsonb_build_object('exercises',v_out_exercises,'block_order',v_block_idx,'module_code','CARDIO','manual_selection',true));
      continue;
    end if;
    if v_type='WOD' and v_shared_wod then
      v_wod_plan:=public.week_composer_wod_authority_v2(p_user_id,jsonb_build_object(
        'mechanic_key',v_mechanic,'variant_key',v_draft#>>'{mechanic,variant_key}',
        'session_minutes',v_duration,'block_minutes',v_minutes,'exercises',v_b->'exercises',
        'equipment_names',to_jsonb(p_available_equipment),'environment_code',v_env,'focus',v_focus,
        'target_region',v_region,'progression_intent',v_intent,'readiness',p_readiness::text,
        'pain_zones',to_jsonb(p_pain_zones)));
      if v_wod_plan->>'status'<>'READY' then
        raise exception 'COMPOSER_WOD_RECOMPOSITION_REQUIRED_%',v_wod_plan->>'reason';
      end if;
      v_wod_plan:=public.week_composer_manual_wod_v1(v_wod_plan,v_b);
      v_params:=v_wod_plan->'parameters';
      if v_mechanic='DECK' then
        select array_agg(public.c4_deck_exercise_rep_cap_v1(p_user_id,value->>'exercise_id',p_readiness::text,v_intent) order by ordinality)
        into v_deck_caps from jsonb_array_elements(v_wod_plan#>'{candidate,exercises}') with ordinality;
        v_deck_plan:=public.c4_build_deck_plan_v2(v_session_id,(v_params->>'cards')::int,v_deck_caps);
        if not coalesce((v_deck_plan->>'safe')::boolean,false) then raise exception 'COMPOSER_NO_SAFE_DECK_DRAW'; end if;
        v_params:=v_params||jsonb_build_object('deck_order',v_deck_plan->'deck_order',
          'deck_order_version','deck-adaptive-order-v1','deck_suit_reps',v_deck_plan->'suit_reps',
          'deck_suit_card_counts',v_deck_plan->'suit_card_counts','deck_shuffle_attempt',v_deck_plan->'shuffle_attempt',
          'source_deck_cards',52,'without_replacement',true,'safe_random_draw',true);
      end if;
      v_sets:=null;
    elsif v_program_preview IS NOT NULL AND v_type IN ('WARMUP','STRENGTH') THEN
      SELECT value INTO v_ctx FROM jsonb_array_elements(v_program_preview->'blocks') WHERE value->>'type'=v_type;
      v_sets:=CASE WHEN v_type='WARMUP' THEN (v_ctx#>>'{exercises,0,sets}')::int ELSE NULL END;
      v_params:=jsonb_build_object('duration_minutes',v_minutes,'time',v_ctx->'time','manual_per_exercise',true,'dose_authority','PERSONAL_PROGRAM_V1')||CASE WHEN v_type='WARMUP' THEN jsonb_build_object('rounds',v_sets) ELSE '{}'::jsonb END;
    elsif v_type='WARMUP' then
      v_sets:=case when v_draft->>'skill_engine_version'='C4_COMPOSER_SKILL_V1' then 3 when v_minutes>=6 then 2 else 1 end;
      v_params:=jsonb_build_object('rounds',v_sets);
    elsif v_type='TABATA' then
      v_sets:=1;
      v_params:=jsonb_build_object('rounds',8,'work_seconds',20,'rest_seconds',10,
        'duration_minutes',4,'exercise_count',v_count);
    elsif v_type='STRENGTH' then
      v_strength_plan:=public.week_composer_strength_authority_v2(
        p_user_id,v_b->'exercises',v_duration,v_minutes,v_intent,
        p_available_equipment,v_focus,v_region,
        public.normalize_session_readiness(p_readiness::text),v_env
      );
      if v_strength_plan->>'status'<>'READY' then
        raise exception 'COMPOSER_STRENGTH_RECOMPOSITION_REQUIRED_%',v_strength_plan->>'status';
      end if;
      v_sets:=(v_strength_plan->>'sets')::int;
      v_rest:=(v_strength_plan->>'rest_seconds')::int;
      v_params:=jsonb_build_object(
        'sets',v_sets,'rest_seconds',v_rest,'duration_minutes',v_minutes,
        'dose_authority',v_strength_plan->>'source','time',v_strength_plan->'time'
      );
    elsif v_type='SKILL' then
      if v_draft->>'skill_engine_version'='C4_COMPOSER_SKILL_V1' then
        v_skill_plan:=public.week_composer_skill_authority_v1(p_user_id,
          public.week_composer_skill_context_v1(v_draft,v_b,p_available_equipment,p_pain_zones,p_readiness::text));
        if v_skill_plan->>'status'<>'READY' then
          raise exception 'COMPOSER_SKILL_RECOMPOSITION_REQUIRED_%',v_skill_plan->>'reason';
        end if;
        v_sets:=null;
        v_params:=jsonb_build_object('duration_minutes',v_minutes,'dose_authority',v_skill_plan->>'source','time',v_skill_plan->'time');
      else
        v_sets:=case when v_minutes>=15 then 3 else 2 end;
        v_rest:=60;
        v_params:=jsonb_build_object('sets',v_sets,'rest_seconds',v_rest,'duration_minutes',v_minutes);
      end if;
    else
      v_sets:=null;
      if v_mechanic='EMOM' then
        v_cycles:=floor(v_minutes::numeric/v_count)::integer;
        v_wod_minutes:=v_cycles*v_count;
        v_params:=jsonb_build_object('duration_minutes',v_wod_minutes,
          'cycles',v_cycles,'station_seconds',60,'exercise_count',v_count,
          'transition_budget_minutes',v_minutes-v_wod_minutes);
      elsif v_mechanic='AMRAP' then
        v_params:=jsonb_build_object('duration_minutes',v_minutes,'exercise_count',v_count);
      elsif v_mechanic='FOR_TIME' then
        v_rounds:=greatest(1,least(5,floor(v_minutes::numeric/4)::integer));
        v_params:=jsonb_build_object('rounds',v_rounds,'time_cap_minutes',v_minutes,
          'cap_seconds',v_minutes*60);
      elsif v_mechanic='CIRCUIT' then
        v_rounds:=greatest(2,least(4,floor(v_minutes::numeric/5)::integer));
        v_params:=jsonb_build_object('rounds',v_rounds,'rest_seconds',45,'rest_between_rounds_seconds',45,
          'duration_minutes',v_minutes);
      elsif v_mechanic='HIIT' then
        v_cycles:=floor(v_minutes::numeric/v_count)::integer;
        if v_cycles<2 then raise exception 'HIIT_TOO_SHORT_FOR_STATIONS'; end if;
        v_wod_minutes:=v_cycles*v_count;
        v_params:=jsonb_build_object('rounds',v_cycles,'exercise_count',v_count,
          'work_seconds',40,'rest_seconds',20,'duration_minutes',v_wod_minutes,
          'transition_budget_minutes',v_minutes-v_wod_minutes);
      end if;
    end if;
    v_estimated_round_seconds:=0;
    v_out_exercises:='[]'::jsonb;
    v_item_idx:=0;
    for v_e in select value from jsonb_array_elements(v_b->'exercises') loop
      v_item_idx:=v_item_idx+1;
      v_id:=v_e->>'id';
      select * into v_ex from public.exercises where id=v_id;
      if v_program_preview IS NOT NULL then
        SELECT ex->'prescription_json' INTO v_pres FROM jsonb_array_elements(v_program_preview->'blocks') z CROSS JOIN LATERAL jsonb_array_elements(z->'exercises') ex WHERE z->>'type'=v_type AND ex->>'id'=v_id;
        IF v_pres IS NULL THEN RAISE EXCEPTION 'PERSONAL_PROGRAM_DOSE_MISSING'; END IF;
        v_solver:=v_pres;
      elsif v_skill_plan is not null then
        select value->'prescription' into v_pres from jsonb_array_elements(v_skill_plan->'exercises')
          where value->>'exercise_id'=v_id;
        if v_pres is null then raise exception 'COMPOSER_SKILL_DOSE_MISSING'; end if;
        v_solver:=v_pres;
      elsif v_wod_plan is not null then
        select value->'prescription' into v_pres from jsonb_array_elements(v_wod_plan#>'{candidate,exercises}')
        where value->>'exercise_id'=v_id;
        if v_pres is null then raise exception 'COMPOSER_WOD_DOSE_MISSING'; end if;
        v_pres:=v_pres||jsonb_build_object('block_parameters',v_params);
        v_solver:=v_pres;
      else
      if v_type='STRENGTH' then
        select value->'solver_reference' into v_solver
        from jsonb_array_elements(v_strength_plan->'exercises') value
        where value->>'id'=v_id limit 1;
      else
        v_solver:=public.c2_solver_prescription(p_user_id,v_id,case when v_type='WARMUP' then '{"preparation_context":"composer_mobility_v1"}'::jsonb else '{}'::jsonb end,
          case when v_type='WARMUP' then 'WARMUP'
            when v_type='TABATA' then 'TABATA'
            when v_type='SKILL' then 'STRENGTH'
            else v_mechanic end,v_intent,v_inventory);
      end if;
      if jsonb_typeof(v_solver)<>'object' then raise exception 'COMPOSER_DOSE_UNAVAILABLE_%',v_id; end if;
      v_reps:=case when jsonb_typeof(v_solver->'reps_min')='number'
        then (v_solver->>'reps_min')::integer else null end;
      v_reps_max:=case when jsonb_typeof(v_solver->'reps_max')='number'
        then (v_solver->>'reps_max')::integer else null end;
      v_reps:=coalesce(v_reps,v_reps_max);
      v_pres:=jsonb_build_object('source','w11_composer_day_j_v1','finalized',true,
        'tracking_modes',case when v_type='WARMUP' and v_solver->>'mobility_warmup_contract'='v1' then v_solver->'tracking_modes' else coalesce(to_jsonb(v_ex.tracking_modes),'[]'::jsonb) end,
        'target_rpe_min',v_solver->'target_rpe_min','target_rpe_max',v_solver->'target_rpe_max',
        'solver_reference',v_solver,'duration_budget_minutes',v_minutes);
      if v_type='TABATA' then
        v_pres:=v_pres||jsonb_build_object('mechanic','TABATA','protocol',
          jsonb_build_object('rounds',8,'work_seconds',20,'rest_seconds',10),
          'duration_seconds',20,'text','20 s effort / 10 s récupération · 4 cycles par mouvement');
      elsif v_reps is not null and v_reps>0 then
        -- Strength doses are owned by C2/C4; do not apply a second cap.
        if v_type='STRENGTH' then
          v_reps:=greatest(1,v_reps);
        else
          v_reps:=greatest(1,least(v_reps,30));
        end if;
        -- Keep a real rest window inside each EMOM minute. Cap prescribed reps
        -- from the solver, never increase them to fill the available minute.
        if v_type='WOD' and v_mechanic='EMOM' then
          v_reps:=least(v_reps,10);
        end if;
        v_rep_time:=case when v_type='WOD' then 4 else 5 end;
        v_work_seconds:=v_reps*v_rep_time;
        v_estimated_round_seconds:=v_estimated_round_seconds+v_work_seconds+10;
        if v_type='WOD' and v_mechanic='EMOM' and v_work_seconds>42 then
          v_reps:=greatest(1,floor(42.0/v_rep_time)::integer);
          v_work_seconds:=v_reps*v_rep_time;
        end if;
        v_pres:=v_pres||jsonb_build_object('reps_min',v_reps,'reps_max',v_reps,
          'reps_semantics',coalesce(v_solver->>'reps_semantics','total'));
        if v_sets is not null then
          v_pres:=v_pres||jsonb_build_object('sets',v_sets,'rest_seconds',coalesce(v_rest,0));
        end if;
        v_pres:=v_pres||jsonb_build_object('text',
          case when v_sets is not null then v_sets||' × ' else '' end||v_reps||' reps');
      elsif jsonb_typeof(v_solver->'duration_seconds_min')='number' then
        v_work_seconds:=case when v_type='STRENGTH' or (v_type='WARMUP' and v_solver->>'mobility_warmup_contract'='v1') then
          (v_solver->>'duration_seconds_min')::integer
          else least(40,greatest(10,(v_solver->>'duration_seconds_min')::integer)) end;
        v_estimated_round_seconds:=v_estimated_round_seconds+v_work_seconds*case when v_type='WARMUP' and v_solver->>'mobility_warmup_contract'='v1' then 2 else 1 end+10;
        v_pres:=v_pres||jsonb_build_object('duration_seconds',v_work_seconds,
          'text',v_work_seconds||' s'||case when v_type='WARMUP' and v_solver->>'mobility_warmup_contract'='v1' then ' / côté' else '' end);
      elsif jsonb_typeof(v_solver->'distance_meters_min')='number' then
        v_pres:=v_pres||jsonb_build_object('distance_meters',
          (v_solver->>'distance_meters_min')::integer,
          'text',(v_solver->>'distance_meters_min')||' m');
        v_estimated_round_seconds:=v_estimated_round_seconds+45;
      else
        raise exception 'COMPOSER_EXERCISE_DOSE_NOT_ACTIONABLE_%',v_id;
      end if;
      -- Preserve explicit series scope/mode, without inferring from anatomy or changing fixed intervals.
      if v_type in ('WARMUP','SKILL','STRENGTH') then
        v_pres:=v_pres||jsonb_strip_nulls(jsonb_build_object('duration_semantics',CASE WHEN v_reps IS NULL AND jsonb_typeof(v_solver->'duration_seconds_min')='number' THEN v_solver->'duration_semantics' END,'distance_semantics',CASE WHEN v_reps IS NULL AND jsonb_typeof(v_solver->'duration_seconds_min') IS DISTINCT FROM 'number' AND jsonb_typeof(v_solver->'distance_meters_min')='number' THEN v_solver->'distance_semantics' END,'execution_side_mode',v_solver->'execution_side_mode','execution_side',v_solver->'execution_side','rest_between_sides_seconds',v_solver->'rest_between_sides_seconds'));
      end if;
      -- Numeric loads only from confirmed engine prescriptions (never inferred).
      if jsonb_typeof(v_solver->'load_kg')='number' then
        v_pres:=v_pres||jsonb_build_object('load_kg',v_solver->'load_kg',
          'load_scope',v_solver->'load_scope');
      end if;
      end if; -- canonical WOD prescriptions bypass the legacy scalar formatter
      if v_type in ('WARMUP','STRENGTH','SKILL') and v_sets is not null then
        v_pres:=v_pres||jsonb_build_object('sets',v_sets,'rest_seconds',coalesce(v_rest,0),
          'reps_semantics',coalesce(v_pres->>'reps_semantics',v_solver->>'reps_semantics','total'));
      end if;
      IF v_program_preview IS NULL AND v_type IN ('STRENGTH','SKILL') THEN
        v_pres:=public.week_composer_manual_exercise_v1(v_id,v_pres,v_e->'manual_dose',v_type,null);
      END IF;
      v_exercise_instance_id:=gen_random_uuid();
      insert into public.workout_session_exercises (
        id,session_id,exercise_id,exercise_name,block_key,position,status,
        prescription,prescription_json,expected_outcome_json,
        expected_rpe_min,expected_rpe_max,solver_decision_json,selection_provenance,user_execution_status
      ) values (
        v_exercise_instance_id,v_session_id,v_id,coalesce(v_ex.display_name,v_ex.name),
        v_block_key,v_item_idx,'pending',v_pres->>'text',v_pres,v_pres,
        nullif(v_pres->>'target_rpe_min','')::numeric,
        nullif(v_pres->>'target_rpe_max','')::numeric,
        jsonb_build_object('source','w11_composer_day_j_v1','selection_provenance','USER_COMPOSER',
          'solver_source',v_solver->>'solver_version','original_block_type',v_type),
        'USER_SELECTED','pending'
      );
      v_ejson:=jsonb_build_object('id',v_id,'exercise_id',v_id,
        'session_exercise_id',v_exercise_instance_id,
        'name',coalesce(v_ex.display_name,v_ex.name),
        'family',v_ex.exercise_family,'region',v_ex.body_region,
        'pattern',v_ex.movement_pattern,'tracking_modes',case when v_type='WARMUP' and v_solver->>'mobility_warmup_contract'='v1' then v_solver->'tracking_modes' else to_jsonb(v_ex.tracking_modes) end,
        'prescription',v_pres,'prescription_json',v_pres);
      v_out_exercises:=v_out_exercises||jsonb_build_array(v_ejson);
    end loop;
    if v_type='WOD' and v_wod_plan is null and (
       (v_mechanic='AMRAP' and v_estimated_round_seconds>v_minutes*60*0.85)
       or (v_mechanic in ('FOR_TIME','CIRCUIT')
         and (v_estimated_round_seconds*v_rounds
            + greatest(0,v_rounds-1)*coalesce(v_params->>'rest_seconds','0')::integer)>v_minutes*60*0.85)
       ) then
      raise exception 'COMPOSER_DENSITY_EXCEEDS_BUDGET';
    end if;
    IF v_program_preview IS NULL AND v_type IN ('SKILL','STRENGTH') THEN
      v_ctx:=public.week_composer_manual_series_preview_v1(jsonb_build_object('type',v_type,'minutes',v_minutes,'time',v_params->'time','exercises',v_out_exercises),jsonb_build_object('exercises','[]'::jsonb));
      IF v_ctx#>>'{time,manual_estimate}'='true' THEN
        v_params:=v_params||jsonb_build_object('time',v_ctx->'time','manual_per_exercise',true);
        IF v_skill_plan IS NOT NULL THEN v_skill_plan:=v_skill_plan||jsonb_build_object('time',v_ctx->'time'); END IF;
      END IF;
    END IF;
    if v_type='WOD' then
      v_wod_mechanic:=v_mechanic;
      v_wod_params:=v_params;
    end if;
    v_out_blocks:=v_out_blocks||jsonb_build_array(jsonb_build_object(
      'block_key',v_block_key,'block_name',coalesce(v_b->>'label',initcap(v_type)),
      'module_code',v_type,'duration_minutes',v_wod_minutes,
      'mechanic',case when v_type='WOD' then v_mechanic when v_type='STRENGTH' then 'SETS_REPS'
        when v_type='TABATA' then 'TABATA' when v_type='WARMUP' then 'WARMUP' else 'SKILL' end,
      'mechanic_json',jsonb_build_object(
        'mechanic_key',case when v_type='WOD' then v_mechanic when v_type='STRENGTH' then 'SETS_REPS'
        when v_type='TABATA' then 'TABATA' when v_type='WARMUP' then 'WARMUP' else 'SKILL' end,
        'variant_key',case when v_type='WOD' and v_shared_wod then v_draft#>>'{mechanic,variant_key}' else null end,
        'parameters',v_params,'source','W11_COMPOSER_DAY_J'),
      'exercises',v_out_exercises,'user_editable',true,'manual_selection',true,
      'block_order',v_block_idx,'warmup_rounds',case when v_type='WARMUP' then v_sets else null end
    )||case when v_skill_plan is not null then jsonb_build_object(
      'skill_contract',v_skill_plan->'skill_contract','curriculum',v_skill_plan->'curriculum',
      'skill_path',v_skill_plan->'skill_path','time',v_skill_plan->'time') else '{}'::jsonb end);
  end loop;

  update public.workout_sessions
    set generated_workout=jsonb_build_object('version','w11-composer-player-v1',
      'meta',jsonb_build_object('source','w11_composer','plan_item_id',v_item.id,'environment_code',v_env,
        'focus',v_focus,'target_region',v_region,'total_duration_minutes',v_duration,
        'day_j_dose_finalized',true,'original_selection_preserved',true),
      'blocks',v_out_blocks),
      mechanic_json=case when v_wod_mechanic is null then '{}'::jsonb else
        jsonb_build_object('mechanic_key',v_wod_mechanic,
          'variant_key',case when v_shared_wod then v_draft#>>'{mechanic,variant_key}' else null end,
          'parameters',v_wod_params,'source','W11_COMPOSER_DAY_J') end,
      updated_at=now()
    where id=v_session_id;
  update public.user_training_plan_items
    set session_id=v_session_id,status='claimed',claimed_at=coalesce(claimed_at,now()),
      updated_at=now()
    where id=v_item.id;
  return jsonb_build_object('status','READY','session_id',v_session_id,
    'plan_item_id',v_item.id,'idempotent',false,
    'block_count',jsonb_array_length(v_out_blocks),
    'exercise_count',cardinality(v_ids),
    'mechanic',v_wod_mechanic,
    'duration_minutes',v_duration,'planned_block_minutes',v_total_minutes,
    'source','W11_COMPOSER_DAY_J_V1');
end;
$function$;

CREATE OR REPLACE FUNCTION public.week_compile_composer_outdoor_day_j_v1(p_user_id uuid, p_plan_item_id uuid, p_local_date date, p_readiness integer, p_pain_zones text[], p_available_equipment text[], p_environment_code text, p_outdoor_context jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_item public.user_training_plan_items%rowtype;
  v_draft jsonb;
  v_blocks jsonb;
  v_b jsonb;
  v_e jsonb;
  v_ex public.exercises%rowtype;
  v_inventory jsonb;
  v_mechanic text;
  v_env text;
  v_focus text;
  v_region text;
  v_intent text;
  v_duration integer;
  v_minutes integer;
  v_wod_minutes integer;
  v_total_minutes integer := 0;
  v_count integer;
  v_cycles integer;
  v_sets integer;
  v_rounds integer;
  v_rest integer;
  v_reps integer;
  v_reps_max integer;
  v_work integer;
  v_work_seconds integer;
  v_estimated_round_seconds integer;
  v_block_key text;
  v_type text;
  v_pres jsonb;
  v_solver jsonb;
  v_strength_plan jsonb;
  v_wod_plan jsonb;
  v_deck_plan jsonb;
  v_deck_caps numeric[];
  v_shared_wod boolean;
  v_skill_plan jsonb;
  v_cardio_plan jsonb;
  v_params jsonb;
  v_ejson jsonb;
  v_out_blocks jsonb := '[]'::jsonb;
  v_out_exercises jsonb;
  v_ids text[] := '{}';
  v_block_ids text[] := '{}';
  v_keys text[] := '{}';
  v_id text;
  v_session_id uuid;
  v_exercise_instance_id uuid;
  v_active uuid;
  v_existing_status text;
  v_existing_source text;
  v_block_idx integer := 0;
  v_item_idx integer;
  v_wod_mechanic text;
  v_wod_params jsonb;
  v_pres_text text;
  v_rep_time integer;
  v_max_station integer;
  v_ctx jsonb;
  v_result jsonb;
  v_expected_stimulus jsonb;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  if auth.uid() is not null and auth.uid() <> p_user_id then
    raise exception 'Forbidden user' using errcode='42501';
  end if;
  if p_user_id is null or p_plan_item_id is null or p_local_date is null then
    raise exception 'Missing Composer identity/date';
  end if;
  if p_readiness is null or p_readiness not between 1 and 10 then
    raise exception 'READINESS_REQUIRED';
  end if;
  if p_pain_zones is null or cardinality(p_pain_zones)=0 then
    raise exception 'PAIN_CHECK_REQUIRED';
  end if;
  if p_available_equipment is null then
    raise exception 'EQUIPMENT_CONFIRMATION_REQUIRED';
  end if;
  if p_local_date < current_date-1 or p_local_date > current_date+1 then
    raise exception 'DAY_J_ONLY';
  end if;

  -- Serialize same-day Composer and standard generation.
  perform pg_advisory_xact_lock(hashtextextended('ugerod:environment-generation:'||p_user_id::text||':'||p_local_date::text,0));
  perform pg_advisory_xact_lock(hashtextextended('ugerod:adaptive-generation:'||p_user_id::text||':'||p_local_date::text,0));
  select * into v_item
  from public.user_training_plan_items
  where id=p_plan_item_id and user_id=p_user_id
  for update;
  if not found or v_item.recommended_date is distinct from p_local_date then
    raise exception 'COMPOSER_DAY_MISMATCH';
  end if;
  if v_item.session_id is not null then
    select status,planning_context_json->>'session_source'
      into v_existing_status,v_existing_source
    from public.workout_sessions
    where id=v_item.session_id and user_id=p_user_id;
    if v_existing_source='W11_COMPOSER_DAY_J' then
      return jsonb_build_object('status','ALREADY_READY','session_id',v_item.session_id,
        'session_status',v_existing_status,'plan_item_id',v_item.id,'idempotent',true);
    end if;
    raise exception 'PLAN_ITEM_ALREADY_BOUND_TO_ANOTHER_SESSION';
  end if;
  if v_item.status not in ('available','claimed') then
    raise exception 'PLAN_ITEM_NOT_EDITABLE';
  end if;
  select id into v_active from public.workout_sessions
  where user_id=p_user_id and generation_local_date=p_local_date and status in ('generated','in_progress')
  order by generated_at desc limit 1;
  if v_active is not null then
    return jsonb_build_object('status','OTHER_SESSION_ACTIVE','session_id',v_active,
      'plan_item_id',v_item.id,'idempotent',false);
  end if;

  v_draft:=v_item.planning_context_json #> '{w11,composer_draft}';
  if jsonb_typeof(v_draft)<>'object' or coalesce(v_draft->>'version','')<>'w11-composer-draft-v1' then
    raise exception 'COMPOSER_DRAFT_NOT_FOUND';
  end if;
  if coalesce((v_draft->>'structure_stable')::boolean,false)<>true then
    raise exception 'UNSTABLE_COMPOSITION';
  end if;
  v_shared_wod:=coalesce(v_draft->>'wod_engine_version','')='C4_COMPOSER_V2';

  if v_draft->>'environment_code'<>'OUTDOOR' or v_draft->>'outdoor_engine_version' is distinct from 'COMPOSER_OUTDOOR_V1'
    or jsonb_typeof(p_outdoor_context) is distinct from 'object' then raise exception 'OUTDOOR_CONTEXT_REQUIRED'; end if;
  if public.outdoor_place_context_v1(p_outdoor_context->>'place_code',p_outdoor_context->>'surface_code')->>'effective_surface_code' is null then
    raise exception 'OUTDOOR_SURFACE_REQUIRED'; end if;
  v_draft:=jsonb_set(v_draft,'{outdoor_context}',p_outdoor_context);
  v_blocks:=v_draft #> '{architecture,blocks}';
  if jsonb_typeof(v_blocks)<>'array' or jsonb_array_length(v_blocks) not between 1 and 6 then
    raise exception 'COMPOSER_BLOCKS_INVALID';
  end if;
  v_duration:=nullif(v_draft->>'duration_minutes','')::integer;
  if v_duration is null or v_duration not between 15 and 180 then
    raise exception 'COMPOSER_DURATION_INVALID';
  end if;
  v_env:=upper(coalesce(v_draft->>'environment_code',''));
  if v_env not in ('HOME','BOX','GYM','OUTDOOR')
     or v_env<>upper(coalesce(p_environment_code,'')) then
    raise exception 'ENVIRONMENT_CHANGED_REQUIRES_RECOMPOSITION';
  end if;
  -- Outdoor needs the same explicit terrain gate as the standard generator.
  if v_env='OUTDOOR' and nullif(v_draft #>> '{outdoor_context,surface_code}','') is null then
    raise exception 'OUTDOOR_SURFACE_REQUIRED';
  end if;
  v_region:=nullif(v_draft->>'target_region','');
  v_focus:=coalesce(nullif(v_draft#>>'{intent,focus}',''),'General Fitness');
  v_intent:=coalesce(nullif(v_item.planned_progression_intent,''),'MAINTAIN');
  v_inventory:=public.resolve_user_equipment_inventory(p_user_id,p_available_equipment,'c4-final-default');
  v_mechanic:=upper(coalesce(v_draft#>>'{mechanic,key}',''));
  if exists(select 1 from jsonb_array_elements(v_blocks) b where upper(b->>'type')='WOD') then
    if not v_shared_wod and (v_mechanic not in ('AMRAP','EMOM','FOR_TIME','CIRCUIT','HIIT')
       or not exists(select 1 from public.workout_mechanics m where m.mechanic_key=v_mechanic
          and m.active and m.mechanic_kind='core' and m.manual_free_eligible)) then
      raise exception 'COMPOSER_MECHANIC_NOT_EXECUTABLE_%',v_mechanic;
    end if;
  end if;

  -- Preflight the entire user-selected structure before creating anything.
  for v_b in select value from jsonb_array_elements(v_blocks) loop
    v_block_ids:='{}'; -- separate uniqueness per authored block
    v_type:=upper(coalesce(v_b->>'type',''));
    if v_type not in ('WARMUP','TABATA','STRENGTH','SKILL','WOD','CARDIO') then
      raise exception 'COMPOSER_UNSUPPORTED_BLOCK_%',v_type;
    end if;
    if v_type=any(v_keys) then raise exception 'COMPOSER_DUPLICATE_BLOCK_%',v_type; end if;
    v_keys:=array_append(v_keys,v_type);
    v_minutes:=nullif(v_b->>'minutes','')::integer;
    if v_minutes is null or v_minutes<2 or v_minutes>90 then
      raise exception 'COMPOSER_INVALID_BLOCK_DURATION_%',v_type;
    end if;
    if v_type='TABATA' and v_minutes<>4 then
      raise exception 'TABATA_MUST_BE_4_MINUTES';
    end if;
    v_total_minutes:=v_total_minutes+v_minutes;
    if jsonb_typeof(v_b->'exercises')<>'array' or jsonb_array_length(v_b->'exercises')=0
       or jsonb_array_length(v_b->'exercises')>8 then
      raise exception 'COMPOSER_BLOCK_EXERCISES_INVALID_%',v_type;
    end if;
    if v_type='WOD' and v_mechanic='EMOM'
       and v_minutes<jsonb_array_length(v_b->'exercises') then
      raise exception 'EMOM_TOO_SHORT_FOR_STATIONS';
    end if;
    for v_e in select value from jsonb_array_elements(v_b->'exercises') loop
      v_id:=v_e->>'id';
      if v_id is null or v_id=any(v_block_ids) then
        raise exception 'COMPOSER_DUPLICATE_OR_MISSING_EXERCISE_%',coalesce(v_id,'null');
      end if;
      v_block_ids:=array_append(v_block_ids,v_id);
      v_ids:=array_append(v_ids,v_id);
      select * into v_ex from public.exercises where id=v_id;
      if not found then raise exception 'COMPOSER_UNKNOWN_EXERCISE_%',v_id; end if;
      if not public.exercise_environment_eligible_v1(v_id,v_env)
        or not public.exercise_safe_for_zones(v_id,public.normalize_body_zone_ids(p_pain_zones))
        or not public.exercise_equipment_compatible(v_id,v_inventory) then
        raise exception 'COMPOSER_EXERCISE_INCOMPATIBLE_%',v_id;
      end if;
      if v_type='WARMUP' and not coalesce(v_ex.warmup_eligible,false) then
        raise exception 'COMPOSER_NOT_WARMUP_ELIGIBLE_%',v_id;
      end if;
      if v_type='TABATA' and not coalesce(v_ex.tabata_eligible,false) then
        raise exception 'COMPOSER_NOT_TABATA_ELIGIBLE_%',v_id;
      end if;
    end loop;
  end loop;
  if v_total_minutes>v_duration then
    raise exception 'COMPOSER_TIME_BUDGET_EXCEEDED';
  end if;

  -- Store the selected workload as an explicit user-authored expected-stimulus
  -- contract; the generic C4 target policy may not support every Composer focus.
  begin
    v_expected_stimulus:=public.build_session_stimulus_target(v_focus,v_duration,
      p_readiness::text,v_region,v_intent,'c4-final-default');
  exception when others then
    v_expected_stimulus:=jsonb_build_object(
      'stimulus_model_status','USER_AUTHORED_NOT_AUTO_DERIVED');
  end;
  v_expected_stimulus:=coalesce(v_expected_stimulus,'{}'::jsonb)||
    jsonb_build_object('source','W11_COMPOSER_DAY_J','user_authored',true,
      'focus',v_focus,'duration_minutes',v_duration,'readiness',p_readiness,
      'target_region',v_region,'progression_intent',v_intent,
      'auto_generation_used',false);

  -- A single transaction owns both the session and every exercise; any failed
  -- dose, compatibility or density check rolls everything back.
  v_session_id:=gen_random_uuid();
  insert into public.workout_sessions (
    id,user_id,status,duration_minutes,target_region,readiness,focus,
    available_equipment,injured_zones,generated_at,progression_intent,
    generated_workout,planning_context_json,expected_stimulus_json,quality_gate_json,generation_local_date,
    planned_environment_code,planned_environment_source,planned_environment_selected_at,planned_surface_code
  ) values (
    v_session_id,p_user_id,'generated',v_duration,v_region,p_readiness::text,v_focus,
    p_available_equipment,p_pain_zones,now(),v_intent,
    jsonb_build_object('version','w11-composer-player-v1','blocks','[]'::jsonb),
    jsonb_build_object('session_source','W11_COMPOSER_DAY_J','plan_item_id',v_item.id,
      'composer_draft',v_draft,'user_block_order_preserved',true,'day_j_readiness',p_readiness),
    v_expected_stimulus,
    jsonb_build_object('source','w11-composer-finalizer-v1','pass',true,
      'user_exercise_choices_preserved',true,'time_budget_minutes',v_duration),
    p_local_date,v_env,'USER_COMPOSER',now(),
    nullif(v_draft #>> '{outdoor_context,surface_code}','')
  );

  for v_b in select value from jsonb_array_elements(v_blocks) loop
    v_block_idx:=v_block_idx+1;
    v_type:=upper(v_b->>'type');
    v_minutes:=(v_b->>'minutes')::integer;
    v_count:=jsonb_array_length(v_b->'exercises');
    v_block_key:=case v_type when 'WARMUP' then 'warm_up'
      when 'TABATA' then 'tabata' when 'STRENGTH' then 'strength'
      when 'SKILL' then 'skill' else 'wod' end;
    v_params:='{}'::jsonb;
    v_rounds:=null;
    v_rest:=null;
    v_wod_minutes:=v_minutes;
    v_wod_plan:=null;
    v_skill_plan:=null;
    if v_type='CARDIO' then
      v_cardio_plan:=public.week_composer_cardio_authority_v1(p_user_id,public.week_composer_outdoor_context_v1(v_draft)||jsonb_build_object('focus',v_focus,'session_minutes',v_duration,
        'block_minutes',v_minutes,'environment_code',v_env,'equipment_names',to_jsonb(p_available_equipment),
        'pain_zones',to_jsonb(p_pain_zones),'readiness',p_readiness::text,'target_region',v_region,
        'progression_intent',v_intent,'exercises',v_b->'exercises'));
      if v_cardio_plan->>'status'<>'READY' then raise exception 'COMPOSER_CARDIO_RECOMPOSITION_REQUIRED_%',v_cardio_plan->>'reason'; end if;
      v_out_exercises:='[]'; v_item_idx:=0;
      for v_e in select value from jsonb_array_elements(v_cardio_plan#>'{block,exercises}') loop
        v_item_idx:=v_item_idx+1; v_exercise_instance_id:=gen_random_uuid();
        insert into public.workout_session_exercises(id,session_id,exercise_id,exercise_name,block_key,position,prescription,prescription_json,status,user_execution_status,expected_outcome_json,selection_provenance)
          values(v_exercise_instance_id,v_session_id,v_e->>'exercise_id',v_e->>'name','cardio',v_item_idx,
            v_e#>>'{prescription,text}',v_e->'prescription','pending','pending',v_e->'prescription','USER_SELECTED');
        v_out_exercises:=v_out_exercises||jsonb_build_array(v_e||jsonb_build_object('session_exercise_id',v_exercise_instance_id));
      end loop;
      v_out_blocks:=v_out_blocks||jsonb_build_array((v_cardio_plan->'block')||jsonb_build_object('exercises',v_out_exercises,'block_order',v_block_idx,'module_code','CARDIO','manual_selection',true));
      continue;
    end if;
    if v_type='WOD' and v_shared_wod then
      v_wod_plan:=public.week_composer_wod_authority_v2(p_user_id,jsonb_build_object(
        'mechanic_key',v_mechanic,'variant_key',v_draft#>>'{mechanic,variant_key}',
        'session_minutes',v_duration,'block_minutes',v_minutes,'exercises',v_b->'exercises',
        'equipment_names',to_jsonb(p_available_equipment),'environment_code',v_env,'focus',v_focus,
        'target_region',v_region,'progression_intent',v_intent,'readiness',p_readiness::text,
        'pain_zones',to_jsonb(p_pain_zones)));
      if v_wod_plan->>'status'<>'READY' then
        raise exception 'COMPOSER_WOD_RECOMPOSITION_REQUIRED_%',v_wod_plan->>'reason';
      end if;
      v_params:=v_wod_plan->'parameters';
      if v_mechanic='DECK' then
        select array_agg(public.c4_deck_exercise_rep_cap_v1(p_user_id,value->>'exercise_id',p_readiness::text,v_intent) order by ordinality)
        into v_deck_caps from jsonb_array_elements(v_wod_plan#>'{candidate,exercises}') with ordinality;
        v_deck_plan:=public.c4_build_deck_plan_v2(v_session_id,(v_params->>'cards')::int,v_deck_caps);
        if not coalesce((v_deck_plan->>'safe')::boolean,false) then raise exception 'COMPOSER_NO_SAFE_DECK_DRAW'; end if;
        v_params:=v_params||jsonb_build_object('deck_order',v_deck_plan->'deck_order',
          'deck_order_version','deck-adaptive-order-v1','deck_suit_reps',v_deck_plan->'suit_reps',
          'deck_suit_card_counts',v_deck_plan->'suit_card_counts','deck_shuffle_attempt',v_deck_plan->'shuffle_attempt',
          'source_deck_cards',52,'without_replacement',true,'safe_random_draw',true);
      end if;
      v_sets:=null;
    elsif v_type='WARMUP' then
      v_sets:=case when v_draft->>'skill_engine_version'='C4_COMPOSER_SKILL_V1' then 3 when v_minutes>=6 then 2 else 1 end;
      v_params:=jsonb_build_object('rounds',v_sets);
    elsif v_type='TABATA' then
      v_sets:=1;
      v_params:=jsonb_build_object('rounds',8,'work_seconds',20,'rest_seconds',10,
        'duration_minutes',4,'exercise_count',v_count);
    elsif v_type='STRENGTH' then
      v_strength_plan:=public.week_composer_strength_authority_v2(
        p_user_id,v_b->'exercises',v_duration,v_minutes,v_intent,
        p_available_equipment,v_focus,v_region,
        public.normalize_session_readiness(p_readiness::text),v_env
      );
      if v_strength_plan->>'status'<>'READY' then
        raise exception 'COMPOSER_STRENGTH_RECOMPOSITION_REQUIRED_%',v_strength_plan->>'status';
      end if;
      v_sets:=(v_strength_plan->>'sets')::int;
      v_rest:=(v_strength_plan->>'rest_seconds')::int;
      v_params:=jsonb_build_object(
        'sets',v_sets,'rest_seconds',v_rest,'duration_minutes',v_minutes,
        'dose_authority',v_strength_plan->>'source','time',v_strength_plan->'time'
      );
    elsif v_type='SKILL' then
      if v_draft->>'skill_engine_version'='C4_COMPOSER_SKILL_V1' then
        v_skill_plan:=public.week_composer_skill_authority_v1(p_user_id,
          public.week_composer_skill_context_v1(v_draft,v_b,p_available_equipment,p_pain_zones,p_readiness::text));
        if v_skill_plan->>'status'<>'READY' then
          raise exception 'COMPOSER_SKILL_RECOMPOSITION_REQUIRED_%',v_skill_plan->>'reason';
        end if;
        v_sets:=null;
        v_params:=jsonb_build_object('duration_minutes',v_minutes,'dose_authority',v_skill_plan->>'source','time',v_skill_plan->'time');
      else
        v_sets:=case when v_minutes>=15 then 3 else 2 end;
        v_rest:=60;
        v_params:=jsonb_build_object('sets',v_sets,'rest_seconds',v_rest,'duration_minutes',v_minutes);
      end if;
    else
      v_sets:=null;
      if v_mechanic='EMOM' then
        v_cycles:=floor(v_minutes::numeric/v_count)::integer;
        v_wod_minutes:=v_cycles*v_count;
        v_params:=jsonb_build_object('duration_minutes',v_wod_minutes,
          'cycles',v_cycles,'station_seconds',60,'exercise_count',v_count,
          'transition_budget_minutes',v_minutes-v_wod_minutes);
      elsif v_mechanic='AMRAP' then
        v_params:=jsonb_build_object('duration_minutes',v_minutes,'exercise_count',v_count);
      elsif v_mechanic='FOR_TIME' then
        v_rounds:=greatest(1,least(5,floor(v_minutes::numeric/4)::integer));
        v_params:=jsonb_build_object('rounds',v_rounds,'time_cap_minutes',v_minutes,
          'cap_seconds',v_minutes*60);
      elsif v_mechanic='CIRCUIT' then
        v_rounds:=greatest(2,least(4,floor(v_minutes::numeric/5)::integer));
        v_params:=jsonb_build_object('rounds',v_rounds,'rest_seconds',45,'rest_between_rounds_seconds',45,
          'duration_minutes',v_minutes);
      elsif v_mechanic='HIIT' then
        v_cycles:=floor(v_minutes::numeric/v_count)::integer;
        if v_cycles<2 then raise exception 'HIIT_TOO_SHORT_FOR_STATIONS'; end if;
        v_wod_minutes:=v_cycles*v_count;
        v_params:=jsonb_build_object('rounds',v_cycles,'exercise_count',v_count,
          'work_seconds',40,'rest_seconds',20,'duration_minutes',v_wod_minutes,
          'transition_budget_minutes',v_minutes-v_wod_minutes);
      end if;
    end if;
    v_estimated_round_seconds:=0;
    v_out_exercises:='[]'::jsonb;
    v_item_idx:=0;
    for v_e in select value from jsonb_array_elements(v_b->'exercises') loop
      v_item_idx:=v_item_idx+1;
      v_id:=v_e->>'id';
      select * into v_ex from public.exercises where id=v_id;
      if v_skill_plan is not null then
        select value->'prescription' into v_pres from jsonb_array_elements(v_skill_plan->'exercises')
          where value->>'exercise_id'=v_id;
        if v_pres is null then raise exception 'COMPOSER_SKILL_DOSE_MISSING'; end if;
        v_solver:=v_pres;
      elsif v_wod_plan is not null then
        select value->'prescription' into v_pres from jsonb_array_elements(v_wod_plan#>'{candidate,exercises}')
        where value->>'exercise_id'=v_id;
        if v_pres is null then raise exception 'COMPOSER_WOD_DOSE_MISSING'; end if;
        v_pres:=v_pres||jsonb_build_object('block_parameters',v_params);
        v_solver:=v_pres;
      else
      if v_type='STRENGTH' then
        select value->'solver_reference' into v_solver
        from jsonb_array_elements(v_strength_plan->'exercises') value
        where value->>'id'=v_id limit 1;
      else
        v_solver:=public.c2_solver_prescription(p_user_id,v_id,case when v_type='WARMUP' then '{"preparation_context":"composer_mobility_v1"}'::jsonb else '{}'::jsonb end,
          case when v_type='WARMUP' then 'WARMUP'
            when v_type='TABATA' then 'TABATA'
            when v_type='SKILL' then 'STRENGTH'
            else v_mechanic end,v_intent,v_inventory);
      end if;
      if jsonb_typeof(v_solver)<>'object' then raise exception 'COMPOSER_DOSE_UNAVAILABLE_%',v_id; end if;
      v_reps:=case when jsonb_typeof(v_solver->'reps_min')='number'
        then (v_solver->>'reps_min')::integer else null end;
      v_reps_max:=case when jsonb_typeof(v_solver->'reps_max')='number'
        then (v_solver->>'reps_max')::integer else null end;
      v_reps:=coalesce(v_reps,v_reps_max);
      v_pres:=jsonb_build_object('source','w11_composer_day_j_v1','finalized',true,
        'tracking_modes',case when v_type='WARMUP' and v_solver->>'mobility_warmup_contract'='v1' then v_solver->'tracking_modes' else coalesce(to_jsonb(v_ex.tracking_modes),'[]'::jsonb) end,
        'target_rpe_min',v_solver->'target_rpe_min','target_rpe_max',v_solver->'target_rpe_max',
        'solver_reference',v_solver,'duration_budget_minutes',v_minutes);
      if v_type='TABATA' then
        v_pres:=v_pres||jsonb_build_object('mechanic','TABATA','protocol',
          jsonb_build_object('rounds',8,'work_seconds',20,'rest_seconds',10),
          'duration_seconds',20,'text','20 s effort / 10 s récupération · 4 cycles par mouvement');
      elsif v_reps is not null and v_reps>0 then
        -- Strength doses are owned by C2/C4; do not apply a second cap.
        if v_type='STRENGTH' then
          v_reps:=greatest(1,v_reps);
        else
          v_reps:=greatest(1,least(v_reps,30));
        end if;
        -- Keep a real rest window inside each EMOM minute. Cap prescribed reps
        -- from the solver, never increase them to fill the available minute.
        if v_type='WOD' and v_mechanic='EMOM' then
          v_reps:=least(v_reps,10);
        end if;
        v_rep_time:=case when v_type='WOD' then 4 else 5 end;
        v_work_seconds:=v_reps*v_rep_time;
        v_estimated_round_seconds:=v_estimated_round_seconds+v_work_seconds+10;
        if v_type='WOD' and v_mechanic='EMOM' and v_work_seconds>42 then
          v_reps:=greatest(1,floor(42.0/v_rep_time)::integer);
          v_work_seconds:=v_reps*v_rep_time;
        end if;
        v_pres:=v_pres||jsonb_build_object('reps_min',v_reps,'reps_max',v_reps,
          'reps_semantics',coalesce(v_solver->>'reps_semantics','total'));
        if v_sets is not null then
          v_pres:=v_pres||jsonb_build_object('sets',v_sets,'rest_seconds',coalesce(v_rest,0));
        end if;
        v_pres:=v_pres||jsonb_build_object('text',
          case when v_sets is not null then v_sets||' × ' else '' end||v_reps||' reps');
      elsif jsonb_typeof(v_solver->'duration_seconds_min')='number' then
        v_work_seconds:=case when v_type='STRENGTH' or (v_type='WARMUP' and v_solver->>'mobility_warmup_contract'='v1') then
          (v_solver->>'duration_seconds_min')::integer
          else least(40,greatest(10,(v_solver->>'duration_seconds_min')::integer)) end;
        v_estimated_round_seconds:=v_estimated_round_seconds+v_work_seconds*case when v_type='WARMUP' and v_solver->>'mobility_warmup_contract'='v1' then 2 else 1 end+10;
        v_pres:=v_pres||jsonb_build_object('duration_seconds',v_work_seconds,
          'text',v_work_seconds||' s'||case when v_type='WARMUP' and v_solver->>'mobility_warmup_contract'='v1' then ' / côté' else '' end);
      elsif jsonb_typeof(v_solver->'distance_meters_min')='number' then
        v_pres:=v_pres||jsonb_build_object('distance_meters',
          (v_solver->>'distance_meters_min')::integer,
          'text',(v_solver->>'distance_meters_min')||' m');
        v_estimated_round_seconds:=v_estimated_round_seconds+45;
      else
        raise exception 'COMPOSER_EXERCISE_DOSE_NOT_ACTIONABLE_%',v_id;
      end if;
      -- Preserve explicit series scope/mode, without inferring from anatomy or changing fixed intervals.
      if v_type in ('WARMUP','SKILL','STRENGTH') then
        v_pres:=v_pres||jsonb_strip_nulls(jsonb_build_object('duration_semantics',CASE WHEN v_reps IS NULL AND jsonb_typeof(v_solver->'duration_seconds_min')='number' THEN v_solver->'duration_semantics' END,'distance_semantics',CASE WHEN v_reps IS NULL AND jsonb_typeof(v_solver->'duration_seconds_min') IS DISTINCT FROM 'number' AND jsonb_typeof(v_solver->'distance_meters_min')='number' THEN v_solver->'distance_semantics' END,'execution_side_mode',v_solver->'execution_side_mode','execution_side',v_solver->'execution_side','rest_between_sides_seconds',v_solver->'rest_between_sides_seconds'));
      end if;
      -- Numeric loads only from confirmed engine prescriptions (never inferred).
      if jsonb_typeof(v_solver->'load_kg')='number' then
        v_pres:=v_pres||jsonb_build_object('load_kg',v_solver->'load_kg',
          'load_scope',v_solver->'load_scope');
      end if;
      end if; -- canonical WOD prescriptions bypass the legacy scalar formatter
      if v_type in ('WARMUP','STRENGTH','SKILL') and v_sets is not null then
        v_pres:=v_pres||jsonb_build_object('sets',v_sets,'rest_seconds',coalesce(v_rest,0),
          'reps_semantics',coalesce(v_pres->>'reps_semantics',v_solver->>'reps_semantics','total'));
      end if;
      v_exercise_instance_id:=gen_random_uuid();
      insert into public.workout_session_exercises (
        id,session_id,exercise_id,exercise_name,block_key,position,status,
        prescription,prescription_json,expected_outcome_json,
        expected_rpe_min,expected_rpe_max,solver_decision_json,selection_provenance,user_execution_status
      ) values (
        v_exercise_instance_id,v_session_id,v_id,coalesce(v_ex.display_name,v_ex.name),
        v_block_key,v_item_idx,'pending',v_pres->>'text',v_pres,v_pres,
        nullif(v_pres->>'target_rpe_min','')::numeric,
        nullif(v_pres->>'target_rpe_max','')::numeric,
        jsonb_build_object('source','w11_composer_day_j_v1','selection_provenance','USER_COMPOSER',
          'solver_source',v_solver->>'solver_version','original_block_type',v_type),
        'USER_SELECTED','pending'
      );
      v_ejson:=jsonb_build_object('id',v_id,'exercise_id',v_id,
        'session_exercise_id',v_exercise_instance_id,
        'name',coalesce(v_ex.display_name,v_ex.name),
        'family',v_ex.exercise_family,'region',v_ex.body_region,
        'pattern',v_ex.movement_pattern,'tracking_modes',case when v_type='WARMUP' and v_solver->>'mobility_warmup_contract'='v1' then v_solver->'tracking_modes' else to_jsonb(v_ex.tracking_modes) end,
        'prescription',v_pres,'prescription_json',v_pres);
      v_out_exercises:=v_out_exercises||jsonb_build_array(v_ejson);
    end loop;
    if v_type='WOD' and v_wod_plan is null and (
       (v_mechanic='AMRAP' and v_estimated_round_seconds>v_minutes*60*0.85)
       or (v_mechanic in ('FOR_TIME','CIRCUIT')
         and (v_estimated_round_seconds*v_rounds
            + greatest(0,v_rounds-1)*coalesce(v_params->>'rest_seconds','0')::integer)>v_minutes*60*0.85)
       ) then
      raise exception 'COMPOSER_DENSITY_EXCEEDS_BUDGET';
    end if;
    if v_type='WOD' then
      v_wod_mechanic:=v_mechanic;
      v_wod_params:=v_params;
    end if;
    v_out_blocks:=v_out_blocks||jsonb_build_array(jsonb_build_object(
      'block_key',v_block_key,'block_name',coalesce(v_b->>'label',initcap(v_type)),
      'module_code',v_type,'duration_minutes',v_wod_minutes,
      'mechanic',case when v_type='WOD' then v_mechanic when v_type='STRENGTH' then 'SETS_REPS'
        when v_type='TABATA' then 'TABATA' when v_type='WARMUP' then 'WARMUP' else 'SKILL' end,
      'mechanic_json',jsonb_build_object(
        'mechanic_key',case when v_type='WOD' then v_mechanic when v_type='STRENGTH' then 'SETS_REPS'
        when v_type='TABATA' then 'TABATA' when v_type='WARMUP' then 'WARMUP' else 'SKILL' end,
        'variant_key',case when v_type='WOD' and v_shared_wod then v_draft#>>'{mechanic,variant_key}' else null end,
        'parameters',v_params,'source','W11_COMPOSER_DAY_J'),
      'exercises',v_out_exercises,'user_editable',true,'manual_selection',true,
      'block_order',v_block_idx,'warmup_rounds',case when v_type='WARMUP' then v_sets else null end
    )||case when v_skill_plan is not null then jsonb_build_object(
      'skill_contract',v_skill_plan->'skill_contract','curriculum',v_skill_plan->'curriculum',
      'skill_path',v_skill_plan->'skill_path','time',v_skill_plan->'time') else '{}'::jsonb end);
  end loop;

  update public.workout_sessions
    set generated_workout=jsonb_build_object('version','w11-composer-player-v1',
      'meta',jsonb_build_object('source','w11_composer','plan_item_id',v_item.id,'environment_code',v_env,
        'focus',v_focus,'target_region',v_region,'total_duration_minutes',v_duration,
        'day_j_dose_finalized',true,'original_selection_preserved',true),
      'blocks',v_out_blocks),
      mechanic_json=case when v_wod_mechanic is null then '{}'::jsonb else
        jsonb_build_object('mechanic_key',v_wod_mechanic,
          'variant_key',case when v_shared_wod then v_draft#>>'{mechanic,variant_key}' else null end,
          'parameters',v_wod_params,'source','W11_COMPOSER_DAY_J') end,
      updated_at=now()
    where id=v_session_id;
  update public.user_training_plan_items
    set session_id=v_session_id,status='claimed',claimed_at=coalesce(claimed_at,now()),
      updated_at=now()
    where id=v_item.id;
  return jsonb_build_object('status','READY','session_id',v_session_id,
    'plan_item_id',v_item.id,'idempotent',false,
    'block_count',jsonb_array_length(v_out_blocks),
    'exercise_count',cardinality(v_ids),
    'mechanic',v_wod_mechanic,
    'duration_minutes',v_duration,'planned_block_minutes',v_total_minutes,
    'source','W11_COMPOSER_DAY_J_V1');
end;
$function$;

CREATE OR REPLACE FUNCTION public.week_composer_prescription_preview_v1(p_user_id uuid, p_draft jsonb, p_equipment_names text[] DEFAULT '{}'::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
 b jsonb; x jsonb; sol jsonb; blocks jsonb:='[]'; exercises jsonb; inventory jsonb;
 k text; mechanic text; n int; count_ex int; sets_count int; rest_s int; rounds_count int;
 reps int; total int:=0; duration int; intent text; seen text[]:='{}';
 strength_plan jsonb; wod_plan jsonb; skill_plan jsonb; cardio_plan jsonb;
BEGIN
 IF auth.uid() IS NULL OR auth.uid()<>p_user_id THEN
   RAISE EXCEPTION 'FORBIDDEN_PREVIEW' USING ERRCODE='42501';
 END IF;
 IF p_draft->>'personal_program_version'='PERSONAL_PROGRAM_V1' THEN RETURN public.week_personal_program_preview_v1(p_user_id,p_draft,p_equipment_names); END IF;
 IF jsonb_typeof(p_draft #> '{architecture,blocks}')<>'array'
    OR jsonb_array_length(p_draft #> '{architecture,blocks}') NOT BETWEEN 1 AND 6 THEN
   RAISE EXCEPTION 'INVALID_PREVIEW_BLOCKS';
 END IF;
 duration:=NULLIF(p_draft->>'duration_minutes','')::int;
 IF duration NOT BETWEEN 15 AND 180 THEN RAISE EXCEPTION 'INVALID_PREVIEW_DURATION'; END IF;
 mechanic:=upper(coalesce(p_draft #>> '{mechanic,key}',''));
 intent:=coalesce(nullif(p_draft->>'progression_intent',''),'MAINTAIN');
 inventory:=public.resolve_user_equipment_inventory(p_user_id,coalesce(p_equipment_names,'{}'::text[]),'c4-final-default');
 FOR b IN SELECT value FROM jsonb_array_elements(p_draft #> '{architecture,blocks}') LOOP
   k:=upper(coalesce(b->>'type','')); n:=nullif(b->>'minutes','')::int;
   IF k NOT IN ('WARMUP','TABATA','STRENGTH','SKILL','WOD','CARDIO') OR n NOT BETWEEN 2 AND 90
     OR k=ANY(seen) OR jsonb_typeof(b->'exercises')<>'array'
     OR jsonb_array_length(b->'exercises') NOT BETWEEN 1 AND 8 THEN
     RAISE EXCEPTION 'INVALID_PREVIEW_BLOCK';
   END IF;
   seen:=array_append(seen,k); total:=total+n; count_ex:=jsonb_array_length(b->'exercises');
   IF k<>'WOD' AND coalesce(b->'manual_parameters','{}')<>'{}' THEN RAISE EXCEPTION 'COMPOSER_MANUAL_UNSUPPORTED_BLOCK'; END IF;
   IF (k NOT IN ('SKILL','STRENGTH','WOD') OR (k='SKILL' AND public.week_composer_preferences_v1(p_draft)->>'skill_target_path_key' IS NOT NULL) OR (k='WOD' AND p_draft->>'wod_engine_version' IS DISTINCT FROM 'C4_COMPOSER_V2'))
    AND (coalesce(b->'manual_parameters','{}')<>'{}' OR EXISTS(SELECT 1 FROM jsonb_array_elements(b->'exercises') q WHERE coalesce(q->'manual_dose','{}')<>'{}'))
   THEN RAISE EXCEPTION 'COMPOSER_MANUAL_UNSUPPORTED_BLOCK'; END IF;

   if k='CARDIO' then
     cardio_plan:=public.week_composer_cardio_authority_v1(p_user_id,public.week_composer_outdoor_context_v1(p_draft)||jsonb_build_object('focus',p_draft#>>'{intent,focus}','session_minutes',duration,'block_minutes',n,
       'environment_code',p_draft->>'environment_code','equipment_names',to_jsonb(p_equipment_names),'exercises',b->'exercises',
       'target_region',p_draft->>'target_region','progression_intent',intent));
     if cardio_plan->>'status'<>'READY' then return cardio_plan||jsonb_build_object('block_type','CARDIO'); end if;
     select jsonb_agg(jsonb_build_object('id',e->>'exercise_id','name',e->>'name','prescription_json',e->'prescription',
       'duration_seconds',e#>'{prescription,duration_seconds}','text',e#>'{prescription,text}') order by ord) into exercises
       from jsonb_array_elements(cardio_plan#>'{block,exercises}') with ordinality e(e,ord);
     blocks:=blocks||jsonb_build_array(jsonb_build_object('type','CARDIO','minutes',n,'mechanic',cardio_plan#>>'{block,mechanic}',
       'parameters',cardio_plan#>'{block,mechanic_json,parameters}','exercises',exercises,'source',cardio_plan->>'source','time',cardio_plan#>'{block,time}'));
     continue;
   end if;
   if k='WOD' and p_draft->>'wod_engine_version'='C4_COMPOSER_V2' then
     wod_plan:=public.week_composer_wod_authority_v2(p_user_id,jsonb_build_object(
       'mechanic_key',mechanic,'variant_key',p_draft#>>'{mechanic,variant_key}',
       'session_minutes',duration,'block_minutes',n,'exercises',b->'exercises',
       'equipment_names',to_jsonb(p_equipment_names),'environment_code',p_draft->>'environment_code',
       'focus',p_draft#>>'{intent,focus}','target_region',p_draft->>'target_region',
       'progression_intent',intent,'readiness','normal'));
     if wod_plan->>'status'<>'READY' then
       return wod_plan||jsonb_build_object('block_type','WOD','block_minutes',n);
     end if;
     wod_plan:=public.week_composer_manual_wod_v1(wod_plan,b);
     select jsonb_agg(jsonb_build_object('id',e->>'exercise_id','name',e->>'name',
       'reps',coalesce(e#>'{prescription,execution_target_reps}',e#>'{prescription,reps_min}'),
       'reps_semantics',e#>'{prescription,reps_semantics}',
       'duration_seconds',coalesce(e#>'{prescription,execution_target_duration_seconds}',e#>'{prescription,duration_seconds}',e#>'{prescription,duration_seconds_min}'),
       'distance_meters',coalesce(e#>'{prescription,execution_target_distance_meters}',e#>'{prescription,distance_meters}',e#>'{prescription,distance_meters_min}'),
       'sets',e#>'{prescription,sets}','rest_seconds',e#>'{prescription,rest_seconds}',
       'load_kg',e#>'{prescription,load_kg}','load_scope',e#>'{prescription,load_scope}',
       'prescription_json',e->'prescription') ORDER BY ordinality) into exercises
       from jsonb_array_elements(wod_plan#>'{candidate,exercises}') WITH ORDINALITY e(e,ordinality);
     blocks:=blocks||jsonb_build_array(jsonb_build_object('type',k,'minutes',n,'mechanic',mechanic,
       'variant_key',p_draft#>>'{mechanic,variant_key}','parameters',wod_plan->'parameters',
       'time',wod_plan->'time','exercises',exercises,'source',wod_plan->>'source'));
     continue;
   end if;
   if k='SKILL' and p_draft->>'skill_engine_version'='C4_COMPOSER_SKILL_V1' then
     skill_plan:=public.week_composer_skill_authority_v1(p_user_id,
       public.week_composer_skill_context_v1(p_draft,b,p_equipment_names));
     if skill_plan->>'status'<>'READY' then return skill_plan||jsonb_build_object('block_minutes',n); end if;
     select jsonb_agg(jsonb_build_object('id',e->>'exercise_id','name',e->>'name',
       'reps',coalesce(e#>'{prescription,execution_target_reps}',e#>'{prescription,reps_min}'),
       'reps_semantics',e#>'{prescription,reps_semantics}',
       'duration_seconds',coalesce(e#>'{prescription,execution_target_duration_seconds}',e#>'{prescription,duration_seconds}'),
       'distance_meters',coalesce(e#>'{prescription,execution_target_distance_meters}',e#>'{prescription,distance_meters}'),
       'sets',e#>'{prescription,sets}','rest_seconds',e#>'{prescription,rest_seconds}',
       'load_kg',e#>'{prescription,load_kg}','load_scope',e#>'{prescription,load_scope}',
       'prescription_json',e->'prescription') order by ord) into exercises
       from jsonb_array_elements(skill_plan->'exercises') with ordinality e(e,ord);
     blocks:=blocks||jsonb_build_array(jsonb_build_object('type',k,'minutes',n,
       'source',skill_plan->'source','time',skill_plan->'time','skill_contract',skill_plan->'skill_contract',
       'curriculum',skill_plan->'curriculum','skill_path',skill_plan->'skill_path','exercises',exercises));
     continue;
   end if;
   strength_plan:=null;
   if k='STRENGTH' then
     strength_plan:=public.week_composer_strength_authority_v2(
       p_user_id,b->'exercises',duration,n,intent,p_equipment_names,
       coalesce(nullif(p_draft#>>'{intent,focus}',''),'Strength'),
       nullif(p_draft->>'target_region',''),'normal',
       coalesce(nullif(p_draft->>'environment_code',''),'BOX')
     );
     if strength_plan->>'status'<>'READY' then
       return jsonb_build_object(
         'status','NEEDS_RECOMPOSITION',
         'reason','STRENGTH_BLOCK_TIME_MISMATCH',
         'block_type',k,'block_minutes',n,
         'time',strength_plan->'time',
         'calculated_exercises',strength_plan->'exercises',
         'source',strength_plan->>'source'
       );
     end if;
   end if;
   sets_count:=CASE WHEN k='WARMUP' THEN CASE WHEN p_draft->>'skill_engine_version'='C4_COMPOSER_SKILL_V1' THEN 3 WHEN n>=6 THEN 2 ELSE 1 END
     WHEN k='STRENGTH' THEN (strength_plan->>'sets')::int
     WHEN k='SKILL' THEN CASE WHEN n>=15 THEN 3 ELSE 2 END ELSE NULL END;
   rest_s:=CASE WHEN k='STRENGTH' THEN (strength_plan->>'rest_seconds')::int WHEN k='SKILL' THEN 60 ELSE NULL END;
   rounds_count:=CASE WHEN k='TABATA' THEN 8
     WHEN k='WOD' AND mechanic='EMOM' THEN floor(n::numeric/count_ex)::int
     WHEN k='WOD' AND mechanic='FOR_TIME' THEN greatest(1,least(5,floor(n::numeric/4)::int))
     WHEN k='WOD' AND mechanic='CIRCUIT' THEN greatest(2,least(4,floor(n::numeric/5)::int))
     WHEN k='WOD' AND mechanic='HIIT' THEN floor(n::numeric/count_ex)::int
     ELSE NULL END;
   exercises:='[]';
   FOR x IN SELECT value FROM jsonb_array_elements(b->'exercises') LOOP
     IF NOT EXISTS(SELECT 1 FROM public.exercises WHERE id=x->>'id') THEN
       RAISE EXCEPTION 'UNKNOWN_PREVIEW_EXERCISE';
     END IF;
     if k='STRENGTH' then
       select value->'solver_reference' into sol
       from jsonb_array_elements(strength_plan->'exercises') value
       where value->>'id'=x->>'id' limit 1;
     else
       sol:=public.c2_solver_prescription(p_user_id,x->>'id',CASE WHEN k='WARMUP' THEN '{"preparation_context":"composer_mobility_v1"}'::jsonb ELSE '{}'::jsonb END,
         CASE WHEN k='SKILL' THEN 'STRENGTH' WHEN k='WOD' THEN mechanic ELSE k END,
         intent,inventory);
     end if;
     IF jsonb_typeof(sol)<>'object' THEN RAISE EXCEPTION 'MISSING_C2_PREVIEW'; END IF;
     reps:=coalesce(nullif(sol->>'reps_min','')::int,nullif(sol->>'reps_max','')::int);
     IF reps IS NOT NULL THEN
       if k='STRENGTH' then
         reps:=greatest(1,reps); -- Keep exact C2 dose used by C4 and Day J.
       else
         reps:=greatest(1,least(30,reps));
       end if;
       IF k='WOD' AND mechanic='EMOM' THEN reps:=least(10,reps); END IF;
     END IF;
     exercises:=exercises||jsonb_build_array(jsonb_build_object(
       'id',x->>'id','name',x->>'name','sets',sets_count,'rest_seconds',rest_s,
       'reps',CASE WHEN k='TABATA' THEN NULL ELSE reps END,
       'reps_semantics',sol->>'reps_semantics',
       'duration_seconds',CASE WHEN k<>'TABATA' AND reps IS NULL AND jsonb_typeof(sol->'duration_seconds_min')='number'
         THEN CASE WHEN k='STRENGTH' OR (k='WARMUP' AND sol->>'mobility_warmup_contract'='v1') THEN (sol->>'duration_seconds_min')::int ELSE least(40,greatest(10,(sol->>'duration_seconds_min')::int)) END ELSE NULL END,
       'distance_meters',CASE WHEN k<>'TABATA' AND reps IS NULL AND jsonb_typeof(sol->'distance_meters_min')='number'
         THEN (sol->>'distance_meters_min')::int ELSE NULL END,
       'load_kg',CASE WHEN jsonb_typeof(sol->'load_kg')='number' THEN sol->'load_kg' ELSE NULL END,
       'load_scope',sol->'load_scope','band_resistance_label',sol->'band_resistance_label',
       'target_rpe_min',sol->'target_rpe_min','target_rpe_max',sol->'target_rpe_max',
       'evidence_count',sol->'valid_evidence_count',
       'intervals_per_exercise',CASE WHEN k='TABATA' AND 8%count_ex=0 THEN 8/count_ex ELSE NULL END,
       'work_seconds',CASE WHEN k='TABATA' THEN 20 ELSE NULL END,
       'solver_version',sol->'solver_version') || CASE WHEN k IN ('WARMUP','SKILL','STRENGTH') THEN jsonb_strip_nulls(jsonb_build_object('duration_semantics',CASE WHEN reps IS NULL AND jsonb_typeof(sol->'duration_seconds_min')='number' THEN sol->'duration_semantics' END,'distance_semantics',CASE WHEN reps IS NULL AND jsonb_typeof(sol->'duration_seconds_min') IS DISTINCT FROM 'number' AND jsonb_typeof(sol->'distance_meters_min')='number' THEN sol->'distance_semantics' END,'execution_side_mode',sol->'execution_side_mode','execution_side',sol->'execution_side','rest_between_sides_seconds',sol->'rest_between_sides_seconds')) ELSE '{}'::jsonb END);
   END LOOP;
   blocks:=blocks||jsonb_build_array(jsonb_build_object(
     'type',k,'minutes',n,'mechanic',CASE WHEN k='WOD' THEN mechanic ELSE NULL END,
     'rounds',rounds_count,'work_seconds',CASE WHEN k='TABATA' THEN 20 WHEN k='WOD' AND mechanic='HIIT' THEN 40 ELSE NULL END,
     'rest_seconds',CASE WHEN k='TABATA' THEN 10 WHEN k='WOD' AND mechanic='HIIT' THEN 20 ELSE NULL END,
     'exercises',exercises,'time',CASE WHEN k='STRENGTH' THEN strength_plan->'time' ELSE NULL END));
 END LOOP;
 IF total>duration THEN RAISE EXCEPTION 'PREVIEW_TIME_BUDGET_EXCEEDED'; END IF;
 SELECT jsonb_agg(CASE WHEN q.value->>'type' IN ('STRENGTH','SKILL') THEN public.week_composer_manual_series_preview_v1(q.value,a.value) ELSE q.value END ORDER BY q.ordinality)
 INTO blocks FROM jsonb_array_elements(blocks) WITH ORDINALITY q(value,ordinality)
 JOIN jsonb_array_elements(p_draft#>'{architecture,blocks}') a(value) ON a.value->>'type'=q.value->>'type';
 RETURN jsonb_build_object('status','PREVIEW','version','composer-c2-preview-v1',
   'provisional',true,'duration_minutes',duration,'planned_block_minutes',total,'blocks',blocks,
   'shared_engine',true,'strength_authority','C2+C3+C4+UGEROD_TIME_ENGINE');
END;
$function$;
