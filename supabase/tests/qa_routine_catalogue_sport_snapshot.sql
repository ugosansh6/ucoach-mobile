-- Compare the result JSON before and after each #52 migration on the same DEV revision.
begin;
set local statement_timeout = '100s';
set local ugerod.session_environment = 'HOME';

insert into auth.users(id, instance_id, aud, role, email, created_at, updated_at)
values ('00000000-0000-4000-8000-000000000052', '00000000-0000-0000-0000-000000000000',
        'authenticated', 'authenticated', 'qa-routine-catalogue-sport@example.invalid', now(), now());
insert into public.profiles(id, weight)
values ('00000000-0000-4000-8000-000000000052', 80) on conflict do nothing;

with contexts as (
  select block, inventory.name, inventory.items
  from unnest(array['Core', 'Skill', 'STRENGTH', 'Warm-up', 'WOD']) as blocks(block)
  cross join (values
    ('bodyweight', '[]'::jsonb),
    ('equipment', public.resolve_user_equipment_inventory('00000000-0000-4000-8000-000000000052', array['Tapis','Haltères','Élastiques','Box'], 'c4-final-default'))
  ) as inventory(name, items)
),
gate as (
  select block, name, coalesce(
    (select jsonb_agg(g.exercise_id order by g.exercise_id)
     from public.session_hard_gate_candidates('{}', items, block, 5, 'Avancé') as g),
    '[]'::jsonb
  ) as ids
  from contexts
),
c2 as (
  select block, name, coalesce(
    (select jsonb_agg(c.exercise_id order by c.exercise_id)
     from public.c2_candidate_pool('00000000-0000-4000-8000-000000000052', 'Conditioning', 30, 'normal',
       'Full Body', 'MAINTAIN', '{}', items, block, 5, 'Avancé', 360) as c),
    '[]'::jsonb
  ) as ids
  from contexts
),
readers as (
  select p.oid::regprocedure::text as signature, pg_get_functiondef(p.oid) as definition
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.prokind = 'f'
    and p.prosrc ~* '\m(from|join)\s+(public\.)?exercises\M'
)
select
  (select count(*) from public.exercises) as sports_exercises,
  (select md5(string_agg(to_jsonb(exercises)::text, E'\n' order by id)) from public.exercises) as sports_rows_digest,
  (select count(*) from readers) as direct_sports_readers,
  (select md5(string_agg(definition, E'\n' order by signature)) from readers) as sports_readers_digest,
  (select jsonb_object_agg(block || ' / ' || name, jsonb_build_array(jsonb_array_length(ids), md5(ids::text))) from gate) as hard_gate_sets,
  (select jsonb_object_agg(block || ' / ' || name, jsonb_build_array(jsonb_array_length(ids), md5(ids::text))) from c2) as c2_sets;
rollback;
