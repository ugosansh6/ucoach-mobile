-- #70. Location feasibility for this Outdoor session, independent of the athlete.
-- Cross-check IDs against the catalogue audit and the dedicated running compiler.
create or replace function public.outdoor_running_exercise_ids_v1()
returns text[]
language sql immutable parallel safe
set search_path = ''
as $$
  select array['EX312', 'EX313', 'EX512']::text[];
$$;

create or replace function ugerod_private.outdoor_context_allows_running_v1(context jsonb)
returns boolean
language sql immutable parallel safe
set search_path = ''
as $$
  select coalesce(
    context->>'running_allowed',
    context#>>'{outdoor_context,running_allowed}',
    context#>>'{composer_draft,outdoor_context,running_allowed}',
    context#>>'{w11,composer_draft,outdoor_context,running_allowed}',
    context#>>'{w11,future_context,running_allowed}',
    case when context#>>'{running_family,reason}' = 'EXPLICIT_RUNNING_UNAVAILABLE_OR_NOT_WANTED'
      then 'false' end
  ) is distinct from 'false';
$$;

create or replace function ugerod_private.outdoor_running_exclusions_v1(environment_code text, context jsonb)
returns text[]
language sql immutable parallel safe
set search_path = ''
as $$
  select case when environment_code = 'OUTDOOR'
    and not ugerod_private.outdoor_context_allows_running_v1(context)
    then public.outdoor_running_exercise_ids_v1() else array[]::text[] end;
$$;

create or replace function public.outdoor_blocks_contain_running_v1(blocks jsonb)
returns boolean
language sql immutable parallel safe
set search_path = ''
as $$
  select exists (
    select 1 from pg_catalog.jsonb_path_query(
      blocks, '$[*].exercises[*]'::jsonpath
    ) movement
    where coalesce(movement->>'exercise_id', movement->>'id')
      = any(public.outdoor_running_exercise_ids_v1())
  ) or coalesce(pg_catalog.jsonb_path_exists(
    blocks, '$[*] ? (exists(@.running_protocol) && @.running_protocol.type() == "object")'::jsonpath
  ), false);
$$;

create or replace function ugerod_private.outdoor_composer_disallows_selection_v1(draft jsonb)
returns boolean
language sql immutable parallel safe
set search_path = ''
as $$
  select coalesce(draft->>'environment_code' = 'OUTDOOR', false)
    and not ugerod_private.outdoor_context_allows_running_v1(draft)
    and (
      public.outdoor_blocks_contain_running_v1(draft#>'{architecture,blocks}')
      -- The Outdoor CARDIO block is produced by the existing running authority.
      or coalesce(pg_catalog.jsonb_path_exists(
        draft, '$.architecture.blocks[*] ? (@.type == "CARDIO")'::jsonpath
      ), false)
    );
$$;

create or replace function ugerod_private.outdoor_session_contains_running_v1(p_session_id uuid, workout jsonb)
returns boolean
language sql stable
set search_path = ''
as $$
  select public.outdoor_blocks_contain_running_v1(workout->'blocks') or exists (
    select 1 from public.workout_session_exercises e
    where e.session_id = p_session_id and e.exercise_id = any(public.outdoor_running_exercise_ids_v1())
  );
$$;

revoke all on function ugerod_private.outdoor_context_allows_running_v1(jsonb),
  ugerod_private.outdoor_running_exclusions_v1(text,jsonb),
  ugerod_private.outdoor_composer_disallows_selection_v1(jsonb),
  ugerod_private.outdoor_session_contains_running_v1(uuid,jsonb) from public, anon;
grant execute on function ugerod_private.outdoor_context_allows_running_v1(jsonb),
  ugerod_private.outdoor_running_exclusions_v1(text,jsonb),
  ugerod_private.outdoor_composer_disallows_selection_v1(jsonb),
  ugerod_private.outdoor_session_contains_running_v1(uuid,jsonb) to authenticated, service_role;

-- Final consistency checks at the two write boundaries. Existing history is not
-- scanned, rewritten or validated when a session is closed or progress is saved.
create or replace function ugerod_private.guard_outdoor_running_session_v1()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  if new.status in ('generated', 'in_progress')
    and not ugerod_private.outdoor_context_allows_running_v1(new.planning_context_json)
    and (tg_op = 'INSERT'
      or old.generated_workout is distinct from new.generated_workout
      or old.status is distinct from new.status
      or old.planned_environment_code is distinct from new.planned_environment_code
      or ugerod_private.outdoor_context_allows_running_v1(old.planning_context_json))
    and ugerod_private.outdoor_session_contains_running_v1(new.id, new.generated_workout)
  then
    raise exception 'OUTDOOR_RUNNING_NOT_ALLOWED' using errcode = '23514';
  end if;
  return new;
end;
$$;

create or replace function ugerod_private.guard_outdoor_running_exercise_v1()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare unavailable boolean;
begin
  if tg_op = 'UPDATE' and old.exercise_id = new.exercise_id and old.session_id = new.session_id then
    return new;
  end if;
  -- Follow the same parent lock as the swap authorities. A running station
  -- and a concurrent change of the session context cannot pass independently.
  select s.status in ('generated','in_progress') and s.planned_environment_code = 'OUTDOOR'
    and not ugerod_private.outdoor_context_allows_running_v1(s.planning_context_json)
    into unavailable from public.workout_sessions s where s.id = new.session_id
    for no key update;
  if unavailable then
    raise exception 'OUTDOOR_RUNNING_NOT_ALLOWED' using errcode = '23514';
  end if;
  return new;
end;
$$;

revoke all on function ugerod_private.guard_outdoor_running_session_v1(),
  ugerod_private.guard_outdoor_running_exercise_v1() from public, anon, authenticated, service_role;

create trigger ticket70_guard_outdoor_running_session
  before insert or update of planned_environment_code, planning_context_json, generated_workout, status
  on public.workout_sessions
  for each row when (new.planned_environment_code = 'OUTDOOR')
  execute function ugerod_private.guard_outdoor_running_session_v1();

create trigger ticket70_guard_outdoor_running_exercise
  before insert or update of exercise_id, session_id
  on public.workout_session_exercises
  for each row when (new.exercise_id = any(public.outdoor_running_exercise_ids_v1()))
  execute function ugerod_private.guard_outdoor_running_exercise_v1();

-- Preserve existing signatures/ownership/grants and anchor each targeted edit
-- to the deployed body. Older historical functions do not get reapplied.
do $migration$
declare patch record; fn regprocedure; def text; found_count int;
begin
  for patch in select * from (values
    ('public.c2_candidate_pool_pre_p1b', 1,
      $old$where not coalesce(e.warmup_only,false)$old$,
      $new$where not coalesce(e.warmup_only,false)
    and (current_setting('ugerod.outdoor_running_allowed', true) is distinct from 'false'
      or e.id <> all(public.outdoor_running_exercise_ids_v1()))$new$),
    ('public.exercise_environment_eligible_v1', 1,
      $old$    when venue.code = 'UNKNOWN' then true$old$,
      $new$    when venue.code = 'OUTDOOR'
      and current_setting('ugerod.outdoor_running_allowed', true) = 'false'
      and p_exercise_id = any(public.outdoor_running_exercise_ids_v1()) then false
    when venue.code = 'UNKNOWN' then true$new$),
    ('public.c4_apply_preparation_quality_v2', 4,
      $old$where 'Warm-up'=any(e.usable_for)$old$,
      $new$where (current_setting('ugerod.outdoor_running_allowed', true) is distinct from 'false'
                   or e.id <> all(public.outdoor_running_exercise_ids_v1()))
            and 'Warm-up'=any(e.usable_for)$new$),
    ('public.outdoor_generate_session_v1', 1,
      $old$'session_source','outdoor_auto_generation','environment_code','OUTDOOR','format_code',v_plan->>'format_code','place_context'$old$,
      $new$'session_source','outdoor_auto_generation','environment_code','OUTDOOR','format_code',v_plan->>'format_code',
      'running_allowed',p_running_allowed is distinct from false,'reliable_distance',p_reliable_distance,'place_context'$new$),
    ('public.change_outdoor_session_plan_fast_v1', 1,
      $old$  v_running_allowed:=coalesce(
    nullif(v_session.planning_context_json->>'running_allowed','')::boolean,
    true
  );$old$,
      $new$  v_running_allowed:=ugerod_private.outdoor_context_allows_running_v1(v_session.planning_context_json);$new$),
    ('public.generate_environment_session_v3', 1,
      $old$      and (v_environment<>'OUTDOOR' or coalesce(cardinality(public.daily_generation_regions_v1()),0)<2
        or (coalesce((v_existing.planning_context_json->>'running_allowed')::boolean,true)=p_running_allowed
        and coalesce((v_existing.planning_context_json->>'reliable_distance')::boolean,false)=p_reliable_distance))$old$,
      $new$      and (v_environment<>'OUTDOOR'
        or (ugerod_private.outdoor_context_allows_running_v1(v_existing.planning_context_json)
              = (p_running_allowed is distinct from false)
          and coalesce(nullif(v_existing.planning_context_json->>'reliable_distance','')::boolean,
                       nullif(v_existing.planning_context_json#>>'{running_family,reliable_distance}','')::boolean,false)
              = (p_reliable_distance is true)))$new$),
    ('public.generate_environment_session_v3', 1,
      $old$    if v_same_context and coalesce(v_existing.planning_context_json->>'session_source','') in ('gym_auto_generation','outdoor_auto_generation') then$old$,
      $new$    if v_environment='OUTDOOR' and p_running_allowed is false and v_same_context
      and ugerod_private.outdoor_session_contains_running_v1(v_existing.id,v_existing.generated_workout) then
      return jsonb_build_object('status','EXISTING_GENERATED_SESSION_CONFLICT','reason_code','OUTDOOR_RUNNING_NOT_ALLOWED',
        'session_id',v_existing.id,'existing_environment_code',v_existing.planned_environment_code,
        'requested_environment_code',v_environment,'session_persisted',false,'mutated',false,
        'replacement_requires_explicit_lifecycle',true,'anchor_date',v_anchor);
    end if;
    if v_same_context and coalesce(v_existing.planning_context_json->>'session_source','') in ('gym_auto_generation','outdoor_auto_generation') then$new$),
    ('public.e_mark_session_started', 1,
      $old$  -- Same-day lifecycle uniqueness;$old$,
      $new$  if v_session.planned_environment_code='OUTDOOR'
    and not ugerod_private.outdoor_context_allows_running_v1(v_session.planning_context_json)
    and ugerod_private.outdoor_session_contains_running_v1(v_session.id,v_session.generated_workout) then
    return jsonb_build_object('status','OUTDOOR_RUNNING_NOT_ALLOWED','session_id',p_session_id);
  end if;

  -- Same-day lifecycle uniqueness;$new$),
    ('public.mark_wod_started', 1,
      $old$  if v_session.wod_revealed_at is null then$old$,
      $new$  if v_session.planned_environment_code='OUTDOOR'
    and not ugerod_private.outdoor_context_allows_running_v1(v_session.planning_context_json)
    and ugerod_private.outdoor_session_contains_running_v1(v_session.id,v_session.generated_workout) then
    return jsonb_build_object('status','OUTDOOR_RUNNING_NOT_ALLOWED','session_id',p_session_id);
  end if;

  if v_session.wod_revealed_at is null then$new$),
    ('public.week_save_composer_draft_v1', 1,
      $old$  v_saved := v_draft || jsonb_build_object($old$,
      $new$  if ugerod_private.outdoor_composer_disallows_selection_v1(v_draft) then
    raise exception 'OUTDOOR_RUNNING_NOT_ALLOWED' using errcode='23514';
  end if;

  v_saved := v_draft || jsonb_build_object($new$),
    ('public.week_composer_prescription_preview_v1', 1,
      $old$ duration:=NULLIF(p_draft->>'duration_minutes','')::int;$old$,
      $new$ if ugerod_private.outdoor_composer_disallows_selection_v1(p_draft) then
   return jsonb_build_object('status','RECOMPOSITION_REQUIRED','reason','OUTDOOR_RUNNING_NOT_ALLOWED');
 end if;
 duration:=NULLIF(p_draft->>'duration_minutes','')::int;$new$),
    ('public.week_compile_composer_day_j_v1', 1,
      $old$  -- Outdoor needs the same explicit terrain gate as the standard generator.$old$,
      $new$  if v_env='OUTDOOR' then
    v_draft:=jsonb_set(v_draft,'{outdoor_context}',
      jsonb_strip_nulls(jsonb_build_object('running_allowed',
        v_item.planning_context_json#>'{w11,future_context,running_allowed}'))
        || coalesce(v_draft->'outdoor_context','{}'::jsonb));
    if current_setting('ugerod.outdoor_running_allowed',true)='false' then
      v_draft:=jsonb_set(v_draft,'{outdoor_context,running_allowed}','false'::jsonb);
    end if;
    if ugerod_private.outdoor_composer_disallows_selection_v1(v_draft) then
      return jsonb_build_object('status','RECOMPOSITION_REQUIRED','reason','OUTDOOR_RUNNING_NOT_ALLOWED',
        'plan_item_id',v_item.id);
    end if;
  end if;
  -- Outdoor needs the same explicit terrain gate as the standard generator.$new$),
    ('public.week_compile_composer_day_j_v1', 1,
      $old$    if v_existing_source='W11_COMPOSER_DAY_J' then$old$,
      $new$    if exists (select 1 from public.workout_sessions existing
      where existing.id=v_item.session_id and existing.user_id=p_user_id
        and existing.status in ('generated','in_progress') and existing.planned_environment_code='OUTDOOR'
        and ((current_setting('ugerod.outdoor_running_allowed',true)='false'
                and ugerod_private.outdoor_context_allows_running_v1(existing.planning_context_json))
          or (not ugerod_private.outdoor_context_allows_running_v1(existing.planning_context_json)
                and ugerod_private.outdoor_session_contains_running_v1(existing.id,existing.generated_workout)))) then
      return jsonb_build_object('status','RECOMPOSITION_REQUIRED','reason','OUTDOOR_RUNNING_NOT_ALLOWED',
        'plan_item_id',v_item.id);
    end if;
    if v_existing_source='W11_COMPOSER_DAY_J' then$new$),
    ('public.week_compile_composer_outdoor_day_j_v1', 1,
      $old$  v_item public.user_training_plan_items%rowtype;$old$,
      $new$  v_item public.user_training_plan_items%rowtype;
  v_previous_running text;
  v_legacy_result jsonb;$new$),
    ('public.week_compile_composer_outdoor_day_j_v1', 1,
      $old$  if v_item.session_id is not null then$old$,
      $new$  if p_outdoor_context->>'running_allowed'='false'
    and v_item.planning_context_json#>>'{w11,composer_draft,environment_code}'='OUTDOOR'
    and v_item.planning_context_json#>>'{w11,composer_draft,outdoor_engine_version}' is distinct from 'COMPOSER_OUTDOOR_V1' then
    -- Older authored sessions keep their own compiler and dose contracts.
    v_previous_running:=current_setting('ugerod.outdoor_running_allowed',true);
    perform set_config('ugerod.outdoor_running_allowed','false',true);
    v_legacy_result:=public.week_compile_composer_day_j_v1(
      p_user_id,p_plan_item_id,p_local_date,p_readiness,p_pain_zones,p_available_equipment,p_environment_code);
    perform set_config('ugerod.outdoor_running_allowed',coalesce(v_previous_running,''),true);
    return v_legacy_result;
  end if;
  if v_item.session_id is not null then$new$),
    ('public.week_compile_composer_outdoor_day_j_v1', 1,
      $old$  v_draft:=jsonb_set(v_draft,'{outdoor_context}',p_outdoor_context);$old$,
      $new$  v_draft:=jsonb_set(v_draft,'{outdoor_context}',
    coalesce(v_draft->'outdoor_context','{}'::jsonb) || jsonb_strip_nulls(p_outdoor_context));
  if ugerod_private.outdoor_composer_disallows_selection_v1(v_draft) then
    return jsonb_build_object('status','RECOMPOSITION_REQUIRED','reason','OUTDOOR_RUNNING_NOT_ALLOWED',
      'plan_item_id',v_item.id);
  end if;$new$),
    ('public.week_compile_composer_outdoor_day_j_v1', 1,
      $old$    if v_existing_source='W11_COMPOSER_DAY_J' then$old$,
      $new$    if exists (select 1 from public.workout_sessions existing
      where existing.id=v_item.session_id and existing.user_id=p_user_id
        and existing.status in ('generated','in_progress') and existing.planned_environment_code='OUTDOOR'
        and ((p_outdoor_context->>'running_allowed'='false'
                and ugerod_private.outdoor_context_allows_running_v1(existing.planning_context_json))
          or (not ugerod_private.outdoor_context_allows_running_v1(existing.planning_context_json)
                and ugerod_private.outdoor_session_contains_running_v1(existing.id,existing.generated_workout)))) then
      return jsonb_build_object('status','RECOMPOSITION_REQUIRED','reason','OUTDOOR_RUNNING_NOT_ALLOWED',
        'plan_item_id',v_item.id);
    end if;
    if v_existing_source='W11_COMPOSER_DAY_J' then$new$)
  ) p(function_name, occurrences, anchor, replacement) loop
    select p.oid::regprocedure into strict fn
      from pg_proc p join pg_namespace n on n.oid=p.pronamespace
      where n.nspname||'.'||p.proname=patch.function_name;
    def:=pg_get_functiondef(fn);
    found_count:=(length(def)-length(replace(def,patch.anchor,'')))/length(patch.anchor);
    if found_count<>patch.occurrences then
      raise exception 'Ticket 70: expected % occurrences in %, got %',patch.occurrences,fn,found_count;
    end if;
    execute replace(def,patch.anchor,patch.replacement);
  end loop;
end
$migration$;

-- Scope the legacy C2/C4 call chain without changing its signatures. All exits
-- restore the caller's setting, including blocked results. A raised SQL error
-- rolls back the transaction-local setting with the failing call.
do $migration$
declare planner record; def text; returns_count int;
begin
  for planner in select * from (values
    ('outdoor_plan_session_v1_pre_contract_alignment_v3','2bc6a616d218d814ebde0831cc8525bd'),
    ('outdoor_plan_session_v3','1954229ed344310211d323780998a22d'),
    ('outdoor_plan_session_v4','757908e5c3095ef18114bca12b7d81ca')
  ) p(name, expected_hash) loop
    select pg_get_functiondef(p.oid) into strict def from pg_proc p
      join pg_namespace n on n.oid=p.pronamespace
      where n.nspname='public' and p.proname=planner.name;
    if md5(def)<>planner.expected_hash then
      raise exception 'Ticket 70: Outdoor planner % changed since audit',planner.name;
    end if;
    select count(*) into returns_count from regexp_matches(def,'\n[ ]+return ([^;]+);','g');
    if returns_count=0 then raise exception 'Ticket 70: no planner return in %',planner.name; end if;
    def:=regexp_replace(def,'\n([ ]+)return ([^;]+);',E'\n\\1v_outdoor_plan := \\2; exit outdoor_plan;', 'g');
    def:=replace(def,E'\nbegin\n', $scope$
  v_previous_running text:=current_setting('ugerod.outdoor_running_allowed',true);
  v_outdoor_plan jsonb;
begin
  perform set_config('ugerod.outdoor_running_allowed',
    case when p_running_allowed is false then 'false' else 'true' end,true);
  <<outdoor_plan>>
  begin
$scope$);
    def:=replace(def,E'\nend;\n$function$', $scope$
  end outdoor_plan;
  perform set_config('ugerod.outdoor_running_allowed',coalesce(v_previous_running,''),true);
  if p_running_allowed is false and v_outdoor_plan->>'status'='READY'
    and public.outdoor_blocks_contain_running_v1(v_outdoor_plan->'blocks') then
    return jsonb_build_object('status','blocked','reason_code','OUTDOOR_RUNNING_NOT_ALLOWED',
      'format_code',v_outdoor_plan->>'format_code','place_context',v_outdoor_plan->'place_context');
  end if;
  return v_outdoor_plan;
end;
$function$$scope$);
    execute def;
  end loop;
end
$migration$;

-- The existing per-session exclusion lists already drive swaps, Undo,
-- structural fallback, pre-reveal format changes, and adaptation.
do $migration$
declare target record; fn oid; def text; anchor text;
begin
  for target in select * from (values
    ('public','c4_non_wod_swap_candidate_v3_base','ws'),('public','c4_wod_swap_candidate_v3_base','ws'),
    ('public','c4_wod_structural_fallback_v1','ws'),('public','d_adapt_started_session_safety_v1','ws'),
    ('public','c4_evaluate_session_format_pre_reveal_guard','ws'),
    ('public','c4_recompile_session_format_core_pre_reveal_guard','ws'),
    ('ugerod_private','next_workout_swap_alternative_v1','v_station')
  ) t(schema_name, name, session_var) loop
    anchor:=format('ugerod_private.exercise_ids_requiring_unavailable_environment_v1(%s.planning_context_json->''runtime_environment'')',
      target.session_var);
    select p.oid into strict fn from pg_proc p join pg_namespace n on n.oid=p.pronamespace
      where n.nspname=target.schema_name and p.proname=target.name and strpos(p.prosrc,anchor)>0;
    def:=pg_get_functiondef(fn);
    execute replace(def,anchor,format('(%s || ugerod_private.outdoor_running_exclusions_v1(%s.planned_environment_code,%s.planning_context_json))',
      anchor,target.session_var,target.session_var));
  end loop;
end
$migration$;
