-- V2.3 exercise data projection. The driver supplies v23_payload and starts
-- a transaction before invoking this file. This is outside the migration path.
do $preflight$
declare
  payload jsonb := (select bundle from pg_temp.v23_payload);
begin
  if inet_server_addr() is not null or current_database() <> 'ugerod_v22_fixture_resolved' then
    raise exception 'La qualification V2.3 exige le PostgreSQL V2.2 isolé sur socket Unix.';
  end if;
  if payload->>'baseline' <> 'a805217039394c1ddd5bd6e80da4fee41a814748'
      or to_regclass('catalogue_v22.profiles') is null
      or jsonb_array_length(payload->'items') <> 88
      or (select count(*) from public.exercises) <> 360
      or (select count(*) from public.routine_catalogue_exercises) <> 42
      or (select count(*) from catalogue_v22.profiles) <> 402 then
    raise exception 'La base de qualification ne correspond pas à la référence V2.2.';
  end if;
  if exists (
    select 1 from jsonb_array_elements(payload->'items') i(item)
    where exists(select 1 from public.exercises e where e.id=i.item->>'id')
       or exists(select 1 from public.routine_catalogue_exercises r where r.id=i.item->>'id')
  ) or exists (
    select 1 from jsonb_to_recordset(payload->'equipment') e(id text,name text)
    join public.equipment original on original.id=e.id or original.name=e.name
  ) or exists (
    select 1 from jsonb_to_recordset(payload->'patterns') p(id text,name text)
    join public.movement_patterns original on original.id=p.id or original.name=p.name
  ) then
    raise exception 'Collision avec un exercice, un matériel ou un pattern historique.';
  end if;
end $preflight$;

create temp table v23_items (
  id text primary key,
  source_number integer not null unique,
  item jsonb not null,
  library_open boolean not null default false,
  manual_open boolean not null default false,
  coach_open boolean not null default false
) on commit drop;

insert into pg_temp.v23_items(id,source_number,item)
select item->>'id',(item->>'number')::integer,item
from pg_temp.v23_payload cross join lateral jsonb_array_elements(bundle->'items') i(item);

insert into public.equipment(id,name,category,description)
select e.id,e.name,e.category,e.description from pg_temp.v23_payload
cross join lateral jsonb_to_recordset(bundle->'equipment')
  e(id text,name text,category text,description text);

insert into public.equipment_locations(equipment_id,location_key,display_order)
select e.id,l.location,300+substring(e.id from 2)::integer
from pg_temp.v23_payload cross join lateral jsonb_to_recordset(bundle->'equipment') e(id text,locations text[])
cross join lateral unnest(e.locations) l(location);

insert into public.movement_patterns(id,name,description)
select p.id,p.name,p.description from pg_temp.v23_payload
cross join lateral jsonb_to_recordset(bundle->'patterns') p(id text,name text,description text);

insert into public.exercises(
  id,name,display_name,description,instructions,tips,exercise_type,difficulty,technical_complexity,
  movement_pattern,exercise_family,body_region,training_focus,equipment_requirement,
  fatigue_score,cardio_score,joint_impact,stability_requirement,mobility_requirement,energy_system,
  movement_side,starting_position,transition_cost,selection_weight,usable_for,home_friendly,
  prescription_type,tracking_modes,tabata_eligible,warmup_eligible,warmup_only,wod_role
)
select i.id,i.item->>'name_en',i.item->>'name_fr',i.item->>'description',i.item->>'instructions',i.item->>'tips',
  s.exercise_type,s.difficulty,s.technical_complexity,s.movement_pattern,s.exercise_family,s.body_region,
  s.training_focus,s.equipment_requirement,s.fatigue_score,s.cardio_score,s.joint_impact,s.stability_requirement,
  s.mobility_requirement,s.energy_system,s.movement_side,s.starting_position,s.transition_cost,s.selection_weight,
  array[]::text[],s.home_friendly,s.prescription_type,s.tracking_modes,false,false,false,'prep_only'
from pg_temp.v23_items i
cross join lateral jsonb_to_record(i.item->'sport') s(
  exercise_type text,difficulty text,technical_complexity integer,movement_pattern text,exercise_family text,
  body_region text,training_focus text,equipment_requirement text,fatigue_score integer,cardio_score integer,
  joint_impact integer,stability_requirement integer,mobility_requirement integer,energy_system text,
  movement_side text,starting_position text,transition_cost integer,selection_weight integer,home_friendly boolean,
  prescription_type text,tracking_modes text[]
)
where i.item->>'kind'='sport';

insert into public.routine_catalogue_exercises(
  id,name_fr,name_en,categories,body_region,area,family,difficulty,description,instructions,
  equipment_id,equipment_optional,tracking_modes,movement_side
)
select i.id,i.item->>'name_fr',i.item->>'name_en',r.categories,r.body_region,r.area,r.family,r.difficulty,
  i.item->>'description',i.item->>'instructions',r.equipment_id,r.equipment_optional,r.tracking_modes,r.movement_side
from pg_temp.v23_items i
cross join lateral jsonb_to_record(i.item->'routine') r(
  categories text[],body_region text,area text,family text,difficulty text,equipment_id text,
  equipment_optional boolean,tracking_modes text[],movement_side text
)
where i.item->>'kind'='routine';

insert into public.exercise_equipment_requirements_v2(
  exercise_id,option_group,equipment_id,min_quantity,is_optional
)
select i.id,r.option_group,r.equipment_id,r.min_quantity,r.is_optional
from pg_temp.v23_items i
cross join lateral jsonb_to_recordset(i.item#>'{sport,requirements}')
  r(option_group smallint,equipment_id text,min_quantity smallint,is_optional boolean);

-- A flat inventory for detail facets only. All safety and eligibility checks
-- continue to use the complete option groups above.
insert into public.exercise_equipment(exercise_id,equipment_id)
select distinct r.exercise_id,r.equipment_id
from public.exercise_equipment_requirements_v2 r join pg_temp.v23_items i on i.id=r.exercise_id
union
select i.id,'E00' from pg_temp.v23_items i
where i.item->>'kind'='sport' and i.item#>>'{sport,equipment_requirement}'<>'required';

insert into public.exercise_load_semantics(
  exercise_id,equipment_id,load_scope,expected_implement_count,symmetric_load
)
select i.id,s.equipment_id,s.load_scope,s.expected_implement_count,s.symmetric_load
from pg_temp.v23_items i
cross join lateral jsonb_to_record(case when jsonb_typeof(i.item#>'{sport,load}')='object'
  then i.item#>'{sport,load}' end)
  s(equipment_id text,load_scope text,expected_implement_count smallint,symmetric_load boolean)
where s.equipment_id is not null;

insert into public.exercise_environment_compatibility(exercise_id,environment_code,compatibility,reason_code,source)
select i.id,e.key,e.value,'V23_EXPLICIT_EQUIPMENT','CATALOGUE_V23_QUALIFICATION'
from pg_temp.v23_items i cross join lateral jsonb_each_text(i.item->'environments') e
where i.item->>'kind'='sport';

insert into public.exercise_environment_requirements(exercise_id,requirement_key,reason)
select i.id,r.key,'Conditions d’exécution du mouvement à vérifier dans ce lieu.'
from pg_temp.v23_items i cross join lateral jsonb_array_elements_text(i.item#>'{sport,environment_requirements}') r(key);

create temp view v23_associations as
select i.id,a.muscle_id,a.visual_role,a.target_priority,a.relative_importance,a.exposure_policy
from pg_temp.v23_items i
cross join lateral jsonb_to_recordset(i.item#>'{profile,associations}')
  a(muscle_id text,visual_role text,target_priority boolean,relative_importance text,exposure_policy text);

insert into public.exercise_muscles(exercise_id,muscle_id,priority)
select i.id,a.muscle_id,a.visual_role
from pg_temp.v23_items i join pg_temp.v23_associations a on a.id=i.id
where i.item->>'kind'='sport';

insert into catalogue_v22.profiles(
  id,exercise_id,routine_exercise_id,nature,review_status,anatomical_primary_ids,selection_target_ids,
  effective_primary_ids,effective_secondary_ids,conditional_primary_ids,conditional_secondary_ids
)
select i.id,case when i.item->>'kind'='sport' then i.id end,
  case when i.item->>'kind'='routine' then i.id end,i.item#>>'{profile,nature}',i.item#>>'{profile,review_status}',
  x.anatomical,x.targets,x.effective_primary,x.effective_secondary,x.conditional_primary,x.conditional_secondary
from pg_temp.v23_items i
cross join lateral (
  select array(select a.muscle_id from pg_temp.v23_associations a where a.id=i.id and a.visual_role='primary') anatomical,
    array(select jsonb_array_elements_text(i.item#>'{profile,selection_target_ids}')) targets,
    array(select a.muscle_id from pg_temp.v23_associations a where a.id=i.id and a.visual_role='primary'
      and a.exposure_policy='effective_dose') effective_primary,
    array(select a.muscle_id from pg_temp.v23_associations a where a.id=i.id and a.visual_role='secondary'
      and a.exposure_policy='effective_dose') effective_secondary,
    array(select a.muscle_id from pg_temp.v23_associations a where a.id=i.id and a.visual_role='primary'
      and a.exposure_policy='conditional_dose') conditional_primary,
    array(select a.muscle_id from pg_temp.v23_associations a where a.id=i.id and a.visual_role='secondary'
      and a.exposure_policy='conditional_dose') conditional_secondary
) x;

insert into catalogue_v22.associations(profile_id,muscle_id,visual_role,target_priority,relative_importance,exposure_policy)
select id,muscle_id,visual_role,target_priority,relative_importance,exposure_policy from pg_temp.v23_associations;

-- Preserve the existing exclusion policy. Use the affected joints from the
-- chosen analogues plus zones with an explicit anatomical link. The union is
-- conservative and scoped to new exercises during this qualification.
insert into public.exercise_body_zones(exercise_id,body_zone_id,involvement,source)
with muscular_zones as (
  select a.id, case
    when a.muscle_id='M01' then 'chest'
    when a.muscle_id in ('M02','M13') then 'upper_back_neck'
    when a.muscle_id='M03' then 'shoulder'
    when a.muscle_id in ('M04','M05') then 'arm_elbow'
    when a.muscle_id='M06' then 'quadriceps'
    when a.muscle_id='M07' then 'hamstring'
    when a.muscle_id in ('M08','M14','M18') then 'hip_glute_groin'
    when a.muscle_id in ('M09','M19') then 'calf_shin'
    when a.muscle_id in ('M10','M11') then 'core_abdomen'
    when a.muscle_id='M12' then 'lower_back'
    when a.muscle_id='M17' then 'forearm_wrist_hand'
    end as zone
  from pg_temp.v23_associations a join pg_temp.v23_items i on i.id=a.id
  where i.item->>'kind'='sport'
), analogous_zones as (
  select i.id,z.body_zone_id from pg_temp.v23_items i
  cross join lateral jsonb_array_elements_text(i.item#>'{sport,analogue_ids}') a(id)
  join public.exercise_body_zones z on z.exercise_id=a.id
)
select distinct id,zone,'primary','catalogue_v23_qualification'
from (
  select id,zone from muscular_zones where zone is not null
  union all
  select id,body_zone_id from analogous_zones
) zones;

-- The three channels can be opened independently, only in this connection.
-- History and detail continue to resolve by stable ID.
create temp view v23_library as
select e.* from public.exercises e left join pg_temp.v23_items i using(id)
where coalesce(i.library_open,true);

create temp view v23_manual as
select e.* from public.exercises e left join pg_temp.v23_items i using(id)
where coalesce(i.manual_open,true);

create temp view v23_routine_library as
select r.* from public.routine_catalogue_exercises r left join pg_temp.v23_items i using(id)
where coalesce(i.library_open,true);

create function pg_temp.v23_project_coach()
returns integer language plpgsql set search_path = '' as $$
declare
  affected integer;
begin
  update public.exercises e
  set usable_for=case when active.enabled then s.usable_for else array[]::text[] end,
      warmup_eligible=active.enabled and s.warmup,
      warmup_only=active.enabled and s.warmup_only,
      warmup_role=case when active.enabled and s.warmup then s.warmup_role end,
      warmup_intensity=case when active.enabled and s.warmup then s.warmup_intensity end,
      wod_role=case when active.enabled then s.wod_role else 'prep_only' end
  from pg_temp.v23_items i
  cross join lateral jsonb_to_record(i.item->'sport') s(
    usable_for text[],warmup boolean,warmup_only boolean,warmup_role text,warmup_intensity smallint,
    wod_role text,coach_mode text
  )
  cross join lateral (select i.coach_open and s.coach_mode in (
    'CANDIDAT_APRES_RECETTE','WARMUP_APRES_RECETTE'
  ) as enabled) active
  where i.id=e.id and i.item->>'kind'='sport';
  get diagnostics affected=row_count;
  return affected;
end $$;
