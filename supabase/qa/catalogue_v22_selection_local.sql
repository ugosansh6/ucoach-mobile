\set ON_ERROR_STOP on
begin;
do $local$
begin
  if inet_server_addr() is not null or current_database() !~ '^ugerod_v22_fixture(_[a-z0-9]+)?$' then
    raise exception 'Cette recette exige une base de travail isolée via un socket Unix.';
  end if;
  if catalogue_v22.active_at() then raise exception 'La recette doit démarrer hors activation'; end if;
end $local$;

\set athlete '00000000-0000-0000-0000-000000220200'
\set session_id '00000000-0000-0000-0000-000000220201'
\set warmup_id '00000000-0000-0000-0000-000000220202'
\set strength_id '00000000-0000-0000-0000-000000220203'
\set wod_id '00000000-0000-0000-0000-000000220204'

insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
values(:'athlete','00000000-0000-0000-0000-000000000000','authenticated','authenticated','v22-selection@example.invalid',now(),now());
insert into public.profiles(id,weight,subscription_tier,experience) values(:'athlete',75,'PREMIUM','advanced');
select set_config('request.jwt.claim.sub',:'athlete',true);
select set_config('ugerod.session_environment','GYM',true);
insert into public.user_equipment_inventory(user_id,equipment_id,inventory_mode,quantity,load_kg)
values(:'athlete','E03','fixed_load',2,8);
-- When replayed with V2.3 and FLOW-01, this is a Salle fixture.
do $venue_fixture$
begin
  if to_regprocedure('public.resolve_user_equipment_inventory(uuid,text[],text,text)') is not null then
    insert into public.user_environment_equipment_presets(user_id,environment_code,equipment_id,quantity)
    values(auth.uid(),'GYM','E03',2);
  end if;
end $venue_fixture$;

insert into public.workout_sessions(id,user_id,planned_environment_code,status,readiness,focus,duration_minutes,target_region,
  progression_intent,available_equipment,expected_stimulus_json,mechanic_json)
select :'session_id',:'athlete','GYM','generated','normal','Strength',45,'Full Body','MAINTAIN',array[e.name],
  public.build_session_stimulus_target('Strength',45,'normal','Full Body','MAINTAIN','c1-default'),
  '{"mechanic_key":"CIRCUIT","wod_budget_minutes":15}'
from public.equipment e where e.id='E03';

insert into public.workout_session_exercises(id,session_id,exercise_id,exercise_name,block_key,position,solver_decision_json, prescription_json)
select sid::uuid,:'session_id',e.id,e.name,block,1,coalesce(metadata,'{}'),
  '{"sets":3,"reps_min":6,"reps_max":10,"execution_target_reps":8}'
from (values (:'warmup_id','EXW015','warmup',null::jsonb),(:'strength_id','GYM008','strength','{"module_code":"STRENGTH"}'),
  (:'wod_id','EX009','wod',null)) x(sid,id,block,metadata)
join public.exercises e on e.id=x.id;
insert into public.workout_session_exercises(session_id,exercise_id,exercise_name,block_key,position,prescription_json)
select :'session_id',e.id,e.name,'wod',x.position,'{"reps_min":6,"reps_max":10,"execution_target_reps":8}'
from (values ('EX033',2),('EX406',3)) x(id,position) join public.exercises e on e.id=x.id;

create temp table selection_before on commit drop as
select public.week_composer_manual_exercise_v1('EX033','{"sets":3,"reps_min":6,"reps_max":10}',
  '{"reps":8,"rest_seconds":40}','STRENGTH','SETS_REPS') manual,
  public.gym_strength_swap_candidate_v1(:'athlete',:'strength_id','equivalent','{}','EX586') strength,
  public.c4_non_wod_swap_candidate_v3_base(:'athlete',:'warmup_id','equivalent','{}','EXW016') warmup,
  public.c4_wod_swap_candidate_v3_base(:'athlete',:'wod_id','equivalent','{}','EX307') wod;

do $gates$
declare
  saved text;
  inv jsonb;
  zones text[];
  ids text[]:=array['EX009','EX033','EX406','EX586',null,'EX586'];
  baseline text[];
  upgraded text[];
begin
  select original_sql into strict saved from ugerod_private.catalogue_v22_function_backups
  where signature='public.session_hard_gate_candidates(text[],jsonb,text,integer,text)';
  execute replace(saved,'FUNCTION public.session_hard_gate_candidates(', 'FUNCTION pg_temp.v22_original_gate(');
  foreach inv in array array['[]'::jsonb,'[{"equipment_id":"E03","quantity":2,"inventory_mode":"fixed_load","load_kg":8}]'::jsonb,
    '[{"equipment_id":"E03","quantity":1,"inventory_mode":"fixed_load","load_kg":8},{"equipment_id":"E03","quantity":1,"inventory_mode":"fixed_load","load_kg":10}]'::jsonb] loop
    foreach zones slice 1 in array array[array[null::text],array['KNEE'],array['SHOULDER']] loop
      select array_agg(exercise_id order by exercise_id) into baseline
      from pg_temp.v22_original_gate(zones,inv,'WOD',4,'Intermédiaire');
      select array_agg(exercise_id order by exercise_id) into upgraded
      from public.session_hard_gate_candidates(zones,inv,'WOD',4,'Intermédiaire');
      if upgraded is distinct from baseline then raise exception 'Le filtre catalogue a changé'; end if;
      select array_agg(exercise_id order by exercise_id) into upgraded
      from public.session_hard_gate_candidates_for_exercises(zones,inv,'WOD',4,'Intermédiaire',ids);
      if upgraded is distinct from (select array_agg(id order by id) from unnest(baseline) ids_old(id) where id=any(ids)) then
        raise exception 'Le filtre de station a changé';
      end if;
      if exists(select 1 from public.session_hard_gate_candidates_for_exercises(zones,inv,'WOD',4,'Intermédiaire','{}')) then
        raise exception 'Un filtre vide ne doit proposer aucun exercice';
      end if;
    end loop;
  end loop;
end $gates$;

update public.session_engine_policy
set config=jsonb_set(config,'{catalogue_muscles_v22}',jsonb_build_object('enabled_from','2001-01-02T00:00:00Z'),true)
where policy_key='c4-final-default';

do $checks$
declare
  u uuid:=auth.uid();
  old selection_before%rowtype;
  result jsonb;
  gear jsonb:='[{"equipment_id":"E03","quantity":2,"inventory_mode":"fixed_load","load_kg":8}]';
  back_ids text[];
begin
  select * into strict old from selection_before;
  if catalogue_v22.selection_affinity('EX585','EX587') is distinct from 'priority'
     or catalogue_v22.selection_affinity('EX585','EX586') is distinct from 'secondary'
     or catalogue_v22.selection_affinity('EX585','EX519') is distinct from 'none' then
    raise exception 'Une cible musculaire explicite ne départage pas les substitutions';
  end if;

  result:=public.week_composer_manual_exercise_v1('EX033','{"sets":3,"reps_min":6,"reps_max":10}',
    '{"reps":8,"rest_seconds":40}','STRENGTH','SETS_REPS');
  if result is distinct from old.manual
     or (result @> '{"sets":3,"execution_target_reps":8,"rest_seconds":40}') is not true then
    raise exception 'La prescription personnalisée a changé';
  end if;

  result:=public.gym_strength_swap_candidate_v1(u,'00000000-0000-0000-0000-000000220203','equivalent','{}','EX586');
  if result->>'status' is distinct from 'AVAILABLE' or result->>'new_exercise_id' is distinct from 'EX586'
     or result is distinct from old.strength then raise exception 'La substitution Salle a changé : %',result->>'status'; end if;
  result:=public.c4_non_wod_swap_candidate_v3_base(u,'00000000-0000-0000-0000-000000220202','equivalent','{}','EXW016');
  if result->>'status' is distinct from 'AVAILABLE' or result->>'new_exercise_id' is distinct from 'EXW016'
     or result->>'status' is distinct from old.warmup->>'status' then
    raise exception 'La substitution échauffement a changé : %',result;
  end if;
  result:=public.c4_wod_swap_candidate_v3_base(u,'00000000-0000-0000-0000-000000220204','equivalent','{}','EX307');
  if result->>'status' not in ('AVAILABLE','NO_SAFE_SWAP')
     or result->>'status' is distinct from old.wod->>'status'
     or (result->>'status'='AVAILABLE' and result->>'new_exercise_id' is distinct from 'EX307') then
    raise exception 'La substitution WOD ne respecte pas le choix ou le filtre : %',result;
  end if;
  raise notice 'Vérification WOD sur la cible EX307 : %',result->>'status';

  select array_agg(exercise_id) into back_ids from public.c2_candidate_pool_v2(u,'Strength',45,'normal','Back','MAINTAIN',
    '{}',gear,'WOD',4,'Intermédiaire',8,'CLASSIC',null,null);
  if cardinality(coalesce(back_ids,'{}'))=0
     or exists(select 1 from unnest(back_ids) e(id)
       where not exists(select 1 from public.catalogue_exercise_back_links_v22(back_ids) b where b.exercise_id=e.id)) then
    raise exception 'Le ciblage Dos a quitté la lecture anatomique partagée';
  end if;
  result:=public.c4_warmup_candidate_for_target_v1(u,'EX033','wod','{}','{}','{}','[]',4);
  if result->>'status' is distinct from 'AVAILABLE'
     or not public.exercise_equipment_compatible(result->>'candidate_exercise_id','[]') then
    raise exception 'L’échauffement ne peut plus préparer le mouvement retenu';
  end if;
  raise notice 'Admissibilité et matériel, ciblage Dos, substitutions, composition manuelle et échauffement : OK';
end $checks$;

rollback;
