-- Run with psql against a synthetic PostgreSQL fixture. Each case rolls back.
-- Options: -v environments=HOME,BOX,GYM,OUTDOOR -v suite=mixed|scalar|transport|constraints
-- The scalar suite also runs on the engine before the migration.
\set ON_ERROR_STOP on
\if :{?environments}
\else
  \set environments HOME,BOX,GYM,OUTDOOR
\endif
\if :{?suite}
\else
  \set suite mixed
\endif

create function pg_temp.daily_qa(
  p_environment text,p_regions text[],p_mode text,p_minutes int,p_seed date,
  p_no_equipment boolean,p_zone_terms text[]
)
returns jsonb language plpgsql as $test$
declare
  athlete uuid:=md5(concat_ws('|','qa-daily',p_environment,p_regions::text,p_minutes::text,
    p_seed::text,p_no_equipment::text,p_zone_terms::text))::uuid;
  gear text[]:=array['Tapis','Élastiques','Haltères','Barre de traction','Kettlebell'];
  inventory jsonb;
  focus text:='General Fitness';
  result jsonb;
  snapshot jsonb;
  plan jsonb;
  coverage jsonb;
  work jsonb;
  duration numeric;
  selected_session uuid;
  start_at timestamptz;
  elapsed_ms numeric;
  equipment_ok boolean;
  discomfort_ok boolean;
  unique_work boolean;
  functional_ok boolean;
  have_progress boolean;
  seen_ids text[];
begin
  insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
  values(athlete,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
    'qa-multizone-'||athlete::text||'@example.invalid',now(),now());
  insert into public.profiles(id,weight) values(athlete,80) on conflict do nothing;
  update public.profiles set weight=80,experience='advanced',subscription_tier='PREMIUM' where id=athlete;
  if p_environment in ('BOX','GYM') then
    select array_agg(name order by name) into gear from public.equipment_catalog_v2;
  end if;
  if p_no_equipment then gear:='{}'; end if;
  perform set_config('request.jwt.claim.sub',athlete::text,true);
  perform set_config('request.jwt.claim.role','authenticated',true);
  inventory:=public.resolve_user_equipment_inventory(athlete,gear,'c4-final-default',p_environment);

  start_at:=clock_timestamp();
  if p_environment in ('HOME','BOX') then
    if p_mode='scalar' then
      result:=public.d_generate_adaptive_session_v3(athlete,focus,p_minutes,'normal',p_regions[1],
        p_inventory=>inventory,p_available_equipment=>gear,p_zone_terms=>p_zone_terms,
        p_environment_code=>p_environment,p_candidate_count=>8,p_anchor_date=>p_seed);
    else
      result:=public.d_generate_daily_multi_region_v1(athlete,focus,p_minutes,'normal',p_regions,
        p_inventory=>inventory,p_available_equipment=>gear,p_zone_terms=>p_zone_terms,
        p_environment_code=>p_environment,p_candidate_count=>8,p_anchor_date=>p_seed);
    end if;
  else
    if p_mode='scalar' then
      result:=public.generate_environment_session_v4(athlete,p_environment,
        p_target_region=>p_regions[1],p_user_focus=>focus,p_duration_minutes=>p_minutes,
        p_inventory=>inventory,p_available_equipment=>gear,p_zone_terms=>p_zone_terms,
        p_surface_code=>case when p_environment='OUTDOOR' then 'ROAD' end,
        p_requested_format_code=>case p_environment
          when 'OUTDOOR' then 'OUTDOOR_CONDITIONING_WOD' when 'GYM' then 'GYM_STRENGTH' end,
        p_outdoor_place_code=>case when p_environment='OUTDOOR' then 'PARK' end,
        p_candidate_count=>8,p_anchor_date=>p_seed);
    else
      result:=public.generate_environment_daily_multi_region_v1(athlete,p_environment,p_regions,
        p_user_focus=>focus,p_duration_minutes=>p_minutes,
        p_inventory=>inventory,p_available_equipment=>gear,p_zone_terms=>p_zone_terms,
        p_surface_code=>case when p_environment='OUTDOOR' then 'ROAD' end,
        p_requested_format_code=>case when p_mode='transport' then
          case p_environment when 'OUTDOOR' then 'OUTDOOR_CONDITIONING_WOD' when 'GYM' then 'GYM_STRENGTH' end end,
        p_outdoor_place_code=>case when p_environment='OUTDOOR' then 'PARK' end,
        p_candidate_count=>8,p_anchor_date=>p_seed);
    end if;
  end if;
  elapsed_ms:=round(extract(epoch from clock_timestamp()-start_at)*1000);
  selected_session:=nullif(result->>'session_id','')::uuid;
  select s.generated_workout,s.planning_context_json into plan,snapshot from public.workout_sessions s
  where s.id=selected_session and s.user_id=athlete;
  if selected_session is not null then
    if p_mode<>'scalar' and cardinality(p_regions)>1 then
      coverage:=public.daily_multi_region_exposure_v1(plan->'blocks',p_regions);
    end if;
    select sum((block->>'duration_minutes')::numeric) into duration
    from jsonb_array_elements(plan->'blocks') as block;
    select array_agg(w.exercise_id order by block.ordinality, entry.ordinality),
      bool_and(public.exercise_equipment_compatible(w.exercise_id,inventory)),
      bool_and(public.exercise_safe_for_zones(w.exercise_id,p_zone_terms)),
      jsonb_agg(jsonb_build_object('block',block.value->>'block_key','id',w.exercise_id,'name',w.exercise_name,
        'prescription',w.prescription_json) order by block.ordinality,entry.ordinality)
    into seen_ids,equipment_ok,discomfort_ok,work
    from jsonb_array_elements(plan->'blocks') with ordinality as block(value, ordinality)
    cross join lateral jsonb_array_elements(block.value->'exercises') with ordinality as entry(value, ordinality)
    join public.workout_session_exercises w on w.id=(entry.value->>'session_exercise_id')::uuid
      and w.session_id=selected_session
    where block.value->>'block_key' in ('skill','wod','strength','gym','street_gym');
    unique_work:=cardinality(seen_ids)=(select count(distinct id) from unnest(seen_ids) e(id));
    select coalesce((public.c4_plan_functional_conflicts_v1(
      jsonb_build_object('blocks',coalesce(jsonb_agg(b),'[]'::jsonb)))->>'pass')::boolean,false)
    into functional_ok from jsonb_array_elements(plan->'blocks') as b
    where b->>'block_key' in ('wod','strength','gym','street_gym');
  end if;
  have_progress:=(select count(*)=0 from public.workout_sessions where user_id=athlete);
  if p_mode='mixed' and selected_session is null then
    raise exception 'Feasible matrix case rejected % %: %',p_environment,p_regions,result;
  end if;
  if p_mode in ('mixed','constraints') and selected_session is not null then
    if coalesce((coverage->>'missing_count')::int,-1)<>0
      or snapshot->'daily_preferred_regions' is distinct from to_jsonb(p_regions)
      or not coalesce(equipment_ok and discomfort_ok and unique_work and functional_ok,false)
      or duration is null or duration>p_minutes then
      raise exception 'Invalid persisted matrix case % %: %, time %, equipment %, restrictions %, unique %, coherence %',
        p_environment,p_regions,coverage,duration,equipment_ok,discomfort_ok,unique_work,functional_ok;
    end if;
  elsif p_mode='constraints' and (not have_progress
    or result->>'code' is distinct from 'DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE') then
    raise exception 'A rejected constraint case left data or used the wrong status: %',result;
  end if;
  return jsonb_strip_nulls(jsonb_build_object(
    'environment',p_environment,'regions',p_regions,'mode',p_mode,
    'requested_minutes',p_minutes,'date',p_seed,'elapsed_ms',elapsed_ms,'status',result->>'status',
    'reason',coalesce(result->>'reason_code',result->>'reason'),'missing_regions',result->'missing_regions',
    'persisted',selected_session is not null,'no_session_on_failure',case when selected_session is null then have_progress end,
    'target_region',(select s.target_region from public.workout_sessions s where s.id=selected_session),
    'stored_regions',snapshot->'daily_preferred_regions','coverage',coverage,
    'duration',duration,'time_model',plan#>'{meta,architecture,time_engine,status}',
    'equipment_ok',equipment_ok,'discomfort_ok',discomfort_ok,'unique_work',unique_work,
    'functional_ok',functional_ok,
    'work',work
  ));
end;
$test$;

with contexts as (
  select :'suite' as mode,
    environment,regions,
    case when environment in ('GYM','OUTDOOR') then 55 else 45 end minutes,
    current_date as anchor,false as no_equipment,'{}'::text[] as zone_terms
  from unnest(string_to_array(:'environments',',')) e(environment)
  cross join lateral (
    select array(select region from unnest(array['Upper','Back','Lower','Core']) with ordinality
      r(region,ord) where mask & (1 << (ord::int-1)) <> 0) as regions
    from generate_series(0,15) g(mask)
    where (:'suite' in ('scalar','transport') and mask in (0,1,2,4,8))
       or (:'suite'='mixed' and mask not in (0,1,2,4,8))
    union all select array['Full Body'] where :'suite' in ('scalar','transport')
  ) combinations
  union all
  select 'constraints',environment,regions,minutes,current_date,no_equipment,zone_terms
  from (values
    ('HOME',array['Upper','Back'],20,true,array['Épaule']),
    ('HOME',array['Lower','Core'],60,false,array['Avant-bras / poignet / main']),
    ('BOX',array['Back','Lower'],30,false,array['Avant-bras / poignet / main']),
    ('BOX',array['Upper','Back','Lower','Core'],75,false,array[]::text[]),
    ('GYM',array['Upper','Back','Lower','Core'],30,true,array['Épaule']),
    ('GYM',array['Back','Lower'],60,false,array['Avant-bras / poignet / main']),
    ('OUTDOOR',array['Upper','Back','Core'],30,true,array['Genou']),
    ('OUTDOOR',array['Upper','Lower'],90,false,array['Avant-bras / poignet / main'])
  ) c(environment,regions,minutes,no_equipment,zone_terms)
  where :'suite'='constraints' and environment=any(string_to_array(:'environments',','))
)
select format(
  'begin; set local statement_timeout=''55s''; select pg_temp.daily_qa(%L,%L,%L,%s,%L,%L,%L); rollback;',
  environment,regions,mode,minutes,anchor,no_equipment,zone_terms)
from contexts
order by environment,cardinality(regions),regions
\gexec
