-- DEV baseline for the 6 December catalogue audit. This query only reads public reference data.
with equipment_cases(label, exercise_id, inventory, expected) as (
  values
    ('ancrage haut et élastique', 'EX582', '[{"equipment_id":"E05","quantity":1},{"equipment_id":"E52","quantity":1}]'::jsonb, true),
    ('élastique sans ancrage haut', 'EX582', '[{"equipment_id":"E05","quantity":1}]'::jsonb, false),
    ('serviette sans barre', 'EX584', '[{"equipment_id":"E51","quantity":1}]'::jsonb, false),
    ('barre et serviette', 'EX584', '[{"equipment_id":"E07","quantity":1},{"equipment_id":"E51","quantity":1}]'::jsonb, true),
    ('marche de fitness', 'EX517', '[{"equipment_id":"E11","quantity":1}]'::jsonb, true),
    ('escalier seul', 'EX517', '[{"equipment_id":"E21","quantity":1}]'::jsonb, true),
    ('banc à la place de la marche', 'EX517', '[{"equipment_id":"E08","quantity":1}]'::jsonb, false),
    ('banc et deux haltères égaux', 'EX541', '[{"equipment_id":"E08","quantity":1},{"equipment_id":"E03","quantity":2,"inventory_mode":"fixed_load","load_kg":10}]'::jsonb, true),
    ('box et deux haltères égaux', 'EX541', '[{"equipment_id":"E10","quantity":1},{"equipment_id":"E03","quantity":2,"inventory_mode":"fixed_load","load_kg":10}]'::jsonb, true),
    ('box et un haltère', 'EX541', '[{"equipment_id":"E10","quantity":1},{"equipment_id":"E03","quantity":1,"inventory_mode":"fixed_load","load_kg":10}]'::jsonb, false),
    ('haltères de poids différents pour un exercice symétrique', 'EX061', '[{"equipment_id":"E03","quantity":1,"inventory_mode":"fixed_load","load_kg":10},{"equipment_id":"E03","quantity":1,"inventory_mode":"fixed_load","load_kg":15}]'::jsonb, false)
), band_inventory(inventory) as (
  values ('[{"equipment_id":"E05","resistance_label":"Légère"},{"equipment_id":"E05","resistance_label":"Moyenne"},{"equipment_id":"E05","resistance_label":"Forte"}]'::jsonb)
), band_cases(label, exercise_id, intent, expected_semantics, expected_level) as (
  values
    ('progression avec résistance', 'EX582', 'PROGRESS', 'resistance', 'strong'),
    ('allègement avec résistance', 'EX582', 'DELOAD', 'resistance', 'light'),
    ('progression avec assistance', 'EX067', 'PROGRESS', 'assistance', 'light'),
    ('allègement avec assistance', 'EX067', 'DELOAD', 'assistance', 'strong')
), checks as (
  select label, public.exercise_equipment_compatible(exercise_id::varchar, inventory) is not distinct from expected as ok
    from equipment_cases
  union all
  select label, (result ->> 'band_resistance_semantics' is not distinct from expected_semantics)
                and (result ->> 'band_resistance_level' is not distinct from expected_level)
    from band_cases cross join band_inventory
    cross join lateral (select public.c2_band_resistance_prescription_v1(exercise_id, inventory, 'normal', intent) as result) band
)
select jsonb_build_object(
  'exercices', (select count(*) from public.exercises),
  'routines', (select count(*) from public.routine_catalogue_exercises),
  'materiels', (select count(*) from public.equipment),
  'muscles', (select array_agg(id order by id) from public.muscles),
  'images_explicites', (select count(*) from public.exercises where nullif(btrim(image_path), '') is not null),
  'controles_materiel_et_bandes', (select jsonb_object_agg(label, ok order by label) from checks),
  'orphelins', jsonb_build_object(
    'muscles', (
      select count(*) from public.exercise_muscles em
      left join public.exercises e on e.id = em.exercise_id
      left join public.muscles m on m.id = em.muscle_id where e.id is null or m.id is null
    ),
    'materiels', (
      select count(*) from public.exercise_equipment ee
      left join public.exercises e on e.id = ee.exercise_id
      left join public.equipment m on m.id = ee.equipment_id where e.id is null or m.id is null
    ),
    'options_materiel', (
      select count(*) from public.exercise_equipment_requirements_v2 eq
      left join public.exercises e on e.id = eq.exercise_id
      left join public.equipment m on m.id = eq.equipment_id where e.id is null or m.id is null
    ),
    'zones', (
      select count(*) from public.exercise_body_zones ez
      left join public.exercises e on e.id = ez.exercise_id
      left join public.body_zones z on z.id = ez.body_zone_id where e.id is null or z.id is null
    ),
    'variantes', (
      select count(*) from public.exercise_variants ev
      left join public.exercises e on e.id = ev.exercise_id
      left join public.exercises t on t.id = ev.target_exercise_id where e.id is null or t.id is null
    ),
    'profils_elastiques', (
      select count(*) from public.exercise_band_resistance_profiles eb
      left join public.exercises e on e.id = eb.exercise_id where e.id is null
    )
  ),
  'arbitrages', (
    select jsonb_agg(jsonb_build_object(
      'id', id, 'nom', name, 'affichage', display_name, 'suivi', tracking_modes, 'prescription', prescription_type
    ) order by id)
    from public.exercises where id in ('GYM014', 'EX098', 'EX095', 'EX572', 'EX401', 'EXW017')
  )
) as avant_import;
