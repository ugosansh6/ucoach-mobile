-- Manual recovery only; do not replay automatically. Verify current definitions before restoring.
DO $rollback$
BEGIN
 IF md5(pg_get_functiondef('public.c4_non_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure)) IS DISTINCT FROM 'ee82d51ccb11f742bf30504d23291c62' THEN RAISE EXCEPTION 'Unexpected c4_non_wod_swap_candidate_v3_base'; END IF;
 IF md5(pg_get_functiondef('public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure)) IS DISTINCT FROM '4a2d07ce382f9255f5d744262fbe6017' THEN RAISE EXCEPTION 'Unexpected c4_wod_swap_candidate_v3_base'; END IF;
 IF md5(pg_get_functiondef('public.gym_strength_swap_candidate_v1(uuid,uuid,text,text[],text)'::regprocedure)) IS DISTINCT FROM 'b56105dbc71f4325bde88a0d1e52ed50' THEN RAISE EXCEPTION 'Unexpected gym_strength_swap_candidate_v1'; END IF;
 EXECUTE $original0$CREATE OR REPLACE FUNCTION public.c4_non_wod_swap_candidate_v3_base(p_user_id uuid, p_session_exercise_id uuid, p_direction text DEFAULT 'equivalent'::text, p_excluded_exercise_ids text[] DEFAULT '{}'::text[], p_target_exercise_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_environment_exclusions text[];
  target record; ws record; v_block_key text; v_direction text:=lower(coalesce(p_direction,'equivalent')); v_names text[]; v_inventory jsonb; v_zones text[]; v_user_max_complexity int; v_block_minutes int; v_candidate record; v_pres jsonb; v_expected jsonb; v_cap jsonb:='{}'::jsonb; v_direct_variant boolean:=false; v_is_progression boolean:=false; v_is_regression boolean:=false; v_manual_direct_progression boolean:=false; v_manual_direct_regression boolean:=false; v_complexity_cap_bypassed boolean:=false; v_skill_contract jsonb; v_alloc int; v_lesson_count int; v_historical_preparation boolean:=false; v_preparation_runtime jsonb; v_rounds int; v_rest int; v_scalar int; v_unit jsonb; v_total numeric; v_other record; v_other_pres jsonb; v_tab_block jsonb; v_tab_protocol jsonb; v_saved jsonb; v_progress jsonb;
begin
  if auth.uid() is not null and auth.uid()<>p_user_id then raise exception 'Forbidden user'; end if;
  if v_direction not in ('easier','equivalent','harder','undo') then raise exception 'Invalid swap direction %',p_direction; end if;
  select wse.*,e.movement_pattern old_pattern,e.exercise_family old_family,e.body_region old_region,e.technical_complexity old_complexity,e.warmup_role old_warmup_role into target
  from public.workout_session_exercises wse join public.workout_sessions s on s.id=wse.session_id join public.exercises e on e.id=wse.exercise_id
  where wse.id=p_session_exercise_id and s.user_id=p_user_id;
  if not found then raise exception 'Session exercise instance not found'; end if;
  v_block_key:=case target.block_key when 'warm_up' then 'warmup' else target.block_key end;
  if v_block_key not in ('warmup','tabata','skill')
    and not (v_block_key='unlock' and target.prescription_json->>'preparation_execution_version' IS NOT DISTINCT FROM 'preparation-execution-v1') then return jsonb_build_object('status','NOT_SUPPORTED','reason','NON_WOD_SWAP_REQUIRES_WARMUP_TABATA_OR_SKILL','session_exercise_id',p_session_exercise_id,'block_key',v_block_key); end if;
  select * into ws from public.workout_sessions where id=target.session_id and user_id=p_user_id;
  v_historical_preparation:=v_block_key in ('warmup','unlock') and coalesce(
    target.prescription_json->>'preparation_execution_version'='preparation-execution-v1',false);
  if v_historical_preparation then
    v_saved:=ws.planning_context_json->'composer_player_progress_v1';
    v_progress:=v_saved->'progress';
    v_preparation_runtime:=v_progress->(case when v_block_key='unlock' then 'unlockRuntime' else 'warmupRuntime' end);
    if (v_saved is not null and (
        v_saved->>'contract_key' is distinct from public.composer_player_contract_key_v1(ws.generated_workout,ws.mechanic_json)
        or jsonb_typeof(v_saved->'contract_instances') is distinct from 'array'))
      or coalesce((v_preparation_runtime->>'index')::int,0)>0
      or v_preparation_runtime->>'runningSince' is not null
      or coalesce((v_preparation_runtime->>'elapsedSeconds')::numeric,0)>0
      or v_preparation_runtime->>'restUntil' is not null
      or v_preparation_runtime->>'actual' is not null
      or exists(select 1 from public.workout_session_exercises e where e.session_id=ws.id
        and (case e.block_key when 'warm_up' then 'warmup' else e.block_key end)=v_block_key and (e.status<>'pending' or e.user_execution_status<>'pending'))
      or exists(select 1 from jsonb_array_elements(coalesce(v_progress->'exercises','[]')) e
        join public.workout_session_exercises w on w.id::text=e->>'sessionExerciseId'
        where w.session_id=ws.id and (case w.block_key when 'warm_up' then 'warmup' else w.block_key end)=v_block_key
          and (e->>'status'<>'pending' or e->>'userExecutionStatus'<>'pending')) then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,
        'reason','WARMUP_SWAP_REALIZED_BLOCK_PROTECTED','session_exercise_id',p_session_exercise_id);
    end if;
  end if;

  if ws.status not in ('generated','in_progress') then return jsonb_build_object('status','NOT_AVAILABLE','reason','SESSION_NOT_MUTABLE','session_exercise_id',p_session_exercise_id,'block_key',v_block_key); end if;
  if v_direction='harder' and (public.normalize_session_readiness(coalesce(ws.readiness,'normal'))='low' or upper(coalesce(ws.progression_intent,''))='DELOAD') then return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'session_exercise_id',p_session_exercise_id,'block_key',v_block_key,'old_exercise_id',target.exercise_id,'direction',v_direction,'reason','HARDER_SWAP_BLOCKED_BY_READINESS_OR_DELOAD','exercise_specific_capability',true); end if;

  if v_block_key='skill' and p_target_exercise_id is not null then
    if v_direction='harder' then select exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=p_target_exercise_id and lower(ev.variant_type)='progression') into v_manual_direct_progression;
    elsif v_direction='easier' then select exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=p_target_exercise_id and lower(ev.variant_type)='regression') into v_manual_direct_regression;
    end if;
  end if;

  v_environment_exclusions := ugerod_private.exercise_ids_requiring_unavailable_environment_v1(ws.planning_context_json->'runtime_environment');
  if p_target_exercise_id = any(v_environment_exclusions) then
    return jsonb_build_object('status','NO_SAFE_SWAP','reason','ENVIRONMENT_REQUIREMENT_UNAVAILABLE',
      'session_exercise_id',p_session_exercise_id,'mutated',false);
  end if;

  v_names:=coalesce(ws.available_equipment,'{}'::text[]);
  if cardinality(v_names)=0 and public.normalize_session_environment_v1(ws.planned_environment_code)='UNKNOWN' then select coalesce(array_agg(e.name order by e.id),'{}'::text[]) into v_names from public.user_equipment_inventory ui join public.equipment e on e.id=ui.equipment_id where ui.user_id=p_user_id and ui.active; end if;
  if cardinality(v_names)=0 then v_names:=array['Aucun']; end if;
  v_inventory:=public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default',ws.planned_environment_code);
  v_zones:=public.normalize_body_zone_ids(coalesce(ws.injured_zones,'{}'::text[]));
  v_user_max_complexity:=public.c4_user_max_swap_complexity(p_user_id,ws.readiness);
  select coalesce((b->>'duration_minutes')::int,0) into v_block_minutes from jsonb_array_elements(coalesce(ws.generated_workout->'blocks','[]'::jsonb)) b where (case b->>'block_key' when 'warm_up' then 'warmup' else b->>'block_key' end)=v_block_key limit 1;
  v_block_minutes:=coalesce(v_block_minutes,0);

  select e.*,
         exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id and lower(ev.variant_type)='progression') as is_progression,
         exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id and lower(ev.variant_type)='regression') as is_regression,
         exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id) as direct_variant
  into v_candidate
  from public.exercises e
  where e.id<>target.exercise_id
    and (p_target_exercise_id is null or e.id=p_target_exercise_id)
    and (p_target_exercise_id is not null or not (e.id=any(coalesce(p_excluded_exercise_ids,'{}'::text[]))))
    and not (e.id=any(v_environment_exclusions))
    and (not e.catalogue_v23_managed or ((e.coach_selectable or v_direction='undo') and public.exercise_environment_eligible_v1(e.id,ws.planned_environment_code)))
    and not exists(select 1 from public.workout_session_exercises used where used.session_id=target.session_id and used.id<>target.id and used.exercise_id=e.id)
    and not exists(
      select 1 from public.workout_session_exercises used
      where used.session_id=target.session_id and used.id<>target.id
        and (case used.block_key when 'warm_up' then 'warmup' else used.block_key end)=v_block_key
        and public.exercise_functional_group_key_v1(used.exercise_id)=public.exercise_functional_group_key_v1(e.id)
        and public.exercise_functional_group_key_v1(e.id) not like 'SELF:%'
    )
    and (v_manual_direct_progression or v_manual_direct_regression or coalesce(e.technical_complexity,99)<=v_user_max_complexity)
    and public.exercise_safe_for_zones(e.id,v_zones)
    and public.exercise_equipment_compatible(e.id,v_inventory)
    and (p_target_exercise_id is not null
      or (v_direction='easier' and (exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id and lower(ev.variant_type)='regression') or ((e.movement_pattern=target.old_pattern or e.exercise_family=target.old_family) and coalesce(e.technical_complexity,99)<coalesce(target.old_complexity,99))))
      or (v_direction='equivalent' and (e.movement_pattern=target.old_pattern or e.exercise_family=target.old_family) and coalesce(e.technical_complexity,99)=coalesce(target.old_complexity,99) and not exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id and lower(ev.variant_type) in ('progression','regression')))
      or (v_direction='harder' and (exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id and lower(ev.variant_type)='progression') or ((e.movement_pattern=target.old_pattern or e.exercise_family=target.old_family) and coalesce(e.technical_complexity,99)>coalesce(target.old_complexity,0) and coalesce(e.technical_complexity,99)<=coalesce(target.old_complexity,0)+1))) or v_direction='undo')
    and ((v_block_key='warmup' and (('Warm-up'=any(e.usable_for) and coalesce(e.warmup_eligible,false) and coalesce(e.warmup_intensity,99)<=2 and coalesce(e.fatigue_score,99)<=2 and coalesce(e.joint_impact,99)<=2 and coalesce(e.warmup_role,'')=coalesce(target.old_warmup_role,target.prescription_json->>'warmup_role','')) or (exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id) and e.movement_pattern=target.old_pattern and e.exercise_family=target.old_family and coalesce(e.fatigue_score,99)<=2 and coalesce(e.joint_impact,99)<=2)))
      or (v_block_key='unlock' and 'Warm-up'=any(e.usable_for) and coalesce(e.warmup_eligible,false)
        and e.warmup_role=target.prescription_json->>'unlock_role'
        and coalesce(e.warmup_intensity,99)<=2 and coalesce(e.fatigue_score,99)<=2 and coalesce(e.joint_impact,99)<=2)
      or (v_block_key='tabata' and 'Core'=any(e.usable_for) and coalesce(e.tabata_eligible,false) and not coalesce(e.warmup_only,false) and e.exercise_family='Core' and coalesce(e.fatigue_score,99)<=4 and coalesce(e.joint_impact,99)<=3 and not exists(select 1 from public.workout_session_exercises other join public.exercises oe on oe.id=other.exercise_id where other.session_id=target.session_id and other.block_key='tabata' and other.id<>target.id and oe.movement_pattern=e.movement_pattern))
      or (v_block_key='skill' and 'Skill'=any(e.usable_for) and not coalesce(e.warmup_only,false) and (v_manual_direct_progression or v_manual_direct_regression or (coalesce(e.fatigue_score,99)<=3 and coalesce(e.joint_impact,99)<=3)) and (ws.target_region is null or ws.target_region='Full Body' or e.body_region=ws.target_region) and (e.movement_pattern=target.old_pattern or e.exercise_family=target.old_family or p_target_exercise_id is not null)))
  order by case when p_target_exercise_id is not null and e.id=p_target_exercise_id then 0 else 1 end,
           case when v_direction='easier' and exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id and lower(ev.variant_type)='regression') then 0 when v_direction='harder' and exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id and lower(ev.variant_type)='progression') then 0 else 1 end,
           case when e.movement_pattern=target.old_pattern then 0 when e.exercise_family=target.old_family then 1 else 2 end,
           abs(coalesce(e.technical_complexity,99)-coalesce(target.old_complexity,99)),coalesce(e.selection_weight,0) desc,catalogue_v22.selection_affinity(target.exercise_id,e.id),e.id
  limit 1;

  if not found then return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'session_exercise_id',p_session_exercise_id,'block_key',v_block_key,'old_exercise_id',target.exercise_id,'old_technical_complexity',target.old_complexity,'direction',v_direction,'target_exercise_id',p_target_exercise_id,'exercise_specific_capability',true); end if;

  v_direct_variant:=coalesce(v_candidate.direct_variant,false); v_is_progression:=coalesce(v_candidate.is_progression,false); v_is_regression:=coalesce(v_candidate.is_regression,false);
  v_complexity_cap_bypassed:=(v_manual_direct_progression or v_manual_direct_regression) and coalesce(v_candidate.technical_complexity,99)>v_user_max_complexity;
  v_pres:=public.c2_solver_prescription(p_user_id,v_candidate.id,ws.expected_stimulus_json,case v_block_key when 'warmup' then 'WARMUP' when 'tabata' then 'TABATA' else 'SKILL' end,ws.progression_intent,v_inventory);
  if v_block_key='warmup' then v_pres:=v_pres||jsonb_build_object('block_role','warmup','warmup_role',coalesce(v_candidate.warmup_role,target.old_warmup_role,target.prescription_json->>'warmup_role'),'target_duration_minutes',v_block_minutes);
  elsif v_block_key='tabata' then v_pres:=v_pres||jsonb_build_object('block_role','tabata','protocol',coalesce(target.prescription_json->'protocol',jsonb_build_object('rounds',8,'work_seconds',20,'rest_seconds',10,'rotation','alternate_exercises')));
  else v_pres:=v_pres||jsonb_build_object('block_role','skill','target_duration_minutes',v_block_minutes,'quality_priority','technique_before_fatigue','manual_progression_self_selected',v_manual_direct_progression,'manual_regression_self_selected',v_manual_direct_regression,'exercise_specific_progression',true,'exercise_specific_regression',true); end if;

  if v_block_key='tabata' and target.prescription_json->>'source'='w11_composer_day_j_v1' and target.prescription_json->>'finalized'='true' then
    select b into v_tab_block from jsonb_array_elements(coalesce(ws.generated_workout->'blocks','[]')) b where b->>'block_key'='tabata' limit 1;
    v_tab_protocol:=target.prescription_json->'protocol';
    if v_tab_block->>'mechanic' is distinct from 'TABATA' or v_block_minutes<>4
      or not coalesce(v_tab_protocol @> '{"rounds":8,"work_seconds":20,"rest_seconds":10}',false)
      or not coalesce(v_tab_block#>'{mechanic_json,parameters}' @> '{"rounds":8,"work_seconds":20,"rest_seconds":10,"exercise_count":2}',false)
      or not public.exercise_environment_eligible_v1(v_candidate.id,ws.planned_environment_code)
      or (select count(*) from public.workout_session_exercises where session_id=target.session_id and block_key='tabata')<>2 then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','TABATA_SWAP_PROTOCOL_UNAVAILABLE','session_exercise_id',p_session_exercise_id);
    end if;
    v_saved:=ws.planning_context_json->'composer_player_progress_v1'; v_progress:=v_saved->'progress';
    if exists(select 1 from public.workout_session_exercises where session_id=target.session_id and block_key='tabata' and user_execution_status<>'pending')
      or coalesce(v_progress#>>'{tabataRuntime,started}','false')='true'
      or coalesce(v_progress#>>'{timedRuntimes,tabata,started}','false')='true'
      or exists(select 1 from jsonb_array_elements(coalesce(v_progress->'exercises','[]')) e join public.workout_session_exercises w on w.id::text=e->>'sessionExerciseId' where w.session_id=target.session_id and w.block_key='tabata' and (e->>'status'<>'pending' or e->>'userExecutionStatus'<>'pending')) then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','TABATA_SWAP_REALIZED_BLOCK_PROTECTED','session_exercise_id',p_session_exercise_id);
    end if;
    if v_saved is not null and (v_saved->>'contract_key' is distinct from public.composer_player_contract_key_v1(ws.generated_workout,ws.mechanic_json) or jsonb_typeof(v_saved->'contract_instances') is distinct from 'array') then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','TABATA_SWAP_PROGRESS_CONTRACT_CHANGED','session_exercise_id',p_session_exercise_id);
    end if;
    -- The compiler uses a fixed effort window, not C2 repetition targets or a second per-side timer.
    v_unit:=public.c2_solver_prescription(p_user_id,v_candidate.id,'{}'::jsonb,'TABATA',ws.progression_intent,v_inventory);
    v_pres:=jsonb_build_object('source','w11_composer_day_j_v1','finalized',true,'tracking_modes',coalesce(to_jsonb(v_candidate.tracking_modes),'[]'::jsonb),
      'target_rpe_min',v_unit->'target_rpe_min','target_rpe_max',v_unit->'target_rpe_max','solver_reference',v_unit,
      'duration_budget_minutes',v_block_minutes,'mechanic','TABATA','protocol',v_tab_protocol,'duration_seconds',v_tab_protocol->'work_seconds','text',target.prescription_json->'text');
  end if;

  -- Structured automatic Composer warm-up only; authored and legacy blocks are unchanged.
  if v_historical_preparation or (v_block_key='warmup' and target.prescription_json->>'source'='w11_composer_day_j_v1'
     and target.prescription_json->>'finalized'='true') then
    v_rounds:=nullif(target.prescription_json->>'sets','')::int;
    v_rest:=coalesce(nullif(target.prescription_json->>'rest_seconds','')::int,case when v_historical_preparation then 0 end);
    if v_rounds is null or v_rounds<1 or v_rest is null or v_rest<0 or v_block_minutes<1
      or not public.exercise_environment_eligible_v1(v_candidate.id,ws.planned_environment_code) then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','WARMUP_SWAP_SLOT_UNAVAILABLE','session_exercise_id',p_session_exercise_id);
    end if;
    v_unit:=public.c2_solver_prescription(p_user_id,v_candidate.id,'{"preparation_context":"composer_mobility_v1"}'::jsonb,'WARMUP',ws.progression_intent,v_inventory);
    v_pres:=v_unit;
    if jsonb_typeof(v_unit->'reps_min')='number' then
      v_scalar:=greatest(1,least(30,(v_unit->>'reps_min')::int));
      v_pres:=v_unit||jsonb_build_object('reps_min',v_scalar,'reps_max',v_scalar);
    elsif jsonb_typeof(v_unit->'duration_seconds_min')='number' then
      v_scalar:=case when v_unit->>'mobility_warmup_contract'='v1' then (v_unit->>'duration_seconds_min')::int else least(40,greatest(10,(v_unit->>'duration_seconds_min')::int)) end;
      v_pres:=v_unit||jsonb_build_object('duration_seconds',v_scalar,'duration_seconds_min',v_scalar,'duration_seconds_max',v_scalar);
    elsif jsonb_typeof(v_unit->'distance_meters_min')='number' then
      v_scalar:=(v_unit->>'distance_meters_min')::int;
      v_pres:=v_unit||jsonb_build_object('distance_meters',v_scalar,'distance_meters_min',v_scalar,'distance_meters_max',v_scalar);
    else
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','WARMUP_SWAP_DOSE_UNAVAILABLE','session_exercise_id',p_session_exercise_id);
    end if;
    v_pres:=(v_pres||jsonb_build_object('source','w11_composer_day_j_v1','finalized',true,'solver_reference',v_unit,
      'block_role','warmup','warmup_role',v_candidate.warmup_role,'duration_budget_minutes',v_block_minutes,
      'sets',v_rounds,'rest_seconds',v_rest)) - 'target_rpe_min' - 'target_rpe_max' - 'target_duration_minutes';
    if v_pres->>'count_unit'='pas' then v_pres:=public.exercise_preparation_count_projection_v1(v_candidate.id,v_pres,v_scalar);end if;
    if v_historical_preparation then
      v_pres:=(v_pres-'source')||jsonb_strip_nulls(jsonb_build_object(
        'warmup_rounds',target.prescription_json->'warmup_rounds',
        'warmup_role',coalesce(v_candidate.warmup_role,target.old_warmup_role,target.prescription_json->>'warmup_role'),
        'block_role',v_block_key,
        'unlock_role',target.prescription_json->'unlock_role',
        'activation_counts_as_unlock',target.prescription_json->'activation_counts_as_unlock',
        'allocated_duration_seconds',target.prescription_json->'allocated_duration_seconds',
        'per_round_target_seconds',target.prescription_json->'per_round_target_seconds',
        'warmup_target_exercise_id',target.prescription_json->'warmup_target_exercise_id',
        'warmup_target_block',target.prescription_json->'warmup_target_block',
        'fatigue_target',target.prescription_json->'fatigue_target',
        'effort_semantics',target.prescription_json->'effort_semantics',
        'preparation_quality_version',target.prescription_json->'preparation_quality_version',
        'preparation_execution_version',target.prescription_json->'preparation_execution_version'));
    end if;
    v_unit:=public.c3_unit_estimate(v_candidate.id,v_pres,'c3-sim-default');
    v_total:=v_rounds*((v_unit->>'estimated_active_work_seconds')::numeric+(v_unit->>'estimated_transition_seconds')::numeric)+greatest(0,v_rounds-1)*v_rest;
    if v_historical_preparation and (nullif(target.prescription_json->>'allocated_duration_seconds','') is null
      or v_total>(target.prescription_json->>'allocated_duration_seconds')::numeric) then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,
        'reason','WARMUP_SWAP_SLOT_UNAVAILABLE','session_exercise_id',p_session_exercise_id);
    end if;
    for v_other in select exercise_id,prescription_json from public.workout_session_exercises where session_id=target.session_id and id<>target.id and (case block_key when 'warm_up' then 'warmup' else block_key end)=v_block_key loop
      v_other_pres:=v_other.prescription_json;
      if (v_other_pres->>'sets')::int is distinct from v_rounds or coalesce((v_other_pres->>'rest_seconds')::int,case when v_historical_preparation then 0 end) is distinct from v_rest then
        return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','WARMUP_SWAP_SLOT_UNAVAILABLE','session_exercise_id',p_session_exercise_id);
      end if;
      if jsonb_typeof(v_other_pres->'duration_seconds')='number' then v_other_pres:=v_other_pres||jsonb_build_object('duration_seconds_min',v_other_pres->'duration_seconds','duration_seconds_max',v_other_pres->'duration_seconds');end if;
      if jsonb_typeof(v_other_pres->'distance_meters')='number' then v_other_pres:=v_other_pres||jsonb_build_object('distance_meters_min',v_other_pres->'distance_meters','distance_meters_max',v_other_pres->'distance_meters');end if;
      v_unit:=public.c3_unit_estimate(v_other.exercise_id,v_other_pres,'c3-sim-default');
      v_total:=v_total+v_rounds*((v_unit->>'estimated_active_work_seconds')::numeric+(v_unit->>'estimated_transition_seconds')::numeric)+greatest(0,v_rounds-1)*v_rest;
    end loop;
    if v_total>v_block_minutes*60 then return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','WARMUP_SWAP_DOSE_NOT_FEASIBLE','session_exercise_id',p_session_exercise_id);end if;
    v_pres:=v_pres||jsonb_build_object('text',case when v_pres?'execution_target_count' and v_pres->>'count_unit'='pas' then (v_pres->>'execution_target_count')||' pas au total · '||coalesce(v_pres->>'direction_instruction',v_pres->>'movement_instruction')
      else public.c4_prescription_text(v_pres)||case when v_candidate.id='EX426' and v_pres->>'direction_semantics'='total' then ' · '||(v_pres->>'direction_instruction') when v_pres->>'direction_semantics'='total' then ' au total · '||(v_pres->>'direction_instruction') when v_pres->>'duration_semantics'='per_side' or v_pres->>'distance_semantics'='per_side' then ' par côté' else '' end end);
  end if;

  -- Structured practice is fitted inside the existing slot; other exercises are untouched.
  if v_block_key='skill' and target.prescription_json->>'composer_skill_version'='C4_COMPOSER_SKILL_V1'
     and not coalesce((target.prescription_json->>'test_score_required')::boolean,false)
     and nullif(target.prescription_json->>'curriculum_path_key','') is null then
    v_alloc:=nullif(target.prescription_json->>'allocated_duration_seconds','')::int;
    select count(*) into v_lesson_count from public.workout_session_exercises
      where session_id=target.session_id and block_key='skill';
    if v_alloc is null or v_alloc<60 or v_alloc>v_block_minutes*60 or v_lesson_count<1 then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','SKILL_SWAP_SLOT_UNAVAILABLE','session_exercise_id',p_session_exercise_id);
    end if;
    v_pres:=v_pres||jsonb_build_object('practice_only',true);
    v_skill_contract:=public.c4_skill_contract_v1(p_user_id,v_candidate.id,'composer_mastery',greatest(1,ceil(v_alloc/60.0)::int),ws.progression_intent,ws.readiness,v_pres);
    v_pres:=v_pres||coalesce(v_skill_contract->'prescription_patch','{}'::jsonb);
    v_pres:=public.skill_curriculum_duration_fit_v1(v_candidate.id,v_pres->>'curriculum_role',v_pres,v_alloc,v_lesson_count);
    if v_pres->>'duration_fit_status' is distinct from 'FIT' or coalesce((v_pres->>'test_score_required')::boolean,false) then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','SKILL_SWAP_DOSE_NOT_FEASIBLE','session_exercise_id',p_session_exercise_id);
    end if;
    v_pres:=v_pres||jsonb_strip_nulls(jsonb_build_object('source','COMPOSER_SHARED_SKILL_V1',
      'rest_seconds',coalesce(v_pres->'rest_between_sets_seconds',v_pres->'rest_seconds'),
      'reps_min',coalesce(v_pres->'execution_target_reps',v_pres->'reps_min'),
      'duration_seconds',coalesce(v_pres->'execution_target_duration_seconds',v_pres->'duration_seconds'),
      'distance_meters',coalesce(v_pres->'execution_target_distance_meters',v_pres->'distance_meters'),
      'composer_skill_version','C4_COMPOSER_SKILL_V1'));
  end if;

  v_expected:=coalesce(target.expected_outcome_json,'{}'::jsonb);
  if v_block_key='warmup' then v_expected:=v_expected||jsonb_build_object('block_key','warmup','warmup_role',coalesce(v_candidate.warmup_role,target.old_warmup_role,target.prescription_json->>'warmup_role'));
  elsif v_block_key='tabata' then v_expected:=v_expected||jsonb_build_object('block_key','tabata','core_only',true,'protocol','20_on_10_off_x8');
  else v_expected:=v_expected||jsonb_build_object('block_key','skill','goal','technical_quality_or_progression','manual_progression_self_selected',v_manual_direct_progression,'manual_regression_self_selected',v_manual_direct_regression); end if;

  if v_block_key='warmup' and v_pres->>'source'='w11_composer_day_j_v1' then
    v_expected:=v_pres||jsonb_build_object('block_key','warmup','rpe_target_applicable',false,'preparation_metadata_version','preparation-v1.1');
  end if;

  if v_block_key='tabata' and v_pres->>'source'='w11_composer_day_j_v1' then
    v_expected:=v_pres||jsonb_build_object('block_key','tabata','core_only',true);
  end if;

  select coalesce(jsonb_build_object('source','user_exercise_coach_state','state',s.state,'recommendation',s.recommendation,'reps_envelope',s.reps_envelope,'load_envelope',s.load_envelope,'time_envelope',s.time_envelope,'distance_envelope',s.distance_envelope,'pace_envelope',s.pace_envelope,'capability_confidence',s.capability_confidence,'capability_freshness',s.capability_freshness,'valid_evidence_count',s.valid_evidence_count),'{}'::jsonb) into v_cap from public.user_exercise_coach_state s where s.user_id=p_user_id and s.exercise_id=v_candidate.id;
  v_cap:=coalesce(v_cap,'{}'::jsonb);

  return jsonb_build_object('status','AVAILABLE','mutated',false,'session_id',target.session_id,'session_exercise_id',p_session_exercise_id,'block_key',v_block_key,'old_exercise_id',target.exercise_id,'new_exercise_id',v_candidate.id,'old_technical_complexity',target.old_complexity,'new_technical_complexity',v_candidate.technical_complexity,'direction',v_direction,'direct_variant',v_direct_variant,'variant_progression',v_is_progression,'variant_regression',v_is_regression,'manual_direct_progression',v_manual_direct_progression,'manual_direct_regression',v_manual_direct_regression,'global_complexity_cap_bypassed',v_complexity_cap_bypassed,'exercise_specific_capability',true,'capacity_snapshot',v_cap,'expected_outcome',v_expected,'substitute',jsonb_build_object('id',v_candidate.id,'exercise_id',v_candidate.id,'session_exercise_id',p_session_exercise_id,'name',v_candidate.name,'family',v_candidate.exercise_family,'pattern',v_candidate.movement_pattern,'region',v_candidate.body_region,'instructions',v_candidate.instructions,'tips',v_candidate.tips,'image_path',v_candidate.image_path,'tracking_modes',coalesce(to_jsonb(v_candidate.tracking_modes),'[]'::jsonb),'prescription',v_pres,'prescription_json',v_pres,'expected_outcome',v_expected,'warmup_role',case when v_block_key='warmup' then coalesce(v_candidate.warmup_role,target.old_warmup_role,target.prescription_json->>'warmup_role') else null end));
end;
$function$
$original0$;
 EXECUTE $original1$CREATE OR REPLACE FUNCTION public.c4_wod_swap_candidate_v3_base(p_user_id uuid, p_session_exercise_id uuid, p_direction text DEFAULT 'equivalent'::text, p_excluded_exercise_ids text[] DEFAULT '{}'::text[], p_target_exercise_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_environment_exclusions text[];
  target record;
  ws record;
  v_direction text:=lower(coalesce(p_direction,'equivalent'));
  v_names text[];
  v_inventory jsonb;
  v_base jsonb;
  v_candidate jsonb;
  v_exercises jsonb;
  v_final jsonb;
  v_prepared jsonb;
  v_gate jsonb;
  v_red jsonb;
  v_best jsonb:=null;
  v_best_gate jsonb:=null;
  v_best_red jsonb:=null;
  v_best_score numeric:=-1e9; v_best_affinity catalogue_v22.target_match;
  v_score numeric;
  v_wod_min int;
  v_user_max_complexity int;
  v_effective_max_complexity int;
  v_tested int:=0;
  v_pres jsonb;
  v_new_ex jsonb;
  v_new_id text:=null;
  v_new_name text:=null;
  v_new_complexity int:=null;
  v_direct_variant boolean:=false;
  v_is_progression boolean:=false;
  v_is_regression boolean:=false;
  v_old_pres jsonb; v_final_pres jsonb; v_out jsonb; v_station record; v_saved jsonb; v_progress jsonb; v_partial boolean:=false; v_block jsonb; v_manual_direct_progression boolean:=false;
  v_complexity_cap_bypassed boolean:=false;
  r record;
begin
  if auth.uid() is not null and auth.uid()<>p_user_id then raise exception 'Forbidden user'; end if;
  if v_direction not in ('easier','equivalent','harder','undo') then raise exception 'Invalid swap direction %',p_direction; end if;

  select wse.*,e.movement_pattern old_pattern,e.exercise_family old_family,e.technical_complexity old_complexity
  into target
  from public.workout_session_exercises wse
  join public.workout_sessions s on s.id=wse.session_id
  join public.exercises e on e.id=wse.exercise_id
  where wse.id=p_session_exercise_id and s.user_id=p_user_id;
  if not found then raise exception 'Session exercise instance not found'; end if;
  if target.block_key<>'wod' then
    return jsonb_build_object('status','NOT_SUPPORTED','reason','WOD_SWAP_REQUIRES_WOD_INSTANCE','session_exercise_id',p_session_exercise_id,'mutated',false);
  end if;

  select * into ws from public.workout_sessions where id=target.session_id and user_id=p_user_id;
  if ws.status not in ('generated','in_progress') then
    return jsonb_build_object('status','NOT_AVAILABLE','reason','SESSION_NOT_MUTABLE','session_exercise_id',p_session_exercise_id,'mutated',false);
  end if;

  if ws.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J'
    or (ws.wod_started_at is not null and ws.planning_context_json?'composer_player_progress_v1') then
    v_saved:=ws.planning_context_json->'composer_player_progress_v1'; v_progress:=v_saved->'progress';
    if ws.wod_started_at is not null
      or coalesce(v_progress#>>'{wodRuntime,started}','false')='true'
      or coalesce(v_progress#>>'{timedRuntimes,wod,started}','false')='true'
      or exists(select 1 from public.workout_session_exercises where session_id=target.session_id and block_key='wod' and (status<>'pending' or user_execution_status<>'pending'))
      or exists(select 1 from jsonb_array_elements(coalesce(v_progress->'exercises','[]')) e join public.workout_session_exercises w on w.id::text=e->>'sessionExerciseId'
        where w.session_id=target.session_id and w.block_key='wod' and (e->>'status'<>'pending' or e->>'userExecutionStatus'<>'pending')) then
      select b into v_block from jsonb_array_elements(ws.generated_workout->'blocks') b where b->>'block_key'='wod' limit 1;
      v_partial:=ws.wod_started_at is not null AND auth.uid()=p_user_id AND target.status='pending' AND target.user_execution_status='pending'
        AND target.reps_completed is null AND target.duration_seconds is null AND target.distance_meters is null AND target.weight_kg is null AND target.rpe is null
        AND coalesce(target.actual_attempts_json,'{}') IN ('{}','[]') AND target.execution_reason_code is null
        AND public.composer_wod_future_station_v1(v_block,v_progress,target.id::text);
      if not coalesce(v_partial,false) then
        return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','WOD_SWAP_REALIZED_BLOCK_PROTECTED','session_exercise_id',p_session_exercise_id);
      end if;
    end if;
    if v_saved is not null and (v_saved->>'contract_key' is distinct from public.composer_player_contract_key_v1(ws.generated_workout,ws.mechanic_json)
      or jsonb_typeof(v_saved->'contract_instances') is distinct from 'array') then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','WOD_SWAP_PROGRESS_CONTRACT_CHANGED','session_exercise_id',p_session_exercise_id);
    end if;
  end if;

  if v_direction='harder'
     and (public.normalize_session_readiness(coalesce(ws.readiness,'normal'))='low'
          or upper(coalesce(ws.progression_intent,''))='DELOAD') then
    return jsonb_build_object(
      'status','NO_SAFE_SWAP','mutated',false,'session_exercise_id',p_session_exercise_id,
      'block_key','wod','old_exercise_id',target.exercise_id,'direction',v_direction,
      'reason','HARDER_SWAP_BLOCKED_BY_READINESS_OR_DELOAD',
      'exercise_specific_capability',true
    );
  end if;

  if v_direction='harder' and p_target_exercise_id is not null then
    select exists(
      select 1 from public.exercise_variants ev
      where ev.exercise_id=target.exercise_id
        and ev.target_exercise_id=p_target_exercise_id
        and lower(ev.variant_type)='progression'
    ) into v_manual_direct_progression;
  end if;

  v_environment_exclusions := ugerod_private.exercise_ids_requiring_unavailable_environment_v1(ws.planning_context_json->'runtime_environment');
  if p_target_exercise_id = any(v_environment_exclusions) then
    return jsonb_build_object('status','NO_SAFE_SWAP','reason','ENVIRONMENT_REQUIREMENT_UNAVAILABLE',
      'session_exercise_id',p_session_exercise_id,'mutated',false);
  end if;

  v_names:=coalesce(ws.available_equipment,'{}'::text[]);
  if cardinality(v_names)=0 and public.normalize_session_environment_v1(ws.planned_environment_code)='UNKNOWN' then
    select coalesce(array_agg(e.name order by e.id),'{}'::text[]) into v_names
    from public.user_equipment_inventory ui join public.equipment e on e.id=ui.equipment_id
    where ui.user_id=p_user_id and ui.active;
  end if;
  if cardinality(v_names)=0 then v_names:=array['Aucun']; end if;

  v_inventory:=public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default',ws.planned_environment_code);
  v_base:=public.c4_session_wod_candidate(target.session_id);
  v_wod_min:=coalesce(
    nullif(ws.mechanic_json->>'wod_budget_minutes','')::int,
    nullif(ws.planning_context_json#>>'{architecture,wod_minutes}','')::int,
    (select nullif(b->>'duration_minutes','')::int from jsonb_array_elements(coalesce(ws.generated_workout->'blocks','[]'::jsonb)) b where b->>'block_key'='wod' limit 1),
    10
  );
  v_user_max_complexity:=public.c4_user_max_swap_complexity(p_user_id,ws.readiness);
  v_effective_max_complexity:=v_user_max_complexity;

  if v_manual_direct_progression then
    select greatest(v_user_max_complexity,coalesce(e.technical_complexity,v_user_max_complexity))
    into v_effective_max_complexity
    from public.exercises e where e.id=p_target_exercise_id;
  end if;

  for r in
    select cp.*,ne.technical_complexity as new_complexity,ne.name as new_name,
           catalogue_v22.selection_affinity(target.exercise_id,cp.exercise_id) as target_affinity,
           exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=cp.exercise_id and lower(ev.variant_type)='progression') as is_progression,
           exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=cp.exercise_id and lower(ev.variant_type)='regression') as is_regression,
           exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=cp.exercise_id) as direct_variant
    from public.c2_candidate_pool(
      p_user_id,coalesce(ws.focus,'General Fitness'),coalesce(ws.duration_minutes,45),coalesce(ws.readiness,'normal'),ws.target_region,ws.progression_intent,
      coalesce(ws.injured_zones,'{}'::text[]),v_inventory,'WOD',v_effective_max_complexity,'Avancé',80
    ) cp
    join public.exercises ne on ne.id=cp.exercise_id
    where cp.exercise_id<>target.exercise_id
      and (p_target_exercise_id is null or cp.exercise_id=p_target_exercise_id)
      and (p_target_exercise_id is not null or not (cp.exercise_id=any(coalesce(p_excluded_exercise_ids,'{}'::text[]))))
      and not (cp.exercise_id=any(v_environment_exclusions))
      and (not ne.catalogue_v23_managed or ((ne.coach_selectable or v_direction='undo') and public.exercise_environment_eligible_v1(cp.exercise_id,ws.planned_environment_code)))
      and not exists(select 1 from jsonb_array_elements(v_base->'exercises') x where x->>'exercise_id'=cp.exercise_id and (x->>'exercise_id')<>target.exercise_id)
      and not exists(
        select 1 from public.workout_session_exercises used
        where used.session_id=target.session_id and used.id<>target.id and used.block_key='wod'
          and public.exercise_functional_group_key_v1(used.exercise_id)=public.exercise_functional_group_key_v1(cp.exercise_id)
          and public.exercise_functional_group_key_v1(cp.exercise_id) not like 'SELF:%'
      )
      and (v_manual_direct_progression or coalesce(ne.technical_complexity,99)<=v_user_max_complexity)
      and (v_direction='undo' or public.c4_session_wod_local_fatigue_swap_allowed_v1(target.session_id,target.position,cp.exercise_id))
      and (
        p_target_exercise_id is not null
        or (v_direction='easier' and (
          exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=cp.exercise_id and lower(ev.variant_type)='regression')
          or ((cp.movement_pattern=target.old_pattern or cp.exercise_family=target.old_family) and coalesce(ne.technical_complexity,99)<coalesce(target.old_complexity,99))
        ))
        or (v_direction='equivalent' and (cp.movement_pattern=target.old_pattern or cp.exercise_family=target.old_family)
            and coalesce(ne.technical_complexity,99)=coalesce(target.old_complexity,99)
            and not exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=cp.exercise_id and lower(ev.variant_type) in ('progression','regression')))
        or (v_direction='harder' and (
          exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=cp.exercise_id and lower(ev.variant_type)='progression')
          or ((cp.movement_pattern=target.old_pattern or cp.exercise_family=target.old_family)
              and coalesce(ne.technical_complexity,99)>coalesce(target.old_complexity,0)
              and coalesce(ne.technical_complexity,99)<=coalesce(target.old_complexity,0)+1)
        ))
        or v_direction='undo'
      )
    order by
      case when p_target_exercise_id is not null and cp.exercise_id=p_target_exercise_id then 0 else 1 end,
      case when v_direction='easier' and exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=cp.exercise_id and lower(ev.variant_type)='regression') then 0
           when v_direction='harder' and exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=cp.exercise_id and lower(ev.variant_type)='progression') then 0
           else 1 end,
      case when cp.movement_pattern=target.old_pattern then 0 when cp.exercise_family=target.old_family then 1 else 2 end,
      abs(coalesce(ne.technical_complexity,99)-coalesce(target.old_complexity,99)),
      cp.candidate_score desc,target_affinity,cp.exercise_id
  loop
    v_tested:=v_tested+1;
    exit when v_tested>30;

    v_pres:=public.c2_solver_prescription(p_user_id,r.exercise_id,ws.expected_stimulus_json,v_base->>'mechanic',ws.progression_intent,v_inventory);
    if v_manual_direct_progression then
      v_pres:=v_pres||jsonb_build_object('manual_progression_self_selected',true,'exercise_specific_progression',true);
    end if;
    v_new_ex:=jsonb_build_object('exercise_id',r.exercise_id,'name',r.exercise_name,'pattern',r.movement_pattern,'family',r.exercise_family,'candidate_score',r.candidate_score,'components',r.score_components,'prescription',v_pres);

    select coalesce(jsonb_agg(case when ord=target.position then v_new_ex else value end order by ord),'[]'::jsonb)
    into v_exercises
    from jsonb_array_elements(v_base->'exercises') with ordinality x(value,ord);

    v_candidate:=jsonb_set(v_base,'{exercises}',v_exercises,true)
      ||jsonb_build_object('c4_runtime_context',jsonb_build_object('user_id',p_user_id,'focus',coalesce(ws.focus,'General Fitness'),'readiness',coalesce(ws.readiness,'normal'),'progression_intent',ws.progression_intent));
    if (ws.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J' or v_partial)
      and auth.uid()=p_user_id then
      v_candidate:=v_candidate||jsonb_build_object('c4_swap_preserve',jsonb_build_object('session_id',target.session_id,'target_id',target.id));
      -- Keep the original athlete volume context when it is present in the compiled protocol.
      if jsonb_typeof(ws.mechanic_json#>'{parameters,athlete_volume_context}')='object' then
        v_candidate:=v_candidate||jsonb_build_object('c4_volume_context',ws.mechanic_json#>'{parameters,athlete_volume_context}');
      end if;
    end if;
    v_prepared:=public.c4_prepare_candidate(v_candidate,'c4-final-default');
    v_final:=public.c4_finalize_candidate(v_prepared,ws.expected_stimulus_json,coalesce(ws.duration_minutes,45),v_wod_min,'c4-final-default','c3-sim-default');
    if v_candidate?'c4_swap_preserve' then
      v_out:='[]';
      for v_station in select value,ordinality ord from jsonb_array_elements(v_final->'exercises') with ordinality loop
        v_final_pres:=v_station.value->'prescription';
        if v_station.ord<>target.position then
          v_old_pres:=v_base->'exercises'->((v_station.ord-1)::int)->'prescription';
          -- RPE belongs to this unchanged movement, not the new candidate or block prediction.
          v_final_pres:=v_final_pres-ARRAY['target_rpe_min','target_rpe_max'];
          if v_old_pres?'target_rpe_min' then v_final_pres:=v_final_pres||jsonb_build_object('target_rpe_min',v_old_pres->'target_rpe_min');end if;
          if v_old_pres?'target_rpe_max' then v_final_pres:=v_final_pres||jsonb_build_object('target_rpe_max',v_old_pres->'target_rpe_max');end if;
          -- Ladder provenance is retained only when the actual stage schedule is unchanged.
          if v_final->>'mechanic'='LADDER' and v_old_pres#>'{mechanic_overlay,start_reps}' is not distinct from v_final_pres#>'{mechanic_overlay,start_reps}'
            and v_old_pres#>'{mechanic_overlay,increment_reps}' is not distinct from v_final_pres#>'{mechanic_overlay,increment_reps}'
            and v_old_pres#>'{mechanic_overlay,exercise_position}' is not distinct from v_final_pres#>'{mechanic_overlay,exercise_position}'
            and jsonb_typeof(v_old_pres->'mechanic_overlay')='object' then
            v_final_pres:=jsonb_set(v_final_pres,'{mechanic_overlay}',v_old_pres->'mechanic_overlay',true);
          end if;
        end if;
        v_out:=v_out||jsonb_build_array(jsonb_set(v_station.value,'{prescription}',v_final_pres,true));
      end loop;
      v_final:=jsonb_set(v_final,'{exercises}',v_out,true);
    end if;
    if v_partial then
      if not public.exercise_environment_eligible_v1(r.exercise_id,ws.planned_environment_code)
        or v_final->>'mechanic' is distinct from v_block->>'mechanic'
        or (v_final->>'mechanic'='EMOM' and (
           v_final#>'{c4_final,mechanic_json,parameters,station_seconds}' is distinct from v_block#>'{mechanic_json,parameters,station_seconds}'
           or v_final#>'{c4_final,mechanic_json,parameters,cycles}' is distinct from v_block#>'{mechanic_json,parameters,cycles}'))
        or (v_final->>'mechanic'='HIIT' and (
          v_final#>'{c4_final,mechanic_json,parameters,work_seconds}' is distinct from v_block#>'{mechanic_json,parameters,work_seconds}'
          or v_final#>'{c4_final,mechanic_json,parameters,rest_seconds}' is distinct from v_block#>'{mechanic_json,parameters,rest_seconds}'))
        or (v_final->>'mechanic' in ('ODD_EVEN','HIIT') and
          public.wod_timed_occurrence_grid_v1(v_final->>'mechanic',v_final#>'{c4_final,mechanic_json,parameters}',jsonb_array_length(v_final->'exercises'))
          is distinct from public.wod_timed_occurrence_grid_v1(v_block->>'mechanic',v_block#>'{mechanic_json,parameters}',jsonb_array_length(v_block->'exercises')))
        or (v_final->>'mechanic'='DECK' and (
          select public.c4_build_deck_plan_v2(ws.id,
            (v_final#>>'{c4_final,mechanic_json,parameters,cards}')::int,
            array_agg(public.c4_deck_exercise_rep_cap_v1(
              p_user_id,e->>'exercise_id',ws.readiness,ws.progression_intent) order by ord))->'deck_order'
          from jsonb_array_elements(v_final->'exercises') with ordinality as x(e,ord)
        ) is distinct from v_block#>'{mechanic_json,parameters,deck_order}')
        or (v_final->>'mechanic' in ('STRENGTH','SETS_REPS') and
          (v_final#>'{c4_final,mechanic_json,parameters,sets}' is distinct from v_block#>'{mechanic_json,parameters,sets}'
            or v_final#>'{c4_final,mechanic_json,parameters,rest_between_exercises_seconds}' is distinct from
               v_block#>'{mechanic_json,parameters,rest_between_exercises_seconds}'))
        or (v_final->>'mechanic'='CIRCUIT' and (
          v_final#>'{c4_final,mechanic_json,parameters,rounds}' is distinct from v_block#>'{mechanic_json,parameters,rounds}'
          or v_final#>'{c4_final,mechanic_json,parameters,rest_between_rounds_seconds}' is distinct from
             v_block#>'{mechanic_json,parameters,rest_between_rounds_seconds}'))
        or (v_final->>'mechanic' IN ('AMRAP','FOR_TIME','LADDER','COUPLET','PYRAMID') AND (
          public.wod_manual_schedule_v1(jsonb_build_object('mechanic',v_final->'mechanic',
            'mechanic_json',v_final#>'{c4_final,mechanic_json}','exercises',v_final->'exercises'))
            IS DISTINCT FROM public.wod_manual_schedule_v1(v_block)
          or v_final#>'{c4_final,mechanic_json,parameters,cap_seconds}' IS DISTINCT FROM v_block#>'{mechanic_json,parameters,cap_seconds}'
          or v_final#>'{c4_final,mechanic_json,parameters,duration_minutes}' IS DISTINCT FROM v_block#>'{mechanic_json,parameters,duration_minutes}'
          or v_final#>'{c4_final,mechanic_json,parameters,multipliers}' IS DISTINCT FROM v_block#>'{mechanic_json,parameters,multipliers}'))
        or (v_final->>'mechanic' IN ('EVERY_X_MINUTES','PROGRESSIVE_INTERVAL') AND
          public.wod_group_clock_v1(v_final->>'mechanic',v_final#>'{c4_final,mechanic_json,parameters}')
          IS DISTINCT FROM public.wod_group_clock_v1(v_block->>'mechanic',v_block#>'{mechanic_json,parameters}'))
        or (v_final->>'mechanic'='REP_TARGET' and v_final#>'{c4_final,mechanic_json,parameters,total_rep_target}' is distinct from v_block#>'{mechanic_json,parameters,total_rep_target}')
        or exists(select 1 from jsonb_array_elements(v_final->'exercises') with ordinality t(e,ord)
          where ord<>target.position and (e->'prescription')-ARRAY['block_parameters','wod_occurrence_assignments'] is distinct from
          (v_base->'exercises'->((ord-1)::int)->'prescription')-ARRAY['block_parameters','wod_occurrence_assignments'])
        then continue;end if;
      -- Keep the live protocol and all unaffected prescriptions exactly. The finalizer's
      -- prediction still describes the proposed workload; the original clock/parameters remain authoritative.
      select jsonb_agg(case when ord=target.position then jsonb_set(e,'{prescription,block_parameters}',v_block#>'{mechanic_json,parameters}',true)
        else v_base->'exercises'->((ord-1)::int) end order by ord) into v_out from jsonb_array_elements(v_final->'exercises') with ordinality t(e,ord);
      v_final:=jsonb_set(v_final,'{exercises}',v_out,true);
    end if;
    v_gate:=public.c4_candidate_quality_gate_v2(v_final,coalesce(ws.readiness,'normal'),coalesce(ws.focus,'General Fitness'),ws.target_region,coalesce(ws.injured_zones,'{}'::text[]),v_inventory,v_effective_max_complexity,'c4-final-default');

    -- Composer already permits this exact advisory. Every other gate remains mandatory.
    if ws.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J' and auth.uid()=p_user_id
       and public.c4_composer_progressive_underfill_advisory_v1(v_final,v_gate,v_wod_min) then
      v_gate:=v_gate||jsonb_build_object('pass',true,'hard_gate_reasons','[]'::jsonb,
        'composer_duration_advisories',v_final#>'{c4_final,reasons}');
    end if;
    if not coalesce((v_gate->>'pass')::boolean,false) or
      (not coalesce((v_final#>>'{c4_final,feasible}')::boolean,false) and not (v_gate?'composer_duration_advisories')) then continue; end if;

    v_red:=public.c4_redundancy_score(p_user_id,v_final,'c4-final-default');
    v_score:=coalesce(r.candidate_score,0)*0.40
      +coalesce((v_final#>>'{c4_final,whole_wod_metrics,whole_wod_fit}')::numeric,0)*0.40
      +coalesce((v_red->>'score')::numeric,0)*0.20
      +case when r.movement_pattern=target.old_pattern then 10 when r.exercise_family=target.old_family then 5 else 0 end
      +case when v_direction='easier' and r.is_regression then 20 when v_direction='harder' and r.is_progression then 20 else 0 end;

    if v_score>v_best_score or (v_score=v_best_score and r.target_affinity<v_best_affinity) then
      v_best_affinity:=r.target_affinity;
      v_best_score:=v_score;v_best:=v_final;v_best_gate:=v_gate;v_best_red:=v_red;
      v_new_id:=r.exercise_id;v_new_name:=r.new_name;v_new_complexity:=r.new_complexity;
      v_direct_variant:=r.direct_variant;v_is_progression:=r.is_progression;v_is_regression:=r.is_regression;
    end if;
  end loop;

  if v_best is null then
    return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'session_exercise_id',p_session_exercise_id,'block_key','wod','old_exercise_id',target.exercise_id,'old_technical_complexity',target.old_complexity,'direction',v_direction,'target_exercise_id',p_target_exercise_id,'candidates_tested',v_tested,'exercise_specific_capability',true);
  end if;

  v_complexity_cap_bypassed:=v_manual_direct_progression and coalesce(v_new_complexity,99)>v_user_max_complexity;

  return jsonb_build_object(
    'status','AVAILABLE','mutated',false,'session_id',target.session_id,'session_exercise_id',p_session_exercise_id,'block_key','wod',
    'old_exercise_id',target.exercise_id,'new_exercise_id',v_new_id,'new_exercise_name',v_new_name,
    'old_technical_complexity',target.old_complexity,'new_technical_complexity',v_new_complexity,'direction',v_direction,
    'direct_variant',v_direct_variant,'variant_progression',v_is_progression,'variant_regression',v_is_regression,
    'manual_direct_progression',v_manual_direct_progression,'global_complexity_cap_bypassed',v_complexity_cap_bypassed,'exercise_specific_capability',true,
    'candidates_tested',v_tested,'swap_score',round(v_best_score,2),
    'quality_gate',v_best_gate||jsonb_build_object('anti_redundancy',v_best_red,'directional_swap_v3',true,'swap_direction',v_direction,'manual_progression_self_selected',v_manual_direct_progression),
    'candidate',v_best
  )||case when v_partial then jsonb_build_object('future_station_swap',true) else '{}'::jsonb end;
end;
$function$
$original1$;
 EXECUTE $original2$CREATE OR REPLACE FUNCTION public.gym_strength_swap_candidate_v1(p_user_id uuid, p_session_exercise_id uuid, p_direction text DEFAULT 'equivalent'::text, p_excluded_exercise_ids text[] DEFAULT '{}'::text[], p_target_exercise_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_environment_exclusions text[];
  v_direction text := lower(coalesce(p_direction,'equivalent'));
  target record;
  ws public.workout_sessions%rowtype;
  v_inventory jsonb;
  v_zones text[];
  v_max_complexity int;
  v_candidate record;
  v_pres jsonb;
  v_sets int; v_structured boolean; v_rest int; v_budget int; v_solver jsonb; v_block jsonb; v_rows jsonb; v_row record; v_timing jsonb; v_scalar jsonb; v_unit jsonb; v_est jsonb; v_actual_total numeric; v_active numeric; v_time jsonb; n text; v_saved jsonb; v_progress jsonb; v_partial boolean:=false;
  v_cap jsonb := '{}'::jsonb;
begin
  if auth.uid() is not null and auth.uid() <> p_user_id then
    raise exception 'Forbidden user';
  end if;

  if v_direction not in ('easier','equivalent','harder','undo') then
    raise exception 'Invalid swap direction %', p_direction;
  end if;

  select
    wse.*,
    e.movement_pattern as old_pattern,
    e.exercise_family as old_family,
    e.body_region as old_region,
    e.technical_complexity as old_complexity,
    e.tracking_modes as old_tracking_modes,
    e.home_friendly as old_home_friendly
  into target
  from public.workout_session_exercises wse
  join public.workout_sessions s on s.id = wse.session_id
  join public.exercises e on e.id = wse.exercise_id
  where wse.id = p_session_exercise_id
    and s.user_id = p_user_id;

  if not found then
    raise exception 'Session exercise instance not found';
  end if;

  select *
  into ws
  from public.workout_sessions
  where id = target.session_id
    and user_id = p_user_id;

  v_structured:=public.gym_composer_strength_swap_route_v1(ws.planned_environment_code,target.block_key,target.solver_decision_json,target.prescription_json);
  if v_structured and (auth.uid() is distinct from p_user_id or auth.uid() is null) then
    raise exception 'Forbidden user' using errcode='42501';
  end if;
  if v_structured and (coalesce(target.user_execution_status,'pending')<>'pending' OR coalesce(target.status,'pending')<>'pending') then
    return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_ALREADY_EXECUTED','mutated',false);
  end if;
  -- Match the existing Player rebase protection: do not invalidate realized strength work.
  if v_structured then
    v_saved:=ws.planning_context_json->'composer_player_progress_v1';
    if v_saved is not null then
      v_progress:=v_saved->'progress';
      if v_saved->>'contract_key' is distinct from public.composer_player_contract_key_v1(ws.generated_workout,ws.mechanic_json)
        or jsonb_typeof(v_saved->'contract_instances') is distinct from 'array' then
        return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_PROGRESS_CONTRACT_CHANGED','mutated',false);
      end if;
      if exists(select 1 from public.workout_session_exercises used where used.session_id=target.session_id and used.block_key='strength'
        and (used.user_execution_status<>'pending' or used.id::text in (
          select e->>'sessionExerciseId' from jsonb_array_elements(coalesce(v_progress->'exercises','[]')) e where e->>'status'<>'pending'
            or e->>'userExecutionStatus'<>'pending' or (jsonb_typeof(e#>'{performanceActualJson,gym_sets}')='array' and jsonb_array_length(e#>'{performanceActualJson,gym_sets}')>0)
          union select k from jsonb_each(coalesce(v_progress->'strengthDrafts','{}')) d(k,v) where exists(select 1 from jsonb_array_elements(coalesce(v->'sets','[]')) z where z->>'done'='true')
          union select split_part(k,':',1) from jsonb_object_keys(coalesce(v_progress#>'{strengthRuntime,results}','{}')) k
          union select v_progress#>>'{playerCursor,sessionExerciseId}' where v_progress#>>'{strengthRuntime,runningSince}' is not null
        ))) then v_partial:=true;end if;
      if v_progress#>'{strengthRuntime,index}' is not null and (coalesce((v_progress#>>'{strengthRuntime,index}')::numeric,0)>0 or v_progress#>>'{strengthRuntime,runningSince}' is not null or v_progress#>>'{strengthRuntime,actual}' is not null or nullif(v_progress#>>'{strengthRuntime,load}','') is not null or coalesce((v_progress#>>'{strengthRuntime,elapsedSeconds}')::numeric,0)>0 or v_progress#>>'{strengthRuntime,restUntil}' is not null) then v_partial:=true;end if;
      if v_progress#>'{environmentPartialProgress,sessionExerciseIds}' ? target.id::text then v_partial:=true;end if;
      if v_progress#>>'{setRestRuntime,until}' is not null then v_partial:=true;end if;
      if coalesce(v_progress->'strengthRuntime','null')='null' and (
        exists(select 1 from jsonb_array_elements(coalesce(v_progress#>array['strengthDrafts',target.id::text,'sets'],'[]')) r
          where nullif(btrim(r->>'load'),'') is not null or r->>'reps' is not null)
        or (v_progress#>>array['strengthDrafts',target.id::text,'reps'] is not null
          and v_progress#>>array['strengthDrafts',target.id::text,'reps'] is distinct from coalesce(
            target.prescription_json->>'execution_target_reps',target.prescription_json->>'reps',
            target.prescription_json->>'reps_max',target.prescription_json->>'reps_min'))
      ) then v_partial:=true;end if;

    end if;
  end if;
  if not v_structured and (upper(coalesce(ws.planned_environment_code,'')) <> 'GYM'
     or upper(coalesce(target.solver_decision_json->>'module_code','')) <> 'STRENGTH') then
    return jsonb_build_object(
      'status','NOT_SUPPORTED',
      'reason','GYM_STRENGTH_SWAP_REQUIRES_GYM_STRENGTH_INSTANCE',
      'session_exercise_id',p_session_exercise_id
    );
  end if;

  if ws.status not in ('generated','in_progress') then
    return jsonb_build_object(
      'status','NOT_AVAILABLE',
      'reason','SESSION_NOT_MUTABLE',
      'session_exercise_id',p_session_exercise_id
    );
  end if;

  if v_direction='harder'
     and (
       public.normalize_session_readiness(coalesce(ws.readiness,'normal'))='low'
       or upper(coalesce(ws.progression_intent,''))='DELOAD'
     ) then
    return jsonb_build_object(
      'status','NO_SAFE_SWAP',
      'reason','HARDER_SWAP_BLOCKED_BY_READINESS_OR_DELOAD',
      'session_exercise_id',p_session_exercise_id,
      'old_exercise_id',target.exercise_id,
      'direction',v_direction
    );
  end if;

  v_environment_exclusions := ugerod_private.exercise_ids_requiring_unavailable_environment_v1(ws.planning_context_json->'runtime_environment');
  if p_target_exercise_id = any(v_environment_exclusions) then
    return jsonb_build_object('status','NO_SAFE_SWAP','reason','ENVIRONMENT_REQUIREMENT_UNAVAILABLE',
      'session_exercise_id',p_session_exercise_id,'mutated',false);
  end if;

  v_inventory := public.resolve_user_equipment_inventory(
    p_user_id,
    case
      when cardinality(coalesce(ws.available_equipment,'{}'::text[]))=0
        then array['Aucun']::text[]
      else ws.available_equipment
    end,
    'c4-final-default',
    ws.planned_environment_code
  );

  v_zones := public.normalize_body_zone_ids(coalesce(ws.injured_zones,'{}'::text[]));
  v_max_complexity := public.c4_user_max_swap_complexity(p_user_id,ws.readiness);

  select e.*,
    exists(
      select 1 from public.exercise_variants ev
      where ev.exercise_id=target.exercise_id
        and ev.target_exercise_id=e.id
        and lower(ev.variant_type)='progression'
    ) as is_progression,
    exists(
      select 1 from public.exercise_variants ev
      where ev.exercise_id=target.exercise_id
        and ev.target_exercise_id=e.id
        and lower(ev.variant_type)='regression'
    ) as is_regression,
    exists(
      select 1 from public.exercise_variants ev
      where ev.exercise_id=target.exercise_id
        and ev.target_exercise_id=e.id
        and lower(ev.variant_type)='equivalent'
    ) as is_equivalent
  into v_candidate
  from public.exercises e
  where e.id <> target.exercise_id
    and (p_target_exercise_id is null or e.id = p_target_exercise_id)
    and (p_target_exercise_id is not null or not (e.id = any(coalesce(p_excluded_exercise_ids,'{}'::text[]))))
    and not (e.id=any(v_environment_exclusions))
    and (not e.catalogue_v23_managed or ((e.coach_selectable or v_direction='undo') and public.exercise_environment_eligible_v1(e.id,ws.planned_environment_code)))
    and coalesce(e.warmup_only,false)=false
    and (not (v_partial and coalesce(v_progress->'strengthRuntime','null')='null'
         and coalesce(v_progress#>>'{playerCursor,blockId}','')='strength')
      or (lower(coalesce(e.movement_side,''))='bilateral' and 'reps'=any(e.tracking_modes)))

    and (
      'STRENGTH' = any(coalesce(e.usable_for,'{}'::text[]))
      or 'WOD' = any(coalesce(e.usable_for,'{}'::text[]))
      or 'Core' = any(coalesce(e.usable_for,'{}'::text[]))
    )
    and exists (
      select 1
      from public.exercise_environment_compatibility ec
      where ec.exercise_id=e.id
        and upper(ec.environment_code)='GYM'
        and upper(coalesce(ec.compatibility,''))='SUPPORTED'
    )
    and public.exercise_safe_for_zones(e.id,v_zones)
    and public.exercise_equipment_compatible(e.id,v_inventory)
    and coalesce(e.technical_complexity,99) <= v_max_complexity
    and (e.movement_pattern=target.old_pattern or e.exercise_family=target.old_family)
    and not exists (
      select 1
      from public.workout_session_exercises used
      where used.session_id=target.session_id
        and used.id<>target.id
        and used.exercise_id=e.id
    )
    and not exists (
      select 1
      from public.workout_session_exercises used
      where used.session_id=target.session_id
        and used.id<>target.id
        and (upper(coalesce(used.solver_decision_json->>'module_code',''))='STRENGTH' or (v_structured and used.block_key='strength'))
        and public.exercise_functional_group_key_v1(used.exercise_id)
          = public.exercise_functional_group_key_v1(e.id)
        and public.exercise_functional_group_key_v1(e.id) not like 'SELF:%'
    )
    and (
      p_target_exercise_id is not null
      or v_direction='undo'
      or (
        v_direction='easier'
        and (
          exists(
            select 1 from public.exercise_variants ev
            where ev.exercise_id=target.exercise_id
              and ev.target_exercise_id=e.id
              and lower(ev.variant_type)='regression'
          )
          or coalesce(e.technical_complexity,99) <= coalesce(target.old_complexity,99)
        )
      )
      or (
        v_direction='equivalent'
        and abs(coalesce(e.technical_complexity,99)-coalesce(target.old_complexity,99)) <= 1
      )
      or (
        v_direction='harder'
        and (
          exists(
            select 1 from public.exercise_variants ev
            where ev.exercise_id=target.exercise_id
              and ev.target_exercise_id=e.id
              and lower(ev.variant_type)='progression'
          )
          or coalesce(e.technical_complexity,0) >= coalesce(target.old_complexity,0)
        )
      )
    )
  order by
    case
      when p_target_exercise_id is not null and e.id=p_target_exercise_id then 0
      when v_direction='harder' and exists(
        select 1 from public.exercise_variants ev
        where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id and lower(ev.variant_type)='progression'
      ) then 0
      when v_direction='easier' and exists(
        select 1 from public.exercise_variants ev
        where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id and lower(ev.variant_type)='regression'
      ) then 0
      when v_direction='equivalent' and exists(
        select 1 from public.exercise_variants ev
        where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id and lower(ev.variant_type)='equivalent'
      ) then 0
      else 1
    end,
    case when e.movement_pattern=target.old_pattern then 0 else 1 end,
    case when 'load'=any(coalesce(e.tracking_modes,'{}'::text[])) then 0 else 1 end,
    case when coalesce(e.equipment_requirement,'none')='required' then 0 else 1 end,
    case when coalesce(e.home_friendly,true)=false then 0 else 1 end,
    abs(coalesce(e.technical_complexity,99)-coalesce(target.old_complexity,99)),
    coalesce(e.selection_weight,0) desc,
    catalogue_v22.selection_affinity(target.exercise_id,e.id),
    e.id
  limit 1;

  if not found then
    return jsonb_build_object(
      'status','NO_SAFE_SWAP',
      'session_exercise_id',p_session_exercise_id,
      'old_exercise_id',target.exercise_id,
      'direction',v_direction,
      'reason','NO_SAFE_GYM_STRENGTH_ALTERNATIVE'
    );
  end if;

  v_pres := public.c2_solver_prescription(
    p_user_id,
    v_candidate.id,
    coalesce(ws.expected_stimulus_json,'{}'::jsonb),
    'SETS_REPS',
    ws.progression_intent,
    coalesce(v_inventory,'[]'::jsonb)
  );

  begin
    v_sets := nullif(target.prescription_json#>>'{block_parameters,sets}','')::int;
  exception when others then
    v_sets := null;
  end;

  if v_sets is null then
    begin
      v_sets := nullif(target.prescription_json->>'sets','')::int;
    exception when others then
      v_sets := null;
    end;
  end if;

  if v_sets is not null and v_sets > 0 then
    v_pres := jsonb_set(
      coalesce(v_pres,'{}'::jsonb),
      '{block_parameters}',
      coalesce(v_pres->'block_parameters','{}'::jsonb)
        || jsonb_build_object('sets',v_sets),
      true
    );
  end if;

  v_pres := coalesce(v_pres,'{}'::jsonb)
    || jsonb_build_object(
      'mechanic','SETS_REPS',
      'block_mechanic','SETS_REPS',
      'gym_swap_source','gym-strength-swap-v1'
    );

  if v_structured then
    select b into v_block from jsonb_array_elements(coalesce(ws.generated_workout->'blocks','[]')) b where b->>'block_key'='strength' limit 1;
    v_budget:=nullif(v_block->>'duration_minutes','')::int;
    v_rest:=nullif(target.prescription_json->>'rest_seconds','')::int;
    if v_block->>'mechanic' is distinct from 'SETS_REPS' or v_sets is null or v_sets<1 or v_rest is null or v_rest<0 or v_budget is null or v_budget<1 then
      return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_SLOT_UNAVAILABLE','mutated',false);
    end if;
    v_solver:=public.c2_solver_prescription(p_user_id,v_candidate.id,
      public.build_session_stimulus_target(coalesce(ws.focus,'Strength'),ws.duration_minutes,coalesce(ws.readiness,'normal'),ws.target_region,coalesce(ws.progression_intent,'MAINTAIN'),'c1-default'),
      'STRENGTH',ws.progression_intent,v_inventory);
    v_pres:=jsonb_strip_nulls(jsonb_build_object('source','w11_composer_day_j_v1','finalized',true,'solver_reference',v_solver,
      'tracking_modes',v_solver->'tracking_modes','target_rpe_min',v_solver->'target_rpe_min','target_rpe_max',v_solver->'target_rpe_max',
      'duration_budget_minutes',v_budget,'sets',v_sets,'rest_seconds',v_rest,'reps_semantics',coalesce(v_solver->>'reps_semantics','total'),
      'execution_side_mode',v_solver->'execution_side_mode','execution_side',v_solver->'execution_side','rest_between_sides_seconds',v_solver->'rest_between_sides_seconds',
      'load_scope',v_solver->'load_scope','load_kg',v_solver->'load_kg','band_resistance_label',v_solver->'band_resistance_label'));
    if jsonb_typeof(v_solver->'reps_min')='number' and (v_solver->>'reps_min')::numeric>0 then
      v_pres:=v_pres||jsonb_build_object('reps_min',v_solver->'reps_min','reps_max',v_solver->'reps_min');
    elsif jsonb_typeof(v_solver->'duration_seconds_min')='number' and (v_solver->>'duration_seconds_min')::numeric>0 then
      v_pres:=v_pres||jsonb_strip_nulls(jsonb_build_object('duration_seconds',v_solver->'duration_seconds_min','duration_semantics',v_solver->'duration_semantics'));
    elsif jsonb_typeof(v_solver->'distance_meters_min')='number' and (v_solver->>'distance_meters_min')::numeric>0 then
      v_pres:=v_pres||jsonb_strip_nulls(jsonb_build_object('distance_meters',v_solver->'distance_meters_min','distance_semantics',v_solver->'distance_semantics'));
    else return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_DOSE_UNAVAILABLE','mutated',false);end if;
    v_pres:=public.week_composer_manual_exercise_v1(v_candidate.id,v_pres,null,'STRENGTH',null);
    if v_partial and not public.composer_strength_future_station_v1(v_block,v_progress,target.id::text,v_pres) then
      return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_REALIZED_BLOCK_PROTECTED','mutated',false);
    end if;
    v_scalar:=v_pres;
    if v_scalar?'duration_seconds' then v_scalar:=v_scalar||jsonb_build_object('duration_seconds_min',v_scalar->'duration_seconds','duration_seconds_max',v_scalar->'duration_seconds');end if;
    if v_scalar?'distance_meters' then v_scalar:=v_scalar||jsonb_build_object('distance_meters_min',v_scalar->'distance_meters','distance_meters_max',v_scalar->'distance_meters');end if;
    v_pres:=v_pres||jsonb_build_object('text',v_sets||' × '||public.c4_prescription_text(v_scalar)||case when v_scalar->>'duration_semantics'='per_side' or v_scalar->>'distance_semantics'='per_side' then ' par côté' else '' end);
    -- Reuse C3 and the common elapsed engine on a timing-only copy of the actual block.
    v_rows:='[]';
    for v_row in select id,exercise_id,prescription_json from public.workout_session_exercises where session_id=target.session_id and block_key='strength' order by position loop
      v_timing:=case when v_row.id=target.id then v_pres else v_row.prescription_json end;
      n:=case when v_row.id=target.id then v_candidate.id else v_row.exercise_id end;
      if jsonb_typeof(v_timing->'sets') is distinct from 'number' or (v_timing->>'sets')::int<1 then return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_SLOT_UNAVAILABLE','mutated',false);end if;
      v_scalar:=v_timing;
      if jsonb_typeof(v_scalar->'execution_target_reps')='number' then v_scalar:=v_scalar||jsonb_build_object('reps_min',v_scalar->'execution_target_reps','reps_max',v_scalar->'execution_target_reps');end if;
      if jsonb_typeof(v_scalar->'duration_seconds')='number' then v_scalar:=v_scalar||jsonb_build_object('duration_seconds_min',v_scalar->'duration_seconds','duration_seconds_max',v_scalar->'duration_seconds');end if;
      if jsonb_typeof(v_scalar->'distance_meters')='number' then v_scalar:=v_scalar||jsonb_build_object('distance_meters_min',v_scalar->'distance_meters','distance_meters_max',v_scalar->'distance_meters');end if;
      v_unit:=public.c3_unit_estimate(n,v_scalar,'c3-sim-default');
      v_est:=public.ugerod_estimate_block_elapsed_v1(jsonb_build_object('block_key','strength','mechanic','SETS_REPS','exercises',jsonb_build_array(jsonb_build_object('exercise_id',n,'prescription',v_timing))));
      v_active:=greatest((v_unit->>'estimated_active_work_seconds')::numeric,(v_est->>'active_seconds')::numeric/(v_timing->>'sets')::int);
      v_timing:=v_timing||jsonb_build_object('duration_seconds',v_active);
      v_rows:=v_rows||jsonb_build_array(jsonb_build_object('exercise_id',n,'prescription',v_timing));
    end loop;
    v_est:=public.ugerod_estimate_block_elapsed_v1(v_block||jsonb_build_object('exercises',v_rows));
    v_actual_total:=coalesce((v_est->>'active_seconds')::numeric,0)+coalesce((v_est->>'rest_seconds')::numeric,0)+coalesce((v_est->>'setup_seconds')::numeric,0)+coalesce((v_est->>'transition_seconds')::numeric,0)+coalesce((v_est->>'load_adjustment_seconds')::numeric,0);
    if v_actual_total>v_budget*60 then return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_DOSE_NOT_FEASIBLE','mutated',false);end if;
    v_time:=jsonb_build_object('budget_seconds',v_budget*60,'prescribed_seconds',v_actual_total,'utilization_percent',round(v_actual_total/(v_budget*60)*100,2),
      'duration_is_maximum_not_fill_target',true,'components',jsonb_build_object('active',v_est->'active_seconds','rest',v_est->'rest_seconds','setup',v_est->'setup_seconds','transitions',v_est->'transition_seconds','load_adjustment',v_est->'load_adjustment_seconds'));
  end if;

  select coalesce(
    jsonb_build_object(
      'source','user_exercise_coach_state',
      'state',s.state,
      'recommendation',s.recommendation,
      'reps_envelope',s.reps_envelope,
      'load_envelope',s.load_envelope,
      'capability_confidence',s.capability_confidence,
      'capability_freshness',s.capability_freshness,
      'valid_evidence_count',s.valid_evidence_count
    ),
    '{}'::jsonb
  )
  into v_cap
  from public.user_exercise_coach_state s
  where s.user_id=p_user_id
    and s.exercise_id=v_candidate.id;

  v_cap := coalesce(v_cap,'{}'::jsonb);

  return jsonb_build_object(
    'status','AVAILABLE',
    'mutated',false,
    'session_id',target.session_id,
    'session_exercise_id',p_session_exercise_id,
    'block_key','strength',
    'old_exercise_id',target.exercise_id,
    'new_exercise_id',v_candidate.id,
    'direction',v_direction,
    'capacity_snapshot',v_cap,
    'substitute',jsonb_build_object(
      'id',v_candidate.id,
      'exercise_id',v_candidate.id,
      'session_exercise_id',p_session_exercise_id,
      'name',coalesce(nullif(v_candidate.display_name,''),v_candidate.name),
      'family',v_candidate.exercise_family,
      'pattern',v_candidate.movement_pattern,
      'region',v_candidate.body_region,
      'description',v_candidate.description,
      'instructions',v_candidate.instructions,
      'tips',v_candidate.tips,
      'image_path',v_candidate.image_path,
      'tracking_modes',coalesce(to_jsonb(v_candidate.tracking_modes),'[]'::jsonb),
      'prescription',v_pres,
      'prescription_json',v_pres
    ),
    'version','gym-strength-swap-candidate-v1'
  )||case when v_structured then jsonb_build_object('structured_composer',true,'block_time',v_time) else '{}'::jsonb end;
end;
$function$
$original2$;
 IF md5(pg_get_functiondef('public.c4_non_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure)) IS DISTINCT FROM 'cc0c2174c3df079c9175e0fabf4ae4c3' THEN RAISE EXCEPTION 'Rollback verification failed c4_non_wod_swap_candidate_v3_base'; END IF;
 IF md5(pg_get_functiondef('public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure)) IS DISTINCT FROM '5805ce17933483925097e48c7271cc5a' THEN RAISE EXCEPTION 'Rollback verification failed c4_wod_swap_candidate_v3_base'; END IF;
 IF md5(pg_get_functiondef('public.gym_strength_swap_candidate_v1(uuid,uuid,text,text[],text)'::regprocedure)) IS DISTINCT FROM 'd6861e5f59c7916a182fce9f9c01ac6f' THEN RAISE EXCEPTION 'Rollback verification failed gym_strength_swap_candidate_v1'; END IF;
END $rollback$;
