-- #52: dedicated exercises are deliberately outside the sports catalogue.
alter table public.exercises
  add constraint exercises_no_routine_ids check (id !~ '^RTN_');

create table public.routine_catalogue_exercises (
  id text primary key check (id ~ '^RTN_[A-Z0-9_]{1,70}$'),
  name_fr text not null check (length(btrim(name_fr)) between 1 and 200),
  name_en text not null check (length(btrim(name_en)) between 1 and 200),
  aliases text[] not null default '{}',
  categories text[] not null check (
    cardinality(categories) > 0
    and categories <@ array['MOBILITY', 'CORE', 'CONDITIONING', 'PHYSIO']::text[]
    and (not ('PHYSIO' = any(categories)) or categories = array['PHYSIO']::text[])
  ),
  body_region text not null check (body_region in ('Upper', 'Lower', 'Back', 'Core', 'Full Body')),
  area text not null check (btrim(area) <> ''),
  family text not null check (btrim(family) <> ''),
  difficulty text check (difficulty in ('beginner', 'intermediate', 'advanced')),
  description text not null check (btrim(description) <> ''),
  instructions text,
  equipment_id varchar references public.equipment(id),
  equipment_optional boolean not null default false check (not equipment_optional or equipment_id is not null),
  equipment_note text,
  tracking_modes text[] not null check (
    cardinality(tracking_modes) > 0 and tracking_modes <@ array['reps', 'time', 'distance']::text[]
  ),
  movement_side text not null check (movement_side in ('bilateral', 'unilateral', 'alternating')),
  variant_of varchar references public.exercises(id)
);

create index routine_catalogue_equipment_idx on public.routine_catalogue_exercises(equipment_id);
create index routine_catalogue_variant_idx on public.routine_catalogue_exercises(variant_of);

alter table public.routine_catalogue_exercises enable row level security;
revoke all on table public.routine_catalogue_exercises from public, anon, authenticated;
grant select on table public.routine_catalogue_exercises to authenticated;
create policy routine_catalogue_read on public.routine_catalogue_exercises
  for select to authenticated using (true);

create table public.user_routine_exercise_favorites (
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  exercise_id text not null references public.routine_catalogue_exercises(id),
  primary key (user_id, exercise_id)
);

create index routine_exercise_favorites_exercise_idx on public.user_routine_exercise_favorites(exercise_id);

alter table public.user_routine_exercise_favorites enable row level security;
revoke all on table public.user_routine_exercise_favorites from public, anon, authenticated;
grant select, insert, delete on table public.user_routine_exercise_favorites to authenticated;
create policy routine_exercise_favorite_read on public.user_routine_exercise_favorites
  for select to authenticated using ((select auth.uid()) = user_id);
create policy routine_exercise_favorite_insert on public.user_routine_exercise_favorites
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy routine_exercise_favorite_delete on public.user_routine_exercise_favorites
  for delete to authenticated using ((select auth.uid()) = user_id);

create function public.check_routine_catalogue_scope()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if pg_catalog.jsonb_typeof(new.exercises) is distinct from 'array' then
    return new;
  end if;
  if exists (
    select 1
    from pg_catalog.jsonb_array_elements(new.exercises) as item(exercise)
    where (item.exercise->>'exercise_id') ~ '^RTN_'
      and not exists (
        select 1 from public.routine_catalogue_exercises as entry
        where entry.id = item.exercise->>'exercise_id'
          and new.category = any(entry.categories)
      )
  ) then
    raise check_violation using message = 'Un exercice du catalogue est indisponible dans cette catégorie de routine.';
  end if;
  return new;
end;
$$;
revoke all on function public.check_routine_catalogue_scope() from public, anon, authenticated;

create trigger routine_catalogue_scope
  before insert or update of exercises, category on public.user_routines
  for each row execute function public.check_routine_catalogue_scope();

comment on table public.routine_catalogue_exercises is
  'Catalogue réservé à Mes routines. Les exercices partagés avec le moteur restent dans public.exercises sous leur ID historique.';
