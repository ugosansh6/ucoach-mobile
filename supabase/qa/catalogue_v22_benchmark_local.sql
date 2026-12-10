\set ON_ERROR_STOP on
\if :{?reps}
\else
  \set reps 5
\endif

begin;
do $local$
begin
  if inet_server_addr() is not null or current_database() !~ '^ugerod_v22_fixture(_[a-z0-9]+)?$' then
    raise exception 'Ce banc d’essai exige la base de recette locale accessible par socket Unix.';
  end if;
end $local$;
set local statement_timeout = '900s';
set local lock_timeout = '3s';
set local track_functions = 'all';
select set_config('ugerod.v22_bench_reps', :'reps', true) as repetitions \gset
\if :{?anchor_date}
\else
  select current_date::text as anchor_date \gset
\endif
select set_config('ugerod.session_anchor_date', :'anchor_date', true) as benchmark_anchor \gset

\if :{?active_profiles}
  \if :active_profiles
    update public.session_engine_policy
    set config=jsonb_set(config,'{catalogue_muscles_v22}',jsonb_build_object('enabled_from','2001-01-02T00:00:00Z'),true)
    where policy_key='c4-final-default';
  \endif
\endif

\if :{?only_environment}
\else
  \set only_environment ''
\endif
\if :{?home_matrix}
\else
  \set home_matrix false
\endif
\if :{?native_home_limits}
\else
  \set native_home_limits false
\endif
select set_config('ugerod.v22_native_home_limits', :'native_home_limits', true) as native_limits \gset

create temp table bench_cases on commit drop as
select n, label, env, level, focus, region, minutes, readiness, intent, zones, inventory, format, surface,
       ('00000000-0000-0000-0000-0000002200' || lpad(n::text,2,'0'))::uuid as profile_id
from (values
  (1,'maison-complet','HOME','beginner','General Fitness','Full Body',30,'normal','MAINTAIN',array[]::text[],'[]'::jsonb,null,null),
  (2,'maison-haut','HOME','advanced','Strength','Upper',40,'normal','MAINTAIN',array[]::text[],
    '[{"equipment_id":"E03","quantity":2,"inventory_mode":"fixed_load","load_kg":8}]'::jsonb,null,null),
  (3,'box-complet','BOX','intermediate','Conditioning','Full Body',45,'normal','MAINTAIN',array[]::text[],
    '[{"equipment_id":"E10","quantity":1},{"equipment_id":"E04","quantity":1},{"equipment_id":"E26","quantity":1}]'::jsonb,null,null),
  (4,'box-jambes','BOX','advanced','Strength','Lower',35,'low','DELOAD',array[]::text[],
    '[{"equipment_id":"E10","quantity":1},{"equipment_id":"E26","quantity":1}]'::jsonb,null,null),
  (5,'salle-haut','GYM','advanced','Strength','Upper',60,'normal','MAINTAIN',array[]::text[],
    '[{"equipment_id":"E03","quantity":2,"inventory_mode":"fixed_load","load_kg":8},{"equipment_id":"E08","quantity":1},{"equipment_id":"E14","quantity":1},{"equipment_id":"E31","quantity":1},{"equipment_id":"E32","quantity":1}]'::jsonb,'GYM_STRENGTH',null),
  (6,'salle-complet','GYM','beginner','Strength','Full Body',40,'normal','MAINTAIN',array[]::text[],
    '[{"equipment_id":"E03","quantity":2,"inventory_mode":"fixed_load","load_kg":8},{"equipment_id":"E10","quantity":1},{"equipment_id":"E32","quantity":1}]'::jsonb,'GYM_STRENGTH',null),
  (7,'exterieur-reprise','OUTDOOR','intermediate','Conditioning','Full Body',25,'low','DELOAD',array[]::text[],
    '[]'::jsonb,'OUTDOOR_CONDITIONING','ROAD'),
  (8,'exterieur-endurance','OUTDOOR','advanced','Conditioning','Full Body',40,'normal','MAINTAIN',array[]::text[],
    '[]'::jsonb,'OUTDOOR_CONDITIONING','ROAD'),
  (9,'maison-complet-court','HOME','beginner','General Fitness','Full Body',25,'low','DELOAD',array[]::text[],
    '[]'::jsonb,null,null),
  (10,'maison-complet-barre','HOME','intermediate','Strength','Full Body',45,'normal','MAINTAIN',array[]::text[],
    '[{"equipment_id":"E07","quantity":1},{"equipment_id":"E05","quantity":1}]'::jsonb,null,null),
  (11,'maison-complet-historique','HOME','advanced','Strength','Full Body',55,'normal','MAINTAIN',array[]::text[],
    '[{"equipment_id":"E03","quantity":2,"inventory_mode":"fixed_load","load_kg":8}]'::jsonb,null,null),
  (12,'maison-complet-genou','HOME','intermediate','General Fitness','Full Body',35,'normal','MAINTAIN',array['genou'],
    '[{"equipment_id":"E03","quantity":1,"inventory_mode":"fixed_load","load_kg":8}]'::jsonb,null,null)
) as settings(n,label,env,level,focus,region,minutes,readiness,intent,zones,inventory,format,surface)
where :'only_environment' in ('',env) and (n<=8 or :'home_matrix'::boolean);

-- Additional V2.3 scenario marker.

insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
select profile_id,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',label || '@example.invalid',now(),now()
from pg_temp.bench_cases;
insert into public.profiles(id,weight,subscription_tier,experience)
select profile_id,75,'PREMIUM',level::public.experience_level from pg_temp.bench_cases;

-- A known realized history exercises both the weekly and the rolling inputs.
insert into public.workout_sessions(id,user_id,status,duration_minutes,focus,planned_environment_code,completed_at)
select '00000000-0000-0000-0000-000000220099',profile_id,'completed',30,'Strength','HOME',
  public.d_week_start(:'anchor_date'::date)+interval '8 hours' from pg_temp.bench_cases where n=11;
insert into public.weekly_stimulus_targets(user_id,week_start,stimulus_type,stimulus_key,target_value)
select profile_id,public.d_week_start(:'anchor_date'::date),'focus',x.key,x.target
from pg_temp.bench_cases cross join (values ('strength',90),('conditioning',80)) x(key,target) where n=11;
insert into public.session_stimulus_ledger(user_id,session_id,stimulus_type,stimulus_key,realized_value,metadata_json,occurred_at)
select profile_id,'00000000-0000-0000-0000-000000220099',x.type,x.key,x.dose,'{"ledger_role":"realized"}',
  public.d_week_start(:'anchor_date'::date)+interval '8 hours'
from pg_temp.bench_cases cross join (values ('focus','strength',65),('pattern','Pull Horizontal',25)) x(type,key,dose) where n=11;

create temp table bench_results(
  scenario text, environment text, pass integer, elapsed_ms numeric, status text, reason text,
  exercises jsonb, all_equipment_allowed boolean, all_safety_allowed boolean,
  balance jsonb, weekly_realized_strength numeric
) on commit drop;

do $bench$
declare
  c pg_temp.bench_cases%rowtype;
  attempt integer;
  repetitions integer := current_setting('ugerod.v22_bench_reps')::integer;
  started timestamptz;
  elapsed numeric;
  plan jsonb;
  items jsonb;
  equipment_ok boolean;
  safety_ok boolean;
  weekly_strength numeric;
  max_complexity integer;
  max_difficulty text;
begin
  if repetitions < 1 then raise exception 'Une répétition au minimum est requise'; end if;
  for attempt in 0..repetitions loop
    for c in select * from pg_temp.bench_cases order by n loop
      perform set_config('request.jwt.claim.sub',c.profile_id::text,true);
      perform set_config('ugerod.session_environment',c.env,true);
      perform set_config('ugerod.session_surface',coalesce(c.surface,''),true);
      perform setseed((attempt % 9 - 4)::double precision / 5);
      max_complexity:=4;
      max_difficulty:='Intermédiaire';
      if c.env='HOME' and current_setting('ugerod.v22_native_home_limits')::boolean then
        max_complexity:=(case c.level when 'beginner' then 3 when 'advanced' then 5 else 4 end)
          -case when c.readiness='low' then 1 else 0 end;
        max_difficulty:=case c.level when 'beginner' then 'Débutant' when 'advanced' then 'Avancé' else 'Intermédiaire' end;
      end if;
      started := clock_timestamp();
      case c.env
        when 'GYM' then
          plan:=public.gym_plan_session_v2(c.profile_id,c.focus,c.minutes,c.readiness,c.region,c.intent,
             c.zones,c.inventory,c.format,'CLASSIC_SETS',4,'Intermédiaire',6,'c4-final-default');
        when 'OUTDOOR' then
          plan:=public.outdoor_plan_session_v4(c.profile_id,c.minutes,c.readiness,c.focus,c.region,c.intent,
             c.zones,c.inventory,null,c.surface,c.format,false,true,false,4,'Intermédiaire',6);
        else
          plan:=public.c4_plan_full_session_v2(c.profile_id,c.focus,c.minutes,c.readiness,c.region,c.intent,
             c.zones,c.inventory,max_complexity,max_difficulty,
             case when c.env='HOME' and current_setting('ugerod.v22_native_home_limits')::boolean then 8 else 6 end,
             'c4-final-default');
      end case;
      elapsed:=1000*extract(epoch from clock_timestamp()-started);
      if c.n=11 then
        select (entry->>'realized_week')::numeric into strict weekly_strength
        from jsonb_array_elements(public.program_coach_weekly_scoring_snapshot_v1(c.profile_id,
          current_setting('ugerod.session_anchor_date')::date)->'qualities') x(entry)
        where entry->>'stimulus_key'='strength';
        if weekly_strength<>65 then raise exception 'Le profil hebdomadaire de recette n’est pas chargé'; end if;
      else
        weekly_strength:=null;
      end if;
      select coalesce(jsonb_agg(jsonb_build_object('id',e.id,'block',b->>'block_key',
                   'pattern',e.movement_pattern,'family',e.exercise_family,
                   'dose',coalesce(x->'prescription',x->'dose')) order by block_index,item_index),'[]'),
             coalesce(bool_and(public.exercise_equipment_compatible(e.id,c.inventory)),true),
             coalesce(bool_and(public.exercise_safe_for_zones(e.id,public.normalize_body_zone_ids(c.zones))),true)
        into items,equipment_ok,safety_ok
      from jsonb_array_elements(coalesce(plan->'blocks','[]')) with ordinality as blocks(b,block_index)
      cross join lateral jsonb_array_elements(coalesce(b->'exercises','[]')) with ordinality as entries(x,item_index)
      join public.exercises e on e.id=coalesce(x->>'exercise_id',x->>'id');
      insert into bench_results values(c.label,c.env,attempt,round(elapsed,2),plan->>'status',
        coalesce(plan->>'reason_code',plan->>'reason'),items,equipment_ok,safety_ok,
        plan#>'{architecture,full_body_balance}',weekly_strength);
      raise notice '% passage % % ms (%)',c.label,attempt,round(elapsed,2),plan->>'status';
    end loop;
  end loop;
end $bench$;

select jsonb_build_object(
  'postgres',current_setting('server_version'),'work_mem',current_setting('work_mem'),
  'anchor_date',current_setting('ugerod.session_anchor_date'),'calendar_date',current_date,
  'cases',(select jsonb_agg(to_jsonb(r) order by scenario,pass) from bench_results r),
  'summary',(select jsonb_agg(to_jsonb(s) order by environment) from (
    select environment,count(*) as samples,round(percentile_cont(.5) within group (order by elapsed_ms)::numeric,2) as median_ms,
           round(percentile_cont(.95) within group (order by elapsed_ms)::numeric,2) as p95_ms,max(elapsed_ms) as max_ms,
           count(*) filter(where status='READY') as ready,
           count(*) filter(where status='READY'
             and (not all_equipment_allowed or not all_safety_allowed or exercises='[]')) as anomalies
    from bench_results where pass>0 group by environment
  ) s),
  'functions',(select jsonb_agg(to_jsonb(f) order by f.funcname) from (
    select funcname,calls,round(total_time::numeric,2) as total_ms,round(self_time::numeric,2) as self_ms
    from pg_stat_xact_user_functions where schemaname='public' and funcname in (
      'exercise_equipment_compatible','exercise_safe_for_zones','c2_weekly_coherence_from_snapshot_v1',
      'c2_candidate_pool_v2','c4_shared_composition_repair_pool_v1','c4_expand_candidate_to_block_rules',
      'pi_exercise_directives','c4_wod_primary_muscle_concentration_v1',
      'exercise_environment_eligible_v1'
    )
  ) f)
) as benchmark;
rollback;
