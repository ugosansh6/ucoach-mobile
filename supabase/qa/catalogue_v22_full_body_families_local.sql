\set ON_ERROR_STOP on
begin;
do $local$
begin
  if inet_server_addr() is not null or current_database() !~ '^ugerod_v22_fixture(_[a-z0-9]+)?$' then
    raise exception 'Cette recette exige une base de travail isolée via un socket Unix.';
  end if;
  if catalogue_v22.active_at() then raise exception 'La recette doit démarrer hors activation'; end if;
end $local$;

\set athlete '00000000-0000-0000-0000-000000220001'
select set_config('request.jwt.claim.sub',:'athlete',true) as fixture_user \gset
select set_config('ugerod.session_environment','HOME',true) as fixture_environment \gset
select set_config('ugerod.session_anchor_date','2026-12-08',true) as anchor_date \gset

insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
values(:'athlete','00000000-0000-0000-0000-000000000000','authenticated','authenticated','v22-families@example.invalid',now(),now());
insert into public.profiles(id,weight,subscription_tier,experience) values(:'athlete',75,'PREMIUM','beginner');

update public.session_engine_policy
set config=jsonb_set(config,'{catalogue_muscles_v22}',jsonb_build_object('enabled_from','2001-01-02T00:00:00Z'),true)
where policy_key='c4-final-default';

do $family_case$
declare
  u uuid:=auth.uid();
  configuration_jit text:=current_setting('jit');
  plan jsonb;
  wod jsonb;
  families text[];
  simulated jsonb;
  measured integer;
begin
  perform setseed(-0.6);
  plan:=public.c4_plan_full_session_v2(u,'General Fitness',30,'normal','Full Body','MAINTAIN','{}','[]',
    4,'Intermédiaire',6,'c4-final-default');
  if plan->>'status' is distinct from 'READY' then raise exception 'Le cas Full Body n’est plus disponible'; end if;
  if plan::text ~ '_c4_shared_composition_repair_pool|_c4_return_repair_pool' then
    raise exception 'Le plan final expose les données temporaires de réparation';
  end if;
  select b->'exercises' into strict wod from jsonb_array_elements(plan->'blocks') b where b->>'block_key'='wod';
  select array_agg(distinct e.exercise_family) into families
  from jsonb_array_elements(wod) x join public.exercises e on e.id=x->>'exercise_id';
  if (families @> array['Push','Pull']) is not true
     or plan#>>'{architecture,full_body_balance,after,missing_count}' is distinct from '0'
     or catalogue_v22.wod_family_repeat_count(wod)<>0 then
    raise exception 'La réparation Full Body a perdu l’équilibre régional ou la diversité des familles';
  end if;
  if exists(select 1 from jsonb_array_elements(wod) x
            where not public.exercise_equipment_compatible(x->>'exercise_id','[]'))
     or not exists(select 1 from jsonb_array_elements(wod) x where x->>'exercise_id'='EX406')
     or public.exercise_equipment_compatible('EX070','[]') is not false then
    raise exception 'Le scénario sans matériel a sélectionné une alternative indisponible';
  end if;

  simulated:=public.simulate_session_engine_c2_raw_mechanic_policy_shadow_v1(u,'Conditioning',35,'normal',
    'Full Body','MAINTAIN','{}','[]',4,'Intermédiaire',8);
  if jsonb_array_length(simulated->'candidate_sessions')=0 then raise exception 'Plus de candidat C2 de conditionnement'; end if;
  for wod in select value from jsonb_array_elements(simulated->'candidate_sessions') loop
    select coalesce(max(occurrences),1)::integer into measured
    from (select count(*) occurrences
          from jsonb_array_elements(wod->'exercises') x
          cross join lateral catalogue_v22.exposure_links(x->>'exercise_id',statement_timestamp()) e
          where e.priority='primary' group by e.muscle_id) muscle_counts;
    if (wod#>>'{session_components,max_primary_muscle_overlap}')::integer is distinct from measured then
      raise exception 'C2 a utilisé des cibles visuelles dans l’exposition musculaire';
    end if;
  end loop;
  if current_setting('jit') is distinct from configuration_jit then
    raise exception 'Le réglage JIT a quitté le périmètre des fonctions C2';
  end if;
  raise notice 'Diversité Maison, tirage compatible, exposition locale C2 et périmètre JIT : OK';
end $family_case$;
rollback;
