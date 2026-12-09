-- The three machine dossiers use the existing Gym budget and Player mechanic.
-- CARDIO is an exclusive pool role, absent from the WOD route.
do $v23_cardio$
declare def text;
begin
  def:=pg_temp.v23_definition(
    'public.c2_solver_prescription_pre_band_resistance_v1(uuid,text,jsonb,text,text,jsonb)',
    'a86ef539af5df62043242fb1ea873977');
  def:=pg_temp.v23_replace(def,'  v_frontier_load numeric:=null;',
    $new$  v_frontier_load numeric:=null;
  v_continuous_seconds numeric;$new$);
  def:=pg_temp.v23_replace(def,
    '  select id,prescription_type,tracking_modes,movement_side,technical_complexity',
    '  select id,prescription_type,tracking_modes,movement_side,technical_complexity,continuous_cardio');
  execute pg_temp.v23_replace(def,
    $old$  if not found then raise exception 'Unknown exercise %',p_exercise_id; end if;$old$,
    $new$  if not found then raise exception 'Unknown exercise %',p_exercise_id; end if;

  if e.continuous_cardio then
    v_continuous_seconds:=public.jsonb_num(p_stimulus,'target_duration_seconds');
    if upper(p_mechanic_key)='CARDIO_CONTINUOUS'
       and v_continuous_seconds>0 and trunc(v_continuous_seconds)=v_continuous_seconds then
      return jsonb_build_object('prescription_type','time','tracking_modes',e.tracking_modes,
        'capability_family','time','protocol_mechanic','CARDIO_CONTINUOUS',
        'duration_seconds',v_continuous_seconds,'duration_seconds_min',v_continuous_seconds,
        'duration_seconds_max',v_continuous_seconds,'execution_target_duration_seconds',v_continuous_seconds,
        'duration_source','gym-session-budget-v2','capability_source','gym-session-budget-v2',
        'progression_axis','none');
    end if;
    return jsonb_build_object('prescription_type','time','tracking_modes',e.tracking_modes,
      'capability_family','time','status','CONTINUOUS_CARDIO_DURATION_REQUIRED','progression_axis','none');
  end if;$new$);

  def:=pg_temp.v23_definition(
    'public.gym_build_cardio_block_v2(uuid,integer,integer,text,text,text[],jsonb,integer,text,text)',
    'b34c3096e2f6ef787b705f7c96d07356');
  def:=pg_temp.v23_replace(def,'  v_last_family text;',
    $new$  v_last_family text;
  v_continuous_available boolean;$new$);
  def:=pg_temp.v23_replace(def,'  if coalesce(p_cardio_minutes,0)<=0 then return null; end if;',
    $new$  if coalesce(p_cardio_minutes,0)<=0 then return null; end if;

  select exists (
    select 1 from public.exercises ex
    where ex.continuous_cardio and ex.coach_selectable and 'CARDIO'=any(ex.usable_for)
      and public.exercise_equipment_compatible(ex.id,p_inventory)
  ) into v_continuous_available;$new$);
  def:=pg_temp.v23_replace(def,$old$  select
    c.exercise_id,
    c.exercise_name,
    c.candidate_score,
    e.tracking_modes,
    eq.name as equipment_name
  into v_machine
  from public.c2_candidate_pool(
    p_user_id,'Conditioning',p_total_duration_minutes,p_readiness,null,p_progression_intent,
    p_zone_terms,p_inventory,'WOD',p_max_complexity,p_max_difficulty,50
  ) c$old$,
    $new$  select
    c.exercise_id,
    c.exercise_name,
    c.candidate_score,
    e.tracking_modes,
    e.continuous_cardio,
    eq.name as equipment_name
  into v_machine
  from (
    select 'WOD'::text as role
    union all
    select 'CARDIO' where v_continuous_available
  ) catalogue_roles
  cross join lateral public.c2_candidate_pool(
    p_user_id,'Conditioning',p_total_duration_minutes,p_readiness,null,p_progression_intent,
    p_zone_terms,p_inventory,catalogue_roles.role,p_max_complexity,p_max_difficulty,50
  ) c$new$);
  def:=pg_temp.v23_replace(def,
    $old$    and public.exercise_environment_eligible_v1(e.id,'GYM')
  order by c.candidate_score desc,c.exercise_id$old$,
    $new$    and public.exercise_environment_eligible_v1(e.id,'GYM')
    and (catalogue_roles.role<>'CARDIO' or e.continuous_cardio)
  -- Compare the shared C2 score across cardio roles. Bonuses belonging to
  -- WOD readability and role preference do not describe cardio suitability.
  order by c.candidate_score - case when v_continuous_available then
    coalesce(public.jsonb_num(c.score_components,'wod_role_bias'),0)
    + coalesce(public.jsonb_num(c.score_components,'readability_bias'),0)
    else 0 end desc,c.exercise_id$new$);
  def:=pg_temp.v23_replace(def,$old$  if not found then return null; end if;$old$,
    $new$  if not found then return null; end if;

  if not v_machine.continuous_cardio then$new$);
  def:=pg_temp.v23_replace(def,$old$           s.generated_at desc
  limit 1;

  if lower(coalesce(p_readiness,'normal'))='low' then$old$,
    $new$           s.generated_at desc
  limit 1;
  end if;

  if v_machine.continuous_cardio then
    select null::text as exercise_id,null::text as exercise_name,null::numeric as candidate_score into v_support;
    v_family:='CONTINUOUS';
    v_reason_codes:=jsonb_build_array('EXPLICIT_CONTINUOUS_CARDIO_CONTRACT');
  elsif lower(coalesce(p_readiness,'normal'))='low' then$new$);
  execute pg_temp.v23_replace(def,$old$  v_machine_pres:=public.c2_solver_prescription(
    p_user_id,v_machine.exercise_id,'{}'::jsonb,'WOD',p_progression_intent,p_inventory
  );$old$,
    $new$  v_machine_pres:=public.c2_solver_prescription(
    p_user_id,v_machine.exercise_id,
    case when v_machine.continuous_cardio then jsonb_build_object('target_duration_seconds',v_total_seconds)
      else '{}'::jsonb end,
    case when v_machine.continuous_cardio then 'CARDIO_CONTINUOUS' else 'WOD' end,p_progression_intent,p_inventory
  );$new$);
end $v23_cardio$;
