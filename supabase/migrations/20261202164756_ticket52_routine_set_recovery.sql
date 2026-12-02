-- #52: store between-set recovery alongside the exact exercise snapshot.
-- Historical exercises and the existing routine validator keep their current shape.
create function public.routine_set_recovery_valid(p_mechanic text, p_minutes integer, p_exercises jsonb, p_recovery jsonb)
returns boolean
language plpgsql
immutable
security invoker
set search_path = ''
as $$
declare
  item record;
  rest text;
  sets integer;
  work_seconds integer;
  side_rest integer;
  paired boolean;
  total bigint := 0;
begin
  if p_recovery is null then return true; end if;
  if p_mechanic is distinct from 'SETS_REPS'
     or pg_catalog.jsonb_typeof(p_exercises) is distinct from 'array'
     or pg_catalog.jsonb_typeof(p_recovery) is distinct from 'object'
     or (p_recovery - array['exercises', 'seconds']) <> '{}'::jsonb
     or p_recovery->'exercises' is distinct from p_exercises
     or pg_catalog.jsonb_typeof(p_recovery->'seconds') is distinct from 'array' then
    return false;
  end if;
  if pg_catalog.jsonb_array_length(p_recovery->'seconds') <> pg_catalog.jsonb_array_length(p_exercises) then
    return false;
  end if;

  for item in
    select value as exercise, (ordinality - 1)::integer as index
    from pg_catalog.jsonb_array_elements(p_exercises) with ordinality
  loop
    rest := p_recovery->'seconds'->>item.index;
    if pg_catalog.jsonb_typeof(p_recovery->'seconds'->item.index) is distinct from 'number'
       or coalesce(rest, '') !~ '^(0|[1-9][0-9]{0,3})$'
       or coalesce(item.exercise->>'sets', '') !~ '^[1-9][0-9]{0,3}$'
       or coalesce(item.exercise->>'duration_seconds', '0') !~ '^(0|[1-9][0-9]{0,3})$'
       or coalesce(item.exercise->>'rest_between_sides_seconds', '0') !~ '^(0|[1-9][0-9]{0,3})$' then
      return false;
    end if;
    sets := (item.exercise->>'sets')::integer;
    if sets = 1 and rest::integer <> 0 then return false; end if;
    work_seconds := coalesce((item.exercise->>'duration_seconds')::integer, 0);
    paired := coalesce(item.exercise->>'execution_side_mode' = 'successive', false);
    side_rest := case when paired then coalesce((item.exercise->>'rest_between_sides_seconds')::integer, 0) else 0 end;
    total := total
      + sets::bigint * (work_seconds * case when paired then 2 else 1 end + side_rest)
      + (sets - 1)::bigint * rest::integer;
  end loop;

  return total <= least(30, p_minutes + 2) * 60;
end;
$$;

revoke all on function public.routine_set_recovery_valid(text, integer, jsonb, jsonb) from public, anon;
grant execute on function public.routine_set_recovery_valid(text, integer, jsonb, jsonb) to authenticated, service_role;

alter table public.user_routines
  add column set_recovery jsonb,
  add constraint user_routines_set_recovery_check
    check (public.routine_set_recovery_valid(mechanic, planned_minutes, exercises, set_recovery));

comment on column public.user_routines.set_recovery is
  'Optional seconds between sets, tied to the exact exercise snapshot to reject misaligned legacy edits.';
