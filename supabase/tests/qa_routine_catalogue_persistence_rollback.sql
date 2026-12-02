-- #52: exercise the applied catalogue with two synthetic accounts and no retained writes.
begin;
do $qa$
declare
  owner_id uuid := gen_random_uuid();
  other_id uuid := gen_random_uuid();
  stored_id uuid;
  copy_id uuid;
  sample record;
  payload jsonb;
  checked int := 0;
begin
  insert into auth.users(id, instance_id, aud, role, email, created_at, updated_at)
  values
    (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'qa-routine-accepted-' || owner_id || '@example.invalid', now(), now()),
    (other_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'qa-routine-accepted-' || other_id || '@example.invalid', now(), now());
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claim.sub', owner_id::text, true);

  for sample in
    select * from (values
      ('MOBILITY', 'RTN_ANKLE_CARS', 'SETS_REPS', '{}'::jsonb, 10, '{"sets":2,"reps":6,"reps_semantics":"total","execution_side_mode":"single_side","execution_side":"left"}'::jsonb),
      ('CONDITIONING', 'RTN_BRISK_WALKING', 'CIRCUIT', '{"rounds":3,"rest_seconds":20}'::jsonb, 10, '{"sets":1,"distance_meters":20}'::jsonb),
      ('PHYSIO', 'RTN_SHOULDER_PENDULUM', 'HIIT', '{"rounds":3,"work_seconds":20,"rest_seconds":10}'::jsonb, 3, '{"execution_side_mode":"single_side","execution_side":"right","duration_semantics":"total"}'::jsonb),
      ('CORE', 'RTN_BENT_KNEE_SIDE_PLANK', 'TABATA', '{"blocks":1,"work_seconds":20,"rest_seconds":10}'::jsonb, 4, '{"tabata_block":1,"execution_side_mode":"alternate_sets","duration_semantics":"total"}'::jsonb)
    ) as forms(category, exercise_id, mechanic, parameters, minutes, prescription)
  loop
    select jsonb_build_array(jsonb_build_object('name', name_fr, 'exercise_id', id) || sample.prescription)
    into strict payload
    from public.routine_catalogue_exercises
    where id = sample.exercise_id and sample.category = any(categories);

    insert into public.user_routines(name, category, mechanic, parameters, planned_minutes, exercises)
    values ('Recette catalogue', sample.category, sample.mechanic, sample.parameters, sample.minutes, payload)
    returning id into stored_id;
    update public.user_routines set name = 'Recette catalogue modifiée' where id = stored_id;

    insert into public.user_routines(name, category, mechanic, parameters, planned_minutes, exercises)
    select name || ' (copie)', category, mechanic, parameters, planned_minutes, exercises
    from public.user_routines where id = stored_id returning id into copy_id;
    update public.user_routines set archived_at = now() where id = copy_id;

    if not exists (
      select 1 from public.user_routines where id = stored_id and exercises = payload and name = 'Recette catalogue modifiée'
    ) or not exists (
      select 1 from public.user_routines where id = copy_id and exercises = payload and archived_at is not null
    ) then
      raise exception 'Routine snapshot or copy failed for %', sample.exercise_id;
    end if;

    insert into public.user_routine_exercise_favorites(exercise_id)
    values (sample.exercise_id), (sample.exercise_id) on conflict do nothing;
    if (select count(*) from public.user_routine_exercise_favorites where exercise_id = sample.exercise_id) <> 1 then
      raise exception 'Favorite was not idempotent for %', sample.exercise_id;
    end if;

    perform set_config('request.jwt.claim.sub', other_id::text, true);
    if exists (select 1 from public.user_routines where id in (stored_id, copy_id))
      or exists (select 1 from public.user_routine_exercise_favorites where exercise_id = sample.exercise_id) then
      raise exception 'The other account could see a routine or a favorite';
    end if;
    perform set_config('request.jwt.claim.sub', owner_id::text, true);
    checked := checked + 1;
  end loop;

  begin
    insert into public.user_routines(name, category, planned_minutes, exercises)
    values ('Recette hors catégorie', 'CORE', 10, '[{"name":"Fiche Kiné","exercise_id":"RTN_SHOULDER_PENDULUM","sets":1,"reps":5}]');
    raise exception 'Kiné entry accepted outside PHYSIO';
  exception when check_violation then null;
  end;
  if checked <> 4 then raise exception 'Expected four exercised formats'; end if;
  perform set_config('role', 'postgres', true);
end;
$qa$;
select 'PASS 4 applied entries in 4 formats, edition, copy, archival, favorites and account isolation' as result;
rollback;
