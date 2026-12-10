-- Run via qa-catalogue-v23.py after the catalogue and both FLOW-02 migrations.
select set_config('ugerod.session_anchor_date', :'anchor_date', true) as anchor \gset

create temporary table flow02_evidence(section text, value jsonb) on commit drop;

do $venues$
declare managed_checks int; legacy_checks int;
begin
  if exists (
    select 1 from public.exercises e cross join unnest(array['HOME','BOX','GYM','OUTDOOR']) v(code)
    where public.exercise_environment_eligible_v1(e.id,v.code) is distinct from
      case when e.catalogue_v23_managed then catalogue_v23.declared_environment(e.id,true,v.code)
           when v.code in ('HOME','BOX') then true
           else exists (select 1 from public.exercise_environment_compatibility c
             where c.exercise_id=e.id and c.environment_code=v.code
               and c.compatibility in ('SUPPORTED','CONDITIONAL')) end
  ) then raise exception 'The venue authority disagrees with the catalogue or the legacy contract'; end if;
  if exists (select 1 from public.exercises e where not public.exercise_environment_eligible_v1(e.id,'UNKNOWN'))
  then raise exception 'The historical UNKNOWN venue changed'; end if;
  select count(*) filter (where catalogue_v23_managed)*4, count(*) filter (where not catalogue_v23_managed)*4
    into managed_checks,legacy_checks from public.exercises;
  if managed_checks<>332 or legacy_checks<>1440 then raise exception 'Incomplete venue fixture'; end if;
  insert into flow02_evidence values ('venues', jsonb_build_object('managed',managed_checks,'historical',legacy_checks));
end;
$venues$;

do $dayj$
declare
  u uuid:=gen_random_uuid(); item uuid; saved uuid; result jsonb; n int:=0;
  input record; draft jsonb; venue_context jsonb:='{"place_code":"PARK","surface_code":"ROAD"}';
  equipment text[]; plan_date date; compatibility jsonb;
begin
  insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
  values(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-flow02-dayj@example.invalid',now(),now());
  insert into public.profiles(id,weight,subscription_tier,experience) values(u,75,'PREMIUM','intermediate') on conflict(id) do nothing;
  perform set_config('request.jwt.claim.sub',u::text,true);
  select array_agg(id order by id) into equipment from public.equipment;
  insert into public.user_equipment_inventory(user_id,equipment_id,inventory_mode,quantity)
  select u,equipment_id,'load_unknown',max(min_quantity)
  from public.exercise_equipment_requirements_v2
  where exercise_id in ('EX624','EX625','EX631','EX633','EX645','EX652','EX682') and not is_optional
  group by equipment_id having max(min_quantity)>1;

  for input in select * from (values
    ('EX624','HOME',false),('EX625','HOME',false),('EX631','HOME',false),('EX633','HOME',false),
    ('EX645','HOME',false),('EX652','HOME',false),('EX682','HOME',false),
    ('EX603','HOME',true),('EX603','OUTDOOR',true)
  ) x(exercise,venue,close_gates) loop
    n:=n+1;
    plan_date:=current_date;
    if input.close_gates then
      update pg_temp.v23_items set library_open=true,manual_open=false,coach_open=false where id=input.exercise;
      perform pg_temp.v23_project_release();
      if not exists(select 1 from public.exercise_library_v23 where id=input.exercise) then
        raise exception 'The closed fixture is missing from the library';
      end if;
    end if;
    compatibility:=public.week_composer_exercise_compatibility_v1(array[input.exercise],equipment,input.venue);
    if (compatibility#>>array[input.exercise,'environment_ok'])::boolean is distinct from input.close_gates
      or (compatibility#>>array[input.exercise,'equipment_ok'])::boolean is distinct from true then
      raise exception 'The compiler test needs valid equipment and the expected venue status: %',compatibility;
    end if;
    draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'wod_engine_version','C4_COMPOSER_V2',
      'outdoor_engine_version','COMPOSER_OUTDOOR_V1','duration_minutes',45,'environment_code',input.venue,
      'mechanic',jsonb_build_object('key','CIRCUIT'),'intent',jsonb_build_object('focus','Strength'),
      'architecture',jsonb_build_object('blocks',jsonb_build_array(jsonb_build_object('type','STRENGTH',
        'minutes',20,'exercises',jsonb_build_array(jsonb_build_object('id',input.exercise))))));
    insert into public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,
      planned_focus,planned_progression_intent,planning_context_json)
    values(u,n,plan_date,'available',45,'Strength','MAINTAIN',jsonb_build_object('w11',jsonb_build_object('composer_draft',draft)))
    returning id into item;
    begin
      if input.venue='OUTDOOR' then
        result:=public.week_compile_composer_outdoor_day_j_v1(u,item,plan_date,6,array['Aucune'],equipment,input.venue,venue_context);
      else
        result:=public.week_compile_composer_day_j_v1(u,item,plan_date,6,array['Aucune'],equipment,input.venue);
      end if;
      raise exception 'Jour J accepted an ineligible exercise: %',result;
    exception when others then
      if sqlerrm<>'COMPOSER_EXERCISE_INCOMPATIBLE_'||input.exercise then raise; end if;
    end;
    if exists(select 1 from public.workout_sessions where user_id=u)
      or exists(select 1 from public.user_training_plan_items where id=item and session_id is not null) then
      raise exception 'The refusal created or linked a session';
    end if;
    insert into flow02_evidence values ('dayj',to_jsonb(input));
  end loop;

  insert into public.workout_sessions(user_id,status,planned_environment_code,planning_context_json)
  values(u,'generated','OUTDOOR','{"session_source":"W11_COMPOSER_DAY_J"}') returning id into saved;
  update public.user_training_plan_items set session_id=saved where id=item;
  result:=public.week_compile_composer_outdoor_day_j_v1(u,item,plan_date,6,array['Aucune'],equipment,'OUTDOOR',venue_context);
  if result->>'status' is distinct from 'ALREADY_READY' or result->>'session_id' is distinct from saved::text then
    raise exception 'The existing snapshot should be resumed: %',result;
  end if;
  insert into flow02_evidence values ('resume',jsonb_build_object('id_preserved',true));
end;
$dayj$;

do $physical$
declare
  u uuid:=gen_random_uuid(); session uuid; station uuid; input record; result jsonb;
  available text[]; missing jsonb; closed text[]; snapshot jsonb;
begin
  insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
  values(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-flow02-physical@example.invalid',now(),now());
  insert into public.profiles(id,weight,subscription_tier,experience) values(u,75,'PREMIUM','advanced') on conflict(id) do nothing;
  perform set_config('request.jwt.claim.sub',u::text,true);

  for input in select * from (values
    ('EX605','wall','GYM','strength','EX033',array['E65']),
    ('EX612','wall','GYM','strength','GYM015',array['E65']),
    ('EX637','jumping_allowed','BOX','wod','EX148','{}'),
    ('EX638','jumping_allowed','BOX','skill','EX125','{}'),
    ('EX639','travel_space','BOX','wod','EX311','{}'),
    ('EX642','travel_space','BOX','skill','EX009',array['E91','E92']),
    ('EX658','overhead_clearance','GYM','strength','EX037',array['E04']),
    ('EX671','travel_space','BOX','wod','EX301',array['E03']),
    ('EX681','overhead_clearance','GYM','strength','EX325',array['E03'])
  ) x(exercise,requirement,venue,block,current_exercise,equipment) loop
    missing:=jsonb_build_object('unavailable_requirements',jsonb_build_array(input.requirement));
    closed:=ugerod_private.exercise_ids_requiring_unavailable_environment_v1(missing);
    if not input.exercise=any(closed) or cardinality(ugerod_private.exercise_ids_requiring_unavailable_environment_v1('{}'))<>0
      or cardinality(ugerod_private.exercise_ids_requiring_unavailable_environment_v1('{"unavailable_requirements":true}'))<>0 then
      raise exception 'Wrong physical requirement for %',input.exercise;
    end if;
    available:=input.equipment;
    insert into public.workout_sessions(user_id,status,planned_environment_code,readiness,target_region,duration_minutes,
      focus,progression_intent,planning_context_json,generated_workout,available_equipment,mechanic_json)
    values(u,'generated',input.venue,'normal','Full Body',45,'Strength','MAINTAIN',
      jsonb_build_object('runtime_environment',missing),'{}',available,'{"mechanic_key":"CIRCUIT","wod_budget_minutes":15}')
    returning id into session;
    insert into public.workout_session_exercises(session_id,exercise_id,exercise_name,block_key,position,solver_decision_json,
      prescription_json)
    select session,e.id,e.name,input.block,1,
      case when input.block='strength' then '{"module_code":"STRENGTH"}'::jsonb else '{}'::jsonb end,
      '{"sets":3,"reps_min":6,"reps_max":8,"execution_target_reps":6}'::jsonb
    from public.exercises e where e.id=input.current_exercise returning id into station;
    select to_jsonb(ws) into snapshot from public.workout_sessions ws where id=session;

    result:=case input.block
      when 'strength' then public.gym_strength_swap_candidate_v1(u,station,'equivalent','{}',input.exercise)
      when 'wod' then public.c4_wod_swap_candidate_v3_base(u,station,'equivalent','{}',input.exercise)
      else public.c4_non_wod_swap_candidate_v3_base(u,station,'equivalent','{}',input.exercise) end;
    if not (result @> '{"status":"NO_SAFE_SWAP","reason":"ENVIRONMENT_REQUIREMENT_UNAVAILABLE","mutated":false}')
      or (select to_jsonb(ws) from public.workout_sessions ws where id=session) is distinct from snapshot then
      raise exception 'The declared physical condition was ignored for %: %',input.exercise,result;
    end if;

    result:=public.get_workout_swap_availability_for_exercise_v1(station)->'item';
    if exists(select 1 from jsonb_each(result->'directions') d where d.value->>'candidate_exercise_id'=any(closed)) then
      raise exception 'Preview proposed a physically unavailable exercise for %: %',input.exercise,result;
    end if;
    result:=public.confirm_workout_swap_candidate_v1(session,station,input.current_exercise,input.exercise,'equivalent','{}',false);
    if not (result @> '{"status":"SWAP_CANDIDATE_CHANGED","mutated":false}')
      or (select to_jsonb(ws) from public.workout_sessions ws where id=session) is distinct from snapshot
      or exists(select 1 from public.workout_session_swap_history where session_id=session) then
      raise exception 'Confirmation accepted a candidate that violates %: %',input.requirement,result;
    end if;

    update public.workout_sessions set planning_context_json='{}' where id=session;
    result:=case input.block
      when 'strength' then public.gym_strength_swap_candidate_v1(u,station,'equivalent','{}',input.exercise)
      when 'wod' then public.c4_wod_swap_candidate_v3_base(u,station,'equivalent','{}',input.exercise)
      else public.c4_non_wod_swap_candidate_v3_base(u,station,'equivalent','{}',input.exercise) end;
    if result->>'reason'='ENVIRONMENT_REQUIREMENT_UNAVAILABLE' then
      raise exception 'Missing declaration should not trigger a physical veto for %',input.exercise;
    end if;
    insert into flow02_evidence values ('physical',jsonb_build_object('id',input.exercise,'condition',input.requirement,
      'route',input.block,'venue',input.venue,'status_without_declaration',result->>'status'));
  end loop;
  if (select count(*) from flow02_evidence where section='physical')<>9 then raise exception 'Incomplete physical fixture'; end if;
end;
$physical$;

do $structure$
declare
  u uuid:=gen_random_uuid(); session uuid; station uuid; warmup uuid;
  result jsonb; snapshot jsonb; exercises jsonb; protected jsonb;
begin
  insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
  values(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-flow02-structure@example.invalid',now(),now());
  insert into public.profiles(id,weight,subscription_tier,experience) values(u,75,'PREMIUM','advanced') on conflict(id) do nothing;
  perform set_config('request.jwt.claim.sub',u::text,true);
  insert into public.workout_sessions(user_id,status,planned_environment_code,readiness,target_region,duration_minutes,
    focus,progression_intent,planning_context_json,generated_workout,available_equipment,mechanic_json,expected_stimulus_json)
  values(u,'generated','BOX','normal','Full Body',45,'General Fitness','MAINTAIN',
    '{"runtime_environment":{"unavailable_requirements":["travel_space"]}}','{}',array['Aucun'],
    '{"mechanic_key":"CIRCUIT","wod_budget_minutes":15}',
    public.build_session_stimulus_target('General Fitness',45,'normal','Full Body','MAINTAIN','c1-default'))
  returning id into session;
  insert into public.workout_session_exercises(session_id,exercise_id,exercise_name,block_key,position,status,prescription_json)
  select session,e.id,e.name,s.block_key,s.position,s.status,
    '{"sets":3,"reps_min":6,"reps_max":8,"execution_target_reps":6}'::jsonb
  from (values ('EX033','wod',1,'pending'),('EX639','wod',2,'pending'),('EXW013','warm_up',1,'completed'))
    s(exercise_id,block_key,position,status) join public.exercises e on e.id=s.exercise_id;
  select id into strict station from public.workout_session_exercises where session_id=session and exercise_id='EX033';
  select id,to_jsonb(wse) into strict warmup,protected from public.workout_session_exercises wse
    where session_id=session and exercise_id='EXW013';
  select to_jsonb(ws) into snapshot from public.workout_sessions ws where id=session;
  select jsonb_agg(to_jsonb(wse) order by wse.id) into exercises from public.workout_session_exercises wse where session_id=session;

  result:=public.c4_wod_structural_fallback_v1(u,station,'environment',true);
  if not (result @> '{"status":"NO_STRUCTURAL_FALLBACK","reason":"ENVIRONMENT_REQUIREMENT_UNAVAILABLE","mutated":false}') then
    raise exception 'Removal retained an unavailable WOD station: %',result;
  end if;
  result:=public.c4_evaluate_session_format(u,session,'AMRAP',null);
  if not (result @> '{"compatible":false,"reason_codes":["ENVIRONMENT_REQUIREMENT_UNAVAILABLE"]}') then
    raise exception 'Format preview retained an unavailable WOD station: %',result;
  end if;
  result:=public.c4_recompile_session_format(u,session,'AMRAP',null,'[]');
  if not (result @> '{"status":"NOT_RECOMMENDED","reason":"ENVIRONMENT_REQUIREMENT_UNAVAILABLE","mutated":false}')
    or (select to_jsonb(ws) from public.workout_sessions ws where id=session) is distinct from snapshot
    or (select jsonb_agg(to_jsonb(wse) order by wse.id) from public.workout_session_exercises wse where session_id=session)
      is distinct from exercises then
    raise exception 'Recompilation accepted a blocked station or changed the snapshot: %',result;
  end if;
  insert into flow02_evidence values ('structure','{"removed_station_rejected":true,"format_preview_rejected":true,"format_apply_rejected":true,"snapshot_preserved":true}');

  update public.workout_sessions set status='in_progress' where id=session;
  result:=public.d_adapt_started_session_safety_v1(u,session,array['Aucun'],'{}',array[warmup]);
  if not (result @> '{"progress_preserved":true}')
    or not (result @> '{"changed_exercises":[{"from_exercise_id":"EX639"}]}'
      or result @> '{"blocking_exercises":[{"exercise_id":"EX639","reason":"NO_SAFE_WOD_SUBSTITUTE"}]}')
    or (select to_jsonb(wse) from public.workout_session_exercises wse where id=warmup) is distinct from protected then
    raise exception 'Started-session adaptation ignored a blocked station or changed progress: %',result;
  end if;
  insert into flow02_evidence values ('started',jsonb_build_object('status',result->>'status',
    'changed_exercises',result->'changed_exercises','blocking_exercises',result->'blocking_exercises','protected_warmup_preserved',true));
end;
$structure$;

select jsonb_build_object('checks',jsonb_object_agg(section,results))
from (select section,jsonb_agg(value order by value::text) as results from flow02_evidence group by section) evidence;
