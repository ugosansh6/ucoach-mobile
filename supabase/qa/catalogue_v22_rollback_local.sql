\set ON_ERROR_STOP on
begin;
do $local$
begin
  if inet_server_addr() is not null or current_database() !~ '^ugerod_v22_fixture(_[a-z0-9]+)?$' then
    raise exception 'Cette recette exige une base de travail isolée via un socket Unix.';
  end if;
  if not exists (
    select 1 from ugerod_private.catalogue_v22_function_backups
    where installed_hash=md5(pg_get_functiondef(signature::regprocedure))
  ) then raise exception 'Aucune définition installée pour tester le retour arrière'; end if;
end $local$;

-- The fixture recreates tables independently of the remote ACL. Mirror the
-- read access used by the invoker RPCs and exercise the new policies as that role.
grant select on public.session_engine_policy,public.exercise_muscles to authenticated;
set local role authenticated;
do $v22_off$
begin
  if exists(select 1 from catalogue_v22.profiles)
     or exists(select 1 from public.catalogue_exercise_muscles_v22('RTN_HIGH_PLANK',true))
     or not exists(select 1 from public.catalogue_exercise_muscles_v22('EX_C03') where muscle_id='M12') then
    raise exception 'La vue de qualification est exposée avant activation';
  end if;
end $v22_off$;
reset role;

update public.session_engine_policy
set config=jsonb_set(config,'{catalogue_muscles_v22}',jsonb_build_object('enabled_from','2001-01-02T00:00:00Z'),true)
where policy_key='c4-final-default';

set local role authenticated;
do $v22_on$
begin
  if (select count(*) from catalogue_v22.profiles)<>401
     or exists(select 1 from catalogue_v22.profiles where id='EX555')
     or not exists(select 1 from public.catalogue_exercise_muscles_v22('EX574') where muscle_id='M02' and priority='primary')
     or not exists(select 1 from public.catalogue_exercise_muscles_v22('EX585') where muscle_id='M17' and priority='primary') then
    raise exception 'La lecture qualifiée ne respecte pas les autorisations';
  end if;
end $v22_on$;
reset role;

\ir ../qualification/catalogue_v22_rollback.sql

do $v22_reversed$
begin
  if catalogue_v22.active_at()
     or exists(select 1 from ugerod_private.catalogue_v22_function_backups
                where md5(pg_get_functiondef(signature::regprocedure))<>md5(original_sql))
     or (select count(*) from public.exercises)<>360
     or (select count(*) from public.routine_catalogue_exercises)<>42
     or (select md5(string_agg(exercise_id||':'||muscle_id||':'||priority,',' order by exercise_id collate "C",muscle_id collate "C"))
         from public.exercise_muscles) is distinct from 'b29b128fcc20c54b02daf6ab805e141c' then
    raise exception 'Le retour arrière n’a pas restauré le comportement de référence';
  end if;
end $v22_reversed$;

rollback;

do $v22_fingerprint$
begin
  if catalogue_v22.active_at() or exists(select 1 from ugerod_private.catalogue_v22_function_backups
                where md5(pg_get_functiondef(signature::regprocedure))<>installed_hash) then
    raise exception 'La recette du retour arrière a persisté';
  end if;
  raise notice 'Autorisations, restauration des fonctions et contrôle après ROLLBACK : OK';
end $v22_fingerprint$;
