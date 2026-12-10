-- CAT48-FLOW-01 lot B. Existing active callers and the supported Builder suggestion RPC.
-- Check the exact DEV definitions before changing the reviewed runtime branches.
-- Session equipment remains the source of selected names. An empty selection at a
-- known venue never falls back to the full personal inventory.
-- The Salle gateway writes its initial context only when it creates a session.
do $flow01$
declare
  target record;
  function_id oid;
  before_definition text;
  after_definition text;
  original_definition text;
  metadata_before jsonb;
  metadata_after jsonb;
  contextual_guard text;
begin
  for target in select * from (values
    (
      'public.validate_user_session_draft_v1_base(uuid,integer,text)', '15343aa95056cd4f6716bff3fef43a2e',
      $sql$public.resolve_user_equipment_inventory(v_d.user_id,v_d.available_equipment,'c4-final-default')$sql$,
      $sql$public.resolve_user_equipment_inventory(v_d.user_id,v_d.available_equipment,'c4-final-default',v_d.environment_code)$sql$,
      null
    ),
    (
      'public.user_session_builder_auto_preparation_v1(uuid)', 'f340ca7068f40ce996c763a1964f7367',
      $sql$public.resolve_user_equipment_inventory(v_d.user_id,v_d.available_equipment,'c4-final-default')$sql$,
      $sql$public.resolve_user_equipment_inventory(v_d.user_id,v_d.available_equipment,'c4-final-default',v_d.environment_code)$sql$,
      null
    ),
    (
      'public.suggest_user_session_builder_skill_drills_v1(uuid,text,text,integer,integer,integer,text)', '0689bd6f9d20c52555736d38dd0180b3',
      $sql$public.resolve_user_equipment_inventory(v_d.user_id,v_d.available_equipment,'c4-final-default')$sql$,
      $sql$public.resolve_user_equipment_inventory(v_d.user_id,v_d.available_equipment,'c4-final-default',v_d.environment_code)$sql$,
      null
    ),
    (
      'public.generate_environment_session_v3(uuid,text,text,text,text,text,integer,text,text,text,text[],jsonb,text[],text,boolean,boolean,boolean,integer,text,integer,text,boolean,date)', 'ecb475075013b3772e8e3dcfcca816cf',
      $sql$public.resolve_user_equipment_inventory(p_user_id,p_available_equipment,p_policy_key)$sql$,
      $sql$public.resolve_user_equipment_inventory(p_user_id,p_available_equipment,p_policy_key,v_environment)$sql$,
      null
    ),
    (
      'public.generate_environment_session_v4(uuid,text,text,text,text,text,integer,text,text,text,text[],jsonb,text[],text,boolean,boolean,boolean,integer,text,integer,text,boolean,date)', '9c54e7571bb12c60b5901db0864829b6',
      $sql$and coalesce((v_result->>'session_persisted')::boolean,false) then$sql$,
      $sql$and coalesce((v_result->>'session_persisted')::boolean,false)
     and coalesce((v_result->>'new_session_created')::boolean,false) then$sql$,
      null
    ),
    (
      'public.c4_non_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)', '5666d6551ea41ca0cccd0af6ab9eaeb7',
      $sql$public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default')$sql$,
      $sql$public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default',ws.planned_environment_code)$sql$,
      $sql$if cardinality(v_names)=0 then select coalesce(array_agg(e.name order by e.id),'{}'::text[]) into v_names from public.user_equipment_inventory ui join public.equipment e on e.id=ui.equipment_id where ui.user_id=p_user_id and ui.active; end if;$sql$
    ),
    (
      'public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)', 'aa2e783970bfca3f28527146e4afb892',
      $sql$public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default')$sql$,
      $sql$public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default',ws.planned_environment_code)$sql$,
      $sql$if cardinality(v_names)=0 then
    select coalesce(array_agg(e.name order by e.id),'{}'::text[]) into v_names
    from public.user_equipment_inventory ui join public.equipment e on e.id=ui.equipment_id
    where ui.user_id=p_user_id and ui.active;
  end if;$sql$
    ),
    (
      'public.gym_strength_swap_candidate_v1(uuid,uuid,text,text[],text)', '1fbe917e31be25eea2ddfdb6af058620',
      $sql$public.resolve_user_equipment_inventory(
    p_user_id,
    case
      when cardinality(coalesce(ws.available_equipment,'{}'::text[]))=0
        then array['Aucun']::text[]
      else ws.available_equipment
    end,
    'c4-final-default'
  )$sql$,
      $sql$public.resolve_user_equipment_inventory(
    p_user_id,
    case
      when cardinality(coalesce(ws.available_equipment,'{}'::text[]))=0
        then array['Aucun']::text[]
      else ws.available_equipment
    end,
    'c4-final-default',
    ws.planned_environment_code
  )$sql$,
      null
    ),
    (
      'public.c4_wod_structural_fallback_v1(uuid,uuid,text,boolean)', '0b30ba1708c7301c145a8edead08dabc',
      $sql$public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default')$sql$,
      $sql$public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default',ws.planned_environment_code)$sql$,
      null
    ),
    (
      'public.c4_compile_reduced_wod_for_mechanic_v1(uuid,uuid,jsonb,text)', 'b497295f02c840331ddf62ab31fc0217',
      $sql$public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default')$sql$,
      $sql$public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default',ws.planned_environment_code)$sql$,
      null
    ),
    (
      'public.c4_evaluate_session_format_pre_reveal_guard(uuid,uuid,text,text)', '8116eeae23732091ded285be85043da7',
      $sql$public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default')$sql$,
      $sql$public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default',ws.planned_environment_code)$sql$,
      $sql$if cardinality(v_names)=0 then
    select coalesce(array_agg(e.name order by e.id),'{}'::text[]) into v_names
    from public.user_equipment_inventory ui join public.equipment e on e.id=ui.equipment_id
    where ui.user_id=p_user_id and ui.active;
  end if;$sql$
    ),
    (
      'public.c4_recompile_session_format_core_pre_reveal_guard(uuid,uuid,text,text,jsonb)', '33c6bde56b727366483471b7af27d0b3',
      $sql$public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default')$sql$,
      $sql$public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default',ws.planned_environment_code)$sql$,
      $sql$if cardinality(v_names)=0 then
    select coalesce(array_agg(e.name order by e.id),'{}'::text[]) into v_names from public.user_equipment_inventory ui join public.equipment e on e.id=ui.equipment_id where ui.user_id=p_user_id and ui.active;
  end if;$sql$
    ),
    (
      'public.c4_refresh_specific_warmup_session_v1(uuid,uuid)', 'ff8966c2ccb4647d502f06bf0d5ead7c',
      $sql$public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default')$sql$,
      $sql$public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default',ws.planned_environment_code)$sql$,
      null
    ),
    (
      'public.d_adapt_started_session_safety_v1(uuid,uuid,text[],text[],uuid[])', 'df0a352dfbb878a4fb1faa31da4aa0d8',
      $sql$public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default')$sql$,
      $sql$public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default',ws.planned_environment_code)$sql$,
      null
    ),
    (
      'public.c4_preserve_recalculation_continuity_v1(uuid,uuid,uuid)', '5d79fcc615b92ac939f377a3facae88f',
      $sql$public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default')$sql$,
      $sql$public.resolve_user_equipment_inventory(p_user_id,v_names,'c4-final-default',new_ws.planned_environment_code)$sql$,
      null
    ),
    (
      'public.change_gym_session_plan_fast_v1(uuid,uuid)', 'e9055941da3c83ab58801f95084836c4',
      $sql$public.resolve_user_equipment_inventory(
    p_user_id,
    case
      when cardinality(coalesce(v_session.available_equipment,'{}'::text[])) = 0
        then array['Aucun']::text[]
      else v_session.available_equipment
    end,
    'c4-final-default'
  )$sql$,
      $sql$public.resolve_user_equipment_inventory(
    p_user_id,
    case
      when cardinality(coalesce(v_session.available_equipment,'{}'::text[])) = 0
        then array['Aucun']::text[]
      else v_session.available_equipment
    end,
    'c4-final-default',
    v_session.planned_environment_code
  )$sql$,
      null
    ),
    (
      'public.change_outdoor_session_plan_fast_v1(uuid,uuid)', '79c2e893007a832f900ef86dc675d5a2',
      $sql$public.resolve_user_equipment_inventory(
    p_user_id,
    case
      when cardinality(coalesce(v_session.available_equipment,'{}'::text[]))=0
        then array['Aucun']::text[]
      else v_session.available_equipment
    end,
    'c4-final-default'
  )$sql$,
      $sql$public.resolve_user_equipment_inventory(
    p_user_id,
    case
      when cardinality(coalesce(v_session.available_equipment,'{}'::text[]))=0
        then array['Aucun']::text[]
      else v_session.available_equipment
    end,
    'c4-final-default',
    v_session.planned_environment_code
  )$sql$,
      null
    ),
    (
      'public.change_workout_session_plan_v1(uuid,uuid)', 'fd6e5daca8d53baeb30316edc2f82bd6',
      $sql$public.resolve_user_equipment_inventory(
    p_user_id,
    case when cardinality(coalesce(v_session.available_equipment,'{}'::text[]))=0 then array['Aucun']::text[] else v_session.available_equipment end,
    'c4-final-default'
  )$sql$,
      $sql$public.resolve_user_equipment_inventory(
    p_user_id,
    case when cardinality(coalesce(v_session.available_equipment,'{}'::text[]))=0 then array['Aucun']::text[] else v_session.available_equipment end,
    'c4-final-default',
    v_session.planned_environment_code
  )$sql$,
      null
    ),
    (
      'public.change_workout_skill_plan_fast_v1(uuid,uuid,text)', '9eb1ac4c9e1672a84d903fd10d8c3206',
      $sql$public.resolve_user_equipment_inventory(
    p_user_id,
    case when cardinality(coalesce(v_session.available_equipment,'{}'::text[]))=0
      then array['Aucun']::text[] else v_session.available_equipment end,
    'c4-final-default'
  )$sql$,
      $sql$public.resolve_user_equipment_inventory(
    p_user_id,
    case when cardinality(coalesce(v_session.available_equipment,'{}'::text[]))=0
      then array['Aucun']::text[] else v_session.available_equipment end,
    'c4-final-default',
    v_session.planned_environment_code
  )$sql$,
      null
    )
  ) as targets(signature, expected_hash, old_fragment, new_fragment, legacy_guard)
  loop
    function_id := to_regprocedure(target.signature);
    if function_id is null then
      raise exception 'FLOW01 lot B missing %', target.signature;
    end if;

    select pg_get_functiondef(p.oid), to_jsonb(p) - 'prosrc'
    into before_definition, metadata_before
    from pg_proc p where p.oid = function_id;

    contextual_guard := replace(target.legacy_guard,
      'cardinality(v_names)=0',
      'cardinality(v_names)=0 and public.normalize_session_environment_v1(ws.planned_environment_code)=''UNKNOWN''');

    if md5(before_definition) <> target.expected_hash then
      original_definition := replace(before_definition, target.new_fragment, target.old_fragment);
      if contextual_guard is not null then
        original_definition := replace(original_definition, contextual_guard, target.legacy_guard);
      end if;
      if original_definition <> before_definition and md5(original_definition) = target.expected_hash then
        continue;
      end if;
      raise exception 'FLOW01 lot B baseline drift %', target.signature;
    end if;

    if length(before_definition) - length(replace(before_definition, target.old_fragment, ''))
      <> length(target.old_fragment) then
      raise exception 'FLOW01 lot B unexpected function anchor in %', target.signature;
    end if;
    after_definition := replace(before_definition, target.old_fragment, target.new_fragment);
    if target.legacy_guard is not null then
      if length(after_definition) - length(replace(after_definition, target.legacy_guard, ''))
        <> length(target.legacy_guard) then
        raise exception 'FLOW01 lot B unexpected fallback anchor in %', target.signature;
      end if;
      after_definition := replace(after_definition, target.legacy_guard, contextual_guard);
    end if;

    execute after_definition;
    select to_jsonb(p) - 'prosrc' into metadata_after from pg_proc p where p.oid = function_id;
    if metadata_before is distinct from metadata_after or pg_get_functiondef(function_id) <> after_definition then
      raise exception 'FLOW01 lot B unexpected function or permissions change %', target.signature;
    end if;
  end loop;
end;
$flow01$;
