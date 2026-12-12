-- Included by the rollback-only Lot 1 qualification on a local fixture.
do $lot1_release_qa$
declare
  athlete uuid := gen_random_uuid();
  home_item uuid;
  outdoor_item uuid;
  home_draft jsonb := '{"version":"w11-composer-draft-v1","structure_stable":true,"environment_code":"HOME","duration_minutes":30,"free_selection_version":"COMPOSER_FREE_SELECTION_V1","architecture":{"key":"qa-release-gate","blocks":[{"type":"WARMUP","minutes":6,"exercises":[{"id":"EX158"}]}]},"prescription_preview":{"status":"PREVIEW"}}';
  outdoor_draft jsonb;
  outdoor_context jsonb := '{"place_code":"PARK","surface_code":"ROAD","running_allowed":false,"reliable_distance":false}';
  skill_context jsonb := '{"environment_code":"HOME","free_selection_version":"COMPOSER_FREE_SELECTION_V1","session_minutes":30,"block_minutes":15,"focus":"Strength","exercises":[{"id":"EX033"}]}';
  t record;
  checks integer := 0;
begin
  if ugerod_private.composer_free_release_enabled_v1() is distinct from false
    or has_function_privilege('authenticated','ugerod_private.composer_free_release_enabled_v1()','execute')
    or has_function_privilege('anon','ugerod_private.composer_free_release_enabled_v1()','execute')
    or has_function_privilege('service_role','ugerod_private.composer_free_release_enabled_v1()','execute')
    or has_column_privilege('authenticated','public.user_training_plan_items','planning_context_json','insert,update')
    or has_column_privilege('authenticated','public.workout_sessions','planning_context_json','insert,update')
    or has_column_privilege('authenticated','public.workout_session_exercises','prescription_json','insert,update') then
    raise exception 'Lot 1: the server release flag or a server-owned contract is writable by a client';
  end if;

  begin
    insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
      values(athlete,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-lot1-release-'||athlete||'@example.invalid',now(),now());
    insert into public.profiles(id,weight,experience,subscription_tier)
      values(athlete,80,'intermediate','FREE') on conflict(id) do nothing;
    outdoor_draft := home_draft||jsonb_build_object('environment_code','OUTDOOR','outdoor_engine_version','COMPOSER_OUTDOOR_V1','outdoor_context',outdoor_context);
    insert into public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json)
      values(athlete,0,current_date,'available',30,'Strength','MAINTAIN',jsonb_build_object('w11',jsonb_build_object('composer_draft',home_draft)))
      returning id into home_item;
    insert into public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json)
      values(athlete,1,current_date,'available',30,'Strength','MAINTAIN',jsonb_build_object('w11',jsonb_build_object('composer_draft',outdoor_draft)))
      returning id into outdoor_item;
    perform set_config('request.jwt.claim.sub',athlete::text,true);
    set local role authenticated;

    for t in select * from (values
      ('Skill', 'select public.week_composer_skill_authority_v1($1,$5)'),
      ('Automatic Skill', 'select public.week_composer_skill_authority_v1($1,$5||''{"propose":true,"selection_mode":"AUTOMATIC","candidates":[{"id":"EX033"}]}''::jsonb)'),
      ('Preview including Warm-up', 'select public.week_composer_prescription_preview_v1($1,$2,''{}'')'),
      ('Draft save', 'select public.week_save_composer_draft_v1($1,$3,$2)'),
      ('Draft revision', 'select public.week_save_composer_revision_v1($1,$3,$2,null,false)'),
      ('Save with model', 'select public.week_save_composer_with_model_v1($1,$3,$2,null,false)'),
      ('Plan creation', 'select public.week_create_composer_plan_v1($1,current_date,$2,null,''qa-release-gate'')'),
      ('Day J', 'select public.week_compile_composer_day_j_v1($1,$3,current_date,6,array[''Aucune''],''{}'',''HOME'')'),
      ('Outdoor Day J', 'select public.week_compile_composer_outdoor_day_j_v1($1,$4,current_date,6,array[''Aucune''],''{}'',''OUTDOOR'',$6)')
    ) as cases(label, statement) loop
      begin
        execute t.statement using athlete,home_draft,home_item,outdoor_item,skill_context,outdoor_context;
        raise exception 'Lot 1: % accepted a free draft with the release off',t.label;
      exception when sqlstate '55000' then
        if sqlerrm<>'COMPOSER_FREE_SELECTION_DISABLED' then raise; end if;
        checks:=checks+1;
      end;
    end loop;

    if public.week_composer_prescription_preview_v1(athlete,home_draft-'free_selection_version','{}')->>'status'
      is distinct from 'PREVIEW' then
      raise exception 'Lot 1: the same historical preview was rejected';
    end if;
    reset role;

    if checks<>9 or exists(select 1 from public.workout_sessions where user_id=athlete)
      or exists(select 1 from public.personal_workout_models where user_id=athlete)
      or (select count(*) from public.user_training_plan_items where user_id=athlete)<>2
      or (select planning_context_json#>'{w11,composer_draft}' from public.user_training_plan_items where id=home_item) is distinct from home_draft then
      raise exception 'Lot 1: a closed RPC changed a draft, model, or session';
    end if;
    raise notice 'Lot 1: 9 authenticated entry points refused free composition; historical preview passed and stored data stayed identical';
    raise sqlstate 'QAL01';
  exception when sqlstate 'QAL01' then
    -- Keep the rest of the qualification isolated from these fixtures as well.
    null;
  end;
end $lot1_release_qa$;
