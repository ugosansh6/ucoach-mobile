-- Quantities belong to the existing environment preset. HOME still uses the
-- personal inventory and its confirmed load and resistance contracts.
alter table public.user_environment_equipment_presets
  add column quantity smallint not null default 1 check (quantity between 1 and 20);

create function public.resolve_user_equipment_inventory(
  p_user_id uuid,p_selected_names text[],p_policy_key text,p_environment_code text
) returns jsonb language plpgsql stable set search_path = '' as $$
declare environment text:=public.normalize_session_environment_v1(p_environment_code);
begin
  if auth.uid() is not null and auth.uid()<>p_user_id then
    raise exception 'Cannot resolve another user equipment inventory' using errcode='42501';
  end if;
  if environment in ('HOME','UNKNOWN') then
    return public.resolve_user_equipment_inventory(p_user_id,p_selected_names,p_policy_key);
  end if;

  return (select coalesce(jsonb_agg(jsonb_build_object('equipment_id',equipment.id,
    'quantity',coalesce(preset.quantity,1),'inventory_mode','load_unknown','load_confidence','unknown',
    'source',case when preset.quantity is null then 'explicit_equipment_selection' else 'environment_equipment_preset' end
  ) order by equipment.id),'[]'::jsonb)
  from (select distinct e.id from public.equipment e
    join unnest(coalesce(p_selected_names,'{}'::text[])) selected(name)
      on lower(btrim(selected.name)) in (lower(e.id),lower(btrim(e.name)))) equipment
  left join public.user_environment_equipment_presets preset on preset.equipment_id=equipment.id
    and preset.user_id=p_user_id and preset.environment_code=environment);
end $$;

create function public.replace_user_environment_equipment_preset_v23(p_environment_code text,p_items jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare owner_id uuid:=auth.uid(); environment text:=public.normalize_session_environment_v1(p_environment_code);
begin
  if owner_id is null then raise exception 'Authentication required' using errcode='42501'; end if;
  if environment not in ('GYM','BOX','OUTDOOR') or not exists (
    select 1 from public.session_environment_catalog where environment_code=environment and active
  ) then raise exception 'Unsupported environment'; end if;
  if jsonb_typeof(p_items) is distinct from 'array' then raise exception 'Invalid equipment list'; end if;
  if exists (
    select 1 from jsonb_to_recordset(p_items) item(equipment_id text,quantity integer)
    left join public.equipment e on e.id=item.equipment_id
    -- Historical declarations remain editable after catalogue withdrawal.
    left join public.user_environment_equipment_presets previous on previous.equipment_id=e.id
      and previous.user_id=owner_id and previous.environment_code=environment
    where e.id is null or e.id='E00' or item.quantity is null or item.quantity not between 1 and 20
      or (e.catalogue_v23_managed and previous.equipment_id is null
        and not exists(select 1 from public.equipment_catalog_v23 visible where visible.id=e.id))
  ) or jsonb_array_length(p_items)<>(select count(distinct value->>'equipment_id') from jsonb_array_elements(p_items)) then
    raise exception 'Invalid equipment declaration';
  end if;

  insert into public.user_environment_equipment_preset_state
    (user_id,environment_code,initialized_at,initialization_source,updated_at)
  values (owner_id,environment,now(),'manual',now())
  on conflict (user_id,environment_code) do update set initialization_source='manual',updated_at=now();

  insert into public.user_environment_equipment_presets
    (user_id,environment_code,equipment_id,quantity,created_at,updated_at)
  select owner_id,environment,item.equipment_id,item.quantity,now(),now()
  from jsonb_to_recordset(p_items) item(equipment_id text,quantity smallint)
  on conflict (user_id,environment_code,equipment_id) do update set quantity=excluded.quantity,updated_at=now()
  where public.user_environment_equipment_presets.quantity is distinct from excluded.quantity;

  -- Same deliberate removal as the legacy preset editor, scoped to this owner
  -- and environment. Equipment catalogue, session and performance rows are independent.
  delete from public.user_environment_equipment_presets saved
  where saved.user_id=owner_id and saved.environment_code=environment
    and not exists (select 1 from jsonb_array_elements(p_items) item where item->>'equipment_id'=saved.equipment_id);

  return (select coalesce(jsonb_agg(jsonb_build_object('equipment_id',equipment_id,'quantity',quantity)
    order by equipment_id),'[]'::jsonb) from public.user_environment_equipment_presets
    where user_id=owner_id and environment_code=environment);
end $$;

revoke all on function public.resolve_user_equipment_inventory(uuid,text[],text,text),
  public.replace_user_environment_equipment_preset_v23(text,jsonb) from public,anon;
grant execute on function public.resolve_user_equipment_inventory(uuid,text[],text,text),
  public.replace_user_environment_equipment_preset_v23(text,jsonb) to authenticated,service_role;

create function catalogue_v23.declared_environment(p_exercise_id text,p_managed boolean,p_environment text)
returns boolean language sql stable set search_path = '' as $$
  select not p_managed or public.normalize_session_environment_v1(p_environment)='UNKNOWN' or exists (
    select 1 from public.exercise_environment_compatibility compat
    where compat.exercise_id=p_exercise_id
      and compat.environment_code=public.normalize_session_environment_v1(p_environment)
      and compat.compatibility in ('SUPPORTED','CONDITIONAL')
  );
$$;
revoke all on function catalogue_v23.declared_environment(text,boolean,text) from public,anon;
grant execute on function catalogue_v23.declared_environment(text,boolean,text) to authenticated,service_role;

do $catalogue_pickers$
declare def text; picker record;
begin
  for picker in select * from (values
    ('public.get_user_session_builder_exercises_v2(uuid,text,text,integer,integer,text,text,text,boolean)','d01dd71607b88cc8baee4326eca2dd34'),
    ('public.get_user_session_builder_exercises_v3(uuid,text,text,integer,integer,text,text,text,boolean,text[])','7b1c59c592149a41c9a9eae80bb5ee1a')
  ) checked(signature,hash) loop
    def:=pg_temp.v23_definition(picker.signature,picker.hash);
    def:=pg_temp.v23_replace(def,
      'public.resolve_user_equipment_inventory(v_d.user_id,v_d.available_equipment,''c4-final-default'')',
      'public.resolve_user_equipment_inventory(v_d.user_id,v_d.available_equipment,''c4-final-default'',v_d.environment_code)');
    execute pg_temp.v23_replace(def,'    from public.exercises e','    from public.exercise_manual_v23 e');
  end loop;

  def:=pg_temp.v23_definition('public.week_composer_exercise_compatibility_v1(text[],text[],text)','78513ef52c547eec86fa2c946e171b65');
  def:=pg_temp.v23_replace(def,
    'public.resolve_user_equipment_inventory(auth.uid(),coalesce(p_equipment_ids,''{}''::text[]),''c4-final-default'')',
    'public.resolve_user_equipment_inventory(auth.uid(),coalesce(p_equipment_ids,''{}''::text[]),''c4-final-default'',p_environment_code)');
  execute pg_temp.v23_replace(def,'public.exercise_environment_eligible_v1(e.id,p_environment_code)',
    '(public.exercise_environment_eligible_v1(e.id,p_environment_code) and catalogue_v23.declared_environment(e.id,e.catalogue_v23_managed,p_environment_code))');

  def:=pg_temp.v23_definition('public.user_session_builder_candidate_context_v1(uuid,text,text,text,text,text[],jsonb,text,integer,text)','d0dae162940ea30e937886004965a27f');
  execute pg_temp.v23_replace(def,'  v_advisory:=coalesce',
    $enabled$  if not catalogue_v23.declared_environment(v_e.id,v_e.catalogue_v23_managed,p_environment_code) then
    v_hard:=false;
    v_extra:=v_extra||jsonb_build_array('ENVIRONMENT_UNSUPPORTED');
  end if;
  v_advisory:=coalesce$enabled$);

  def:=pg_temp.v23_definition('public.week_composer_strength_authority_v2(uuid,jsonb,integer,integer,text,text[],text,text,text,text)','775d2d895bf836c8e3af8fe03de0576a');
  execute pg_temp.v23_replace(def,
    'public.resolve_user_equipment_inventory(p_user_id,coalesce(p_equipment_names,''{}''::text[]),''c4-final-default'')',
    'public.resolve_user_equipment_inventory(p_user_id,coalesce(p_equipment_names,''{}''::text[]),''c4-final-default'',p_environment_code)');

  -- The preparation producers also search outside C2's hard gate.
  def:=pg_temp.v23_definition('public.c4_warmup_candidate_for_target_v1(uuid,text,text,text[],text[],text[],jsonb,integer)','3b7095f51b36237beb1c4050e0ffb38c');
  execute pg_temp.v23_replace(def,'    from public.exercises e',
    $gate$    from public.exercise_coach_v23 e$gate$);

  def:=pg_temp.v23_definition('public.gym_build_unlock_block_v1(uuid,jsonb,integer,text[],jsonb,integer)','a2794813342da0e4fba64d7131cb17dc');
  execute pg_temp.v23_replace(def,'      FROM public.exercises e',
    '      FROM public.exercise_coach_v23 e');

  def:=pg_temp.v23_definition('public.c4_apply_preparation_quality_v2(uuid,jsonb,text[],jsonb,text,integer,text)','284e4f9122532afa2d70cae464134c43');
  execute replace(def,'from public.exercises e','from public.exercise_coach_v23 e');

  def:=pg_temp.v23_definition('public.c4_apply_preparation_quality_v3_pre_exercise_coherence_v1(uuid,jsonb,text[],jsonb,text,integer,text)','9dd5843a7f934690593f135c22560671');
  execute replace(def,'from public.exercises e','from public.exercise_coach_v23 e');
end $catalogue_pickers$;
