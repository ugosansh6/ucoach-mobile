\set ON_ERROR_STOP on
begin;
do $local$
begin
  if inet_server_addr() is not null or current_database() !~ '^ugerod_v22_fixture(_[a-z0-9]+)?$' then
    raise exception 'Cette recette exige une base de travail isolée via un socket Unix.';
  end if;
  if catalogue_v22.active_at() then raise exception 'La recette doit démarrer hors activation'; end if;
end $local$;

\set athlete '00000000-0000-0000-0000-000000220100'
\set historical '00000000-0000-0000-0000-000000220101'
\set recent '00000000-0000-0000-0000-000000220102'

insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
values(:'athlete','00000000-0000-0000-0000-000000000000','authenticated','authenticated','v22-history@example.invalid',now(),now());
insert into public.profiles(id,weight,subscription_tier,experience) values(:'athlete',75,'PREMIUM','intermediate');
select set_config('request.jwt.claim.sub',:'athlete',true);

insert into public.workout_sessions(id,user_id,status,created_at,started_at,completed_at,readiness,focus,progression_intent,mechanic_json)
select session_id::uuid,:'athlete','completed',at,at,at+interval '30 min','normal','Strength','MAINTAIN','{"mechanic_key":"AMRAP"}'
from (values (:'historical','2001-01-05T12:00:00Z'::timestamptz), (:'recent','2001-02-05T12:00:00Z'::timestamptz)) s(session_id,at);

insert into public.workout_session_exercises(
  session_id,exercise_id,exercise_name,block_key,position,status,user_execution_status,reps_completed,duration_seconds,
  prescription_json,expected_outcome_json,created_at
)
select ws.id,e.id,e.name,'wod',x.position,'completed','completed',x.reps,x.seconds,
  jsonb_strip_nulls(jsonb_build_object('reps_min',x.reps,'reps_max',x.reps,'duration_seconds_min',x.seconds,
    'duration_seconds_max',x.seconds)),
  case when x.position=2 then '{"whole_wod_metrics":{"primary_muscle_exposure_ledger":[{"muscle_id":"M08","share":0.4},{"muscle_id":"M12","share":0.4},{"muscle_id":"M01","share":0.2}]}}'::jsonb
       else '{}'::jsonb end,ws.started_at
from public.workout_sessions ws
cross join (values (1,'EX_C03',null::int,25),(2,'EX585',null,32),(3,'EX148',null,60),
  (4,'EX519',null,20),(5,'EX135',8,null)) x(position,exercise_id,reps,seconds)
join public.exercises e on e.id=x.exercise_id
where ws.id in (:'historical',:'recent');

insert into public.exercise_logs(
  id,user_id,session_id,session_exercise_id,exercise_id,reps_completed,duration_seconds,status,user_execution_status,created_at,prescription_json
)
select 220110+case when ws.id=:'recent' then 10 else 0 end+wse.position,ws.user_id,ws.id,wse.id,wse.exercise_id,
  wse.reps_completed,wse.duration_seconds,'completed','completed',ws.completed_at,wse.prescription_json
from public.workout_sessions ws join public.workout_session_exercises wse on wse.session_id=ws.id
where ws.id in (:'historical',:'recent');

-- Produce tied and distinct documented directives with synthetic history.
insert into public.user_exercise_progress(
  user_id,exercise_id,exposure_count,completed_count,state,recommendation,overall_confidence,last_observed_at,performance_delta
)
select :'athlete',x.id,8,8,'DEVELOP',x.recommendation,85,'2001-02-05',x.delta
from (values ('EX_C03','PROGRESS_RECOMMENDED',8),('EX585','PROGRESS_RECOMMENDED',8),('EX135','CONSOLIDATE',0),
  ('EX148','PROGRESS_RECOMMENDED',8),('EX037','PROGRESS_RECOMMENDED',8),('EX531','PROGRESS_RECOMMENDED',8),
  ('EX488','PROGRESS_RECOMMENDED',8),('EX517','PROGRESS_RECOMMENDED',8),('EX059','PROGRESS_RECOMMENDED',8),
  ('GYM008','PROGRESS_RECOMMENDED',8),('GYM009','PROGRESS_RECOMMENDED',8),('GYM010','PROGRESS_RECOMMENDED',8)
) x(id,recommendation,delta) join public.exercises e on e.id=x.id;
insert into public.user_exercise_capabilities(user_id,exercise_id,confidence,valid_evidence_count,last_observed_at)
select user_id,exercise_id,.85,6,last_observed_at from public.user_exercise_progress where user_id=:'athlete';

do $legacy$
declare saved text;
begin
  select original_sql into strict saved from ugerod_private.catalogue_v22_function_backups
  where signature='public.pi_coaching_directives_pre_swap_feedback_v1(uuid,date,integer)';
  execute replace(saved,'FUNCTION public.pi_coaching_directives_pre_swap_feedback_v1(', 'FUNCTION pg_temp.v22_original_directives(');
  if jsonb_array_length(public.pi_coaching_directives_pre_swap_feedback_v1(auth.uid(),'2001-02-05',90)->'exercise_directives')<10
     or public.pi_coaching_directives_pre_swap_feedback_v1(auth.uid(),'2001-02-05',90)
        is distinct from pg_temp.v22_original_directives(auth.uid(),'2001-02-05',90) then
    raise exception 'Les directives du coach ont changé pour un historique renseigné';
  end if;
end $legacy$;

create temp table historical_contract on commit drop as
select public.progression_session_learning_snapshot_v1(:'historical') w1,
  public.w2_skill_progression_feedback_allows_v1(:'athlete','EX585') w2,
  public.w3_longitudinal_exposure_shadow_v1(:'athlete','2001-01-05',28) w3,
  public.w4_performance_context_v1(220112) w4;

update public.session_engine_policy
set config=jsonb_set(config,'{catalogue_muscles_v22}',jsonb_build_object('enabled_from','2001-01-15T00:00:00Z'),true)
where policy_key='c4-final-default';

do $history$
declare
  u uuid:=auth.uid();
  old_session uuid:='00000000-0000-0000-0000-000000220101';
  new_session uuid:='00000000-0000-0000-0000-000000220102';
  before historical_contract%rowtype;
  recent_w1 jsonb;
  recent_w3 jsonb;
  recent_w4 jsonb;
  recent_dominants jsonb;
begin
  select * into strict before from historical_contract;
  if before.w1 is distinct from public.progression_session_learning_snapshot_v1(old_session)
     or before.w2 is distinct from public.w2_skill_progression_feedback_allows_v1(u,'EX585')
     or before.w3 is distinct from public.w3_longitudinal_exposure_shadow_v1(u,'2001-01-05',28)
     or before.w4 is distinct from public.w4_performance_context_v1(220112) then
    raise exception 'Le contenu historique W1–W4 a changé';
  end if;

  recent_w1:=public.progression_session_learning_snapshot_v1(new_session);
  recent_w3:=public.w3_longitudinal_exposure_shadow_v1(u,'2001-02-05',18);
  recent_w4:=public.w4_performance_context_v1(220124);
  recent_dominants:=public.w4_performance_context_v1(220122)->'muscle_context';
  if (recent_w1->'observations' @> '[{"exercise_id":"EX_C03","priority_muscle_ids":["M12"]}]') is not true
     or (recent_w1#>'{wod_performance_context,muscular_concentration,sequence}' @>
       '[{"exercise_id":"EX_C03","local_primary_exposure_ids":["M08","M12"]},{"exercise_id":"EX148","local_primary_exposure_ids":[]}]') is not true then
    raise exception 'W1 ne sépare pas les cibles et les expositions : %',recent_w1->'wod_performance_context';
  end if;
  if (recent_w3->'realized_muscle_exposure_raw_counts' @>
         '[{"muscle_id":"M17","primary_completed_instances":1},{"muscle_id":"M13","primary_completed_instances":1}]') is not true
     or (recent_w3->'realized_muscle_exposure_raw_counts' @> '[{"muscle_id":"M16"}]')
     or recent_w3#>>'{recent_session_muscle_diagnostics,0,wod_primary_muscle_diagnostic,version}' is distinct from 'local-fatigue-multi-primary-v22' then
    raise exception 'Les expositions longitudinales ne suivent pas le référentiel daté : %',recent_w3->'realized_muscle_exposure_raw_counts';
  end if;
  if recent_w4->>'status' is distinct from 'CONTEXT_AVAILABLE'
     or (recent_w4#>'{muscle_context,catalog_primary_muscles}' @> '[{"muscle_id":"M09","local_fatigue_eligible":false}]') is not true
     or (recent_dominants->'catalog_primary_muscles' @>
         '[{"muscle_id":"M17","local_fatigue_eligible":true}]') is not true then
    raise exception 'W4 ne sépare pas la zone visualisée de la fatigue';
  end if;
  if jsonb_array_length(recent_dominants->'dominant_primary_muscle_exposures') is distinct from 2
     or recent_dominants->'dominant_primary_muscle_exposure' is distinct from 'null'::jsonb
     or recent_dominants->'dominant_share_available' is distinct from 'true'::jsonb then
    raise exception 'W4 a départagé deux expositions égales';
  end if;
  if not (public.c3_unit_estimate('EX135','{"reps_min":8,"reps_max":8}') -> 'primary_muscles' @> '["M03"]')
     or (public.c3_unit_estimate('EX135','{}') -> 'primary_muscles' @> '["M03"]') then
    raise exception 'La présence d’une dose ne commande pas l’exposition conditionnelle C3';
  end if;
  raise notice 'W1–W4, C3 et directives du coach sur des observations synthétiques : OK';
end $history$;

rollback;

do $after_rollback$
begin
  if exists(select 1 from public.workout_sessions where user_id='00000000-0000-0000-0000-000000220100')
     or exists(select 1 from public.exercise_logs where user_id='00000000-0000-0000-0000-000000220100')
     or exists(select 1 from public.profiles where id='00000000-0000-0000-0000-000000220100')
     or catalogue_v22.active_at() then raise exception 'La qualification a laissé une modification persistante'; end if;
end $after_rollback$;
