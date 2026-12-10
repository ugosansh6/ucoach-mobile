\set ON_ERROR_STOP on
begin;
set local statement_timeout = '55s';

do $isolation$
begin
  if inet_server_addr() is not null or current_database() <> 'ugerod_cat48_local' then
    raise exception 'CAT48 requires the isolated ugerod_cat48_local fixture';
  end if;
end;
$isolation$;

do $fixture$
declare u uuid := gen_random_uuid(); draft uuid; block uuid; session uuid; station uuid;
begin
  insert into auth.users(id, instance_id, aud, role, email, created_at, updated_at)
  values (u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
    'qa-flow01-b-' || u || '@example.invalid', now(), now());
  insert into public.profiles(id, weight, experience) values (u, 80, 'advanced') on conflict (id) do nothing;
  perform set_config('request.jwt.claim.sub', u::text, true);

  insert into public.user_equipment_inventory(user_id, equipment_id, inventory_mode, quantity, load_kg)
  values (u, 'E03', 'fixed_load', 2, 12);
  insert into public.user_environment_equipment_presets(user_id, environment_code, equipment_id, quantity)
  values (u, 'GYM', 'E03', 1), (u, 'BOX', 'E03', 2);

  insert into public.user_session_drafts(user_id, environment_code, duration_minutes, readiness, focus,
    target_region, progression_intent, format_code, available_equipment)
  values (u, 'GYM', 45, 'normal', 'Strength', 'Lower', 'MAINTAIN', 'GYM_STRENGTH', array['E03'])
  returning id into draft;
  insert into public.user_session_draft_blocks(draft_id, module_code, position, duration_minutes, execution_style)
  values (draft, 'STRENGTH', 1, 25, 'CLASSIC_SETS') returning id into block;
  insert into public.user_session_draft_items(block_id, exercise_id, position, prescription_json)
  values (block, 'EX115', 1, '{"sets":3,"reps":8,"rest_seconds":60}');

  insert into public.workout_sessions(user_id, status, duration_minutes, target_region, readiness, focus,
    planned_environment_code, progression_intent, available_equipment, generation_local_date,
    planning_context_json, generated_workout)
  values (u, 'generated', 45, 'Lower', 'normal', 'Strength', 'GYM', 'MAINTAIN', array['E03'], current_date,
    '{"format_code":"GYM_STRENGTH","session_source":"gym_auto_generation","gym_target_region_resolution":{"source":"INITIAL_AUTHORITY"},"manual_adjustment":"preserve"}',
    '{"meta":{"gym_target_region_resolution":{"source":"INITIAL_AUTHORITY"}},"blocks":[]}')
  returning id into session;
  insert into public.workout_session_exercises(session_id, exercise_id, exercise_name, block_key, position,
    solver_decision_json, prescription_json)
  select session, id, name, 'strength', 1, '{"module_code":"STRENGTH"}',
    '{"sets":3,"reps_min":6,"reps_max":10,"execution_target_reps":8}'
  from public.exercises where id = 'GYM008' returning id into station;
  perform set_config('qa.flow01_b_draft', draft::text, true);
  perform set_config('qa.flow01_b_session', session::text, true);
  perform set_config('qa.flow01_b_station', station::text, true);
end;
$fixture$;

create function pg_temp.flow01_builder_equipment_rejected(draft uuid) returns boolean
language sql as $test$
  select exists (
    select 1 from jsonb_array_elements(public.validate_user_session_draft_v2(draft)->'errors') e
    where e->>'exercise_id' = 'EX115' and e->>'code' = 'EXERCISE_HARD_GATE_FAILED'
      and e#>>'{details,resolver,checks,equipment,eligible}' = 'false'
  )
$test$;

create function pg_temp.flow01_gym_gateway() returns jsonb
language sql as $test$
  select public.generate_environment_session_v4(auth.uid(), 'GYM', p_requested_format_code => 'GYM_STRENGTH',
    p_user_focus => 'Strength', p_target_region => 'Lower', p_progression_intent => 'MAINTAIN',
    p_available_equipment => array['E03'])
$test$;

create function pg_temp.flow01_gym_swap() returns jsonb
language sql as $test$
  select public.gym_strength_swap_candidate_v1(auth.uid(), current_setting('qa.flow01_b_station')::uuid,
    'equivalent', '{}', 'EX586')
$test$;

create temporary table flow01_saved_session as
select to_jsonb(s) as value from public.workout_sessions s where s.id = current_setting('qa.flow01_b_session')::uuid;

do $before$
declare result jsonb;
begin
  if pg_temp.flow01_builder_equipment_rejected(current_setting('qa.flow01_b_draft')::uuid) then
    raise exception 'Builder baseline should reproduce the personal-inventory leak';
  end if;
  if pg_temp.flow01_gym_swap()->>'status' is distinct from 'AVAILABLE' then
    raise exception 'Strength swap baseline should reproduce the personal-inventory leak';
  end if;
  result := pg_temp.flow01_gym_gateway();
  if result->>'status' is distinct from 'RESUME_EXISTING' then
    raise exception 'Expected the baseline Salle replay, got %', result;
  end if;
  if (select to_jsonb(s) from public.workout_sessions s where s.id = current_setting('qa.flow01_b_session')::uuid)
    is not distinct from (select value from flow01_saved_session) then
    raise exception 'Salle baseline should reproduce the snapshot rewrite';
  end if;
end;
$before$;

\ir ../migrations/20261210102857_ticket48_flow01_runtime_environment_inventory.sql
\ir ../migrations/20261210102857_ticket48_flow01_runtime_environment_inventory.sql

do $after$
declare
  u uuid := auth.uid();
  draft uuid := current_setting('qa.flow01_b_draft')::uuid;
  session uuid := current_setting('qa.flow01_b_session')::uuid;
  inventory jsonb; result jsonb; saved jsonb; venue text;
  rejected boolean := false;
begin
  foreach venue in array array['GYM', 'BOX', 'OUTDOOR'] loop
    inventory := public.resolve_user_equipment_inventory(u, array['E03'], 'c4-final-default', venue);
    if inventory#>>'{0,load_kg}' is not null or inventory#>>'{0,load_confidence}' is distinct from 'unknown'
      or (inventory#>>'{0,quantity}')::integer is distinct from (case when venue = 'BOX' then 2 else 1 end) then
      raise exception 'Wrong venue quantity/load in %: %', venue, inventory;
    end if;
  end loop;
  inventory := public.resolve_user_equipment_inventory(u, array['E03'], 'c4-final-default', 'HOME');
  if (inventory#>>'{0,load_kg}')::numeric is distinct from 12 or (inventory#>>'{0,quantity}')::int is distinct from 2 then
    raise exception 'Maison loses confirmed inventory: %', inventory;
  end if;
  if not pg_temp.flow01_builder_equipment_rejected(draft) then
    raise exception 'Builder accepted one dumbbell in Salle for a two-dumbbell exercise';
  end if;
  if pg_temp.flow01_gym_swap()->>'status' is distinct from 'NO_SAFE_SWAP' then
    raise exception 'Strength swap accepted one dumbbell in Salle for a two-dumbbell exercise';
  end if;
  begin
    result := public.commit_user_session_draft_v2(draft, false, false);
  exception when others then
    if sqlerrm <> 'Session draft has hard validation errors' then raise; end if;
    rejected := true;
  end;
  if not rejected or exists (
    select 1 from public.workout_sessions where user_id = u and id <> session
  ) then
    raise exception 'Builder saved an incompatible session: %', result;
  end if;
  update public.user_environment_equipment_presets set quantity = 2
  where user_id = u and environment_code = 'GYM' and equipment_id = 'E03';
  if pg_temp.flow01_builder_equipment_rejected(draft) then
    raise exception 'Builder refused the equipment after the Salle quantity was corrected';
  end if;
  if pg_temp.flow01_gym_swap()->>'new_exercise_id' is distinct from 'EX586' then
    raise exception 'Strength swap rejected the equipment after the Salle quantity was corrected';
  end if;

  select to_jsonb(s) into saved from public.workout_sessions s where id = session;
  result := pg_temp.flow01_gym_gateway();
  if result->>'status' is distinct from 'RESUME_EXISTING'
    or result->>'session_id' is distinct from session::text
    or (select to_jsonb(s) from public.workout_sessions s where id = session) is distinct from saved then
    raise exception 'Salle replay changed the existing session: %', result;
  end if;

  perform public.e_mark_session_started(session, current_date);
  select to_jsonb(s) into saved from public.workout_sessions s where id = session;
  result := pg_temp.flow01_gym_gateway();
  if result->>'status' is distinct from 'ACTIVE_SESSION_CONFIRM_REQUIRED'
    or (select to_jsonb(s) from public.workout_sessions s where id = session) is distinct from saved then
    raise exception 'Salle generation changed a started session: %', result;
  end if;
end;
$after$;

select 'CAT48 FLOW01 | Builder and strength swap 1 vs 2 | four venues | Salle snapshots preserved' as result;
rollback;
