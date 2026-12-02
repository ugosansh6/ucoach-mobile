-- #52: approved dedicated catalogue and synthetic accounts. All writes are rolled back.
begin;

do $qa$
declare
  owner_id constant uuid := '00000000-0000-4000-8000-000000000053';
  other_id constant uuid := '00000000-0000-4000-8000-000000000054';
  entry_id constant text := 'RTN_SHOULDER_PENDULUM';
  reserved_id constant text := 'RTN_QATEST';
  violated_constraint text;
  routine_id uuid;
  copy_id uuid;
  entry jsonb;
  sample record;
begin
  insert into auth.users(id, instance_id, aud, role, email, created_at, updated_at)
  values
    (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'qa-routine-catalogue-a@example.invalid', now(), now()),
    (other_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'qa-routine-catalogue-b@example.invalid', now(), now());

  if exists (select 1 from public.exercises where id = entry_id) then
    raise exception 'Routine catalogue ID reached the sports catalogue';
  end if;
  begin
    insert into public.exercises
    select (jsonb_populate_record(null::public.exercises, to_jsonb(source) || jsonb_build_object('id', reserved_id))).*
    from public.exercises as source where source.id = 'EX095';
    raise exception 'Sports catalogue allowed a reserved ID';
  exception when check_violation then
    get stacked diagnostics violated_constraint = constraint_name;
    if violated_constraint <> 'exercises_no_routine_ids' then
      raise exception 'Unexpected sports constraint %', violated_constraint;
    end if;
  end;

  perform set_config('role', 'anon', true);
  begin
    perform id from public.routine_catalogue_exercises where id = entry_id;
    raise exception 'Anonymous catalogue read was allowed';
  exception when insufficient_privilege then null;
  end;

  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claim.sub', owner_id::text, true);
  if not exists (select 1 from public.routine_catalogue_exercises where id = entry_id and categories = '{PHYSIO}') then
    raise exception 'Kiné entry missing from the authenticated catalogue';
  end if;
  begin
    update public.routine_catalogue_exercises set categories = '{CORE}' where id = entry_id;
    raise exception 'Authenticated user edited the shared catalogue';
  exception when insufficient_privilege then null;
  end;

  for sample in
    select * from (values
      ('SETS_REPS', '{}'::jsonb, 10, '{"sets":2,"reps":6,"reps_semantics":"per_side","execution_side_mode":"successive","rest_between_sides_seconds":0}'::jsonb),
      ('CIRCUIT', '{"rounds":3,"rest_seconds":20}'::jsonb, 10, '{"sets":1,"duration_seconds":20,"duration_semantics":"total","execution_side_mode":"single_side","execution_side":"right"}'::jsonb),
      ('HIIT', '{"rounds":3,"work_seconds":20,"rest_seconds":10}'::jsonb, 3, '{"execution_side_mode":"single_side","execution_side":"left","duration_semantics":"total"}'::jsonb),
      ('TABATA', '{"blocks":1,"work_seconds":20,"rest_seconds":10}'::jsonb, 4, '{"tabata_block":1,"execution_side_mode":"alternate_sets","duration_semantics":"total"}'::jsonb)
    ) as forms(mechanic, parameters, minutes, prescription)
  loop
    entry := jsonb_build_array(jsonb_build_object('name', 'Mouvement de test', 'exercise_id', entry_id) || sample.prescription);
    insert into public.user_routines(name, category, mechanic, parameters, planned_minutes, exercises)
    values ('QA catalogue', 'PHYSIO', sample.mechanic, sample.parameters, sample.minutes, entry)
    returning id into routine_id;
    if (select exercises from public.user_routines where id = routine_id) is distinct from entry then
      raise exception 'Wrong catalogue snapshot for %', sample.mechanic;
    end if;
    update public.user_routines set name = 'QA catalogue modifié', exercises = entry where id = routine_id;
    insert into public.user_routines(name, category, mechanic, parameters, planned_minutes, exercises)
    select name || ' (copie)', category, mechanic, parameters, planned_minutes, exercises
    from public.user_routines where id = routine_id returning id into copy_id;
    update public.user_routines set archived_at = now() where id = copy_id;
    if not exists(select 1 from public.user_routines where id = copy_id and archived_at is not null and exercises = entry) then
      raise exception 'Copy, editing or archival lost the catalogue entry';
    end if;
  end loop;

  begin
    update public.user_routines set category = 'CORE' where id = routine_id;
    raise exception 'Kiné entry accepted in CORE';
  exception when check_violation then null;
  end;
  begin
    update public.user_routines set exercises = jsonb_set(exercises, '{0,exercise_id}', '"RTN_QA_MISSING"') where id = routine_id;
    raise exception 'Unknown routine ID accepted';
  exception when check_violation then null;
  end;

  insert into public.user_routine_exercise_favorites(exercise_id) values (entry_id), (entry_id) on conflict do nothing;
  if (select count(*) from public.user_routine_exercise_favorites where exercise_id = entry_id) <> 1 then
    raise exception 'Favorite insertion was not idempotent';
  end if;
  perform set_config('request.jwt.claim.sub', other_id::text, true);
  if exists (select 1 from public.user_routine_exercise_favorites where exercise_id = entry_id)
      or exists (select 1 from public.user_routines where id = routine_id) then
    raise exception 'Cross-account routine or favorite read';
  end if;
  begin
    insert into public.user_routine_exercise_favorites(user_id, exercise_id) values (owner_id, entry_id);
    raise exception 'Cross-account favorite insertion';
  exception when insufficient_privilege then null;
  end;
  delete from public.user_routine_exercise_favorites where exercise_id = entry_id;
  perform set_config('request.jwt.claim.sub', owner_id::text, true);
  if not exists (select 1 from public.user_routine_exercise_favorites where exercise_id = entry_id) then
    raise exception 'Cross-account favorite deletion';
  end if;
  delete from public.user_routine_exercise_favorites where exercise_id = entry_id;
  if exists (select 1 from public.user_routine_exercise_favorites where exercise_id = entry_id) then
    raise exception 'Owner could not remove a favorite';
  end if;
  perform set_config('role', 'postgres', true);
end;
$qa$;

select 'PASS isolated catalogue and favorites, RLS, four formats, editing, copy and archival' as result;
rollback;
