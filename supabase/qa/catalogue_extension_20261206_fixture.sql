-- Référentiels et données synthétiques à utiliser dans une transaction annulée.
\ir ../qualification/20261206180156_catalogue_extension_referentiels_v1.sql
\ir ../qualification/20261206180156_catalogue_extension_referentiels_v1.sql
\ir ../qualification/20261206180658_catalogue_extension_associations_v1.sql
\ir ../qualification/20261206180658_catalogue_extension_associations_v1.sql

insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at) values
('00000000-0000-0000-0000-000000120601','00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-catalogue-20261206-01@example.invalid',now(),now()),
('00000000-0000-0000-0000-000000120602','00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-catalogue-20261206-02@example.invalid',now(),now());

insert into public.profiles (id, weight, subscription_tier, experience) values
('00000000-0000-0000-0000-000000120601',80,'PREMIUM','advanced'),
('00000000-0000-0000-0000-000000120602',68,'FREE','beginner')
on conflict (id) do update set weight=excluded.weight, subscription_tier=excluded.subscription_tier, experience=excluded.experience;

with rows(id, analogue, name, display_name, description, instructions, tips, family, pattern, region, side, starting_position, prescription_type, tracking_modes) as (
  values
    ('EXQ120603','EX009','Decline Push-up','Pompes pieds surélevés','Pompe avec les pieds sur un support surélevé.','1. Place les pieds sur un support stable et les mains au sol.' || chr(10) || '2. Descends en fléchissant les coudes.' || chr(10) || '3. Repousse le sol.','Garde le tronc gainé.','Push','Push Horizontal','Upper','Bilateral','Plank','reps_standard',array['reps']),
    ('EXQ120605','EX095','Wall Sit','Chaise contre un mur','Maintien isométrique en position de squat contre un mur.','1. Appuie le dos contre le mur.' || chr(10) || '2. Descends à une flexion confortable.' || chr(10) || '3. Maintiens la position.','Garde les pieds à plat et respire.','Squat','Squat','Lower','Bilateral','Standing','isometric',array['time']),
    ('EXQ120621','GYM011','Band Triceps Pushdown','Extension triceps élastique','Extension des coudes contre un élastique ancré en hauteur.','1. Fixe l’élastique en hauteur.' || chr(10) || '2. Tends les bras en gardant les coudes près du corps.' || chr(10) || '3. Reviens sous contrôle.','Vérifie l’ancrage haut.','Push','Elbow Extension','Upper','Bilateral','Standing','reps_standard',array['reps']),
    ('EXQ1206101','EX153','Dumbbell Step-up','Step-up haltères','Montée sur box avec haltères.','1. Tiens les haltères le long du corps.' || chr(10) || '2. Pose un pied entier sur la box.' || chr(10) || '3. Monte puis redescends sous contrôle.','Garde la box stable et utilise chaque jambe.','Lunge','Step','Lower','Unilateral','Standing','reps_unilateral',array['reps','load','rpe'])
)
insert into public.exercises (
  id,name,display_name,description,instructions,tips,exercise_type,difficulty,technical_complexity,
  exercise_family,movement_pattern,body_region,training_focus,movement_side,starting_position,
  equipment_requirement,fatigue_score,cardio_score,joint_impact,stability_requirement,mobility_requirement,
  energy_system,transition_cost,selection_weight,usable_for,home_friendly,prescription_type,tracking_modes,
  wod_role,notes
)
select r.id,r.name,r.display_name,r.description,r.instructions,r.tips,
  'strength',a.difficulty,a.technical_complexity,r.family,r.pattern,r.region,'Strength',r.side,r.starting_position,
  'required',a.fatigue_score,a.cardio_score,a.joint_impact,a.stability_requirement,a.mobility_requirement,
  a.energy_system,a.transition_cost,a.selection_weight,array['STRENGTH'],true,r.prescription_type,r.tracking_modes,
  'adaptation','Qualification sous rollback uniquement'
from rows r join public.exercises a on a.id=r.analogue;

insert into public.exercise_equipment_requirements_v2 (exercise_id,option_group,equipment_id,min_quantity) values
  ('EXQ120603',1,'E08',1),('EXQ120603',2,'E10',1),
  ('EXQ120605',1,'E65',1),('EXQ120621',1,'E05',1),('EXQ120621',1,'E52',1),
  ('EXQ1206101',1,'E03',2),('EXQ1206101',1,'E10',1);
insert into public.exercise_equipment (exercise_id,equipment_id)
select exercise_id,equipment_id from public.exercise_equipment_requirements_v2 where exercise_id like 'EXQ1206%';
insert into public.exercise_band_resistance_profiles (exercise_id,semantics) values ('EXQ120621','resistance');
insert into public.exercise_load_semantics (exercise_id,equipment_id,load_scope,expected_implement_count,symmetric_load)
values ('EXQ1206101','E03','per_implement',2,true);
insert into public.exercise_muscles (exercise_id,muscle_id,priority) values
  ('EXQ120603','M01','primary'),('EXQ120603','M05','primary'),('EXQ120603','M03','secondary'),
  ('EXQ120605','M06','primary'),('EXQ120605','M08','secondary'),('EXQ120605','M10','secondary'),
  ('EXQ120621','M05','primary'),
  ('EXQ1206101','M06','primary'),('EXQ1206101','M08','primary'),('EXQ1206101','M07','secondary'),('EXQ1206101','M10','secondary');
