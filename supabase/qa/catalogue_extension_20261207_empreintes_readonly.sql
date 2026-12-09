-- Read-only fingerprint before or after a catalogue qualification transaction.
select
  (select count(*) from public.exercises) as sportifs,
  (select count(*) from public.routine_catalogue_exercises) as routines,
  (select count(*) from public.exercise_muscles) as associations,
  (select count(*) from public.muscles) as groupes,
  (select md5(string_agg(to_jsonb(e)::text,',' order by e.id)) from public.exercises e) as exercices_hash,
  (select md5(string_agg(to_jsonb(e)::text,',' order by e.id)) from public.equipment e) as materiel_hash,
  (select md5(string_agg(to_jsonb(e)::text,',' order by e.id)) from public.muscles e) as muscles_hash,
  (select md5(string_agg(to_jsonb(e)::text,',' order by e.exercise_id,e.muscle_id,e.priority))
   from public.exercise_muscles e) as associations_hash,
  (select count(*) from public.exercises where id like 'EXQVV%' or id like 'EXQX%') as fixtures_exercices,
  (select count(*) from auth.users where id in (
     '00000000-0000-0000-0000-000000120611','00000000-0000-0000-0000-000000120612',
     '00000000-0000-0000-0000-000000120613','00000000-0000-0000-0000-000000120614')) as fixtures_auth,
  (select count(*) from public.profiles where id in (
     '00000000-0000-0000-0000-000000120611','00000000-0000-0000-0000-000000120612',
     '00000000-0000-0000-0000-000000120613','00000000-0000-0000-0000-000000120614')) as fixtures_profils,
  (select max(version) from supabase_migrations.schema_migrations) as migration;
