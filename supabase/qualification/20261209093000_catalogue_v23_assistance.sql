-- Machine counterweights use completed, comparable series from the existing
-- W1 observation adapter and W4 comparison. Raw logs and load scores are retained.
create function catalogue_v23.assistance_observation(p_log_id bigint)
returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('assistance_kg',dose.assistance_kg,'sets',dose.set_count,
      'reps_per_set',dose.reps_per_set,'block_key',wse.block_key)
  from public.exercise_logs el
  join public.workout_session_exercises wse on wse.id=el.session_exercise_id
  join public.workout_sessions ws on ws.id=el.session_id and ws.user_id=el.user_id
  join public.exercises ex on ex.id=el.exercise_id and 'assistance'=any(ex.tracking_modes)
  join public.performance_observation_contract poc on poc.exercise_log_id=el.id
  cross join lateral (select case wse.block_key when 'skill' then el.actual_json->'skill_sets'
      when 'strength' then el.actual_json->'gym_sets' end as series) source
  cross join lateral (
    select count(*) as set_count,min(public.jsonb_num(s,'reps')) as reps_per_set,
      min(public.jsonb_num(s,'assistance_kg')) as assistance_kg
    from jsonb_array_elements(case when jsonb_typeof(source.series)='array' then source.series else '[]'::jsonb end) s
    having count(*)=public.jsonb_num(wse.prescription_json,'sets')
      and count(distinct s->>'set_index')=count(*) and count(*)>0
      and min(public.jsonb_num(s,'reps'))=max(public.jsonb_num(s,'reps'))
      and min(public.jsonb_num(s,'assistance_kg'))=max(public.jsonb_num(s,'assistance_kg'))
      and bool_and(coalesce(s->>'status'='completed' and s->>'side' is null and s->>'load_kg' is null
        and s->>'rest_shortened_before_set' is distinct from 'true'
        and jsonb_typeof(s->'set_index')='number' and public.jsonb_num(s,'set_index') between 1 and public.jsonb_num(wse.prescription_json,'sets')
        and trunc(public.jsonb_num(s,'set_index'))=public.jsonb_num(s,'set_index')
        and jsonb_typeof(s->'reps')='number' and public.jsonb_num(s,'reps')>0
        and trunc(public.jsonb_num(s,'reps'))=public.jsonb_num(s,'reps')
        and jsonb_typeof(s->'assistance_kg')='number' and public.jsonb_num(s,'assistance_kg')>=0,false))
  ) dose
  where el.id=p_log_id and (auth.uid() is null or el.user_id=auth.uid())
    and el.source_kind='internal' and el.user_execution_status='completed' and el.weight_kg is null
    and poc.observation_role='CAPABILITY_CANDIDATE'
    and coalesce(ws.actual_environment_code,ws.planned_environment_code)='GYM'
    and el.actual_json->>'protocol_completed'='true';
$$;

create function catalogue_v23.assistance_reference(p_current_id bigint,p_previous_id bigint)
returns jsonb language plpgsql stable set search_path = '' as $$
declare current_dose jsonb; previous_dose jsonb;
begin
  current_dose:=catalogue_v23.assistance_observation(p_current_id);
  if current_dose is null then return null; end if;
  previous_dose:=catalogue_v23.assistance_observation(p_previous_id);
  if previous_dose is null
     or (current_dose-'assistance_kg') is distinct from (previous_dose-'assistance_kg')
     or public.w4_performance_comparability_v1(p_current_id,p_previous_id)->>'status' is distinct from 'STRICTLY_COMPARABLE'
  then return jsonb_build_object('current',current_dose); end if;
  return jsonb_build_object('current',current_dose,'previous',previous_dose,
    'trend',case
      when (current_dose->>'assistance_kg')::numeric < (previous_dose->>'assistance_kg')::numeric then 'LESS_ASSISTANCE'
      when current_dose->'assistance_kg'=previous_dose->'assistance_kg' then 'SAME_ASSISTANCE'
      else 'MORE_ASSISTANCE' end,
    'comparison_contract','w4_performance_comparability_v1');
end $$;

create function catalogue_v23.assistance_prescription(p_user_id uuid,p_exercise_id text,p_date date,p_dose jsonb)
returns jsonb language plpgsql stable set search_path = '' as $$
declare ids bigint[]; reference jsonb; observed_reps numeric;
begin
  -- A C2 read touches only the last two completed sessions of the assisted exercise.
  -- Incomplete or incomparable evidence cannot set a target on the next session.
  if p_user_id is null or (auth.uid() is not null and auth.uid()<>p_user_id) then return '{}'::jsonb; end if;
  select array_agg(id order by created_at desc,id desc) into ids from (
    select id,created_at from public.exercise_logs
    where user_id=p_user_id and exercise_id=p_exercise_id and user_execution_status='completed'
      and created_at<(p_date+1)::timestamptz
    order by created_at desc,id desc limit 2
  ) recent;
  if cardinality(ids) is distinct from 2 then return '{}'::jsonb; end if;
  reference:=catalogue_v23.assistance_reference(ids[1],ids[2]);
  observed_reps:=(reference#>>'{current,reps_per_set}')::numeric;
  if reference->>'trend' in ('LESS_ASSISTANCE','SAME_ASSISTANCE','MORE_ASSISTANCE')
    and observed_reps between public.jsonb_num(p_dose,'reps_min') and public.jsonb_num(p_dose,'reps_max')
  then return jsonb_build_object('assistance_kg',reference#>'{current,assistance_kg}',
      'assistance_reference',reference,'assistance_source','last_comparable_machine_performance'); end if;
  return '{}'::jsonb;
end $$;

revoke all on function catalogue_v23.assistance_observation(bigint),
  catalogue_v23.assistance_reference(bigint,bigint),catalogue_v23.assistance_prescription(uuid,text,date,jsonb) from public,anon;
grant execute on function catalogue_v23.assistance_observation(bigint),
  catalogue_v23.assistance_reference(bigint,bigint),catalogue_v23.assistance_prescription(uuid,text,date,jsonb) to authenticated,service_role;

do $assistance_contract$
declare def text;
begin
  def:=pg_temp.v23_definition('public.gym_normalize_set_actuals_v1(jsonb)','adbfcc73796a267bf913325ddce366ff');
  execute pg_temp.v23_replace(def,
    $old$    'rpe',case when nullif(s->>'rpe','') is not null$old$,
    $new$    'assistance_kg',case when jsonb_typeof(s->'assistance_kg')='number'
      and (s->>'assistance_kg')::numeric>=0 then s->'assistance_kg' end,
    'rest_shortened_before_set',case when jsonb_typeof(s->'assistance_kg')='number'
      and s->>'rest_shortened_before_set'='true' then true end,
    'rpe',case when nullif(s->>'rpe','') is not null$new$);

  def:=pg_temp.v23_definition('public.gym_enrich_completion_payload_v1(uuid,jsonb)','12dc3680c7bbbf4e71a32d0640056409');
  def:=pg_temp.v23_replace(def,'  v_rep_set jsonb;','  v_rep_set jsonb; v_assisted boolean;');
  def:=pg_temp.v23_replace(def,'    if v_actual ? ''gym_sets'' then',
    $new$    if v_actual ? 'gym_sets' then
      select 'assistance'=any(e.tracking_modes) into v_assisted from public.exercises e where e.id=v_wse.exercise_id;$new$);
  def:=pg_temp.v23_replace(def,'''measurement_kind'',''sets_reps_load''',
    $new$'measurement_kind',case when v_assisted then 'sets_reps_assistance' else 'sets_reps_load' end$new$);
  execute pg_temp.v23_replace(def,$old$      if v_wse.prescription_json->>'execution_side_mode'='alternating' then$old$,
    $new$      if v_assisted then
        v_item:=v_item-'weight_kg';
        v_actual:=v_actual||jsonb_build_object('capability_observation_unit','confirmed_assisted_sets');
      elsif v_wse.prescription_json->>'execution_side_mode'='alternating' then$new$);

  def:=pg_temp.v23_definition('public.build_capability_observation_inputs(bigint,text)','15f1172613517e9188d93dd7f59491a4');
  def:=pg_temp.v23_replace(def,'  v_actual jsonb;','  v_actual jsonb; v_assistance jsonb;');
  def:=pg_temp.v23_replace(def,$old$  return v_result;
$old$,$new$  if v_actual ?| array['gym_sets','skill_sets'] and exists(
    select 1 from public.exercises ex where ex.id=v_result->>'exercise_id' and 'assistance'=any(ex.tracking_modes)
  ) then
    -- The ordinary reps/load envelope cannot rank two opposite counterweights.
    v_result:=v_result||jsonb_build_object('updates','[]'::jsonb);
    v_assistance:=catalogue_v23.assistance_observation(p_exercise_log_id);
    if v_assistance is not null then
      v_result:=jsonb_set(v_result,'{actual}',coalesce(v_result->'actual','{}'::jsonb)
        || jsonb_build_object('assistance_kg',v_assistance->'assistance_kg','machine_assistance_observation',v_assistance),true);
    end if;
  end if;
  return v_result;
$new$);
  execute def;

  def:=pg_temp.v23_definition('public.progression_session_learning_snapshot_v1(uuid)','c3d7a766261d55c95d1b94d313fc50c4');
  execute pg_temp.v23_replace(def,$old$      )), false) as has_complete_metric$old$,
    $new$      )), false) or adapter.payload#>'{actual,machine_assistance_observation}' is not null as has_complete_metric$new$);

  def:=pg_temp.v23_definition('public.w4_capability_comparison_reference_v1(uuid,text,date,integer)','5d7d5231b3401adce1d43e8cf9962acb');
  def:=pg_temp.v23_replace(def,'  v_related_count integer:=0;','  v_related_count integer:=0; v_assistance jsonb;');
  def:=pg_temp.v23_replace(def,$old$  return jsonb_build_object(
    'version','w4-capability-comparison-reference-v1',
    'status',case$old$,$new$  if exists(select 1 from public.exercises e where e.id=p_exercise_id and 'assistance'=any(e.tracking_modes)) then
    v_assistance:=catalogue_v23.assistance_reference(v_latest_id,(v_strict->>'reference_exercise_log_id')::bigint);
  end if;
  return (case when v_assistance is null then '{}'::jsonb else jsonb_build_object('machine_assistance',v_assistance) end)
    || jsonb_build_object(
    'version','w4-capability-comparison-reference-v1',
    'status',case$new$);
  execute def;

  def:=pg_temp.v23_definition('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)','55b538cbabc6eeaded2f1dff8395235a');
  def:=pg_temp.v23_replace(def,$old$  return r;
$old$,$new$  if coalesce(r->'tracking_modes','[]'::jsonb) ? 'assistance' then
    r:=(r-array['load_kg','load_scope','load_resolution'])
      || catalogue_v23.assistance_prescription(p_user_id,p_exercise_id,
        coalesce(nullif(current_setting('ugerod.session_anchor_date',true),'')::date,current_date),r);
  end if;
  return r;
$new$);
  execute def;
end $assistance_contract$;
