set local lock_timeout='3s';
set local statement_timeout='120s';

create temp view v23_sport as
select i.*,e.usable_for,e.warmup_eligible,e.tracking_modes,e.prescription_type,e.movement_side,e.equipment_requirement
from pg_temp.v23_items i join public.exercises e using(id);

create temp view v23_inventory_options as
select e.id,r.option_group,jsonb_agg(jsonb_build_object(
  'equipment_id',r.equipment_id,'quantity',r.min_quantity,'inventory_mode','non_load'
) order by r.equipment_id) inventory
from pg_temp.v23_sport e join public.exercise_equipment_requirements_v2 r on r.exercise_id=e.id
where not r.is_optional group by e.id,r.option_group;

create temp view v23_full_inventory as
select jsonb_agg(jsonb_build_object('equipment_id',e.id,'quantity',2,'inventory_mode','non_load')) inventory
from public.equipment e;

create temp table v23_gate_evidence(phase text primary key,library integer,manual integer,routines integer,coach integer)
on commit drop;

create function pg_temp.v23_gate_sample(p_phase text) returns void language sql set search_path = '' as $$
  insert into pg_temp.v23_gate_evidence
  select p_phase,(select count(*) from pg_temp.v23_library),(select count(*) from pg_temp.v23_manual),
    (select count(*) from pg_temp.v23_routine_library),
    (select count(*) from pg_temp.v23_sport where cardinality(usable_for)>0 or warmup_eligible);
$$;

select pg_temp.v23_gate_sample('fermé');
update pg_temp.v23_items set library_open=true;
select pg_temp.v23_gate_sample('bibliothèque');
update pg_temp.v23_items set library_open=false,manual_open=item->>'kind'='sport';
select pg_temp.v23_gate_sample('manuel');
update pg_temp.v23_items set library_open=false,manual_open=false,coach_open=true;
select pg_temp.v23_project_coach();
select pg_temp.v23_gate_sample('coach');

do $invariants$
begin
  if (select count(*) from public.exercises)<>443
     or (select count(*) from public.routine_catalogue_exercises)<>47
     or (select count(*) from catalogue_v22.profiles)<>490
     or exists(select 1 from public.exercises where id like 'RTN\_%' escape '\') then
    raise exception 'Périmètre du catalogue incohérent';
  end if;
  if exists (
    select 1 from jsonb_to_recordset((select bundle->'mapping' from pg_temp.v23_payload))
      m(catalogue_id text,other_existing_ids text[],decision text)
    cross join lateral unnest(array[m.catalogue_id]||m.other_existing_ids) d(id)
    where m.decision='REUTILISER'
      and not exists(select 1 from public.exercises e where e.id=d.id)
      and not exists(select 1 from public.routine_catalogue_exercises r where r.id=d.id)
  ) then raise exception 'Un identifiant réutilisé est absent'; end if;

  if exists (
    select 1 from pg_temp.v23_sport s
    where not exists(select 1 from public.exercise_body_zones z where z.exercise_id=s.id)
      or (s.equipment_requirement='required'
        and not exists(select 1 from pg_temp.v23_inventory_options v where v.id=s.id))
      or (s.equipment_requirement='required' and public.exercise_equipment_compatible(s.id,'[]'))
  ) then raise exception 'Métadonnée de sécurité ou de matériel obligatoire absente'; end if;
  if exists(select 1 from pg_temp.v23_inventory_options o where not public.exercise_equipment_compatible(o.id,o.inventory))
    then raise exception 'Un groupe de matériel complet est refusé'; end if;

  if exists (
    select 1 from pg_temp.v23_items i join catalogue_v22.profiles p using(id)
    where array['M15','M16'] &&
      (p.effective_primary_ids||p.effective_secondary_ids||p.conditional_primary_ids||p.conditional_secondary_ids)
      or (i.item->>'kind'='routine' and cardinality(p.effective_primary_ids||p.effective_secondary_ids
             ||p.conditional_primary_ids||p.conditional_secondary_ids)>0)
  ) then raise exception 'Exposition locale non attendue'; end if;

  if exists (
    select 1 from pg_temp.v23_sport s
    where (s.item#>>'{sport,coach_mode}' in ('MANUEL_INITIAL','BLOQUE_RECETTE_SPECIFIQUE')
      and (cardinality(s.usable_for)>0 or s.warmup_eligible))
      or (s.warmup_eligible and s.usable_for<>array['Warm-up']::text[])
  ) then raise exception 'Une réserve a été rendue éligible au coach'; end if;

  if (select count(*) from pg_temp.v23_gate_evidence g join (
      values ('fermé',360,360,42,0),('bibliothèque',443,360,47,0),
        ('manuel',360,443,42,0),('coach',360,360,42,50)
    ) x(phase,library,manual,routines,coach) using(phase,library,manual,routines,coach)) <> 4 then
    raise exception 'Indépendance de la visibilité incorrecte';
  end if;

  if exists (
    select 1 from jsonb_to_recordset((select bundle->'analogues' from pg_temp.v23_payload))
    a(id text,energy_system text,technical_complexity integer,fatigue_score integer,cardio_score integer,
      joint_impact integer,stability_requirement integer,mobility_requirement integer,
      transition_cost integer,selection_weight integer)
    left join public.exercises e using(id)
    where row(a.energy_system,a.technical_complexity,a.fatigue_score,a.cardio_score,a.joint_impact,
              a.stability_requirement,a.mobility_requirement,a.transition_cost,a.selection_weight)
      is distinct from
      row(e.energy_system,e.technical_complexity,e.fatigue_score,e.cardio_score,e.joint_impact,
              e.stability_requirement,e.mobility_requirement,e.transition_cost,e.selection_weight)
  ) then raise exception 'Les valeurs observées des analogues ont divergé'; end if;
end $invariants$;

create temp table v23_gear_checks on commit drop as
select n,label,expected,public.exercise_equipment_compatible(i.id,inventory::jsonb) actual
from (values
 (8,'Glisse sans sol adapté',false,'[{"equipment_id":"E73","quantity":1}]'),
 (8,'Glisse, option complète',true,'[{"equipment_id":"E73","quantity":1},{"equipment_id":"E74","quantity":1}]'),
 (6,'Nordic avec partenaire déclaré',true,'[{"equipment_id":"E72","quantity":1}]'),
 (25,'Pas de déduction boucle depuis les élastiques',false,'[{"equipment_id":"E05","quantity":1}]'),
 (26,'Contrepoids sans fonction traction',false,'[{"equipment_id":"E53","quantity":1},{"equipment_id":"E96","quantity":1}]'),
 (27,'Contrepoids avec fonction dip',true,'[{"equipment_id":"E53","quantity":1},{"equipment_id":"E96","quantity":1}]'),
 (63,'Tapis sans inclinaison',false,'[{"equipment_id":"E27","quantity":1}]'),
 (75,'Deux poulies sans deux poignées',false,'[{"equipment_id":"E28","quantity":1},{"equipment_id":"E85","quantity":1},{"equipment_id":"E82","quantity":1}]'),
 (75,'Une machine double et deux poignées',true,'[{"equipment_id":"E28","quantity":1},{"equipment_id":"E85","quantity":1},{"equipment_id":"E82","quantity":2}]'),
 (77,'Barre droite compatible à charge fixe',true,'[{"equipment_id":"E58","quantity":1},{"equipment_id":"E97","quantity":1}]'),
 (77,'Barre EZ chargeable sans disques',false,'[{"equipment_id":"E58","quantity":1},{"equipment_id":"E98","quantity":1}]'),
 (85,'Kettlebell sans banc',false,'[{"equipment_id":"E04","quantity":1}]'),
 (101,'Deux haltères inégaux',false,'[{"equipment_id":"E03","quantity":1,"inventory_mode":"fixed_load","load_kg":8},{"equipment_id":"E03","quantity":1,"inventory_mode":"fixed_load","load_kg":12},{"equipment_id":"E11","quantity":1}]'),
 (101,'Deux haltères égaux avec marche',true,'[{"equipment_id":"E03","quantity":2,"inventory_mode":"fixed_load","load_kg":8},{"equipment_id":"E21","quantity":1}]'),
 (111,'Presse sans capacité unilatérale',false,'[{"equipment_id":"E32","quantity":1}]')
) fixtures(n,label,expected,inventory) join pg_temp.v23_items i on i.source_number=n;

do $gear$
begin
  if (select count(*) from pg_temp.v23_gear_checks)<>15
    or exists(select 1 from pg_temp.v23_gear_checks where actual is distinct from expected) then
    raise exception 'La matrice de matériel n’est pas conforme.';
  end if;
end $gear$;

-- Produce exact prescription outputs on three synthetic levels, with the
-- first valid equipment option, without fabricated training history.
create temp table v23_level_profiles(level text primary key,id uuid unique) on commit drop;
insert into pg_temp.v23_level_profiles values
 ('beginner','00000000-0000-0000-0000-000000230001'),
 ('intermediate','00000000-0000-0000-0000-000000230002'),
 ('advanced','00000000-0000-0000-0000-000000230003');
insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
select id,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',level||'@example.invalid',now(),now()
from pg_temp.v23_level_profiles;
insert into public.profiles(id,weight,subscription_tier,experience)
select id,75,'PREMIUM',level::public.experience_level from pg_temp.v23_level_profiles;

create temp table v23_prescriptions on commit drop as
with trials as materialized (
  select e.id,e.source_number,e.prescription_type,e.tracking_modes,e.movement_side,l.level,
    public.c2_solver_prescription(
      l.id,e.id,
      jsonb_build_object('density',jsonb_build_object('score',50),'readiness',jsonb_build_object('band','normal')),
      case when e.warmup_eligible then 'WARMUP'
        when e.item#>'{sport,usable_for}' ? 'STRENGTH' then 'STRENGTH'
        else 'CIRCUIT' end,
      'MAINTAIN',coalesce(inventory,'[]')
    ) dose
  from pg_temp.v23_sport e cross join pg_temp.v23_level_profiles l
  left join lateral (select inventory from pg_temp.v23_inventory_options v where v.id=e.id order by option_group limit 1) v on true
)
select t.*,case
  when source_number in (63,64,65) and (
    coalesce((dose->>'duration_seconds_max')::int,0)<300 or dose ?| array['distance_meters_min','reps_min']
  ) then 'Cardio continu indisponible sur cette route'
  when source_number in (26,27) and
    (not (dose->'tracking_modes' ? 'assistance') or dose ? 'load_kg') then 'Contrat assistance incomplet'
  when prescription_type in ('time','time_hold','isometric') and
    (not (dose ?& array['duration_seconds_min','duration_seconds_max']) or dose ?| array['distance_meters_min','reps_min'])
    then 'Durée attendue'
  when prescription_type='distance' and not (dose ?& array['distance_meters_min','distance_meters_max']) then 'Distance attendue'
  when 'reps'=any(tracking_modes) and not (dose ?& array['reps_min','reps_max']) then 'Répétitions attendues'
  when movement_side='Unilateral' and dose ? 'reps_min' and dose->>'reps_semantics' is distinct from 'per_side'
    then 'Répétitions par côté attendues'
  when movement_side='Unilateral' and dose ? 'duration_seconds_min' and dose->>'duration_semantics' is distinct from 'per_side'
    then 'Durée par côté attendue'
  when movement_side='Alternating' and coalesce(dose->>'reps_semantics','total')<>'total' then 'Total alterné attendu'
  else null end as issue
from trials t;

-- Record the actual pool before a planner chooses exercises, with matched
-- context restrictions, including a declared knee limitation.
create temp table v23_candidates on commit drop as
with contexts(label,environment,role,zone_ids) as (
  values ('Maison','HOME','STRENGTH',array[]::text[]),('Box','BOX','WOD',array[]::text[]),
  ('Salle','GYM','STRENGTH',array[]::text[]),('Extérieur','OUTDOOR','WOD',array[]::text[]),
  ('Échauffement','HOME','Warm-up',array[]::text[]),('Genou','HOME','STRENGTH',array['knee'])
)
select c.label,c.environment,c.role,c.zone_ids,e.exercise_id,e.exercise_family,e.movement_pattern
from contexts c cross join pg_temp.v23_full_inventory n
cross join lateral public.session_hard_gate_candidates(c.zone_ids,n.inventory,c.role,5,'Avancé') e
join pg_temp.v23_items i on i.id=e.exercise_id and i.item->'environments' ? c.environment;

-- A strength-only movement with unique available equipment should be admitted
-- to a strength pool even when the WOD route must reject it.
select set_config('ugerod.session_environment','GYM',true) as environment \gset
create temp table v23_strength_route on commit drop as
select r.role,i.source_number,i.id,p.candidate_score,p.prescription_simulation as dose
from (values ('STRENGTH'),('WOD')) r(role)
cross join lateral public.c2_candidate_pool_v2(
  '00000000-0000-0000-0000-000000230002','Strength',45,'normal','Lower','MAINTAIN',array[]::text[],
  '[{"equipment_id":"E54","quantity":1},{"equipment_id":"E66","quantity":1}]',
  r.role,4,'Intermédiaire',30) p
join pg_temp.v23_items i on i.id=p.exercise_id;

do $strength_role$
begin
  if not exists(select 1 from pg_temp.v23_strength_route where source_number=31 and role='STRENGTH')
     or exists(select 1 from pg_temp.v23_strength_route where role='WOD') then
    raise exception 'La Trap Bar doit être accessible au pool de renforcement et rester hors du WOD.';
  end if;
end $strength_role$;

create temp table v23_side_counts on commit drop as
select fixtures.n,fixtures.quantity,fixtures.expected,
 (public.c3_unit_estimate(i.id,fixtures.dose::jsonb)->>fixtures.unit)::numeric * 3 as actual
from (values
 (13,30,180,'duration_seconds_total','{"duration_seconds_min":30,"duration_seconds_max":30,"duration_semantics":"per_side","execution_side_mode":"successive"}'),
 (101,6,36,'reps_total','{"reps_min":6,"reps_max":6,"reps_semantics":"per_side"}'),
 (86,12,36,'reps_total','{"reps_min":12,"reps_max":12,"reps_semantics":"total","execution_side_mode":"alternating"}')
) fixtures(n,quantity,expected,unit,dose) join pg_temp.v23_items i on i.source_number=fixtures.n;

do $sides$
begin
  if exists(select 1 from pg_temp.v23_side_counts where actual is distinct from expected)
    or (select count(*) from pg_temp.v23_side_counts)<>3 then
    raise exception 'Le volume physique calculé par C3 diffère de la prescription.';
  end if;
  if exists(select 1 from pg_temp.v23_prescriptions where source_number=13 and issue is not null) then
    raise exception 'Le maintien unilatéral n’a pas basculé en durée par côté.';
  end if;
end $sides$;

-- Explicit probe of an existing machine block. These three exercises remain
-- excluded from every actual benchmark pool and from the release projection.
select set_config('ugerod.session_environment','GYM',true) as environment \gset
update public.exercises e set usable_for=array['WOD']::text[],wod_role='wod'
from pg_temp.v23_items i where i.id=e.id and i.source_number in (63,64,65);
create temp table v23_cardio_probes on commit drop as
with trials as materialized (
  select i.source_number,i.id,d.minutes,l.readiness,public.gym_build_cardio_block_v2(
    '00000000-0000-0000-0000-000000230001',30,d.minutes,l.readiness,'MAINTAIN',array[]::text[],
    v.inventory,5,'Avancé','Full Body') block
  from pg_temp.v23_items i join pg_temp.v23_inventory_options v on v.id=i.id
  cross join (values (5),(10),(15)) d(minutes) cross join (values ('low'),('normal')) l(readiness)
  where i.source_number in (63,64,65)
)
select source_number,id,minutes,readiness,block->>'mechanic' as mechanic,
  block#>>'{exercises,0,exercise_id}' as selected,
  block#>>'{mechanic_json,parameters,duration_seconds}' as duration_seconds
from trials;
select pg_temp.v23_project_coach();

select jsonb_build_object(
  'scope',(select jsonb_build_object(
    'sports',count(*) filter(where item->>'kind'='sport'),'routines',count(*) filter(where item->>'kind'='routine'),
    'new_equipment',(select jsonb_array_length(bundle->'equipment') from pg_temp.v23_payload),
    'new_equipment_locations',(select count(*) from public.equipment_locations l
      join jsonb_to_recordset((select bundle->'equipment' from pg_temp.v23_payload)) e(id text) on l.equipment_id=e.id),
    'equipment_links',(select count(*) from public.exercise_equipment l join pg_temp.v23_items i on i.id=l.exercise_id),
    'equipment_rules',(select count(*) from public.exercise_equipment_requirements_v2 l join pg_temp.v23_items i on i.id=l.exercise_id),
    'load_contracts',(select count(*) from public.exercise_load_semantics l join pg_temp.v23_items i on i.id=l.exercise_id),
    'environment_compatibility',(select count(*) from public.exercise_environment_compatibility l join pg_temp.v23_items i on i.id=l.exercise_id),
    'environment_requirements',(select count(*) from public.exercise_environment_requirements l join pg_temp.v23_items i on i.id=l.exercise_id),
    'safety_zones',(select count(*) from public.exercise_body_zones l join pg_temp.v23_items i on i.id=l.exercise_id),
    'v22_associations',(select count(*) from pg_temp.v23_associations),
    'sport_associations',(select count(*) from public.exercise_muscles l join pg_temp.v23_items i on i.id=l.exercise_id),
    'analogue_compared',76,
    'environment_groups',(select count(*) from pg_temp.v23_inventory_options)
  ) from pg_temp.v23_items),
  'visibility',(select jsonb_agg(to_jsonb(g) order by g.phase) from pg_temp.v23_gate_evidence g),
  'equipment_checks',(select jsonb_agg(to_jsonb(g) order by g.n,g.label) from pg_temp.v23_gear_checks g),
  'side_counts',(select jsonb_agg(to_jsonb(s) order by s.n) from pg_temp.v23_side_counts s),
  'cardio_probes',(select jsonb_agg(to_jsonb(c) order by c.source_number,c.minutes,c.readiness) from pg_temp.v23_cardio_probes c),
  'strength_route',(select jsonb_agg(to_jsonb(s) order by s.role,s.source_number) from pg_temp.v23_strength_route s),
  'prescriptions',(select jsonb_agg(to_jsonb(p) order by p.source_number,p.level) from pg_temp.v23_prescriptions p),
  'eligible_counts',(select jsonb_object_agg(label,qty) from (
    select label,count(*) qty from pg_temp.v23_candidates group by label
  ) x),
  'candidate_ids',(select jsonb_agg(to_jsonb(c) order by c.label,c.exercise_id) from pg_temp.v23_candidates c)
);
