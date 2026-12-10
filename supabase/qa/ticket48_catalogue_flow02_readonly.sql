-- The installed V2.3 catalogue. No profile, fixture write or gate change.
with sports as (
  select id from public.exercises where catalogue_v23_managed
), requirements as (
  select r.exercise_id, r.option_group, r.equipment_id,
    case when coalesce(bool_or(s.symmetric_load), false)
      then greatest(r.min_quantity, max(s.expected_implement_count))
      else r.min_quantity end as quantity
  from public.exercise_equipment_requirements_v2 r
  join sports e on e.id = r.exercise_id
  left join public.exercise_load_semantics s
    on s.exercise_id = r.exercise_id and s.equipment_id = r.equipment_id
  where not r.is_optional
  group by r.exercise_id, r.option_group, r.equipment_id, r.min_quantity
), test_keys as (
  select id as exercise_id, null::integer as option_group, null::text as missing_equipment, 'empty' as case_type from sports
  union all
  select distinct exercise_id, option_group, null, 'complete' from requirements
  union all
  select exercise_id, option_group, equipment_id, 'one_less' from requirements
), cases as (
  select k.*, coalesce((
    select jsonb_object_agg(r.equipment_id, r.quantity - (r.equipment_id is not distinct from k.missing_equipment)::integer)
    from requirements r where r.exercise_id = k.exercise_id and r.option_group = k.option_group
  ), '{}'::jsonb) as quantities
  from test_keys k
), evaluated as (
  select c.*,
    not exists (select 1 from requirements r where r.exercise_id = c.exercise_id)
    or exists (
      select 1 from requirements r where r.exercise_id = c.exercise_id
      group by r.option_group
      having bool_and(coalesce((c.quantities->>r.equipment_id)::integer, 0) >= r.quantity)
    ) as expected,
    public.exercise_equipment_compatible(c.exercise_id, (
      select coalesce(jsonb_agg(jsonb_build_object('equipment_id', q.key, 'quantity', q.value)), '[]'::jsonb)
      from jsonb_each(c.quantities) q
    )) as actual
  from cases c
), locations as (
  select sport.id as exercise_id, place.code,
    exists (select 1 from public.exercise_environment_compatibility c
      where c.exercise_id = sport.id and c.environment_code = place.code
        and c.compatibility in ('SUPPORTED', 'CONDITIONAL')) as declared,
    catalogue_v23.declared_environment(sport.id, true, place.code) as actual,
    public.exercise_environment_eligible_v1(sport.id, place.code) as legacy
  from sports sport cross join (values ('HOME'), ('BOX'), ('GYM'), ('OUTDOOR')) place(code)
)
select jsonb_build_object(
  'equipment', (select jsonb_build_object('tested', count(*), 'accepted', count(*) filter (where actual),
    'mismatches', coalesce(jsonb_agg(to_jsonb(e)) filter (where actual is distinct from expected), '[]'::jsonb)) from evaluated e),
  'environments', (select jsonb_build_object('tested', count(*),
    'mismatches', coalesce(jsonb_agg(to_jsonb(e)) filter (where actual is distinct from declared), '[]'::jsonb),
    'legacy_mismatches', coalesce(jsonb_agg(to_jsonb(e) order by exercise_id, code) filter (where legacy is distinct from declared), '[]'::jsonb)) from locations e),
  'physical_requirements', (select coalesce(jsonb_object_agg(exercise_id, requirements_by_exercise), '{}'::jsonb)
    from (select r.exercise_id, array_agg(r.requirement_key order by r.requirement_key) as requirements_by_exercise
      from public.exercise_environment_requirements r join sports s on s.id = r.exercise_id group by r.exercise_id) by_exercise)
) as evidence;
