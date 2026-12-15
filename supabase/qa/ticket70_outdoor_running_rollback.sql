-- #70. Run with psql -v ON_ERROR_STOP=1 against a qualified deployment.
-- Every athlete/session below is synthetic and inserted within this rollback.
-- Optional ugerod.qa_ticket70 case list (CSV) for short individual DEV runs.
begin;
set local statement_timeout = '180s';

do $qa$
<<qa_case>>
declare
  scenario record;
  cases text[] := string_to_array(nullif(current_setting('ugerod.qa_ticket70',true),''),',');
  athlete uuid; session_id uuid; station uuid; item_id uuid;
  result jsonb; report jsonb := '[]'::jsonb; started_at timestamptz;
  snapshot jsonb; draft jsonb; blocks jsonb; context jsonb; gear text[];
  baseline_pool text[]; restricted_pool text[]; run_ids text[];
  elapsed_ms numeric; swapped jsonb; exercise_rows jsonb; alternative text;
  current_exercise text; environment text;
  expected_error boolean; fixtures uuid[] := '{}';
begin
  if public.outdoor_running_exercise_ids_v1() is distinct from array['EX312','EX313','EX512']::text[] then
    raise exception 'Unexpected running classification';
  end if;
  begin
  for scenario in
    select * from (values
      ('park-30',30,'PARK','ROAD','OUTDOOR_CONDITIONING',false,false),
      ('track-45',45,'ATHLETICS_TRACK',null,'OUTDOOR_CONDITIONING_WOD',false,false),
      ('beach-60',60,'BEACH',null,'OUTDOOR_CONDITIONING_ABS',false,false),
      ('street-45',45,'STREET_WORKOUT','ROAD','OUTDOOR_CONDITIONING_GYM',false,true),
      ('forest-60',60,'FOREST_PATH','TRAIL','OUTDOOR_CONDITIONING_WOD',false,true),
      ('track-course-45',45,'ATHLETICS_TRACK',null,'OUTDOOR_CONDITIONING',true,false),
      ('montagne-45-multiple',45,'MOUNTAIN','TRAIL','OUTDOOR_CONDITIONING_WOD',false,true),
      ('week-day-j',45,'CITY_URBAN','ROAD',null,false,false),
      ('candidate-pool',30,null,null,null,false,false),
      ('non-outdoor',45,null,null,null,false,false)
    ) v(name,minutes,place,surface,format,allowed,with_equipment)
    where cases is null or name=any(cases)
  loop
    athlete:=gen_random_uuid();
    fixtures:=array_append(fixtures,athlete);
    perform set_config('request.jwt.claim.sub','',true);
    insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
    values(athlete,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
      'qa-ticket70-'||athlete::text||'@example.invalid',now(),now());
    insert into public.profiles(id,weight,experience,subscription_tier)
    values(athlete,80,'advanced','PREMIUM') on conflict(id) do nothing;
    update public.profiles set weight=80,experience='advanced',subscription_tier='PREMIUM'
      where id=athlete;
    perform set_config('request.jwt.claim.sub',athlete::text,true);
    perform set_config('request.jwt.claim.role','authenticated',true);
    gear:='{}';
    if scenario.with_equipment or scenario.name='non-outdoor' then
      select array_agg(name order by id) into gear from public.equipment_catalog_v2
        where id in ('E01','E02','E03','E04','E05','E06','E07','E08','E09','E10','E12','E13','E18','E19','E20','E21','E29','E50','E51','E52');
    end if;
    started_at:=clock_timestamp();
    if scenario.name='candidate-pool' then
      -- Test a genuinely eligible course candidate before and after the
      -- restriction. A random generation with no course is insufficient.
      perform set_config('ugerod.outdoor_running_allowed','',true);
      select array_agg(exercise_id order by exercise_id) into baseline_pool
      from public.c2_candidate_pool_pre_p1b(athlete,'Conditioning',30,'normal','Full Body','MAINTAIN',
        '{}','[]','WOD',3,'Intermédiaire',100);
      if not coalesce(baseline_pool && array['EX312','EX313']::text[],false) then
        raise exception 'Appropriate comparison fixture must have an eligible running candidate';
      end if;
      perform set_config('ugerod.outdoor_running_allowed','false',true);
      select array_agg(exercise_id order by exercise_id) into restricted_pool
      from public.c2_candidate_pool_pre_p1b(athlete,'Conditioning',30,'normal','Full Body','MAINTAIN',
        '{}','[]','WOD',3,'Intermédiaire',100);
      if restricted_pool is null or restricted_pool && public.outdoor_running_exercise_ids_v1()
        or not public.exercise_environment_eligible_v1('EX442','OUTDOOR')
        or not public.exercise_environment_eligible_v1('EX151','OUTDOOR')
        or public.exercise_environment_eligible_v1('EX312','OUTDOOR') then
        raise exception 'Pool regression %',restricted_pool;
      end if;
      perform set_config('ugerod.outdoor_running_allowed','',true);
      result:=public.outdoor_plan_session_v4(athlete,p_duration_minutes=>30,p_place_code=>'PARK',
        p_running_allowed=>false);
      if result->>'status'='READY' or current_setting('ugerod.outdoor_running_allowed',true)='false' then
        raise exception 'Context leaked on the blocked path: %',result;
      end if;
      report:=report||jsonb_build_array(jsonb_build_object('case',scenario.name,
        'course_initiale',array(select unnest(baseline_pool) intersect select unnest(public.outdoor_running_exercise_ids_v1())),
        'candidats_interdits',array(select unnest(restricted_pool) intersect select unnest(public.outdoor_running_exercise_ids_v1())),
        'locomotion_conservee',array['EX151','EX442']));
      continue;
    elsif scenario.name='non-outdoor' then
      foreach environment in array array['HOME','BOX','GYM'] loop
        if environment='GYM' then
          result:=public.generate_environment_session_v4(athlete,'GYM',p_user_focus=>'Strength',
            p_duration_minutes=>45,p_requested_format_code=>'GYM_STRENGTH',p_target_region=>'Full Body',
            p_available_equipment=>gear,p_running_allowed=>false,p_candidate_count=>8,p_anchor_date=>current_date+2);
        else
          result:=public.d_generate_adaptive_session_v3(athlete,'Conditioning',45,'normal','Full Body',
            p_inventory=>public.resolve_user_equipment_inventory(athlete,gear,'c4-final-default',environment),
            p_available_equipment=>gear,p_environment_code=>environment,p_candidate_count=>8,
            p_anchor_date=>current_date+case when environment='BOX' then 1 else 0 end);
        end if;
        session_id:=nullif(result->>'session_id','')::uuid;
        if session_id is null or not exists(select 1 from public.workout_session_exercises e where e.session_id=qa_case.session_id)
        then raise exception 'Non-Outdoor generation %: %',environment,left(result::text,1100); end if;
        report:=report||jsonb_build_array(jsonb_build_object('case',environment,'status',result->>'status',
          'ids',(select jsonb_agg(distinct e.exercise_id) from public.workout_session_exercises e where e.session_id=qa_case.session_id)));
      end loop;
      continue;
    elsif scenario.name='week-day-j' then
      context:='{"place_code":"CITY_URBAN","surface_code":"ROAD","running_allowed":false,"reliable_distance":false}';
      blocks:='[{"type":"WARMUP","minutes":6,"exercises":[{"id":"EX158"}]},
        {"type":"TABATA","minutes":4,"exercises":[{"id":"EX087"}]},
        {"type":"WOD","minutes":35,"exercises":[{"id":"EX033"},{"id":"EX006"}]}]';
      draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,
        'outdoor_engine_version','COMPOSER_OUTDOOR_V1','outdoor_context',context,'wod_engine_version','C4_COMPOSER_V2',
        'mechanic','{"key":"AMRAP"}'::jsonb,'duration_minutes',45,'environment_code','OUTDOOR','progression_intent','MAINTAIN',
        'intent','{"key":"CONDITIONING","focus":"Conditioning"}'::jsonb,
        'architecture',jsonb_build_object('key','outdoor-qa','blocks',blocks));
      result:=public.week_composer_prescription_preview_v1(athlete,
        jsonb_set(draft,'{architecture,blocks,2,exercises,0,id}','"EX312"'),gear);
      if result->>'reason' is distinct from 'OUTDOOR_RUNNING_NOT_ALLOWED' then
        raise exception 'Preview allowed Shuttle Run %',result;
      end if;
      result:=public.week_composer_prescription_preview_v1(athlete,draft,gear);
      if result->>'status' is distinct from 'PREVIEW' then
        raise exception 'Preview rejected lawful WOD %',result;
      end if;
      insert into public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,
        planned_focus,planned_progression_intent,planning_context_json)
      values(athlete,0,current_date,'available',45,'Conditioning','MAINTAIN','{"w11":{}}') returning id into item_id;
      expected_error:=false;
      begin
        perform public.week_save_composer_draft_v1(athlete,item_id,
          jsonb_set(draft,'{architecture,blocks,2,exercises,0,id}','"EX313"'));
      exception when check_violation then
        if sqlerrm<>'OUTDOOR_RUNNING_NOT_ALLOWED' then raise; end if;
        expected_error:=true;
      end;
      if not expected_error then raise exception 'Composer draft accepted running when unavailable'; end if;
      -- Simulate a pre-existing draft with incompatible content without
      -- touching any non-synthetic plan, and verify Day J rejects the draft.
      update public.user_training_plan_items set planning_context_json=jsonb_build_object('w11',
        jsonb_build_object('composer_draft',jsonb_set(draft,'{architecture,blocks,2,exercises,0,id}','"EX512"')))
        where id=item_id and user_id=athlete;
      result:=public.week_compile_composer_outdoor_day_j_v1(athlete,item_id,current_date,6,array['Aucune'],gear,'OUTDOOR',context-'running_allowed');
      if result->>'reason' is distinct from 'OUTDOOR_RUNNING_NOT_ALLOWED' then
        raise exception 'Day J accepted the invalid saved draft %',result;
      end if;
      update public.user_training_plan_items set planning_context_json=jsonb_build_object('w11',
        jsonb_build_object('future_context','{"surface_code":"ROAD"}'::jsonb,
          'composer_draft',jsonb_set(draft-'outdoor_engine_version'-'outdoor_context',
            '{architecture,blocks,2,exercises,0,id}','"EX312"')))
        where id=item_id and user_id=athlete;
      result:=public.week_compile_composer_outdoor_day_j_v1(athlete,item_id,current_date,6,array['Aucune'],gear,'OUTDOOR',context);
      if result->>'reason' is distinct from 'OUTDOOR_RUNNING_NOT_ALLOWED'
        or current_setting('ugerod.outdoor_running_allowed',true)='false' then
        raise exception 'Legacy Day J lost the restriction or leaked it: %',result;
      end if;
      perform public.week_save_composer_draft_v1(athlete,item_id,draft);
      result:=public.week_compile_composer_outdoor_day_j_v1(athlete,item_id,current_date,6,array['Aucune'],gear,'OUTDOOR',context-'running_allowed');
      session_id:=(result->>'session_id')::uuid;
      select s.planning_context_json into snapshot from public.workout_sessions s where s.id=session_id;
      if result->>'status' is distinct from 'READY' or ugerod_private.outdoor_context_allows_running_v1(snapshot)
        or snapshot#>>'{composer_draft,outdoor_context,surface_code}' is distinct from 'ROAD'
        or not exists(select 1 from public.workout_session_exercises e where e.session_id=qa_case.session_id and e.exercise_id='EX033')
      then raise exception 'Day J lost the Outdoor context or the WOD: % %',result,snapshot; end if;
      report:=report||jsonb_build_array(jsonb_build_object('case',scenario.name,'status',result->>'status',
        'draft_preview_denied','EX312','draft_save_denied','EX313','day_j_denied','EX512','legacy_day_j_denied','EX312',
        'ids',(select jsonb_agg(e.exercise_id order by e.block_key,e.position)
          from public.workout_session_exercises e where e.session_id=qa_case.session_id)));
      continue;
    elsif scenario.name='montagne-45-multiple' then
      result:=public.generate_environment_daily_multi_region_v1(athlete,'OUTDOOR',
        array['Upper','Lower'],p_user_focus=>'Conditioning',p_duration_minutes=>45,
        p_surface_code=>scenario.surface,p_requested_format_code=>scenario.format,p_outdoor_place_code=>scenario.place,
        p_available_equipment=>gear,p_running_allowed=>false,p_candidate_count=>8,p_anchor_date=>current_date);
    else
      result:=public.generate_environment_session_v4(athlete,'OUTDOOR',
        p_target_region=>'Full Body',p_user_focus=>'Conditioning',p_duration_minutes=>scenario.minutes,
        p_surface_code=>scenario.surface,p_requested_format_code=>scenario.format,p_outdoor_place_code=>scenario.place,
        p_available_equipment=>gear,p_progression_intent=>'MAINTAIN',p_running_allowed=>scenario.allowed,
        p_candidate_count=>8,p_anchor_date=>current_date);
    end if;
    elapsed_ms:=round(extract(epoch from clock_timestamp()-started_at)*1000);
    session_id:=nullif(result->>'session_id','')::uuid;
    if session_id is null or result->>'status' is distinct from 'GENERATED' then
      raise exception 'Outdoor generation % after % ms: %',scenario.name,elapsed_ms,left(result::text,3000);
    end if;
    select w.planning_context_json,w.generated_workout into snapshot,blocks from public.workout_sessions w
      where w.id=session_id and w.user_id=athlete;
    select jsonb_agg(jsonb_build_object('block',e.block_key,'id',e.exercise_id) order by e.block_key,e.position),
      array_agg(distinct e.exercise_id) filter (where e.exercise_id=any(public.outdoor_running_exercise_ids_v1()))
      into exercise_rows,run_ids from public.workout_session_exercises e where e.session_id=qa_case.session_id;
    if exercise_rows is null or scenario.allowed is distinct from ugerod_private.outdoor_context_allows_running_v1(snapshot)
      or scenario.allowed is distinct from public.outdoor_blocks_contain_running_v1(blocks->'blocks')
      or scenario.allowed is distinct from (run_ids is not null)
      or current_setting('ugerod.outdoor_running_allowed',true)='false'
    then raise exception 'Mismatch for %: % % %',scenario.name,snapshot,run_ids,exercise_rows; end if;
    report:=report||jsonb_build_array(jsonb_build_object('case',scenario.name,'status',result->>'status',
      'format',result->>'format_code','ms',elapsed_ms,'exercises',exercise_rows));
    if scenario.name='park-30' then
      result:=public.generate_environment_session_v4(athlete,'OUTDOOR',
        p_target_region=>'Full Body',p_user_focus=>'Conditioning',p_duration_minutes=>30,
        p_surface_code=>'ROAD',p_requested_format_code=>scenario.format,p_outdoor_place_code=>'PARK',
        p_progression_intent=>'MAINTAIN',p_running_allowed=>false,p_candidate_count=>8,p_anchor_date=>current_date);
      if result->>'status' is distinct from 'RESUME_EXISTING' or (result->>'session_id')::uuid is distinct from session_id
        then raise exception 'Compatible resumption failed: %',left(result::text,800); end if;
      result:=public.generate_environment_session_v4(athlete,'OUTDOOR',
        p_target_region=>'Full Body',p_user_focus=>'Conditioning',p_duration_minutes=>30,
        p_surface_code=>'ROAD',p_requested_format_code=>scenario.format,p_outdoor_place_code=>'PARK',
        p_progression_intent=>'MAINTAIN',p_running_allowed=>true,p_candidate_count=>8,p_anchor_date=>current_date);
      if result->>'status' is distinct from 'EXISTING_GENERATED_SESSION_CONFLICT' then
        raise exception 'Silently reused a different context %',left(result::text,800); end if;
      select e.id,e.exercise_id into station,current_exercise from public.workout_session_exercises e
        where e.session_id=qa_case.session_id and e.block_key='wod' order by e.position limit 1;
      if station is null then raise exception 'Missing replacement fixture'; end if;
      swapped:=public.confirm_workout_swap_candidate_v1(session_id,station,current_exercise,'EX312',
        'equivalent',array[]::text[],false);
      if swapped->>'status' is distinct from 'SWAP_CANDIDATE_CHANGED'
        or ugerod_private.outdoor_session_contains_running_v1(session_id,blocks)
      then raise exception 'Forced swap introduced running %',swapped; end if;
      swapped:=public.next_workout_swap_alternative_v1(station,current_exercise,'equivalent',array[]::text[]);
      alternative:=swapped->>'candidate_exercise_id';
      if swapped->>'status' is distinct from 'AVAILABLE' or alternative is null
        or alternative=any(public.outdoor_running_exercise_ids_v1())
        or not (swapped->'excluded_exercise_ids' @> to_jsonb(public.outdoor_running_exercise_ids_v1()))
      then raise exception 'Lawful alternative not found or exclusions lost: %',swapped; end if;
      swapped:=public.confirm_workout_swap_candidate_v1(session_id,station,current_exercise,alternative,
        'equivalent',array[]::text[],false);
      if swapped->>'status' is distinct from 'APPLIED'
        or not exists(select 1 from public.workout_session_exercises e where e.id=station and e.exercise_id=alternative)
      then raise exception 'Lawful replacement was not persisted: %',swapped; end if;
      expected_error:=false;
      begin
        update public.workout_session_exercises e set exercise_id='EX512'
          where e.id=station and e.session_id=qa_case.session_id;
      exception when check_violation then
        if sqlerrm<>'OUTDOOR_RUNNING_NOT_ALLOWED' then raise; end if;
        expected_error:=true;
      end;
      if not expected_error then raise exception 'Exercise write boundary allowed running'; end if;
      expected_error:=false;
      begin
        update public.workout_sessions w set generated_workout=jsonb_build_object('blocks',
          jsonb_build_array(jsonb_build_object('block_key','tabata','exercises','[{"exercise_id":"EX313"}]'::jsonb)))
          where w.id=session_id and w.user_id=athlete;
      exception when check_violation then
        if sqlerrm<>'OUTDOOR_RUNNING_NOT_ALLOWED' then raise; end if;
        expected_error:=true;
      end;
      if not expected_error then raise exception 'Plan write boundary allowed running'; end if;
      result:=public.change_workout_session_plan_fast_v3(athlete,session_id);
      session_id:=nullif(result->>'new_session_id','')::uuid;
      if session_id is null or result->>'status' is distinct from 'APPLIED' then
        raise exception 'Plan B did not produce an alternative: %',left(result::text,1500);
      end if;
      select w.planning_context_json,w.generated_workout into snapshot,blocks from public.workout_sessions w
        where w.id=session_id and w.user_id=athlete;
      if ugerod_private.outdoor_context_allows_running_v1(snapshot)
        or ugerod_private.outdoor_session_contains_running_v1(session_id,blocks)
      then raise exception 'Plan B lost the course restriction'; end if;
      result:=public.e_mark_session_started(session_id,current_date);
      if result->>'status' is distinct from 'IN_PROGRESS' then raise exception 'Re-entry failed %',result; end if;
      report:=report||jsonb_build_array(jsonb_build_object('case','plan-b-swap-resume',
        'forced_swap','SWAP_CANDIDATE_CHANGED','successful_swap',alternative,
        'resume','RESUME_EXISTING','context_change','EXISTING_GENERATED_SESSION_CONFLICT',
        'plan_b','APPLIED','start',result->>'status','write_guards',2,
        'ids',(select jsonb_agg(e.exercise_id order by e.block_key,e.position)
           from public.workout_session_exercises e where e.session_id=qa_case.session_id)));
    end if;
  end loop;
  if cardinality(fixtures)=0 then raise exception 'No matching Ticket 70 QA case'; end if;
  raise exception using errcode='UG070',message='Rollback Ticket 70 fixtures';
  exception when sqlstate 'UG070' then null;
  end;
  if exists(select from auth.users u where u.id=any(fixtures))
    or exists(select from public.profiles p where p.id=any(fixtures))
    or exists(select from public.workout_sessions w where w.user_id=any(fixtures))
    or exists(select from public.user_training_plan_items i where i.user_id=any(fixtures)) then
    raise exception 'Ticket 70 fixtures survived the savepoint';
  end if;
  perform set_config('ugerod.qa_ticket70_report',report::text,true);
end
$qa$;

select current_setting('ugerod.qa_ticket70_report')::jsonb as ticket70;
rollback;
