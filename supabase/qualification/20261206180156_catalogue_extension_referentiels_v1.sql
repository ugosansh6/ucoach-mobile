-- Draft catalogue release prepared for the owner review. Keep out of the automatic migration path.
-- This file is also run twice inside the DEV qualification transaction.
do $catalogue_extension$
declare
  additions_muscles constant jsonb := '[
    {"id":"M17","name":"Avant-bras"},
    {"id":"M18","name":"Adducteurs"},
    {"id":"M19","name":"Tibial antérieur"}
  ]';
  additions_equipment constant jsonb := '[
    {"id":"E53","name":"Machine tractions et dips assistés","category":"Machine","description":"Machine guidée avec contrepoids réglable et plateforme de soutien. Plus le contrepoids est élevé, plus l’assistance augmente."},
    {"id":"E54","name":"Trap Bar","category":"Poids libre","description":"Barre hexagonale chargée de disques compatibles. Vérifie la position des poignées et le poids à vide de la barre."},
    {"id":"E55","name":"Ancrage Landmine","category":"Accessoire","description":"Pivot conçu pour recevoir la barre. Vérifie sa fixation, la compatibilité de la barre et la présence de la poignée requise."},
    {"id":"E56","name":"GHD","category":"Machine","description":"Banc Glute Ham Developer avec soutien réglable et maintien des pieds."},
    {"id":"E57","name":"Barre EZ","category":"Poids libre","description":"Barre coudée. Si elle est chargeable, utilise des disques compatibles."},
    {"id":"E58","name":"Pupitre à biceps","category":"Support","description":"Pupitre stable qui soutient les bras pendant un curl."},
    {"id":"E59","name":"Wrist Roller","category":"Accessoire","description":"Poignée à enrouleur avec sangle ou corde et dispositif de fixation de la charge."},
    {"id":"E60","name":"Belt Squat","category":"Machine","description":"Poste de squat avec transmission de la charge par une ceinture adaptée."},
    {"id":"E61","name":"Pendulum Squat","category":"Machine","description":"Machine de squat à levier pendulaire et trajectoire guidée."},
    {"id":"E62","name":"Stair Climber","category":"Cardio","description":"Machine à marches continues. Seules les mesures effectivement fournies sont utilisables."},
    {"id":"E63","name":"Vélo elliptique","category":"Cardio","description":"Appareil elliptique. La présence de poignées mobiles et les métriques disponibles dépendent du modèle."},
    {"id":"E64","name":"Ancrage bas pour élastique","category":"Support","description":"Point bas stable conçu pour recevoir la tension d’un élastique."},
    {"id":"E65","name":"Mur d’appui","category":"Support","description":"Mur rigide, dégagé et adapté à un appui du corps. Une cible verticale seule ne couvre pas ce besoin."},
    {"id":"E66","name":"Disques compatibles","category":"Poids libre","description":"Disques dont le diamètre et la fixation sont compatibles avec la barre choisie. La tenue en pince doit être qualifiée séparément."},
    {"id":"E67","name":"Leg Curl assis","category":"Machine","description":"Machine de flexion du genou en position assise, avec siège et maintien des cuisses réglables."},
    {"id":"E68","name":"Banc Seal Row","category":"Support","description":"Banc horizontal stable dont la hauteur et le dégagement permettent un tirage en appui poitrine avec les bras tendus."}
  ]';
  renamed_muscles constant jsonb := '[
    ["M02","Grand Dorsal","Grands dorsaux"],
    ["M03","Deltoïdes","Épaules"],
    ["M10","Sangle abdominale","Abdominaux"],
    ["M13","Trapèzes","Haut du dos — trapèzes et rhomboïdes"],
    ["M14","Psoas","Psoas / fléchisseurs de hanche"],
    ["M15","Mobilité Globale","Mobilité globale"],
    ["M16","Cardio-vasculaire","Cardiovasculaire"]
  ]';
begin
  if exists (
    select 1 from jsonb_array_elements(renamed_muscles) as label(value)
    left join public.muscles m on m.id=label.value->>0
    where m.id is null or m.name not in (label.value->>1,label.value->>2)
  ) then
    raise exception 'Libellés historiques différents du relevé DEV';
  end if;

  if exists (
    select 1 from jsonb_to_recordset(additions_muscles) as proposed(id text, name text)
    join public.muscles m on m.id = proposed.id or lower(m.name) = lower(proposed.name)
    where (m.id, m.name, m.semantic_type, m.local_fatigue_eligible)
      is distinct from (proposed.id, proposed.name, 'local_muscle'::text, true)
  ) then
    raise exception 'Collision avec les groupes musculaires du catalogue';
  end if;

  if exists (
    select 1 from jsonb_to_recordset(additions_equipment) as proposed(id text, name text, category text, description text)
    join public.equipment e on e.id = proposed.id or lower(e.name) = lower(proposed.name)
    where (e.id, e.name, e.category, e.description)
      is distinct from (proposed.id, proposed.name, proposed.category, proposed.description)
  ) then
    raise exception 'Collision avec le matériel du catalogue';
  end if;

  insert into public.muscles (id, name, semantic_type, local_fatigue_eligible)
  select id, name, 'local_muscle', true from jsonb_to_recordset(additions_muscles) as proposed(id text, name text)
  on conflict (id) do nothing;

  update public.muscles m set name=label.value->>2
  from jsonb_array_elements(renamed_muscles) as label(value)
  where m.id=label.value->>0 and m.name=label.value->>1;

  insert into public.equipment (id, name, category, description)
  select id, name, category, description
  from jsonb_to_recordset(additions_equipment) as proposed(id text, name text, category text, description text)
  on conflict (id) do nothing;
end $catalogue_extension$;
