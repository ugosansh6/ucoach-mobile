-- Exécuter uniquement sur le projet DEV fjjhzzwupjhcasoyerym.
BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
SELECT json_build_object(
 'sport', (SELECT json_agg(s ORDER BY s.id) FROM (
   SELECT id,name,display_name,body_region,exercise_type,movement_pattern,training_focus,
     description,instructions,tips,image_path,difficulty,exercise_family,tracking_modes,movement_side
   FROM public.exercises
 ) s),
 'dedicated', (SELECT json_agg(d ORDER BY d.id) FROM (
   SELECT r.*,CASE WHEN e.id IS NOT NULL THEN json_build_object('name',e.name) END AS equipment
   FROM public.routine_catalogue_exercises r LEFT JOIN public.equipment e ON e.id=r.equipment_id
 ) d),
 'equipment', (SELECT json_agg(e ORDER BY e.id) FROM (
   SELECT id,name,description FROM public.equipment
 ) e),
 'equipmentView', (SELECT json_agg(e ORDER BY e.name,e.id) FROM (
   SELECT id,name,category,description,locations,exercise_count FROM public.equipment_catalog_v2
 ) e),
 'links', (SELECT json_agg(l ORDER BY l.exercise_id,l.equipment_id) FROM (
   SELECT exercise_id,equipment_id FROM public.exercise_equipment
 ) l),
 'back', (SELECT json_agg(b ORDER BY b.exercise_id,b.muscle_id) FROM (
   SELECT exercise_id,muscle_id,priority FROM public.exercise_muscles
   WHERE muscle_id IN ('M02','M12','M13') AND priority='primary'
 ) b)
);
ROLLBACK;
