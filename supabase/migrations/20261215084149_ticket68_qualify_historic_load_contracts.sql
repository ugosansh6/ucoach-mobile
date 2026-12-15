-- #68 · Install only the historic contracts whose exercise and equipment
-- identify one kind of load. The other proposals remain in the review matrix.
do $catalogue$
declare
  contract record;
begin
  for contract in select * from (values
    ('EX509','E25','single_implement',1,false,'implement_mass'),
    ('EX510','E25','single_implement',1,false,'implement_mass'),
    ('EX516','E29','single_implement',1,false,'implement_mass'),
    ('EX522','E30','single_implement',1,false,'implement_mass'),
    ('EX531','E14','total_external',1,false,'bar_total_mass'),
    ('EX532','E14','total_external',1,false,'bar_total_mass'),
    ('EX533','E14','total_external',1,false,'bar_total_mass'),
    ('EX534','E14','total_external',1,false,'bar_total_mass'),
    ('EX535','E14','total_external',1,false,'bar_total_mass'),
    ('EX536','E14','total_external',1,false,'bar_total_mass'),
    ('EX537','E14','total_external',1,false,'bar_total_mass'),
    ('EX538','E09','single_implement',1,false,'implement_mass'),
    ('EX540','E04','single_implement',1,false,'implement_mass'),
    ('EX541','E03','per_implement',2,true,'implement_mass'),
    ('EX559','E04','single_implement',1,false,'implement_mass'),
    ('EX560','E04','single_implement',1,false,'implement_mass'),
    ('EX561','E04','single_implement',1,false,'implement_mass'),
    ('EX562','E04','single_implement',1,false,'implement_mass'),
    ('EX563','E04','single_implement',1,false,'implement_mass'),
    ('EX576','E04','per_implement',2,true,'implement_mass'),
    ('EX577','E25','single_implement',1,false,'implement_mass'),
    ('GYM001','E14','total_external',1,false,'bar_total_mass'),
    ('GYM002','E03','per_implement',2,true,'implement_mass'),
    ('GYM009','E14','total_external',1,false,'bar_total_mass'),
    ('GYM019','E03','per_implement',2,true,'implement_mass'),
    ('GYM021','E03','per_implement',2,true,'implement_mass')
  ) as definitions(exercise_id,equipment_id,load_scope,quantity,needs_equal_loads,basis)
  loop
    if not exists (
      select from public.exercises e where e.id=contract.exercise_id
        and e.coach_selectable and not e.catalogue_v23_managed and 'load'=any(e.tracking_modes)
    ) or not exists (
      select from public.exercise_equipment_requirements_v2 r
      where r.exercise_id=contract.exercise_id and r.equipment_id=contract.equipment_id
        and not r.is_optional and r.min_quantity=contract.quantity
    ) or exists (
      select from public.exercise_equipment_requirements_v2 required
      where required.exercise_id=contract.exercise_id and not required.is_optional
        and not exists (
          select from public.exercise_equipment_requirements_v2 available
          where available.exercise_id=required.exercise_id and available.option_group=required.option_group
            and available.equipment_id=contract.equipment_id and not available.is_optional
            and available.min_quantity=contract.quantity
        )
    ) then
      raise exception '#68 historic exercise/equipment contract drift for %',contract.exercise_id;
    end if;

    insert into public.exercise_load_semantics(
      exercise_id,equipment_id,load_scope,expected_implement_count,symmetric_load,notes,load_basis
    ) values (
      contract.exercise_id,contract.equipment_id,contract.load_scope,contract.quantity,contract.needs_equal_loads,
      'Ticket #68: explicit load basis; historic unscoped observations remain historic.',contract.basis
    ) on conflict (exercise_id) do nothing;

    if not exists (
      select from public.exercise_load_semantics s
      where s.exercise_id=contract.exercise_id and s.equipment_id=contract.equipment_id
        and s.load_scope=contract.load_scope and s.expected_implement_count=contract.quantity
        and s.symmetric_load=contract.needs_equal_loads and s.load_basis=contract.basis
    ) then
      raise exception '#68 existing load semantics differ for %',contract.exercise_id;
    end if;
  end loop;
end;
$catalogue$;

-- Reuse the current two-exposure learner. Only a scoped observation of a
-- newly typed exercise can seed or confirm its scoped numeric reference.
-- Leave historical logs, before-state evidence and all untyped contracts intact.
do $qualification$
declare
  definition text:=pg_get_functiondef('public.apply_capability_observation(uuid,character varying,bigint,text,jsonb,jsonb,numeric,boolean,boolean,text,jsonb,text,timestamp with time zone)'::regprocedure);
  declaration text:='  v_event_id bigint;';
  original text:=$original$  v_result:=public.propose_capability_state_update(
    v_state,p_family,p_expected,p_actual,p_quality,p_capability_eligible,p_pain_affected,
    p_comparison,p_policy_key,p_observed_at
  );
  v_after:=v_result->'after_state';$original$;
  scoped text:=$scoped$  -- Ticket #68: use one repeatable learner with explicitly comparable loads.
  v_proposal_input:=v_state;
  if p_family in ('load_reps','loaded_distance') then
    select load_basis,load_scope into v_new_basis,v_new_scope
    from public.exercise_load_semantics where exercise_id=p_exercise_id and load_basis is not null;
  end if;

  if v_new_basis is not null then
    v_num_eligible:=coalesce(p_capability_eligible,false)
      and coalesce(p_expected->>'load_scope',v_new_scope)=v_new_scope
      and p_actual->>'load_scope' is not distinct from v_new_scope;
    v_env_key68:=case when p_family='load_reps' then 'load_envelope' else 'distance_envelope' end;
    v_mode68:=coalesce(nullif(p_comparison->>'capability_mode',''),'repeatable');
    v_reference68:=coalesce(v_state#>array[v_env_key68,v_mode68],'{}'::jsonb);

    if v_num_eligible and not coalesce(p_pain_affected,false) and coalesce(p_quality,0)>0
      and (v_reference68->>'numeric_load_scope' is distinct from v_new_scope
        or v_reference68->>'numeric_load_basis' is distinct from v_new_basis) then
      -- Exclude the old unqualified measurements from this proposal only. The
      -- original state is still retained in the capability event and raw logs.
      v_proposal_input:=jsonb_set(v_state,array[v_env_key68],jsonb_set(
        coalesce(v_state->v_env_key68,'{}'::jsonb),array[v_mode68],
        v_reference68-array['frontier','load_confirmation_candidate','numeric_load_confirmed_max_kg',
          'numeric_load_last_confirmed_at','numeric_load_confirmation_rule'],true
      ),true);
    end if;
  end if;

  v_result:=public.propose_capability_state_update(
    v_proposal_input,p_family,p_expected,p_actual,p_quality,v_num_eligible,p_pain_affected,
    p_comparison,p_policy_key,p_observed_at
  );
  v_after:=v_result->'after_state';
  if v_new_basis is not null and v_num_eligible
    and not coalesce(p_pain_affected,false) and coalesce(p_quality,0)>0 then
    v_reference68:=v_after#>array[v_env_key68,v_mode68];
    if v_reference68 ?| array['load_confirmation_candidate','numeric_load_confirmed_max_kg'] then
      v_reference68:=v_reference68||jsonb_build_object(
        'numeric_load_scope',v_new_scope,'numeric_load_basis',v_new_basis
      );
      v_after:=jsonb_set(v_after,array[v_env_key68,v_mode68],v_reference68,true);
      v_result:=jsonb_set(v_result,'{after_state}',v_after,true);
    elsif v_state is distinct from v_proposal_input then
      -- Failed or incomplete scoped observations cannot erase the prior state.
      v_after:=jsonb_set(v_after,array[v_env_key68],v_state->v_env_key68,true);
      v_result:=jsonb_set(v_result,'{after_state}',v_after,true);
    end if;
  end if;$scoped$;
begin
  if position(scoped in definition)>0 then
    return;
  end if;
  if md5(definition)<>'cbdc9c888fd4ec07872f41adcf2fef7f'
    or position(original in definition)=0 or position(declaration in definition)=0 then
    raise exception '#68 unexpected deployed capability learner';
  end if;
  definition:=replace(definition,declaration,declaration||$new$
  v_proposal_input jsonb;
  v_num_eligible boolean:=p_capability_eligible;
  v_new_basis text;
  v_new_scope text;
  v_env_key68 text;
  v_mode68 text;
  v_reference68 jsonb;$new$);
  definition:=replace(definition,original,scoped);
  definition:=replace(definition,'WHEN COALESCE(p_capability_eligible,false) AND NOT',
    'WHEN COALESCE(v_num_eligible,false) AND NOT');
  execute definition;
end;
$qualification$;
