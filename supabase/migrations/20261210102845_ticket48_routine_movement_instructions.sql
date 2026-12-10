-- #48. Consignes de geste pour les seules fiches PHYSIO historiques sans instructions.
-- Références de geste et vérification dans docs/audits/catalogue-2026-12-06/CAT48-BIBLIOTHEQUE.md.
update public.routine_catalogue_exercises as routine
set instructions = guidance.instructions
from (values
  ('RTN_ANKLE_PUMPS', $steps$1. Assieds-toi ou allonge-toi, la jambe posée sur un support.
2. Ramène les orteils vers le tibia, puis pointe doucement le pied dans l’autre sens.
3. Garde la jambe immobile pendant le mouvement.$steps$),
  ('RTN_HEEL_SLIDE', $steps$1. Allonge-toi sur le dos, la jambe étendue et le talon posé.
2. Fais glisser le talon vers les fesses pour plier le genou sans décoller le talon du support.
3. Fais glisser le talon dans l’autre sens pour revenir à la position de départ.$steps$),
  ('RTN_QUAD_SET', $steps$1. Allonge-toi, la jambe étendue et soutenue.
2. Contracte l’avant de la cuisse en appuyant doucement l’arrière du genou vers le support.
3. Relâche la cuisse en gardant la jambe posée.$steps$),
  ('RTN_SEATED_KNEE_EXTENSION', $steps$1. Assieds-toi sur une chaise stable, les cuisses soutenues et le buste droit.
2. Soulève un pied en dépliant le genou, en gardant la cuisse sur l’assise.
3. Replie le genou et repose doucement le pied.$steps$),
  ('RTN_SHOULDER_PENDULUM', $steps$1. Penche légèrement le buste, pose une main sur un appui stable et laisse pendre l’autre bras.
2. Déplace doucement ton poids pour faire osciller le bras relâché d’avant en arrière ou d’un côté à l’autre.$steps$),
  ('RTN_SIDE_LYING_HIP_ABDUCTION', $steps$1. Allonge-toi sur le côté. Plie la jambe du dessous pour te stabiliser et tends celle du dessus.
2. Soulève la jambe du dessus sur le côté en gardant le bassin stable, sans faire pivoter le pied vers le plafond.
3. Redescends la jambe lentement.$steps$),
  ('RTN_SUPPORTED_CALF_RAISE', $steps$1. Tiens-toi debout, les pieds à plat, les mains posées sur un appui stable.
2. Soulève les deux talons pour monter sur l’avant des pieds.
3. Redescends lentement jusqu’à reposer les talons.$steps$),
  ('RTN_SUPPORTED_SINGLE_LEG_BALANCE', $steps$1. Place-toi debout à côté d’un appui stable et pose une main dessus.
2. Transfère ton poids sur une jambe et décolle l’autre pied du sol en gardant le buste droit.
3. Repose le pied en gardant l’appui à portée de main.$steps$)
) as guidance(id, instructions)
where routine.id = guidance.id
  and routine.categories = array['PHYSIO']::text[]
  and (routine.instructions is null or btrim(routine.instructions) = '');
