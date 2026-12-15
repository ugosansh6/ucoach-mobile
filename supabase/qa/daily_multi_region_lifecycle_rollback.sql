\set ON_ERROR_STOP on
begin;

create function pg_temp.daily_athlete()
returns uuid language plpgsql as $test$
declare athlete uuid:=gen_random_uuid();
begin
  insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
  values(athlete,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
    'qa-multizone-lifecycle-'||athlete::text||'@example.invalid',now(),now());
  insert into public.profiles(id,weight) values(athlete,76) on conflict do nothing;
  update public.profiles set weight=76,experience='advanced',subscription_tier='PREMIUM' where id=athlete;
  perform set_config('request.jwt.claim.sub',athlete::text,true);
  perform set_config('request.jwt.claim.role','authenticated',true);
  return athlete;
end;
$test$;

do $test$
declare
  athlete uuid:=pg_temp.daily_athlete();
  gear text[]:=array['Tapis','Élastiques','Haltères','Barre de traction','Kettlebell'];
  inventory jsonb:=public.resolve_user_equipment_inventory(athlete,gear,'c4-final-default','HOME');
  result jsonb;
  saved uuid;
  refreshed uuid;
  saved_plan jsonb;
  refreshed_plan jsonb;
  changed jsonb;
  has_swap boolean:=false;
  old_id text;
  candidate record;
  started_result jsonb;
  resumed_result jsonb;
  adjusted jsonb;
  protected_id uuid;
  protected_snapshot jsonb;
  simulation uuid;
begin
  perform set_config('ugerod.daily_preferred_regions','{Lower}',true);
  result:=public.d_generate_daily_multi_region_v1(athlete,'General Fitness',45,'normal',array['Upper','Back'],
    p_inventory=>inventory,p_available_equipment=>gear,p_environment_code=>'HOME',p_candidate_count=>8);
  if current_setting('ugerod.daily_preferred_regions',true) is distinct from '{Lower}' then
    raise exception 'Home generation leaked its preferences into the caller';
  end if;
  perform set_config('ugerod.daily_preferred_regions','',true);
  saved:=(result->>'session_id')::uuid;
  if saved is null or result->>'status' is distinct from 'generated' then
    raise exception 'Initial daily generation failed: %',result-'generated_workout';
  end if;
  select generated_workout into saved_plan from public.workout_sessions where id=saved;

  result:=public.d_generate_daily_multi_region_v1(athlete,'General Fitness',45,'normal',array['Back','Upper'],
    p_inventory=>inventory,p_available_equipment=>gear,p_environment_code=>'HOME',p_candidate_count=>8);
  if result->>'status' is distinct from 'resume_existing' or (result->>'session_id')::uuid is distinct from saved
    or (select generated_workout from public.workout_sessions where id=saved) is distinct from saved_plan then
    raise exception 'Canonical preference did not resume the same session: %', result-'generated_workout';
  end if;

  result:=public.d_generate_daily_multi_region_v1(athlete,'General Fitness',45,'normal',array['Back','Core'],
    p_inventory=>inventory,p_available_equipment=>gear,p_environment_code=>'HOME',p_candidate_count=>8);
  refreshed:=(result->>'session_id')::uuid;
  if result->>'status' is distinct from 'generated' or refreshed is null or refreshed=saved
    or (select status from public.workout_sessions where id=saved) is distinct from 'abandoned'
    or (select planning_context_json->'daily_preferred_regions' from public.workout_sessions where id=refreshed)
      is distinct from '["Back","Core"]'::jsonb then
    raise exception 'Changing the zone set did not recalculate in the normal lifecycle: %',result-'generated_workout';
  end if;
  select generated_workout into refreshed_plan from public.workout_sessions where id=refreshed;

  begin
    perform set_config('ugerod.daily_preferred_regions','{Lower}',true);
    result:=public.change_workout_session_plan_fast_v3(athlete,refreshed);
    if current_setting('ugerod.daily_preferred_regions',true) is distinct from '{Lower}' then
      raise exception 'Plan B leaked its preferences into the caller';
    end if;
    if result->>'status'='APPLIED' then
      simulation:=(result->>'new_session_id')::uuid;
      if (select planning_context_json->'daily_preferred_regions' from public.workout_sessions where id=simulation)
        is distinct from '["Back","Core"]'::jsonb then
        raise exception 'Plan B did not preserve the requested regions: %',result;
      end if;
    elsif result->>'status' is distinct from 'NOT_AVAILABLE'
      or coalesce(result->>'diagnostic','') like 'function % does not exist'
      or (select generated_workout from public.workout_sessions where id=refreshed) is distinct from refreshed_plan then
      raise exception 'Rejected Plan B mutated the session: %',result;
    end if;
    raise notice 'LIFECYCLE PLAN_B % % %',result->>'status',result->>'reason',result->>'diagnostic';
    raise exception using errcode='UG004',message='Rollback Plan B probe and continue with the same session';
  exception when sqlstate 'UG004' then null;
  end;

  for candidate in select id,exercise_id from public.workout_session_exercises
    where session_id=refreshed and block_key='wod' order by position
  loop
    result:=public.c4_swap_session_exercise_v3(athlete,candidate.id,'equivalent','{}',false);
    if result->>'code'='DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE'
      and (select generated_workout from public.workout_sessions where id=refreshed) is distinct from refreshed_plan then
      raise exception 'Rejected swap mutated the persisted workout';
    end if;
    if result->>'status'='APPLIED' then
      has_swap:=true;
      old_id:=result->>'old_exercise_id';
      if (select (planning_context_json#>>'{daily_multi_region_coverage,missing_count}')::int
        from public.workout_sessions where id=refreshed)<>0 then
        raise exception 'Applied swap lost coverage: %',result;
      end if;
      result:=public.c4_swap_session_exercise_v3(athlete,candidate.id,'equivalent','{}',true);
      if result->>'status' is distinct from 'APPLIED' or result->>'new_exercise_id' is distinct from old_id then
        raise exception 'Undo did not restore the original station: %',result;
      end if;
      exit;
    end if;
  end loop;

  started_result:=public.e_mark_session_started(refreshed,current_date);
  if started_result->>'status' is distinct from 'IN_PROGRESS' then raise exception 'Player start failed %',started_result; end if;
  resumed_result:=public.d_generate_daily_multi_region_v1(athlete,'General Fitness',45,'normal',array['Core','Back'],
    p_inventory=>inventory,p_available_equipment=>gear,p_environment_code=>'HOME',p_candidate_count=>8);
  if resumed_result->>'status' is distinct from 'resume_existing' or (resumed_result->>'session_id')::uuid is distinct from refreshed then
    raise exception 'Started session did not resume: %',resumed_result-'generated_workout';
  end if;
  select id,to_jsonb(w) into protected_id,protected_snapshot from public.workout_session_exercises w
  where session_id=refreshed and block_key='skill' order by position limit 1;
  adjusted:=public.d_generate_daily_multi_region_v1(athlete,'General Fitness',45,'low',array['Back','Core'],
    p_inventory=>inventory,p_available_equipment=>gear,p_environment_code=>'HOME',p_candidate_count=>8,
    p_force_recalculate_started=>true,p_protected_session_exercise_ids=>array[protected_id]);
  if adjusted->>'status' is distinct from 'safety_adapted_existing'
    or (adjusted->>'session_id')::uuid is distinct from refreshed
    or (select to_jsonb(w) from public.workout_session_exercises w where w.id=protected_id)
      is distinct from protected_snapshot then
    raise exception 'Fatigue adjustment changed the protected Player station: %',adjusted-'generated_workout';
  end if;
  changed:=public.d_generate_daily_multi_region_v1(athlete,'General Fitness',45,'normal',array['Upper','Lower'],
    p_inventory=>inventory,p_available_equipment=>gear,p_environment_code=>'HOME',p_candidate_count=>8);
  if changed->>'status' is distinct from 'STARTED_SESSION_CONFIRM_REQUIRED' then
    raise exception 'Started session was changed without confirmation: %',changed-'generated_workout';
  end if;
  raise notice 'LIFECYCLE HOME canonical_resume=% recalculated=% swap_undo=% started_resumed=% started_change=%',
    saved,refreshed,has_swap,resumed_result->>'status',changed->>'status';
end;
$test$;

do $test$
declare
  athlete uuid:=pg_temp.daily_athlete();
  gear text[]:=array['Tapis','Élastiques','Haltères','Barre de traction','Kettlebell'];
  inventory jsonb:=public.resolve_user_equipment_inventory(athlete,gear,'c4-final-default','OUTDOOR');
  result jsonb;
  saved uuid;
  saved_snapshot jsonb;
begin
  result:=public.generate_environment_daily_multi_region_v1(athlete,'OUTDOOR',array['Upper','Back'],
    p_duration_minutes=>55,p_inventory=>inventory,p_available_equipment=>gear,p_surface_code=>'ROAD',
    p_outdoor_place_code=>'PARK',p_candidate_count=>8);
  saved:=(result->>'session_id')::uuid;
  if saved is null then raise exception 'Initial Outdoor session failed %',result-'generated_workout'; end if;
  select to_jsonb(s) into saved_snapshot from public.workout_sessions s where s.id=saved;

  result:=public.generate_environment_daily_multi_region_v1(athlete,'OUTDOOR',array['Back','Upper'],
    p_duration_minutes=>55,p_inventory=>inventory,p_available_equipment=>gear,p_surface_code=>'ROAD',
    p_outdoor_place_code=>'PARK',p_candidate_count=>8);
  if result->>'status' is distinct from 'RESUME_EXISTING' or (result->>'session_id')::uuid is distinct from saved then
    raise exception 'Outdoor did not reuse the same preference: %',result-'generated_workout';
  end if;

  perform set_config('ugerod.daily_preferred_regions','{Lower}',true);
  result:=public.generate_environment_daily_multi_region_v1(athlete,'OUTDOOR',array['Upper','Back','Lower','Core'],
    p_duration_minutes=>55,p_inventory=>'[]',p_available_equipment=>'{}',p_surface_code=>'ROAD',
    p_requested_format_code=>'OUTDOOR_CONDITIONING',p_outdoor_place_code=>'PARK',p_candidate_count=>8,
    p_zone_terms=>array['Épaule','Haut du dos / nuque','Genou'],p_replace_session_id=>saved);
  if current_setting('ugerod.daily_preferred_regions',true) is distinct from '{Lower}' then
    raise exception 'The rejected Outdoor replacement leaked its preferences into the caller';
  end if;
  perform set_config('ugerod.daily_preferred_regions','',true);
  if result->>'code' is distinct from 'DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE'
    or (select to_jsonb(s) from public.workout_sessions s where s.id=saved) is distinct from saved_snapshot
    or (select count(*) from public.workout_sessions where user_id=athlete)<>1 then
    raise exception 'Failed replacement changed the existing session: %',result-'generated_workout';
  end if;
  raise notice 'LIFECYCLE OUTDOOR resume=RESUME_EXISTING failure=% rollback=identical',result;
end;
$test$;

do $test$
declare
  athlete uuid:=pg_temp.daily_athlete();
  authored uuid;
  result jsonb;
begin
  insert into public.workout_sessions(user_id,status,duration_minutes,generation_local_date,generated_at,planning_context_json)
  values(athlete,'generated',45,current_date,now(),'{"composer_draft":{"preferences":{"preferred_regions":["Core"]}}}')
  returning id into authored;
  result:=public.d_generate_daily_multi_region_v1(athlete,'General Fitness',45,'normal',array['Upper','Back'],
    p_environment_code=>'HOME',p_candidate_count=>8);
  if result->>'reason' is distinct from 'EXISTING_AUTHORED_SESSION'
    or (select status from public.workout_sessions where id=authored) is distinct from 'generated' then
    raise exception 'Authored session was not preserved: %',result;
  end if;
  begin
    perform public.d_generate_daily_multi_region_v1(gen_random_uuid(),'General Fitness',45,'normal',
      array['Upper','Back'],p_environment_code=>'HOME');
    raise exception 'Cross-user call should have been rejected';
  exception when insufficient_privilege then null;
  end;
  if exists(select 1 from pg_proc p where p.pronamespace='public'::regnamespace
    and p.proname in ('d_generate_daily_multi_region_v1','generate_environment_daily_multi_region_v1')
    and (has_function_privilege('anon',p.oid,'execute') or not has_function_privilege('authenticated',p.oid,'execute')))
  then raise exception 'Incorrect private athlete generation ACL'; end if;
  raise notice 'LIFECYCLE AUTHORED session preserved, cross-user and anonymous access rejected';
end;
$test$;

rollback;
