-- Revert only Swap / Undo. Series, the release gate and all saved snapshots are preserved.
-- Run in an authorized transaction, with the feature disabled and no executable free series.
do $lot1_active$
begin
  if exists(select 1 from public.workout_session_exercises e join public.workout_sessions s on s.id=e.session_id
    where e.prescription_json->>'composer_series_version'='COMPOSER_FREE_SERIES_V1' and s.status in ('generated','in_progress')) then
    raise exception 'Lot 1: a free-series session is still executable';
  end if;
end $lot1_active$;
do $lot1_guard$
declare
  fn regprocedure;
  old_def text;
  new_def text;
  metadata jsonb;
begin
  fn:='public.c4_non_wod_swap_candidate_v3(uuid,uuid,text,text[],text)'::regprocedure;
  old_def:=pg_get_functiondef(fn);
  if md5(old_def) is distinct from 'bebb5ece935205768e250e2dc4b856a6' then
    raise exception 'Lot 1: unexpected source for %',fn;
  end if;
  new_def:=old_def;
  select to_jsonb(p)-'prosrc' into metadata from pg_proc p where p.oid=fn;
  new_def:=replace(new_def,$patch0$  v_result jsonb;
  v_had_direct boolean:=false;
  v_free boolean;
begin
  select wse.exercise_id,case wse.block_key when 'warm_up' then 'warmup' else wse.block_key end,
    wse.prescription_json->>'composer_series_version' IS NOT DISTINCT FROM 'COMPOSER_FREE_SERIES_V1'
  into v_current,v_block_key,v_free
  from public.workout_session_exercises wse
  join public.workout_sessions ws on ws.id=wse.session_id
$patch0$,$patch0$  v_result jsonb;
  v_had_direct boolean:=false;
begin
  select wse.exercise_id,case wse.block_key when 'warm_up' then 'warmup' else wse.block_key end
  into v_current,v_block_key
  from public.workout_session_exercises wse
  join public.workout_sessions ws on ws.id=wse.session_id
$patch0$);
  new_def:=replace(new_def,$patch1$  if not found then raise exception 'Session exercise instance not found'; end if;

  if v_block_key='skill' and not v_free then
    v_current_path:=public.c4_skill_path_for_exercise_v1(v_current);
    if v_current_path is not null then
$patch1$,$patch1$  if not found then raise exception 'Session exercise instance not found'; end if;

  if v_block_key='skill' then
    v_current_path:=public.c4_skill_path_for_exercise_v1(v_current);
    if v_current_path is not null then
$patch1$);
  if md5(new_def) is distinct from '464a46f64547cc6ba8add6e02f071b5a' then
    raise exception 'Lot 1: ambiguous patch for %',fn;
  end if;
  execute new_def;
  if (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=fn) is distinct from metadata
    or pg_get_functiondef(fn) is distinct from new_def then
    raise exception 'Lot 1: metadata or definition changed for %',fn;
  end if;

  fn:='public.c4_non_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure;
  old_def:=pg_get_functiondef(fn);
  if md5(old_def) is distinct from 'bebc902813c807b0e393eb999d8c86e0' then
    raise exception 'Lot 1: unexpected source for %',fn;
  end if;
  new_def:=old_def;
  select to_jsonb(p)-'prosrc' into metadata from pg_proc p where p.oid=fn;
  new_def:=replace(new_def,$patch0$  v_environment_exclusions text[];
  v_cat48_hold_targets text[];
  v_free boolean;
  v_free_preview jsonb;
  target record; ws record; v_block_key text; v_direction text:=lower(coalesce(p_direction,'equivalent')); v_names text[]; v_inventory jsonb; v_zones text[]; v_user_max_complexity int; v_block_minutes int; v_candidate record; v_pres jsonb; v_expected jsonb; v_cap jsonb:='{}'::jsonb; v_direct_variant boolean:=false; v_is_progression boolean:=false; v_is_regression boolean:=false; v_manual_direct_progression boolean:=false; v_manual_direct_regression boolean:=false; v_complexity_cap_bypassed boolean:=false; v_skill_contract jsonb; v_alloc int; v_lesson_count int; v_historical_preparation boolean:=false; v_preparation_runtime jsonb; v_rounds int; v_rest int; v_scalar int; v_unit jsonb; v_total numeric; v_other record; v_other_pres jsonb; v_tab_block jsonb; v_tab_protocol jsonb; v_saved jsonb; v_progress jsonb;
begin
$patch0$,$patch0$  v_environment_exclusions text[];
  v_cat48_hold_targets text[];
  target record; ws record; v_block_key text; v_direction text:=lower(coalesce(p_direction,'equivalent')); v_names text[]; v_inventory jsonb; v_zones text[]; v_user_max_complexity int; v_block_minutes int; v_candidate record; v_pres jsonb; v_expected jsonb; v_cap jsonb:='{}'::jsonb; v_direct_variant boolean:=false; v_is_progression boolean:=false; v_is_regression boolean:=false; v_manual_direct_progression boolean:=false; v_manual_direct_regression boolean:=false; v_complexity_cap_bypassed boolean:=false; v_skill_contract jsonb; v_alloc int; v_lesson_count int; v_historical_preparation boolean:=false; v_preparation_runtime jsonb; v_rounds int; v_rest int; v_scalar int; v_unit jsonb; v_total numeric; v_other record; v_other_pres jsonb; v_tab_block jsonb; v_tab_protocol jsonb; v_saved jsonb; v_progress jsonb;
begin
$patch0$);
  new_def:=replace(new_def,$patch1$  if not found then raise exception 'Session exercise instance not found'; end if;
  v_block_key:=case target.block_key when 'warm_up' then 'warmup' else target.block_key end;
  v_free:=v_block_key in ('skill','strength') and target.prescription_json->>'composer_series_version' IS NOT DISTINCT FROM 'COMPOSER_FREE_SERIES_V1';
  if not v_free and v_block_key not in ('warmup','tabata','skill')
    and not (v_block_key='unlock' and target.prescription_json->>'preparation_execution_version' IS NOT DISTINCT FROM 'preparation-execution-v1') then return jsonb_build_object('status','NOT_SUPPORTED','reason','NON_WOD_SWAP_REQUIRES_WARMUP_TABATA_OR_SKILL','session_exercise_id',p_session_exercise_id,'block_key',v_block_key); end if;
  select * into ws from public.workout_sessions where id=target.session_id and user_id=p_user_id;
$patch1$,$patch1$  if not found then raise exception 'Session exercise instance not found'; end if;
  v_block_key:=case target.block_key when 'warm_up' then 'warmup' else target.block_key end;
  if v_block_key not in ('warmup','tabata','skill')
    and not (v_block_key='unlock' and target.prescription_json->>'preparation_execution_version' IS NOT DISTINCT FROM 'preparation-execution-v1') then return jsonb_build_object('status','NOT_SUPPORTED','reason','NON_WOD_SWAP_REQUIRES_WARMUP_TABATA_OR_SKILL','session_exercise_id',p_session_exercise_id,'block_key',v_block_key); end if;
  select * into ws from public.workout_sessions where id=target.session_id and user_id=p_user_id;
$patch1$);
  new_def:=replace(new_def,$patch2$  if v_direction='harder' and (public.normalize_session_readiness(coalesce(ws.readiness,'normal'))='low' or upper(coalesce(ws.progression_intent,''))='DELOAD') then return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'session_exercise_id',p_session_exercise_id,'block_key',v_block_key,'old_exercise_id',target.exercise_id,'direction',v_direction,'reason','HARDER_SWAP_BLOCKED_BY_READINESS_OR_DELOAD','exercise_specific_capability',true); end if;

  if not v_free and v_block_key='skill' and p_target_exercise_id is not null then
    if v_direction='harder' then select exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=p_target_exercise_id and lower(ev.variant_type)='progression') into v_manual_direct_progression;
    elsif v_direction='easier' then select exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=p_target_exercise_id and lower(ev.variant_type)='regression') into v_manual_direct_regression;
$patch2$,$patch2$  if v_direction='harder' and (public.normalize_session_readiness(coalesce(ws.readiness,'normal'))='low' or upper(coalesce(ws.progression_intent,''))='DELOAD') then return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'session_exercise_id',p_session_exercise_id,'block_key',v_block_key,'old_exercise_id',target.exercise_id,'direction',v_direction,'reason','HARDER_SWAP_BLOCKED_BY_READINESS_OR_DELOAD','exercise_specific_capability',true); end if;

  if v_block_key='skill' and p_target_exercise_id is not null then
    if v_direction='harder' then select exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=p_target_exercise_id and lower(ev.variant_type)='progression') into v_manual_direct_progression;
    elsif v_direction='easier' then select exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=p_target_exercise_id and lower(ev.variant_type)='regression') into v_manual_direct_regression;
$patch2$);
  new_def:=replace(new_def,$patch3$  v_block_minutes:=coalesce(v_block_minutes,0);

  for v_candidate in
  select e.*,
         exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id and lower(ev.variant_type)='progression') as is_progression,
         exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id and lower(ev.variant_type)='regression') as is_regression,
         exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id) as direct_variant
  from public.exercises e
  where e.id<>target.exercise_id
$patch3$,$patch3$  v_block_minutes:=coalesce(v_block_minutes,0);

  select e.*,
         exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id and lower(ev.variant_type)='progression') as is_progression,
         exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id and lower(ev.variant_type)='regression') as is_regression,
         exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id) as direct_variant
  into v_candidate
  from public.exercises e
  where e.id<>target.exercise_id
$patch3$);
  new_def:=replace(new_def,$patch4$    and not (e.id=any(v_cat48_hold_targets))
    and (not e.catalogue_v23_managed or ((e.coach_selectable or v_direction='undo') and public.exercise_environment_eligible_v1(e.id,ws.planned_environment_code)))
    and (not v_free or (public.exercise_environment_eligible_v1(e.id,ws.planned_environment_code)
      and (case when v_direction='undo' then e.manual_selectable else e.coach_selectable end)
      and (p_target_exercise_id is null or v_direction='undo' or exists(select 1 from public.exercise_variants rel
        where rel.exercise_id=target.exercise_id and rel.target_exercise_id=e.id and lower(rel.variant_type)=
          case v_direction when 'easier' then 'regression' when 'harder' then 'progression' else 'equivalent' end))))
    and not exists(select 1 from public.workout_session_exercises used where used.session_id=target.session_id
      and used.id<>target.id and used.exercise_id=e.id and (not v_free or used.block_key=target.block_key))
    and (v_free or not exists(
      select 1 from public.workout_session_exercises used
      where used.session_id=target.session_id and used.id<>target.id
$patch4$,$patch4$    and not (e.id=any(v_cat48_hold_targets))
    and (not e.catalogue_v23_managed or ((e.coach_selectable or v_direction='undo') and public.exercise_environment_eligible_v1(e.id,ws.planned_environment_code)))
    and not exists(select 1 from public.workout_session_exercises used where used.session_id=target.session_id and used.id<>target.id and used.exercise_id=e.id)
    and not exists(
      select 1 from public.workout_session_exercises used
      where used.session_id=target.session_id and used.id<>target.id
$patch4$);
  new_def:=replace(new_def,$patch5$        and public.exercise_functional_group_key_v1(used.exercise_id)=public.exercise_functional_group_key_v1(e.id)
        and public.exercise_functional_group_key_v1(e.id) not like 'SELF:%'
    ))
    and (v_manual_direct_progression or v_manual_direct_regression or coalesce(e.technical_complexity,99)<=v_user_max_complexity)
    and public.exercise_safe_for_zones(e.id,v_zones)
$patch5$,$patch5$        and public.exercise_functional_group_key_v1(used.exercise_id)=public.exercise_functional_group_key_v1(e.id)
        and public.exercise_functional_group_key_v1(e.id) not like 'SELF:%'
    )
    and (v_manual_direct_progression or v_manual_direct_regression or coalesce(e.technical_complexity,99)<=v_user_max_complexity)
    and public.exercise_safe_for_zones(e.id,v_zones)
$patch5$);
  new_def:=replace(new_def,$patch6$      or (v_direction='equivalent' and (e.movement_pattern=target.old_pattern or e.exercise_family=target.old_family) and coalesce(e.technical_complexity,99)=coalesce(target.old_complexity,99) and not exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id and lower(ev.variant_type) in ('progression','regression')))
      or (v_direction='harder' and (exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id and lower(ev.variant_type)='progression') or ((e.movement_pattern=target.old_pattern or e.exercise_family=target.old_family) and coalesce(e.technical_complexity,99)>coalesce(target.old_complexity,0) and coalesce(e.technical_complexity,99)<=coalesce(target.old_complexity,0)+1))) or v_direction='undo')
    and ((v_free and not coalesce(e.warmup_only,false))
      or (v_block_key='warmup' and (('Warm-up'=any(e.usable_for) and coalesce(e.warmup_eligible,false) and coalesce(e.warmup_intensity,99)<=2 and coalesce(e.fatigue_score,99)<=2 and coalesce(e.joint_impact,99)<=2 and coalesce(e.warmup_role,'')=coalesce(target.old_warmup_role,target.prescription_json->>'warmup_role','')) or (exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id) and e.movement_pattern=target.old_pattern and e.exercise_family=target.old_family and coalesce(e.fatigue_score,99)<=2 and coalesce(e.joint_impact,99)<=2)))
      or (v_block_key='unlock' and 'Warm-up'=any(e.usable_for) and coalesce(e.warmup_eligible,false)
        and e.warmup_role=target.prescription_json->>'unlock_role'
        and coalesce(e.warmup_intensity,99)<=2 and coalesce(e.fatigue_score,99)<=2 and coalesce(e.joint_impact,99)<=2)
      or (v_block_key='tabata' and 'Core'=any(e.usable_for) and coalesce(e.tabata_eligible,false) and not coalesce(e.warmup_only,false) and e.exercise_family='Core' and coalesce(e.fatigue_score,99)<=4 and coalesce(e.joint_impact,99)<=3 and not exists(select 1 from public.workout_session_exercises other join public.exercises oe on oe.id=other.exercise_id where other.session_id=target.session_id and other.block_key='tabata' and other.id<>target.id and oe.movement_pattern=e.movement_pattern))
      or (not v_free and v_block_key='skill' and 'Skill'=any(e.usable_for) and not coalesce(e.warmup_only,false) and (v_manual_direct_progression or v_manual_direct_regression or (coalesce(e.fatigue_score,99)<=3 and coalesce(e.joint_impact,99)<=3)) and (ws.target_region is null or ws.target_region='Full Body' or e.body_region=ws.target_region) and (e.movement_pattern=target.old_pattern or e.exercise_family=target.old_family or p_target_exercise_id is not null)))
  order by case when p_target_exercise_id is not null and e.id=p_target_exercise_id then 0 else 1 end,
           case when v_direction='easier' and exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id and lower(ev.variant_type)='regression') then 0 when v_direction='harder' and exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id and lower(ev.variant_type)='progression') then 0 else 1 end,
           case when e.movement_pattern=target.old_pattern then 0 when e.exercise_family=target.old_family then 1 else 2 end,
           abs(coalesce(e.technical_complexity,99)-coalesce(target.old_complexity,99)),coalesce(e.selection_weight,0) desc,catalogue_v22.selection_affinity(target.exercise_id,e.id),e.id
  limit case when v_free then null else 1 end
  loop
    if not v_free then exit; end if;
    v_free_preview:=ugerod_private.composer_free_swap_preview_v1(p_user_id,p_session_exercise_id,v_candidate.id,v_direction='undo');
    if v_free_preview->>'status'='AVAILABLE' then
      v_pres:=v_free_preview->'prescription';
      return v_free_preview||jsonb_build_object('mutated',false,'session_id',ws.id,
        'session_exercise_id',p_session_exercise_id,'block_key',v_block_key,'old_exercise_id',target.exercise_id,
        'new_exercise_id',v_candidate.id,'direction',v_direction,'direct_variant',v_candidate.direct_variant,
        'variant_progression',v_candidate.is_progression,'variant_regression',v_candidate.is_regression,
        'substitute',jsonb_build_object('id',v_candidate.id,'exercise_id',v_candidate.id,'session_exercise_id',p_session_exercise_id,
          'name',coalesce(v_candidate.display_name,v_candidate.name),'family',v_candidate.exercise_family,
          'region',v_candidate.body_region,'pattern',v_candidate.movement_pattern,'tracking_modes',to_jsonb(v_candidate.tracking_modes),
          'prescription',v_pres,'prescription_json',v_pres));
    end if;
    if p_target_exercise_id is not null or v_free_preview->>'reason' in ('FREE_SWAP_PROGRESS_PROTECTED','FREE_SWAP_STATION_PROTECTED','FREE_SWAP_CONTEXT_UNAVAILABLE') then
      return v_free_preview||jsonb_build_object('mutated',false,'session_exercise_id',p_session_exercise_id);
    end if;
  end loop;

  if v_free or not found then return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'session_exercise_id',p_session_exercise_id,'block_key',v_block_key,'old_exercise_id',target.exercise_id,'old_technical_complexity',target.old_complexity,'direction',v_direction,'target_exercise_id',p_target_exercise_id,'exercise_specific_capability',true); end if;

  v_direct_variant:=coalesce(v_candidate.direct_variant,false); v_is_progression:=coalesce(v_candidate.is_progression,false); v_is_regression:=coalesce(v_candidate.is_regression,false);
$patch6$,$patch6$      or (v_direction='equivalent' and (e.movement_pattern=target.old_pattern or e.exercise_family=target.old_family) and coalesce(e.technical_complexity,99)=coalesce(target.old_complexity,99) and not exists(select 1 from public.exercise_variants ev where ev.exercise_id=target.exercise_id and ev.target_exercise_id=e.id and lower(ev.variant_type) in ('progression','regression')))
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
$patch6$);
  if md5(new_def) is distinct from 'ee82d51ccb11f742bf30504d23291c62' then
    raise exception 'Lot 1: ambiguous patch for %',fn;
  end if;
  execute new_def;
  if (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=fn) is distinct from metadata
    or pg_get_functiondef(fn) is distinct from new_def then
    raise exception 'Lot 1: metadata or definition changed for %',fn;
  end if;

  fn:='public.get_workout_swap_availability(uuid)'::regprocedure;
  old_def:=pg_get_functiondef(fn);
  if md5(old_def) is distinct from 'f00790c6ee3a1b0de187583d786f5d7a' then
    raise exception 'Lot 1: unexpected source for %',fn;
  end if;
  new_def:=old_def;
  select to_jsonb(p)-'prosrc' into metadata from pg_proc p where p.oid=fn;
  new_def:=replace(new_def,$patch0$    v_block_key:=case r.block_key when 'warm_up' then 'warmup' else r.block_key end;
    v_is_gym_strength :=
      r.prescription_json->>'composer_series_version' IS DISTINCT FROM 'COMPOSER_FREE_SERIES_V1'
      and upper(coalesce(v_session.planned_environment_code,''))='GYM'
      and (upper(coalesce(r.solver_decision_json->>'module_code',''))='STRENGTH'
      or public.gym_composer_strength_swap_route_v1(v_session.planned_environment_code,r.block_key,r.solver_decision_json,r.prescription_json));
$patch0$,$patch0$    v_block_key:=case r.block_key when 'warm_up' then 'warmup' else r.block_key end;
    v_is_gym_strength :=
      upper(coalesce(v_session.planned_environment_code,''))='GYM'
      and (upper(coalesce(r.solver_decision_json->>'module_code',''))='STRENGTH'
      or public.gym_composer_strength_swap_route_v1(v_session.planned_environment_code,r.block_key,r.solver_decision_json,r.prescription_json));
$patch0$);
  new_def:=replace(new_def,$patch1$
    elsif v_session.status in ('generated','in_progress')
      and (v_block_key in ('unlock','warmup','tabata','skill','wod') or
        (v_block_key='strength' and r.prescription_json->>'composer_series_version'='COMPOSER_FREE_SERIES_V1')) then

      if v_block_key='wod' then
$patch1$,$patch1$
    elsif v_session.status in ('generated','in_progress')
      and v_block_key in ('unlock','warmup','tabata','skill','wod') then

      if v_block_key='wod' then
$patch1$);
  new_def:=replace(new_def,$patch2$            'available',coalesce(v_easy->>'status','')='AVAILABLE',
            'candidate_exercise_id',v_easy->>'new_exercise_id'
          )||case when v_easy?'prescription' then jsonb_build_object('prescription',v_easy->'prescription') else '{}'::jsonb end,
          'equivalent',jsonb_build_object(
            'available',coalesce(v_equiv->>'status','')='AVAILABLE',
            'candidate_exercise_id',v_equiv->>'new_exercise_id'
          )||case when v_equiv?'prescription' then jsonb_build_object('prescription',v_equiv->'prescription') else '{}'::jsonb end,
          'harder',jsonb_build_object(
            'available',coalesce(v_hard->>'status','')='AVAILABLE',
            'candidate_exercise_id',v_hard->>'new_exercise_id'
          )||case when v_hard?'prescription' then jsonb_build_object('prescription',v_hard->'prescription') else '{}'::jsonb end
        ),
        'can_undo',coalesce(v_undo->>'status','')='AVAILABLE',
$patch2$,$patch2$            'available',coalesce(v_easy->>'status','')='AVAILABLE',
            'candidate_exercise_id',v_easy->>'new_exercise_id'
          ),
          'equivalent',jsonb_build_object(
            'available',coalesce(v_equiv->>'status','')='AVAILABLE',
            'candidate_exercise_id',v_equiv->>'new_exercise_id'
          ),
          'harder',jsonb_build_object(
            'available',coalesce(v_hard->>'status','')='AVAILABLE',
            'candidate_exercise_id',v_hard->>'new_exercise_id'
          )
        ),
        'can_undo',coalesce(v_undo->>'status','')='AVAILABLE',
$patch2$);
  if md5(new_def) is distinct from '69a2442f728dcd330289184bb2ef629c' then
    raise exception 'Lot 1: ambiguous patch for %',fn;
  end if;
  execute new_def;
  if (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=fn) is distinct from metadata
    or pg_get_functiondef(fn) is distinct from new_def then
    raise exception 'Lot 1: metadata or definition changed for %',fn;
  end if;

  fn:='public.get_workout_swap_availability_for_exercise_v1(uuid)'::regprocedure;
  old_def:=pg_get_functiondef(fn);
  if md5(old_def) is distinct from 'f5028c3016bf80ba1ec3d0ec9bb4757e' then
    raise exception 'Lot 1: unexpected source for %',fn;
  end if;
  new_def:=old_def;
  select to_jsonb(p)-'prosrc' into metadata from pg_proc p where p.oid=fn;
  new_def:=replace(new_def,$patch0$  v_block_key:=case r.block_key when 'warm_up' then 'warmup' else r.block_key end;
  v_is_gym_strength:=
    r.prescription_json->>'composer_series_version' IS DISTINCT FROM 'COMPOSER_FREE_SERIES_V1'
      and upper(coalesce(v_session.planned_environment_code,''))='GYM'
    and (upper(coalesce(r.solver_decision_json->>'module_code',''))='STRENGTH'
      or public.gym_composer_strength_swap_route_v1(v_session.planned_environment_code,r.block_key,r.solver_decision_json,r.prescription_json));
$patch0$,$patch0$  v_block_key:=case r.block_key when 'warm_up' then 'warmup' else r.block_key end;
  v_is_gym_strength:=
    upper(coalesce(v_session.planned_environment_code,''))='GYM'
    and (upper(coalesce(r.solver_decision_json->>'module_code',''))='STRENGTH'
      or public.gym_composer_strength_swap_route_v1(v_session.planned_environment_code,r.block_key,r.solver_decision_json,r.prescription_json));
$patch0$);
  new_def:=replace(new_def,$patch1$
  elsif v_session.status in ('generated','in_progress')
    and (v_block_key in ('unlock','warmup','tabata','skill','wod') or
        (v_block_key='strength' and r.prescription_json->>'composer_series_version'='COMPOSER_FREE_SERIES_V1')) then

    if v_block_key='wod' then
$patch1$,$patch1$
  elsif v_session.status in ('generated','in_progress')
    and v_block_key in ('unlock','warmup','tabata','skill','wod') then

    if v_block_key='wod' then
$patch1$);
  new_def:=replace(new_def,$patch2$    'exercise_id',r.exercise_id,
    'directions',jsonb_build_object(
      'easier',jsonb_build_object('available',coalesce(v_easy->>'status','')='AVAILABLE','candidate_exercise_id',v_easy->>'new_exercise_id')||case when v_easy?'prescription' then jsonb_build_object('prescription',v_easy->'prescription') else '{}'::jsonb end,
      'equivalent',jsonb_build_object('available',coalesce(v_equiv->>'status','')='AVAILABLE','candidate_exercise_id',v_equiv->>'new_exercise_id')||case when v_equiv?'prescription' then jsonb_build_object('prescription',v_equiv->'prescription') else '{}'::jsonb end,
      'harder',jsonb_build_object('available',coalesce(v_hard->>'status','')='AVAILABLE','candidate_exercise_id',v_hard->>'new_exercise_id')||case when v_hard?'prescription' then jsonb_build_object('prescription',v_hard->'prescription') else '{}'::jsonb end
    ),
    'can_undo',coalesce(v_undo->>'status','')='AVAILABLE',
$patch2$,$patch2$    'exercise_id',r.exercise_id,
    'directions',jsonb_build_object(
      'easier',jsonb_build_object('available',coalesce(v_easy->>'status','')='AVAILABLE','candidate_exercise_id',v_easy->>'new_exercise_id'),
      'equivalent',jsonb_build_object('available',coalesce(v_equiv->>'status','')='AVAILABLE','candidate_exercise_id',v_equiv->>'new_exercise_id'),
      'harder',jsonb_build_object('available',coalesce(v_hard->>'status','')='AVAILABLE','candidate_exercise_id',v_hard->>'new_exercise_id')
    ),
    'can_undo',coalesce(v_undo->>'status','')='AVAILABLE',
$patch2$);
  if md5(new_def) is distinct from '0740b509534400e14262ba73b60816f9' then
    raise exception 'Lot 1: ambiguous patch for %',fn;
  end if;
  execute new_def;
  if (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=fn) is distinct from metadata
    or pg_get_functiondef(fn) is distinct from new_def then
    raise exception 'Lot 1: metadata or definition changed for %',fn;
  end if;

  fn:='ugerod_private.next_workout_swap_alternative_v1(uuid,text,text,text[])'::regprocedure;
  old_def:=pg_get_functiondef(fn);
  if md5(old_def) is distinct from 'b229f996e0c3c77ac424550973c2e633' then
    raise exception 'Lot 1: unexpected source for %',fn;
  end if;
  new_def:=old_def;
  select to_jsonb(p)-'prosrc' into metadata from pg_proc p where p.oid=fn;
  new_def:=replace(new_def,$patch0$ v_uid uuid:=auth.uid(); v_station record;
 v_excluded text[]:=coalesce(p_excluded_exercise_ids,'{}'::text[]);
 v_block text; v_gym boolean; v_free boolean; v_result jsonb; v_id text; v_relation text;
BEGIN
 IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
$patch0$,$patch0$ v_uid uuid:=auth.uid(); v_station record;
 v_excluded text[]:=coalesce(p_excluded_exercise_ids,'{}'::text[]);
 v_block text; v_gym boolean; v_result jsonb; v_id text; v_relation text;
BEGIN
 IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
$patch0$);
  new_def:=replace(new_def,$patch1$ INTO v_excluded;
 v_block:=CASE v_station.block_key WHEN 'warm_up' THEN 'warmup' ELSE v_station.block_key END;
 v_free:=v_block in ('strength','skill') and v_station.prescription_json->>'composer_series_version' IS NOT DISTINCT FROM 'COMPOSER_FREE_SERIES_V1';
 v_gym:=not v_free and upper(coalesce(v_station.planned_environment_code,''))='GYM' AND
 (upper(coalesce(v_station.solver_decision_json->>'module_code',''))='STRENGTH'
 OR public.gym_composer_strength_swap_route_v1(v_station.planned_environment_code,v_station.block_key,v_station.solver_decision_json,v_station.prescription_json));
 -- Exhausting a strict variant graph must not unlock an unrelated fallback.
 IF NOT v_gym AND p_direction IN ('easier','harder') AND NOT
 (not v_free AND v_block='skill' AND public.c4_skill_path_for_exercise_v1(v_station.exercise_id) IS NOT NULL) THEN
 v_relation:=CASE p_direction WHEN 'easier' THEN 'regression' ELSE 'progression' END;
 IF EXISTS(SELECT 1 FROM public.exercise_variants WHERE exercise_id=v_station.exercise_id AND lower(variant_type)=v_relation)
$patch1$,$patch1$ INTO v_excluded;
 v_block:=CASE v_station.block_key WHEN 'warm_up' THEN 'warmup' ELSE v_station.block_key END;
 v_gym:=upper(coalesce(v_station.planned_environment_code,''))='GYM' AND
 (upper(coalesce(v_station.solver_decision_json->>'module_code',''))='STRENGTH'
 OR public.gym_composer_strength_swap_route_v1(v_station.planned_environment_code,v_station.block_key,v_station.solver_decision_json,v_station.prescription_json));
 -- Exhausting a strict variant graph must not unlock an unrelated fallback.
 IF NOT v_gym AND p_direction IN ('easier','harder') AND NOT
 (v_block='skill' AND public.c4_skill_path_for_exercise_v1(v_station.exercise_id) IS NOT NULL) THEN
 v_relation:=CASE p_direction WHEN 'easier' THEN 'regression' ELSE 'progression' END;
 IF EXISTS(SELECT 1 FROM public.exercise_variants WHERE exercise_id=v_station.exercise_id AND lower(variant_type)=v_relation)
$patch1$);
  new_def:=replace(new_def,$patch2$ IF v_gym THEN v_result:=public.gym_strength_swap_candidate_v1(v_uid,p_session_exercise_id,p_direction,v_excluded,NULL);
 ELSIF v_block='wod' THEN v_result:=public.c4_wod_swap_candidate_v3(v_uid,p_session_exercise_id,p_direction,v_excluded,NULL);
 ELSIF v_free OR v_block IN ('unlock','warmup','tabata','skill') THEN v_result:=public.c4_non_wod_swap_candidate_v3(v_uid,p_session_exercise_id,p_direction,v_excluded,NULL);
 ELSE RETURN jsonb_build_object('status','NO_SAFE_SWAP'); END IF;
 v_id:=v_result->>'new_exercise_id';
 IF v_result->>'status' IS DISTINCT FROM 'AVAILABLE' OR v_id IS NULL OR v_id=ANY(v_excluded) THEN RETURN jsonb_build_object('status','NO_SAFE_SWAP'); END IF;
 RETURN jsonb_build_object('status','AVAILABLE','exercise_id',v_station.exercise_id,'session_exercise_id',p_session_exercise_id,
 'direction',p_direction,'candidate_exercise_id',v_id,'excluded_exercise_ids',to_jsonb(v_excluded))||
   case when v_free then jsonb_build_object('prescription',v_result->'prescription','block_time',v_result->'block_time') else '{}'::jsonb end;
END
$function$
$patch2$,$patch2$ IF v_gym THEN v_result:=public.gym_strength_swap_candidate_v1(v_uid,p_session_exercise_id,p_direction,v_excluded,NULL);
 ELSIF v_block='wod' THEN v_result:=public.c4_wod_swap_candidate_v3(v_uid,p_session_exercise_id,p_direction,v_excluded,NULL);
 ELSIF v_block IN ('unlock','warmup','tabata','skill') THEN v_result:=public.c4_non_wod_swap_candidate_v3(v_uid,p_session_exercise_id,p_direction,v_excluded,NULL);
 ELSE RETURN jsonb_build_object('status','NO_SAFE_SWAP'); END IF;
 v_id:=v_result->>'new_exercise_id';
 IF v_result->>'status' IS DISTINCT FROM 'AVAILABLE' OR v_id IS NULL OR v_id=ANY(v_excluded) THEN RETURN jsonb_build_object('status','NO_SAFE_SWAP'); END IF;
 RETURN jsonb_build_object('status','AVAILABLE','exercise_id',v_station.exercise_id,'session_exercise_id',p_session_exercise_id,
 'direction',p_direction,'candidate_exercise_id',v_id,'excluded_exercise_ids',to_jsonb(v_excluded));
END
$function$
$patch2$);
  if md5(new_def) is distinct from '9601210ce11ed3ce939aba5567a80de3' then
    raise exception 'Lot 1: ambiguous patch for %',fn;
  end if;
  execute new_def;
  if (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=fn) is distinct from metadata
    or pg_get_functiondef(fn) is distinct from new_def then
    raise exception 'Lot 1: metadata or definition changed for %',fn;
  end if;

  fn:='public.c4_swap_session_exercise_v3(uuid,uuid,text,text[],boolean)'::regprocedure;
  old_def:=pg_get_functiondef(fn);
  if md5(old_def) is distinct from 'a7c5fe4e8932660ff941eee644e80e94' then
    raise exception 'Lot 1: unexpected source for %',fn;
  end if;
  new_def:=old_def;
  select to_jsonb(p)-'prosrc' into metadata from pg_proc p where p.oid=fn;
  new_def:=replace(new_def,$patch0$  where wse.id=p_session_exercise_id and ws.user_id=p_user_id;
  if not found then raise exception 'Session exercise instance not found'; end if;

  if v_before.block_key in ('skill','strength') and v_before.prescription_json->>'composer_series_version'='COMPOSER_FREE_SERIES_V1' then
    if auth.uid() is distinct from p_user_id or auth.uid() is null then raise exception 'Forbidden user' using errcode='42501';end if;
    return public.gym_swap_session_exercise_v1(p_user_id,p_session_exercise_id,p_direction,p_excluded_exercise_ids,p_undo);
  end if;

  if p_undo then
$patch0$,$patch0$  where wse.id=p_session_exercise_id and ws.user_id=p_user_id;
  if not found then raise exception 'Session exercise instance not found'; end if;

  if p_undo then
$patch0$);
  if md5(new_def) is distinct from '8fa5b1a800b7eca2014f33b9e745a345' then
    raise exception 'Lot 1: ambiguous patch for %',fn;
  end if;
  execute new_def;
  if (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=fn) is distinct from metadata
    or pg_get_functiondef(fn) is distinct from new_def then
    raise exception 'Lot 1: metadata or definition changed for %',fn;
  end if;

  fn:='public.gym_strength_swap_candidate_v1(uuid,uuid,text,text[],text)'::regprocedure;
  old_def:=pg_get_functiondef(fn);
  if md5(old_def) is distinct from '4cf735eec84ad02816280126d7af07e2' then
    raise exception 'Lot 1: unexpected source for %',fn;
  end if;
  new_def:=old_def;
  select to_jsonb(p)-'prosrc' into metadata from pg_proc p where p.oid=fn;
  new_def:=replace(new_def,$patch0$    and user_id = p_user_id;

  if target.block_key in ('skill','strength') and target.prescription_json->>'composer_series_version'='COMPOSER_FREE_SERIES_V1' then
    return public.c4_non_wod_swap_candidate_v3(p_user_id,p_session_exercise_id,p_direction,p_excluded_exercise_ids,p_target_exercise_id);
  end if;
  v_structured:=public.gym_composer_strength_swap_route_v1(ws.planned_environment_code,target.block_key,target.solver_decision_json,target.prescription_json);
  if v_structured and (auth.uid() is distinct from p_user_id or auth.uid() is null) then
$patch0$,$patch0$    and user_id = p_user_id;

  v_structured:=public.gym_composer_strength_swap_route_v1(ws.planned_environment_code,target.block_key,target.solver_decision_json,target.prescription_json);
  if v_structured and (auth.uid() is distinct from p_user_id or auth.uid() is null) then
$patch0$);
  if md5(new_def) is distinct from 'b56105dbc71f4325bde88a0d1e52ed50' then
    raise exception 'Lot 1: ambiguous patch for %',fn;
  end if;
  execute new_def;
  if (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=fn) is distinct from metadata
    or pg_get_functiondef(fn) is distinct from new_def then
    raise exception 'Lot 1: metadata or definition changed for %',fn;
  end if;

  fn:='public.gym_swap_session_exercise_v1(uuid,uuid,text,text[],boolean)'::regprocedure;
  old_def:=pg_get_functiondef(fn);
  if md5(old_def) is distinct from '4872be448c884027130cdf7452799e6f' then
    raise exception 'Lot 1: unexpected source for %',fn;
  end if;
  new_def:=old_def;
  select to_jsonb(p)-'prosrc' into metadata from pg_proc p where p.oid=fn;
  new_def:=replace(new_def,$patch0$  v_pres jsonb;
  v_blocks jsonb; v_rebase jsonb; v_key text;
  v_free boolean; v_snapshot jsonb; v_old_entry jsonb; v_block_key text;
  v_direction text := lower(coalesce(p_direction,'equivalent'));
begin
$patch0$,$patch0$  v_pres jsonb;
  v_blocks jsonb; v_rebase jsonb; v_key text;
  v_direction text := lower(coalesce(p_direction,'equivalent'));
begin
$patch0$);
  new_def:=replace(new_def,$patch1$    and user_id=p_user_id
  for update;

  v_free:=target.block_key in ('skill','strength') and target.prescription_json->>'composer_series_version' IS NOT DISTINCT FROM 'COMPOSER_FREE_SERIES_V1';
  v_block_key:=case when v_free then target.block_key else 'strength' end;
  if v_free and (auth.uid() is distinct from p_user_id or auth.uid() is null) then
    raise exception 'Forbidden user' using errcode='42501';
  end if;

  if p_undo then
$patch1$,$patch1$    and user_id=p_user_id
  for update;

  if p_undo then
$patch1$);
  new_def:=replace(new_def,$patch2$
  v_sub := v_preview->'substitute';
  if v_free then
    if p_undo then
      v_snapshot:=v_history.free_series_snapshot;
      v_sub:=v_snapshot->'entry';
    else
      select e.value into strict v_old_entry from jsonb_array_elements(ws.generated_workout->'blocks') b(value)
        cross join lateral jsonb_array_elements(b.value->'exercises') e(value)
        where b.value->>'block_key'=v_block_key and e.value->>'session_exercise_id'=p_session_exercise_id::text;
      v_snapshot:=jsonb_build_object('entry',v_old_entry,'exercise_name',target.exercise_name,
        'prescription',target.prescription,'prescription_json',target.prescription_json,
        'expected_outcome_json',target.expected_outcome_json,'expected_rpe_min',target.expected_rpe_min,
        'expected_rpe_max',target.expected_rpe_max,'capacity_snapshot_json',target.capacity_snapshot_json,
        'solver_decision_json',target.solver_decision_json);
    end if;
  end if;
  v_pres := coalesce(v_sub->'prescription_json',v_sub->'prescription','{}'::jsonb);

  update public.workout_session_exercises
  set exercise_id=v_preview->>'new_exercise_id',
      exercise_name=case when v_free and p_undo then v_snapshot->>'exercise_name' else v_sub->>'name' end,
      prescription=case when v_free and p_undo then v_snapshot->>'prescription' when v_free then v_pres->>'text' else public.c4_prescription_text(v_pres) end,
      prescription_json=case when v_free and p_undo then v_snapshot->'prescription_json' else v_pres end,
      expected_outcome_json=case when v_free and p_undo then nullif(v_snapshot->'expected_outcome_json','null')
        when v_free or v_preview->>'structured_composer'='true' then v_pres else expected_outcome_json end,
      expected_rpe_min=nullif(case when v_free and p_undo then v_snapshot->>'expected_rpe_min' else v_pres->>'target_rpe_min' end,'')::numeric,
      expected_rpe_max=nullif(case when v_free and p_undo then v_snapshot->>'expected_rpe_max' else v_pres->>'target_rpe_max' end,'')::numeric,
      capacity_snapshot_json=case when v_free and p_undo then nullif(v_snapshot->'capacity_snapshot_json','null') else coalesce(v_preview->'capacity_snapshot','{}'::jsonb) end,
      solver_decision_json=case when v_free and p_undo then nullif(v_snapshot->'solver_decision_json','null') else coalesce(solver_decision_json,'{}'::jsonb)
        || jsonb_build_object(
          'gym_swap_version','gym-strength-swap-v1',
$patch2$,$patch2$
  v_sub := v_preview->'substitute';
  v_pres := coalesce(v_sub->'prescription_json',v_sub->'prescription','{}'::jsonb);

  update public.workout_session_exercises
  set exercise_id=v_preview->>'new_exercise_id',
      exercise_name=v_sub->>'name',
      prescription=public.c4_prescription_text(v_pres),
      prescription_json=v_pres,
      expected_outcome_json=case when v_preview->>'structured_composer'='true' then v_pres else expected_outcome_json end,
      expected_rpe_min=nullif(v_pres->>'target_rpe_min','')::numeric,
      expected_rpe_max=nullif(v_pres->>'target_rpe_max','')::numeric,
      capacity_snapshot_json=coalesce(v_preview->'capacity_snapshot','{}'::jsonb),
      solver_decision_json=coalesce(solver_decision_json,'{}'::jsonb)
        || jsonb_build_object(
          'gym_swap_version','gym-strength-swap-v1',
$patch2$);
  new_def:=replace(new_def,$patch3$          'gym_swap_new_exercise_id',v_preview->>'new_exercise_id',
          'user_adaptation',true
        ) end,
      selection_provenance=case
        when p_undo and nullif(v_history.from_selection_provenance,'') is not null
$patch3$,$patch3$          'gym_swap_new_exercise_id',v_preview->>'new_exercise_id',
          'user_adaptation',true
        ),
      selection_provenance=case
        when p_undo and nullif(v_history.from_selection_provenance,'') is not null
$patch3$);
  new_def:=replace(new_def,$patch4$    jsonb_agg(
      case
        when lower(coalesce(b->>'block_key',''))=v_block_key then
          jsonb_set(
            case when v_free then
              jsonb_set(b,'{mechanic_json,parameters,time}',v_preview->'block_time',true)
                ||jsonb_build_object('time',v_preview->'block_time','advisories',v_preview->'advisories')
              when v_preview->>'structured_composer'='true' then jsonb_set(b,'{mechanic_json,parameters,time}',v_preview->'block_time',true)
              else b end,
            '{exercises}',
            coalesce((
$patch4$,$patch4$    jsonb_agg(
      case
        when lower(coalesce(b->>'block_key',''))='strength' then
          jsonb_set(
            case when v_preview->>'structured_composer'='true' then jsonb_set(b,'{mechanic_json,parameters,time}',v_preview->'block_time',true) else b end,
            '{exercises}',
            coalesce((
$patch4$);
  new_def:=replace(new_def,$patch5$                case
                  when ex->>'session_exercise_id'=p_session_exercise_id::text
                    then case when v_free then v_sub else ex || v_sub end
                  else ex
                end
$patch5$,$patch5$                case
                  when ex->>'session_exercise_id'=p_session_exercise_id::text
                    then ex || v_sub
                  else ex
                end
$patch5$);
  new_def:=replace(new_def,$patch6$    and user_id=p_user_id;

  if (v_free or v_preview->>'structured_composer'='true') and ws.planning_context_json?'composer_player_progress_v1' then
    select public.composer_player_contract_key_v1(generated_workout,mechanic_json) into v_key from public.workout_sessions where id=target.session_id;
    v_rebase:=public.composer_player_progress_rebase_v1(target.session_id,v_key);
$patch6$,$patch6$    and user_id=p_user_id;

  if v_preview->>'structured_composer'='true' and ws.planning_context_json?'composer_player_progress_v1' then
    select public.composer_player_contract_key_v1(generated_workout,mechanic_json) into v_key from public.workout_sessions where id=target.session_id;
    v_rebase:=public.composer_player_progress_rebase_v1(target.session_id,v_key);
$patch6$);
  new_def:=replace(new_def,$patch7$      user_id,session_id,session_exercise_id,
      from_exercise_id,to_exercise_id,direction,
      from_selection_provenance,to_selection_provenance,free_series_snapshot
    )
    values(
$patch7$,$patch7$      user_id,session_id,session_exercise_id,
      from_exercise_id,to_exercise_id,direction,
      from_selection_provenance,to_selection_provenance
    )
    values(
$patch7$);
  new_def:=replace(new_def,$patch8$      target.exercise_id,v_preview->>'new_exercise_id',v_direction,
      coalesce(nullif(target.selection_provenance,''),'LEGACY_UNKNOWN'),
      'UGEROD_SUGGESTED_ACCEPTED',v_snapshot
    );
  end if;

  if not v_free and not public.c4_session_block_functionally_coherent_v1(target.session_id,case when v_preview->>'structured_composer'='true' then 'strength' else 'wod' end) then
    raise exception 'FUNCTIONAL_COHERENCE_GUARD: GYM strength swap would duplicate a functional exercise';
  end if;
$patch8$,$patch8$      target.exercise_id,v_preview->>'new_exercise_id',v_direction,
      coalesce(nullif(target.selection_provenance,''),'LEGACY_UNKNOWN'),
      'UGEROD_SUGGESTED_ACCEPTED'
    );
  end if;

  if not public.c4_session_block_functionally_coherent_v1(target.session_id,case when v_preview->>'structured_composer'='true' then 'strength' else 'wod' end) then
    raise exception 'FUNCTIONAL_COHERENCE_GUARD: GYM strength swap would duplicate a functional exercise';
  end if;
$patch8$);
  new_def:=replace(new_def,$patch9$    'session_id',target.session_id,
    'session_exercise_id',p_session_exercise_id,
    'block_key',v_block_key,
    'old_exercise_id',target.exercise_id,
    'new_exercise_id',v_preview->>'new_exercise_id',
$patch9$,$patch9$    'session_id',target.session_id,
    'session_exercise_id',p_session_exercise_id,
    'block_key','strength',
    'old_exercise_id',target.exercise_id,
    'new_exercise_id',v_preview->>'new_exercise_id',
$patch9$);
  if md5(new_def) is distinct from '179c47290d67cd6980d28521ca0e0943' then
    raise exception 'Lot 1: ambiguous patch for %',fn;
  end if;
  execute new_def;
  if (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=fn) is distinct from metadata
    or pg_get_functiondef(fn) is distinct from new_def then
    raise exception 'Lot 1: metadata or definition changed for %',fn;
  end if;
end $lot1_guard$;
