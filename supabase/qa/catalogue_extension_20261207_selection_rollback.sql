-- Run one environment at a time. This compares the same synthetic context and seed.
begin;
set local lock_timeout = '4s';
set local statement_timeout = '65s';
set local idle_in_transaction_session_timeout = '90s';

create temporary table qa_cases on commit drop as
select * from (values
  ('00000000-0000-0000-0000-000000120611'::uuid,'beginner', 'HOME',30,'normal','General Fitness','Full Body','MAINTAIN',null,null,'[]'::jsonb),
  ('00000000-0000-0000-0000-000000120612'::uuid,'intermediate','BOX',45,'normal','Conditioning','Full Body','MAINTAIN',null,null,
    '[{"equipment_id":"E10","quantity":1},{"equipment_id":"E04","quantity":1},{"equipment_id":"E26","quantity":1}]'::jsonb),
  ('00000000-0000-0000-0000-000000120613'::uuid,'advanced','GYM',60,'normal','Strength','Upper','MAINTAIN',null,'GYM_STRENGTH',
    '[{"equipment_id":"E03","quantity":2,"inventory_mode":"fixed_load","load_kg":8},{"equipment_id":"E08","quantity":1},{"equipment_id":"E14","quantity":1},{"equipment_id":"E31","quantity":1},{"equipment_id":"E32","quantity":1}]'::jsonb),
  ('00000000-0000-0000-0000-000000120614'::uuid,'intermediate','OUTDOOR',25,'low','Conditioning','Full Body','DELOAD','ROAD','OUTDOOR_CONDITIONING','[]'::jsonb)
) as setting(profile,level,env,minutes,readiness,focus,region,intent,surface,mode,inventory)
where env=current_setting('ugerod.extension_qa_environment',true);

do $preflight$
begin
  if (select count(*) from pg_temp.qa_cases) <> 1 then
    raise exception 'Choisir exactement un environnement de recette';
  end if;
  if exists (select 1 from pg_temp.qa_cases c join auth.users u
             on u.id=c.profile or u.email='qa-selection-v2-' || lower(c.env) || '@example.invalid')
    or exists (select 1 from pg_temp.qa_cases c join public.profiles p on p.id=c.profile)
    or exists (select 1 from public.exercises where id ~ '^EXQVV0[1-6]$') then
    raise exception 'Une référence de test existe déjà, annulation de la transaction';
  end if;
end $preflight$;

insert into auth.users (id,instance_id,aud,role,email,created_at,updated_at)
select profile,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
       'qa-selection-v2-' || lower(env) || '@example.invalid',now(),now() from pg_temp.qa_cases;
insert into public.profiles (id,weight,subscription_tier,experience)
select profile,75,'PREMIUM',level::public.experience_level from pg_temp.qa_cases
on conflict (id) do update set weight=excluded.weight, subscription_tier=excluded.subscription_tier, experience=excluded.experience;

create function pg_temp.catalogue_plan(c pg_temp.qa_cases, iteration integer) returns jsonb language plpgsql
as $plan$
declare
  dose_minutes integer := c.minutes + (iteration % 3 - 1) * 5;
  recovery text := case when iteration % 4=0 then 'low' else c.readiness end;
  target text := case when c.env='GYM' and iteration % 3=1 then 'Full Body' else c.region end;
  plan jsonb;
begin
  perform setseed((iteration - 5) / 10.0);
  perform set_config('ugerod.session_environment',c.env,true);
  perform set_config('ugerod.session_surface',coalesce(c.surface,''),true);
  if c.env in ('HOME','BOX') then
    plan := public.c4_plan_full_session_v2(c.profile,c.focus,dose_minutes,recovery,target,c.intent,
              '{}'::text[],c.inventory,4,'Intermédiaire',6,'c4-final-default');
  elsif c.env='GYM' then
    plan := public.gym_plan_session_v2(c.profile,c.focus,dose_minutes,recovery,target,c.intent,
              '{}'::text[],c.inventory,c.mode,'CLASSIC_SETS',4,'Intermédiaire',6,'c4-final-default');
  else
    plan := public.outdoor_plan_session_v4(c.profile,dose_minutes,recovery,c.focus,target,c.intent,
              '{}'::text[],c.inventory,null,c.surface,c.mode,false,true,false,4,'Intermédiaire',6);
  end if;
  return jsonb_build_object('status',plan->>'status',
    'reason',plan->>'reason_code',
    'exercises',coalesce((
      select jsonb_agg(jsonb_build_object('id',e.id,'block',b->>'block_key','pattern',e.movement_pattern,'family',e.exercise_family,
        'equipment_ok',public.exercise_equipment_compatible(e.id,c.inventory)) order by block_index, exercise_index)
      from jsonb_array_elements(coalesce(plan->'blocks','[]'::jsonb)) with ordinality as blocks(b,block_index)
      cross join lateral jsonb_array_elements(coalesce(b->'exercises','[]'::jsonb)) with ordinality as items(x,exercise_index)
      join public.exercises e on e.id=coalesce(x->>'exercise_id',x->>'id')
    ),'[]'::jsonb));
end $plan$;

create temporary view qa_selection_trial as
select c.env,n,pg_temp.catalogue_plan(c,n) as plan
from pg_temp.qa_cases c cross join generate_series(1,8) n;

create temporary table qa_selection_results on commit drop as
select 'reference' phase,env,n,plan from pg_temp.qa_selection_trial;

\ir ../qualification/20261206180156_catalogue_extension_referentiels_v1.sql
\ir ../qualification/20261206180658_catalogue_extension_associations_v1.sql

insert into pg_temp.qa_selection_results select 'anatomie',env,n,plan from pg_temp.qa_selection_trial;

-- Stress test six equal-weight alternatives in one movement pattern. Their IDs
-- are synthetic and their sports parameters belong to the existing analogues.
create temporary table qa_variants on commit drop as
select 'EXQVV' || lpad(n::text,2,'0') id,case when n<=4 then 'EX009' else 'GYM001' end analogue
from generate_series(1,6) n;

insert into public.exercises
select (jsonb_populate_record(null::public.exercises, to_jsonb(e) ||
        jsonb_build_object('id',v.id,'name','QA '||v.id,'display_name','QA '||v.id))).*
from pg_temp.qa_variants v join public.exercises e on e.id=v.analogue;

insert into public.exercise_muscles (exercise_id,muscle_id,priority)
select v.id,m.muscle_id,m.priority from pg_temp.qa_variants v join public.exercise_muscles m on m.exercise_id=v.analogue;

insert into public.exercise_equipment (exercise_id,equipment_id)
select v.id,m.equipment_id from pg_temp.qa_variants v join public.exercise_equipment m on m.exercise_id=v.analogue;

insert into pg_temp.qa_selection_results select 'variantes',env,n,plan from pg_temp.qa_selection_trial;

select env,phase,count(*) as generations,count(*) filter (where plan->>'status'='READY') as pretes,
       count(*) filter (where plan->>'status'='READY' and jsonb_array_length(plan->'exercises')=0) as extraction_vide,
       sum(jsonb_array_length(plan->'exercises')) as exercices,
       sum(jsonb_array_length(jsonb_path_query_array(plan,'$.exercises[*] ? (@.block != "unlock" && @.block != "warmup" && @.block != "warm_up")'))) as exercices_hors_preparation,
       sum(jsonb_array_length(jsonb_path_query_array(plan,'$.exercises[*] ? (@.pattern == "Push Horizontal" && @.block != "unlock" && @.block != "warmup" && @.block != "warm_up")'))) as poussees_horizontales_hors_preparation,
       sum(jsonb_array_length(jsonb_path_query_array(plan,'$.exercises[*] ? (@.id starts with "EXQVV")'))) as variantes_retenues,
       sum(jsonb_array_length(jsonb_path_query_array(plan,'$.exercises[*] ? (@.equipment_ok == false)'))) as materiel_incompatible,
       jsonb_agg(jsonb_build_object('cas',n,'plan',plan) order by n) preuves
from pg_temp.qa_selection_results group by env,phase order by env,phase;

rollback;
