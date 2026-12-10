\set ON_ERROR_STOP on
begin;

create temporary table ticket48_routines_before as
select r.id, r.instructions, to_jsonb(r) - 'instructions' as other_fields
from public.routine_catalogue_exercises r;

\ir ../migrations/20261210102845_ticket48_routine_movement_instructions.sql

do $verify$
declare modified text[];
begin
  select array_agg(r.id order by r.id) into modified
  from public.routine_catalogue_exercises r
  join ticket48_routines_before b using (id)
  where r.instructions is distinct from b.instructions;

  if modified is distinct from array[
    'RTN_ANKLE_PUMPS', 'RTN_HEEL_SLIDE', 'RTN_QUAD_SET', 'RTN_SEATED_KNEE_EXTENSION',
    'RTN_SHOULDER_PENDULUM', 'RTN_SIDE_LYING_HIP_ABDUCTION',
    'RTN_SUPPORTED_CALF_RAISE', 'RTN_SUPPORTED_SINGLE_LEG_BALANCE'
  ]::text[] then
    raise exception 'Unexpected routine instruction changes: %', modified;
  end if;

  if exists (
    select 1
    from public.routine_catalogue_exercises r
    full join ticket48_routines_before b using (id)
    where (to_jsonb(r) - 'instructions') is distinct from b.other_fields
      or (r.id = any(modified) and (r.instructions is null or r.instructions !~ E'^1\\. .+\n2\\. '))
  ) then
    raise exception 'Routine metadata changed or instructions are incomplete';
  end if;
end;
$verify$;

create temporary table ticket48_routines_after as table public.routine_catalogue_exercises;

\ir ../migrations/20261210102845_ticket48_routine_movement_instructions.sql

do $repeat$
begin
  if exists (table public.routine_catalogue_exercises except table ticket48_routines_after) then
    raise exception 'A repeated run changed routine instructions';
  end if;
end;
$repeat$;

select 'CAT48 | eight historical routines | only instructions | repeat unchanged' as result;
rollback;
