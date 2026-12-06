-- Compare the current C4 contracts with and without the four synthetic candidates.
begin;
set local lock_timeout = '4s';
set local statement_timeout = '55s';

create temporary table qa_catalogue_environments on commit drop as
select * from (values
  ('00000000-0000-0000-0000-000000120611'::uuid,'beginner', 'HOME',30,'normal','General Fitness','Full Body','MAINTAIN',null,null,'[]'::jsonb),
  ('00000000-0000-0000-0000-000000120612'::uuid,'intermediate','BOX',45,'normal','Conditioning','Full Body','MAINTAIN',null,null,
    '[{"equipment_id":"E10","quantity":1},{"equipment_id":"E04","quantity":1},{"equipment_id":"E26","quantity":1}]'::jsonb),
  ('00000000-0000-0000-0000-000000120613'::uuid,'advanced','GYM',60,'normal','Strength','Lower','MAINTAIN',null,'GYM_STRENGTH',
    '[{"equipment_id":"E03","quantity":2,"inventory_mode":"fixed_load","load_kg":8},{"equipment_id":"E10","quantity":1},{"equipment_id":"E08","quantity":1},{"equipment_id":"E32","quantity":1},{"equipment_id":"E34","quantity":1}]'::jsonb),
  ('00000000-0000-0000-0000-000000120614'::uuid,'intermediate','OUTDOOR',25,'low','Conditioning','Full Body','DELOAD','ROAD','OUTDOOR_CONDITIONING','[]'::jsonb)
) as scenarios(profile,level,env,minutes,readiness,focus,region,intent,surface,mode,inventory);

insert into auth.users (id,instance_id,aud,role,email,created_at,updated_at)
select profile,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
       'qa-catalogue-env-' || lower(env) || '@example.invalid',now(),now()
from pg_temp.qa_catalogue_environments;
insert into public.profiles (id,weight,subscription_tier,experience)
select profile,75,'PREMIUM',level::public.experience_level from pg_temp.qa_catalogue_environments
on conflict (id) do update set weight=excluded.weight, subscription_tier=excluded.subscription_tier, experience=excluded.experience;

create temporary view qa_catalogue_generation_report as
select env,level,public.qa_generation_case_v1(profile,env,minutes,readiness,focus,region,intent,array[]::text[],inventory,surface,mode,6) as result
from pg_temp.qa_catalogue_environments;

create temporary table qa_catalogue_generation_before on commit drop as
select * from pg_temp.qa_catalogue_generation_report;

\ir catalogue_extension_20261206_fixture.sql

with compared as materialized (select * from pg_temp.qa_catalogue_generation_report)
select a.env,a.level,a.result as avant,b.result as avec_pilote,
       not ((a.result->>'pass')::boolean and not (b.result->>'pass')::boolean) as sans_regression_detectee
from pg_temp.qa_catalogue_generation_before a join compared b using (env)
order by a.env;

rollback;
