-- Lecture seule. Exécuter uniquement sur le projet DEV ugoach après vérification de la cible.
select json_build_object(
  'sport', (
    select json_agg(s order by s.id) from (
      select e.id,e.name,e.display_name,e.body_region,e.exercise_type,e.movement_pattern,e.exercise_family,
        e.description,e.instructions,e.tracking_modes,e.movement_side,
        (select jsonb_agg(jsonb_build_object('id',eq.id,'name',eq.name) order by eq.id)
         from public.exercise_equipment link join public.equipment eq on eq.id=link.equipment_id
         where link.exercise_id=e.id) equipment
      from public.exercises e
    ) s
  ),
  'routine', (
    select json_agg(r order by r.id) from (
      select e.id,e.name_fr,e.name_en,e.aliases,e.categories,e.body_region,e.area,e.family,e.description,e.instructions,
        e.tracking_modes,e.movement_side,e.variant_of,e.equipment_optional,e.equipment_note,
        eq.id equipment_id,eq.name equipment_name
      from public.routine_catalogue_exercises e left join public.equipment eq on eq.id=e.equipment_id
    ) r
  ),
  'equipment', (select json_agg(e order by e.id) from (select id,name,description from public.equipment) e)
);
