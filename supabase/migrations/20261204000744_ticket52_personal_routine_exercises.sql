SET LOCAL lock_timeout = '5s';
-- #52. The shared catalogue and the prescription validator remain independent.
create table public.user_personal_exercises (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  scope text not null default 'ROUTINE' check (scope = 'ROUTINE'),
  name text not null check (char_length(btrim(name)) between 1 and 200 and name ~ '[^[:space:]]'),
  categories text[] not null default '{}' check (
    cardinality(categories) <= 4
    and array_position(categories, null) is null
    and categories <@ array['MOBILITY', 'CORE', 'PHYSIO', 'CONDITIONING']
    and (not ('PHYSIO' = any(categories)) or categories = array['PHYSIO'])
  ),
  tracking_mode text check (tracking_mode in ('reps', 'time', 'distance')),
  movement_side text check (movement_side in ('bilateral', 'unilateral', 'alternating')),
  body_region text check (body_region in ('Upper', 'Lower', 'Back', 'Core', 'Full Body')),
  equipment_id varchar references public.equipment(id),
  instructions text check (char_length(instructions) <= 4000),
  original_description text check (char_length(original_description) <= 4000),
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index user_personal_exercises_owner_idx
  on public.user_personal_exercises(user_id, scope, name, id) where archived_at is null;
create index user_personal_exercises_equipment_idx
  on public.user_personal_exercises(equipment_id) where equipment_id is not null;

alter table public.user_personal_exercises enable row level security;
revoke all on table public.user_personal_exercises from public, anon, authenticated;
grant select on table public.user_personal_exercises to authenticated;
grant insert (id, name, categories, tracking_mode, movement_side, body_region, equipment_id, instructions, original_description)
  on table public.user_personal_exercises to authenticated;
grant update (name, categories, tracking_mode, movement_side, body_region, equipment_id, instructions, original_description, archived_at)
  on table public.user_personal_exercises to authenticated;

create policy personal_exercise_read on public.user_personal_exercises for select to authenticated
  using (user_id = (select auth.uid()) and scope = 'ROUTINE');
create policy personal_exercise_insert on public.user_personal_exercises for insert to authenticated
  with check (user_id = (select auth.uid()) and scope = 'ROUTINE' and archived_at is null);
create policy personal_exercise_update on public.user_personal_exercises for update to authenticated
  using (user_id = (select auth.uid()) and scope = 'ROUTINE' and archived_at is null)
  with check (user_id = (select auth.uid()) and scope = 'ROUTINE');

create function public.touch_personal_exercise() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  new.updated_at := pg_catalog.clock_timestamp();
  return new;
end;
$$;
revoke all on function public.touch_personal_exercise() from public, anon, authenticated;
create trigger personal_exercise_updated before update on public.user_personal_exercises
  for each row execute function public.touch_personal_exercise();

-- Keep the existing format rules and their strict field allowlists. Project only
-- this added key out before delegating, including the rest snapshot when present.
create function public.routine_configuration_valid_v10(
  p_category text, p_mechanic text, p_parameters jsonb, p_exercises jsonb, p_minutes integer, p_recovery jsonb
) returns boolean language plpgsql immutable security invoker set search_path = '' as $$
declare
  item jsonb;
  personal jsonb;
  categories jsonb;
  side_mode text;
  interval_format boolean := p_mechanic in ('HIIT','TABATA');
  projected jsonb := '[]'::jsonb;
begin
  if jsonb_typeof(p_exercises) is distinct from 'array' then return false; end if;
  if not p_exercises @? '$[*].personal_exercise' then
    return public.routine_configuration_valid_v9(p_mechanic,p_parameters,p_exercises,p_minutes,p_recovery);
  end if;

  for item in select value from jsonb_array_elements(p_exercises) loop
    if item ? 'personal_exercise' then
      personal := item->'personal_exercise';
      categories := personal->'categories';
      if jsonb_typeof(personal) is distinct from 'object'
         or (personal - array['id','categories','tracking_mode','movement_side','instructions']) <> '{}'::jsonb
         or jsonb_typeof(personal->'id') is distinct from 'string'
         or (personal->>'id') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
         or item->'exercise_id' is distinct from 'null'::jsonb
         or jsonb_typeof(categories) is distinct from 'array'
         or not categories <@ '["MOBILITY","CORE","PHYSIO","CONDITIONING"]'::jsonb
         or (categories ? 'PHYSIO' and categories <> '["PHYSIO"]'::jsonb)
         or (categories <> '[]'::jsonb and not categories ? p_category)
         or (personal->>'tracking_mode' is not null and personal->>'tracking_mode' not in ('reps','time','distance'))
         or (personal->>'movement_side' is not null and personal->>'movement_side' not in ('bilateral','unilateral','alternating'))
         or coalesce(jsonb_typeof(personal->'instructions'),'null') not in ('string','null')
         or char_length(personal->>'instructions') > 4000
         or item ? 'execution_target_count' then return false;
      end if;
      if interval_format then
        if personal->>'tracking_mode' = 'distance' then return false; end if;
      elsif (personal->>'tracking_mode' = 'reps' and not item ? 'reps')
         or (personal->>'tracking_mode' = 'time' and not item ? 'duration_seconds')
         or (personal->>'tracking_mode' = 'distance' and not item ? 'distance_meters') then return false;
      end if;
      side_mode := item->>'execution_side_mode';
      if (personal->>'movement_side' = 'unilateral' and coalesce(side_mode,'') not in ('single_side','successive','alternate_sets','split_interval'))
         or (personal->>'movement_side' = 'alternating' and side_mode is distinct from 'alternating')
         or (personal->>'movement_side' = 'bilateral' and side_mode is not null) then return false;
      end if;
    end if;
    projected := projected || jsonb_build_array(item - 'personal_exercise');
  end loop;

  -- The separate set-recovery CHECK also validates the full, unprojected snapshot.
  if p_recovery is not null and p_recovery->'exercises' = p_exercises then
    p_recovery := jsonb_set(p_recovery, '{exercises}', projected);
  end if;
  return public.routine_configuration_valid_v9(p_mechanic,p_parameters,projected,p_minutes,p_recovery);
end;
$$;
revoke all on function public.routine_configuration_valid_v10(text,text,jsonb,jsonb,integer,jsonb) from public, anon;
grant execute on function public.routine_configuration_valid_v10(text,text,jsonb,jsonb,integer,jsonb) to authenticated, service_role;
alter table public.user_routines add constraint user_routines_configuration_v10_check
  check (public.routine_configuration_valid_v10(category,mechanic,parameters,exercises,planned_minutes,set_recovery)) not valid;
alter table public.user_routines validate constraint user_routines_configuration_v10_check;
alter table public.user_routines drop constraint user_routines_configuration_v9_check;

create function public.check_routine_personal_exercise_scope() returns trigger
language plpgsql security invoker set search_path = '' as $$
declare
  item jsonb;
  personal jsonb;
  reference_id text;
  entry public.user_personal_exercises%rowtype;
begin
  if jsonb_typeof(new.exercises) is distinct from 'array' then return new; end if;
  for item in select distinct jsonb_build_object('name',value->'name','personal_exercise',value->'personal_exercise')
    from jsonb_array_elements(new.exercises) where value ? 'personal_exercise'
  loop
    personal := item->'personal_exercise';
    reference_id := personal->>'id';
    if reference_id is null or reference_id !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' then
      raise check_violation using message = 'Référence d’exercice personnel invalide.';
    end if;
    select * into entry from public.user_personal_exercises
    where id = reference_id::uuid and user_id = new.user_id and scope = 'ROUTINE';
    if not found then
      raise check_violation using message = 'Cet exercice personnel est indisponible.';
    end if;
    if entry.archived_at is null and item->>'name' = entry.name and personal = jsonb_build_object(
      'id',entry.id,'categories',entry.categories,'tracking_mode',entry.tracking_mode,
      'movement_side',entry.movement_side,'instructions',coalesce(entry.instructions,entry.original_description)
    ) then continue; end if;

    -- Preserve exact snapshots when editing or copying a routine already saved
    -- by this owner. An archived entry cannot authorize a fresh snapshot.
    if not exists (
      select 1 from public.user_routines as routine
      where routine.user_id = new.user_id and routine.exercises @> jsonb_build_array(item)
        and exists (
          select 1 from jsonb_array_elements(routine.exercises) as stored(exercise)
          where stored.exercise->'personal_exercise' = personal and stored.exercise->'name' = item->'name'
        )
    ) then
      raise check_violation using message = 'Cet exercice a changé ou a été archivé. Sélectionne à nouveau l’exercice.';
    end if;
  end loop;
  return new;
end;
$$;
revoke all on function public.check_routine_personal_exercise_scope() from public, anon, authenticated;
create trigger routine_personal_exercise_scope before insert or update of exercises, user_id on public.user_routines
  for each row execute function public.check_routine_personal_exercise_scope();

comment on table public.user_personal_exercises is 'Référentiel privé, exposé uniquement au périmètre ROUTINE. L’archivage conserve les identités référencées par les routines.';
