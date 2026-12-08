\set ON_ERROR_STOP on
begin;
do $local$
begin
  if inet_server_addr() is not null or current_database() !~ '^ugerod_v22_fixture(_[a-z0-9]+)?$' then
    raise exception 'Cette recette exige une base de travail isolée via un socket Unix.';
  end if;
end $local$;

create temp table catalogue_before on commit drop as
select (select count(*) from public.exercises) sport,
       (select count(*) from public.routine_catalogue_exercises) routines,
       (select md5(string_agg(exercise_id||':'||muscle_id||':'||priority,',' order by exercise_id,muscle_id))
        from public.exercise_muscles) fingerprint;

do $inactive$
begin
  if catalogue_v22.active_at() then raise exception 'Le référentiel doit démarrer en qualification'; end if;
  if (select count(*) from catalogue_v22.profiles where exercise_id is not null) <> 360
     or (select count(*) from catalogue_v22.profiles where routine_exercise_id is not null) <> 42
     or (select count(*) from catalogue_v22.associations) <> 1253 then
    raise exception 'Le chargement des propositions est incomplet';
  end if;
  if (select array_agg(id order by id) from catalogue_v22.profiles where review_status='BLOCKED_EXPLICIT')
    is distinct from array['EX555'] then raise exception 'La réserve d’exécution du J-Hook doit être conservée'; end if;
  if exists(select 1 from public.catalogue_exercise_muscles_v22('RTN_HIGH_PLANK',true)) then
    raise exception 'Une routine non activée est exposée';
  end if;
end $inactive$;

create temp table old_exposure on commit drop as
select public.c4_wod_primary_muscle_concentration_v1('[{"exercise_id":"EX148"},{"exercise_id":"EX149"},{"exercise_id":"EX150"}]') report;

update public.session_engine_policy
set config=jsonb_set(config,'{catalogue_muscles_v22}',jsonb_build_object('enabled_from','2001-01-02T00:00:00Z'),true)
where policy_key='c4-final-default';

do $profile_checks$
declare
  report jsonb;
  targets text[];
  local_ids text[];
  routine_id text;
begin
  if not catalogue_v22.active_at() then raise exception 'Le contexte de qualification n’est pas actif'; end if;
  if not exists(select 1 from public.catalogue_exercise_muscles_v22('EX_C03') where muscle_id='M08' and priority='primary') then
    raise exception 'Le rôle visuel du fessier dans le Superman est perdu';
  end if;
  select target_ids into targets from catalogue_v22.report_target('EX_C03',statement_timestamp());
  if targets is distinct from array['M12'] then raise exception 'Le rôle anatomique a remplacé la priorité du Superman'; end if;
  select array_agg(muscle_id order by muscle_id) into local_ids
  from catalogue_v22.exposure_links('EX_C03',statement_timestamp()) where priority='primary';
  if local_ids is distinct from array['M08','M12'] then raise exception 'Le Superman doit exposer deux muscles principaux'; end if;

  report:=public.c4_wod_primary_muscle_concentration_v1('[{"exercise_id":"EX148"},{"exercise_id":"EX149"},{"exercise_id":"EX150"}]');
  if report->>'status' <> 'WITHIN_BUDGET' or (report->>'dominant_count')::int <> 0 then
    raise exception 'Le cardio entre dans la concentration locale : %',report;
  end if;
  if catalogue_v22.concentration('[{"exercise_id":"EX148"},{"exercise_id":"EX149"},{"exercise_id":"EX150"}]','2001-01-01')
     is distinct from (select old.report from old_exposure old) then raise exception 'L’ancien diagnostic a changé'; end if;
  report:=public.c4_wod_primary_muscle_concentration_v1('[{"exercise_id":"EX531"},{"exercise_id":"EX488"},{"exercise_id":"EX517"}]');
  if report->>'dominant_primary_muscle_id' <> 'M08' or (report->>'dominant_count')::int <> 3 then
    raise exception 'La concentration fessiers multi-primaire n’a pas été détectée : %',report;
  end if;

  if exists(select 1 from catalogue_v22.exposure_links('EX519',statement_timestamp(),true)) then
    raise exception 'Une cible d’étirement est devenue une exposition';
  end if;
  if exists(select 1 from catalogue_v22.exposure_links('EX135',statement_timestamp(),false) where muscle_id='M13')
     or not exists(select 1 from catalogue_v22.exposure_links('EX135',statement_timestamp(),true) where muscle_id='M13') then
    raise exception 'La mobilité active doit rester conditionnelle à la dose';
  end if;
  if not exists(select 1 from catalogue_v22.exposure_links('EX585',statement_timestamp()) where muscle_id='M17' and priority='primary') then
    raise exception 'La préhension doit être exposée dans la suspension passive';
  end if;
  if not exists(select 1 from public.catalogue_exercise_muscles_v22('EX037') where muscle_id='M18' and priority='secondary') then
    raise exception 'Les adducteurs du goblet squat sont absents';
  end if;
  select p.routine_exercise_id into strict routine_id
  from catalogue_v22.profiles p join catalogue_v22.associations a on a.profile_id=p.id
  where p.routine_exercise_id is not null and a.muscle_id='M19' order by p.routine_exercise_id limit 1;
  if not exists(select 1 from public.catalogue_exercise_muscles_v22(routine_id,true) where muscle_id='M19')
     or exists(select 1 from public.exercises e where e.id=routine_id) then
    raise exception 'Le tibial antérieur de la routine doit rester séparé du catalogue sportif';
  end if;

  if exists (
    (select muscle_id,priority from public.catalogue_exercise_muscles_v22('EX555')
     except select muscle_id::text,priority::text from public.exercise_muscles where exercise_id='EX555')
    union all
    (select muscle_id::text,priority::text from public.exercise_muscles where exercise_id='EX555'
     except select muscle_id,priority from public.catalogue_exercise_muscles_v22('EX555'))
  ) then raise exception 'Le J-Hook ne conserve plus ses associations historiques'; end if;

  select array_agg(muscle_id order by muscle_id) into local_ids
  from catalogue_v22.exposure_links('EX574',statement_timestamp()) where priority='primary';
  select target_ids into targets from catalogue_v22.report_target('EX574',statement_timestamp());
  if local_ids is distinct from array['M02','M13','M17']
     or targets is distinct from array['M02','M13','M17']
     or exists(select 1 from public.catalogue_exercise_muscles_v22('EX574') where muscle_id='M08')
     or not exists(select 1 from public.catalogue_exercise_muscles_v22('EX574') where muscle_id='M10' and priority='secondary')
     or public.exercise_equipment_compatible('EX574','[]') is not false
     or public.exercise_equipment_compatible('EX574','[{"equipment_id":"E24","quantity":1}]') is not true then
    raise exception 'Le profil du tirage manuel ne correspond pas à l’exécution confirmée';
  end if;

  if (select count(*) from public.exercises) <> (select sport from catalogue_before)
     or (select count(*) from public.routine_catalogue_exercises) <> (select routines from catalogue_before)
     or (select md5(string_agg(exercise_id||':'||muscle_id||':'||priority,',' order by exercise_id,muscle_id)) from public.exercise_muscles)
        is distinct from (select fingerprint from catalogue_before) then raise exception 'Le catalogue initial a été modifié'; end if;
  raise notice 'V2.2 rôles visuels, cibles, concentration, dose conditionnelle, M17–M19, réserves et patrimoine : OK';
end $profile_checks$;

rollback;
