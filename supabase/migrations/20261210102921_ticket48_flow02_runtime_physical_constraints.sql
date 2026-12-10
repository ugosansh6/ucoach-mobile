-- CAT48-FLOW-02. Consume the session's explicit constraints in the swap and format authorities.
-- An absent declaration keeps the existing behavior.
create or replace function ugerod_private.exercise_ids_requiring_unavailable_environment_v1(runtime_environment jsonb)
returns text[]
language sql stable
set search_path = ''
as $exclusions$
  select array(
    select distinct r.exercise_id
    from public.exercise_environment_requirements r
    join jsonb_array_elements_text(case
      when jsonb_typeof(runtime_environment->'unavailable_requirements') = 'array'
        then runtime_environment->'unavailable_requirements'
      else '[]'::jsonb end) unavailable(key) on unavailable.key = r.requirement_key
    order by r.exercise_id
  );
$exclusions$;
revoke all on function ugerod_private.exercise_ids_requiring_unavailable_environment_v1(jsonb) from public, anon;
grant execute on function ugerod_private.exercise_ids_requiring_unavailable_environment_v1(jsonb) to authenticated, service_role;

do $flow02$
declare
  target record;
  function_id oid;
  definition text;
  revised_definition text;
  metadata jsonb;
  patch_index integer;
begin
  for target in select * from (values
    (
      'public.c4_non_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)', 'b380345bc7519d1cbc75a1bcaa8863b6',
      array[$sql$declare
$sql$,
      $sql$  v_names:=coalesce(ws.available_equipment,'{}'::text[]);$sql$,
      $sql$    and (p_target_exercise_id is not null or not (e.id=any(coalesce(p_excluded_exercise_ids,'{}'::text[]))))$sql$],
      array[$sql$declare
  v_environment_exclusions text[];
$sql$,
      $sql$  v_environment_exclusions := ugerod_private.exercise_ids_requiring_unavailable_environment_v1(ws.planning_context_json->'runtime_environment');
  if p_target_exercise_id = any(v_environment_exclusions) then
    return jsonb_build_object('status','NO_SAFE_SWAP','reason','ENVIRONMENT_REQUIREMENT_UNAVAILABLE',
      'session_exercise_id',p_session_exercise_id,'mutated',false);
  end if;

  v_names:=coalesce(ws.available_equipment,'{}'::text[]);$sql$,
      $sql$    and (p_target_exercise_id is not null or not (e.id=any(coalesce(p_excluded_exercise_ids,'{}'::text[]))))
    and not (e.id=any(v_environment_exclusions))
    and (not e.catalogue_v23_managed or ((e.coach_selectable or v_direction='undo') and public.exercise_environment_eligible_v1(e.id,ws.planned_environment_code)))$sql$]
    ),
    (
      'public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)', '00a0be0a2ec05dc7353acaef2f35d740',
      array[$sql$declare
$sql$,
      $sql$  v_names:=coalesce(ws.available_equipment,'{}'::text[]);$sql$,
      $sql$      and (p_target_exercise_id is not null or not (cp.exercise_id=any(coalesce(p_excluded_exercise_ids,'{}'::text[]))))$sql$],
      array[$sql$declare
  v_environment_exclusions text[];
$sql$,
      $sql$  v_environment_exclusions := ugerod_private.exercise_ids_requiring_unavailable_environment_v1(ws.planning_context_json->'runtime_environment');
  if p_target_exercise_id = any(v_environment_exclusions) then
    return jsonb_build_object('status','NO_SAFE_SWAP','reason','ENVIRONMENT_REQUIREMENT_UNAVAILABLE',
      'session_exercise_id',p_session_exercise_id,'mutated',false);
  end if;

  v_names:=coalesce(ws.available_equipment,'{}'::text[]);$sql$,
      $sql$      and (p_target_exercise_id is not null or not (cp.exercise_id=any(coalesce(p_excluded_exercise_ids,'{}'::text[]))))
      and not (cp.exercise_id=any(v_environment_exclusions))
      and (not ne.catalogue_v23_managed or ((ne.coach_selectable or v_direction='undo') and public.exercise_environment_eligible_v1(cp.exercise_id,ws.planned_environment_code)))$sql$]
    ),
    (
      'public.gym_strength_swap_candidate_v1(uuid,uuid,text,text[],text)', '56d8732393a042e7d3be340d2576526a',
      array[$sql$declare
$sql$,
      $sql$  v_inventory := public.resolve_user_equipment_inventory($sql$,
      $sql$    and (p_target_exercise_id is not null or not (e.id = any(coalesce(p_excluded_exercise_ids,'{}'::text[]))))$sql$],
      array[$sql$declare
  v_environment_exclusions text[];
$sql$,
      $sql$  v_environment_exclusions := ugerod_private.exercise_ids_requiring_unavailable_environment_v1(ws.planning_context_json->'runtime_environment');
  if p_target_exercise_id = any(v_environment_exclusions) then
    return jsonb_build_object('status','NO_SAFE_SWAP','reason','ENVIRONMENT_REQUIREMENT_UNAVAILABLE',
      'session_exercise_id',p_session_exercise_id,'mutated',false);
  end if;

  v_inventory := public.resolve_user_equipment_inventory($sql$,
      $sql$    and (p_target_exercise_id is not null or not (e.id = any(coalesce(p_excluded_exercise_ids,'{}'::text[]))))
    and not (e.id=any(v_environment_exclusions))
    and (not e.catalogue_v23_managed or ((e.coach_selectable or v_direction='undo') and public.exercise_environment_eligible_v1(e.id,ws.planned_environment_code)))$sql$]
    ),
    (
      'ugerod_private.next_workout_swap_alternative_v1(uuid,text,text,text[])', '2d6bd24a0f4335e5d0b8e24775d4e4fa',
      array[$sql$ARRAY(SELECT e.exercise_id FROM public.exercise_environment_requirements e WHERE e.requirement_key IN
 (SELECT jsonb_array_elements_text(CASE WHEN jsonb_typeof(v_station.planning_context_json#>'{runtime_environment,unavailable_requirements}')='array'
 THEN v_station.planning_context_json#>'{runtime_environment,unavailable_requirements}' ELSE '[]'::jsonb END)))$sql$],
      array[$sql$ugerod_private.exercise_ids_requiring_unavailable_environment_v1(v_station.planning_context_json->'runtime_environment')$sql$]
    ),
    (
      'public.d_adapt_started_session_safety_v1(uuid,uuid,text[],text[],uuid[])', '559f2fd7c1b0f22b74b2f4b8064f9d27',
      array[$sql$  v_inventory jsonb;$sql$,
      $sql$  v_inventory:=public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default',ws.planned_environment_code);$sql$,
      $sql$       and public.exercise_equipment_compatible(item.exercise_id,v_inventory)$sql$,
      $sql$        and public.exercise_equipment_compatible(e.id,v_inventory)$sql$],
      array[$sql$  v_inventory jsonb;
  v_environment_exclusions text[];$sql$,
      $sql$  v_inventory:=public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default',ws.planned_environment_code);
  v_environment_exclusions := ugerod_private.exercise_ids_requiring_unavailable_environment_v1(ws.planning_context_json->'runtime_environment');$sql$,
      $sql$       and public.exercise_equipment_compatible(item.exercise_id,v_inventory)
       and public.exercise_environment_eligible_v1(item.exercise_id,ws.planned_environment_code)
       and not (item.exercise_id=any(v_environment_exclusions))$sql$,
      $sql$        and public.exercise_equipment_compatible(e.id,v_inventory)
        and public.exercise_environment_eligible_v1(e.id,ws.planned_environment_code)
        and not (e.id=any(v_environment_exclusions))
        and (not e.catalogue_v23_managed or e.coach_selectable)$sql$]
    ),
    (
      'public.c4_wod_structural_fallback_v1(uuid,uuid,text,boolean)', '4466b3658e29b542ea9ca22b6cce9a9f',
      array[$sql$  v_reduced:=jsonb_set(v_base,'{exercises}',v_reduced_exercises,true);$sql$],
      array[$sql$  if exists (
    select 1 from jsonb_array_elements(v_reduced_exercises) movement
    where movement->>'exercise_id'=any(ugerod_private.exercise_ids_requiring_unavailable_environment_v1(ws.planning_context_json->'runtime_environment'))
       or not public.exercise_environment_eligible_v1(movement->>'exercise_id',ws.planned_environment_code)
  ) then
    return jsonb_build_object('status','NO_STRUCTURAL_FALLBACK','reason','ENVIRONMENT_REQUIREMENT_UNAVAILABLE',
      'session_id',target.session_id,'session_exercise_id',p_session_exercise_id,'mutated',false);
  end if;

  v_reduced:=jsonb_set(v_base,'{exercises}',v_reduced_exercises,true);$sql$]
    ),
    (
      'public.c4_evaluate_session_format_pre_reveal_guard(uuid,uuid,text,text)', '80bf0d71f90ae597124c2cfba6763519',
      array[$sql$  v_gate:=public.c4_candidate_quality_gate_v2(v_final,coalesce(ws.readiness,'normal'),coalesce(ws.focus,'General Fitness'),ws.target_region,coalesce(ws.injured_zones,'{}'::text[]),v_inventory,v_max_complexity,'c4-final-default');$sql$],
      array[$sql$  if exists (
    select 1 from jsonb_array_elements(coalesce(v_final->'exercises','[]'::jsonb)) movement
    where movement->>'exercise_id'=any(ugerod_private.exercise_ids_requiring_unavailable_environment_v1(ws.planning_context_json->'runtime_environment'))
       or not public.exercise_environment_eligible_v1(movement->>'exercise_id',ws.planned_environment_code)
  ) then
    return jsonb_build_object('compatible',false,'classification','NOT_RECOMMENDED','reason_codes',jsonb_build_array('ENVIRONMENT_REQUIREMENT_UNAVAILABLE'));
  end if;
  v_gate:=public.c4_candidate_quality_gate_v2(v_final,coalesce(ws.readiness,'normal'),coalesce(ws.focus,'General Fitness'),ws.target_region,coalesce(ws.injured_zones,'{}'::text[]),v_inventory,v_max_complexity,'c4-final-default');$sql$]
    ),
    (
      'public.c4_recompile_session_format_core_pre_reveal_guard(uuid,uuid,text,text,jsonb)', '5a7ff00b781fa100865c6a9bc133932d',
      array[$sql$  v_gate:=public.c4_candidate_quality_gate_v2(v_final,coalesce(ws.readiness,'normal'),coalesce(ws.focus,'General Fitness'),ws.target_region,coalesce(ws.injured_zones,'{}'::text[]),v_inventory,v_max_complexity,'c4-final-default');$sql$],
      array[$sql$  if exists (
    select 1 from jsonb_array_elements(coalesce(v_final->'exercises','[]'::jsonb)) movement
    where movement->>'exercise_id'=any(ugerod_private.exercise_ids_requiring_unavailable_environment_v1(ws.planning_context_json->'runtime_environment'))
       or not public.exercise_environment_eligible_v1(movement->>'exercise_id',ws.planned_environment_code)
  ) then
    return jsonb_build_object('status','NOT_RECOMMENDED','classification','NOT_RECOMMENDED','reason','ENVIRONMENT_REQUIREMENT_UNAVAILABLE','mutated',false);
  end if;
  v_gate:=public.c4_candidate_quality_gate_v2(v_final,coalesce(ws.readiness,'normal'),coalesce(ws.focus,'General Fitness'),ws.target_region,coalesce(ws.injured_zones,'{}'::text[]),v_inventory,v_max_complexity,'c4-final-default');$sql$]
    )
  ) as patches(signature, expected_hash, before_fragments, after_fragments)
  loop
    function_id := to_regprocedure(target.signature);
    select pg_get_functiondef(p.oid), to_jsonb(p) - 'prosrc'
    into definition, metadata from pg_proc p where p.oid = function_id;

    revised_definition := definition;
    if md5(definition) is distinct from target.expected_hash then
      for patch_index in reverse cardinality(target.after_fragments)..1 loop
        revised_definition := replace(revised_definition,
          target.after_fragments[patch_index], target.before_fragments[patch_index]);
      end loop;
      if md5(revised_definition) = target.expected_hash then
        continue;
      end if;
      raise exception 'FLOW02 physical baseline drift %', target.signature;
    end if;

    for patch_index in 1..cardinality(target.before_fragments) loop
      if cardinality(string_to_array(revised_definition, target.before_fragments[patch_index])) <> 2 then
        raise exception 'FLOW02 physical anchor drift %', target.signature;
      end if;
      revised_definition := replace(revised_definition,
        target.before_fragments[patch_index], target.after_fragments[patch_index]);
    end loop;

    execute revised_definition;
    if (select to_jsonb(p) - 'prosrc' from pg_proc p where p.oid = function_id) is distinct from metadata
      or pg_get_functiondef(function_id) is distinct from revised_definition then
      raise exception 'FLOW02 physical unexpected function or permission change %', target.signature;
    end if;
  end loop;
end;
$flow02$;
