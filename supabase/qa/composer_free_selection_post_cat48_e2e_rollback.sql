-- Lot 1 candidate and result assertions on an isolated post-#48 copy.
-- The pre-correction Swap diagnostic remains at candidate commit 980301a.
\set ON_ERROR_STOP on
begin;
set local statement_timeout='60s';
do $local$
begin
  if inet_server_addr() is not null or exists(select 1 from auth.users) then
    raise exception 'Lot 1 qualification requires an empty-auth local fixture over a Unix socket';
  end if;
end $local$;
do $sequences$
declare s record;
begin
  for s in select * from pg_catalog.pg_sequences where schemaname in ('public','auth','ugerod_private') loop
    execute format('alter sequence %I.%I restart with %s',s.schemaname,s.sequencename,coalesce(s.last_value+s.increment_by,s.start_value));
  end loop;
end $sequences$;
\ir ../migrations/20261212171401_composer_free_series_lot1.sql
\ir ../migrations/20261212173752_composer_free_rpc_gate_v1.sql
\ir ../migrations/20261212173800_composer_free_swap_lot1.sql
do $lot1_acl$
begin
  if has_function_privilege('anon','public.week_composer_free_series_v1(uuid,jsonb)','execute')
    or has_function_privilege('authenticated','public.week_composer_free_series_v1(uuid,jsonb)','execute')
    or has_function_privilege('authenticated','ugerod_private.composer_free_swap_preview_v1(uuid,uuid,text,boolean)','execute')
    or has_function_privilege('anon','public.confirm_workout_swap_candidate_v1(uuid,uuid,text,text,text,text[],boolean)','execute')
    or not (select relrowsecurity from pg_class where oid='public.workout_session_swap_history'::regclass)
    or has_column_privilege('authenticated','public.workout_session_swap_history','free_series_snapshot','select,insert,update')
    or has_column_privilege('anon','public.workout_session_swap_history','free_series_snapshot','select,insert,update') then
    raise exception 'Lot 1 internal or authenticated entry point exposed';
  end if;
end $lot1_acl$;
\ir composer_free_lot1_release_gate_cases.sql

-- Exercise the future contract only inside this local, rollback-only transaction.
create or replace function ugerod_private.composer_free_release_enabled_v1()
returns boolean language sql immutable security invoker set search_path to ''
as $$ select true $$;

do $qa$
declare u uuid:=gen_random_uuid(); eq text[]; ctx jsonb; p jsonb; ids jsonb:='[{"id":"EX009"},{"id":"EX033"},{"id":"EX051"},{"id":"EX084"},{"id":"EX093"},{"id":"EX095"},{"id":"EX301"},{"id":"EX307"},{"id":"EX309"},{"id":"EX321"}]'; b text; m int; result jsonb:='[]';
  phase_started timestamptz; automatic_ms numeric;
begin
 insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at) values(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-free-series-'||u||'@example.invalid',now(),now());
 insert into public.profiles(id,weight,experience,subscription_tier) values(u,80,'intermediate','FREE') on conflict(id) do update set weight=80,experience='intermediate',subscription_tier='FREE';
 perform set_config('request.jwt.claim.sub',u::text,true);
 select array_agg(name order by id) into eq from public.equipment_catalog_v2;
 ctx:=jsonb_build_object('preferences','{"version":"composer-preferences-v1","preferred_regions":["Lower"]}'::jsonb,'session_minutes',60,'block_minutes',45,'environment_code','HOME','focus','Strength','equipment_names',to_jsonb(eq),'readiness','normal','progression_intent','MAINTAIN','exercises',ids,'selection_mode','MANUAL');
 foreach b in array array['SKILL','STRENGTH'] loop
  foreach m in array array[12,27,45] loop
   p:=public.week_composer_free_series_v1(u,ctx||jsonb_build_object('block_type',b,'block_minutes',m));
   if p->>'status'<>'CANDIDATE' or jsonb_array_length(p->'exercises')<>10 then raise exception 'FREE_SELECTION_%_%: %',b,m,p;end if;
   if array(select v->>'id' from jsonb_array_elements(p->'exercises') v) is distinct from array(select v->>'id' from jsonb_array_elements(ids) v) then raise exception 'SELECTION_CHANGED';end if;
   result:=result||jsonb_build_array(jsonb_build_object('block',b,'minutes',m,'seconds',p#>'{time,prescribed_seconds}','sets',p#>'{exercises,0,prescription,sets}','count',jsonb_array_length(p->'exercises'),'advisories',p->'advisories'));
  end loop;
 end loop;
 p:=public.week_composer_free_series_v1(u,ctx||jsonb_build_object('block_type','SKILL','exercises','[{"id":"EX033","manual_dose":{"sets":4,"reps":12,"rest_seconds":90}},{"id":"EX301"}]'::jsonb));
 if p#>>'{exercises,0,prescription,sets}'<>'4' or p#>>'{exercises,0,prescription,execution_target_reps}'<>'12' or p#>>'{exercises,0,prescription,rest_seconds}'<>'90' then raise exception 'MANUAL_DOSE_DRIFT: %',p;end if;
 if p#>>'{exercises,1,prescription,execution_target_distance_meters}' is null or p#>>'{exercises,1,prescription,execution_target_duration_seconds}' is not null then raise exception 'DISTANCE_DRIFT';end if;
 result:=result||jsonb_build_array(jsonb_build_object('manual_dose_preserved',true,'seconds',p#>'{time,prescribed_seconds}'));
 p:=public.week_composer_free_series_v1(u,ctx||'{"preferences":{"version":"composer-preferences-v1","skill_target_path_key":"HANDSTAND_HSPU"},"block_type":"SKILL"}');
 if p->>'status'<>'NOT_APPLICABLE' then raise exception 'TECHNICAL_PATH_OVERWRITTEN';end if;
 p:=public.week_composer_free_series_v1(u,ctx||'{"exercises":[{"id":"EX301"}],"equipment_names":[]}');
 if p->>'status'<>'REJECTED' then raise exception 'MISSING_EQUIPMENT_ACCEPTED';end if;
 p:=public.week_composer_free_series_v1(u,ctx||'{"exercises":[{"id":"EX033"},{"id":"EX033"}]}');
 if p->>'status'<>'REJECTED' then raise exception 'DUPLICATE_ACCEPTED';end if;
 begin perform public.week_composer_free_series_v1(gen_random_uuid(),ctx);raise exception 'FOREIGN_ACCOUNT_ACCEPTED';exception when insufficient_privilege then null;end;
 phase_started:=clock_timestamp();
 p:=public.week_composer_skill_authority_v1(u,ctx||jsonb_build_object('free_selection_version','COMPOSER_FREE_SELECTION_V1',
   'block_type','SKILL','propose',true,'selection_mode','AUTOMATIC','exercises','[]'::jsonb,'candidates',ids));
 automatic_ms:=round(extract(epoch from clock_timestamp()-phase_started)*1000,1);
 if p->>'status' is distinct from 'READY' or (p#>>'{time,prescribed_seconds}')::numeric>45*60
   or not (ids @> (select jsonb_agg(jsonb_build_object('id',e->>'id')) from jsonb_array_elements(p->'exercises') e)) then
   raise exception 'Lot 1 automatic shortlist was not feasible: %',p;
 end if;
 result:=result||jsonb_build_array(jsonb_build_object('automatic_ms',automatic_ms,'automatic_count',p->'selected_exercise_count',
   'automatic_prescribed_seconds',p#>'{time,prescribed_seconds}'));
 perform set_config('ugerod.qa_free_series',result::text,true);
end $qa$;
select current_setting('ugerod.qa_free_series')::jsonb result;

do $lot1_long_manual$
declare u uuid:=nullif(current_setting('request.jwt.claim.sub',true),'')::uuid; labels text[]; block_type text; plan jsonb;
  ids jsonb:='[{"id":"EX009"},{"id":"EX033"},{"id":"EX051"},{"id":"EX084"},{"id":"EX093"},{"id":"EX095"},{"id":"EX301"},{"id":"EX307"},{"id":"EX309"},{"id":"EX321"},{"id":"EX081"},{"id":"EX104"}]';
begin
 select array_agg(name order by id) into labels from public.equipment_catalog_v2;
 foreach block_type in array array['SKILL','STRENGTH'] loop
   plan:=public.week_composer_free_series_v1(u,jsonb_build_object('environment_code','HOME',
     'session_minutes',45,'block_minutes',2,'focus','Strength','selection_mode','MANUAL',
     'block_type',block_type,'exercises',ids,'equipment_names',labels));
   if plan->>'status' is distinct from 'CANDIDATE'
     or plan->'advisories' ? 'DURATION_OVER_TARGET' is not true
     or array(select e->>'id' from jsonb_array_elements(plan->'exercises') e)
       is distinct from array(select e->>'id' from jsonb_array_elements(ids) e) then
     raise exception 'Lot 1: a long manual selection was truncated or rejected in %: %',block_type,plan;
   end if;
 end loop;
end $lot1_long_manual$;

-- Additional post-CAT48 qualification: independent catalogue gates and venue quantities.
do $post48$
declare u uuid:=gen_random_uuid(); ctx jsonb; p jsonb; mode text; result jsonb:='[]'; loc text;
begin
 insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at) values(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-free-post48-'||u||'@example.invalid',now(),now());
 insert into public.profiles(id,weight,experience,subscription_tier) values(u,80,'advanced','FREE') on conflict(id) do update set weight=80,experience='advanced',subscription_tier='FREE';
 perform set_config('request.jwt.claim.sub',u::text,true);
 insert into public.user_equipment_inventory(user_id,equipment_id,inventory_mode,quantity,load_kg) values(u,'E03','fixed_load',2,12);
 insert into public.user_environment_equipment_presets(user_id,environment_code,equipment_id,quantity) values(u,'GYM','E03',1),(u,'BOX','E03',2) on conflict(user_id,environment_code,equipment_id) do update set quantity=excluded.quantity;
 ctx:=jsonb_build_object('session_minutes',60,'block_minutes',27,'environment_code','GYM','focus','Strength','equipment_names',jsonb_build_array('E03'),'readiness','normal','progression_intent','MAINTAIN','exercises','[{"id":"EX115"}]'::jsonb,'block_type','STRENGTH');
 foreach mode in array array['MANUAL','AUTOMATIC'] loop
   p:=public.week_composer_free_series_v1(u,ctx||jsonb_build_object('selection_mode',mode));
   if p->>'status' is distinct from 'REJECTED' or p->>'reason' is distinct from 'SKILL_CONTEXT_INCOMPATIBLE' then raise exception 'GYM_PAIR_GUARD_% %',mode,p; end if;
   result:=result||jsonb_build_array(jsonb_build_object('case','GYM_ONE_DB','mode',mode,'status',p->>'status','reason',p->>'reason'));
   foreach loc in array array['HOME','BOX'] loop
     p:=public.week_composer_free_series_v1(u,ctx||jsonb_build_object('environment_code',loc,'selection_mode',mode));
     if p->>'status' is distinct from 'CANDIDATE' then raise exception 'PAIR_AVAILABLE_%_% %',loc,mode,p;end if;
     result:=result||jsonb_build_array(jsonb_build_object('case',loc||'_TWO_DB','mode',mode,'status',p->>'status'));
   end loop;
   p:=public.week_composer_free_series_v1(u,ctx||jsonb_build_object('selection_mode',mode,'exercises','[{"id":"EX601"}]'::jsonb));
   if p->>'reason' is distinct from 'EXERCISE_SELECTION_CLOSED' then raise exception 'CLOSED_V23_% %',mode,p;end if;
   result:=result||jsonb_build_array(jsonb_build_object('case','V23_CLOSED','mode',mode,'status',p->>'status','reason',p->>'reason'));
 end loop;
 update public.user_environment_equipment_presets set quantity=2 where user_id=u and environment_code='GYM' and equipment_id='E03';
 foreach mode in array array['MANUAL','AUTOMATIC'] loop
   p:=public.week_composer_free_series_v1(u,ctx||jsonb_build_object('selection_mode',mode));
   if p->>'status' is distinct from 'CANDIDATE' then raise exception 'GYM_TWO_DB_% %',mode,p;end if;
   result:=result||jsonb_build_array(jsonb_build_object('case','GYM_TWO_DB','mode',mode,'status',p->>'status'));
 end loop;
 if has_function_privilege('anon','public.week_composer_free_series_v1(uuid,jsonb)','EXECUTE') or has_function_privilege('authenticated','public.week_composer_free_series_v1(uuid,jsonb)','EXECUTE') then raise exception 'UNINTENDED_DIRECT_RPC'; end if;
 perform set_config('ugerod.qa_free_post48',result::text,true);
end $post48$;
select current_setting('ugerod.qa_free_post48')::jsonb post48_result;
do $warm$
declare u uuid:=gen_random_uuid(); eq text[]; draft jsonb; p jsonb; c jsonb; item uuid; sid uuid; result jsonb; actual jsonb;
begin
 insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at) values(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-free-warmup-'||u||'@example.invalid',now(),now());
 insert into public.profiles(id,weight,experience,subscription_tier) values(u,80,'intermediate','FREE') on conflict(id) do update set weight=80,experience='intermediate',subscription_tier='FREE';
 perform set_config('request.jwt.claim.sub',u::text,true);
 select array_agg(name order by id) into eq from public.equipment_catalog_v2;
 draft:='{"version":"w11-composer-draft-v1","structure_stable":true,"free_selection_version":"COMPOSER_FREE_SELECTION_V1","skill_engine_version":"C4_COMPOSER_SKILL_V1","duration_minutes":45,"environment_code":"HOME","progression_intent":"MAINTAIN","preferences":{"version":"composer-preferences-v1","preferred_regions":["Lower"]},"intent":{"key":"STRENGTH","focus":"Strength"},"architecture":{"key":"qa-warmup","blocks":[{"type":"WARMUP","minutes":8,"exercises":[{"id":"EX421"},{"id":"EX422"},{"id":"EX429"},{"id":"EX430"},{"id":"EX433"},{"id":"EX438"},{"id":"EXW001"},{"id":"EXW037"},{"id":"EX323"},{"id":"EX423"}]},{"type":"TABATA","minutes":4,"exercises":[{"id":"EX081"}]},{"type":"SKILL","minutes":28,"selection_mode":"MANUAL","exercises":[{"id":"EX033"},{"id":"EX051"}]}]}}'::jsonb;
 p:=public.week_composer_prescription_preview_v1(u,draft,eq);
 if p->>'status'<>'PREVIEW' or jsonb_array_length(p#>'{blocks,0,exercises}')<>10 then raise exception 'FREE_WARMUP_PREVIEW: %',p;end if;
 if not (p#>'{blocks,0,time,advisories}'?'DURATION_OVER_TARGET') then raise exception 'WARMUP_OVER_TARGET_HIDDEN';end if;
 insert into public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json)
 values(u,0,current_date,'available',45,'Strength','MAINTAIN','{"w11":{}}'::jsonb) returning id into item;
 perform public.week_save_composer_draft_v1(u,item,draft);
 c:=public.week_compile_composer_day_j_v1(u,item,current_date,6,array['Aucune'],eq,'HOME');
 if c->>'status'<>'READY' then raise exception 'FREE_WARMUP_COMPILE: %',c;end if;
 sid:=(c->>'session_id')::uuid;
 select v into actual from public.workout_sessions ws,jsonb_array_elements(ws.generated_workout->'blocks') v where ws.id=sid and v->>'block_key'='warm_up';
 if (select count(*) from public.workout_session_exercises where session_id=sid and block_key='warm_up')<>10 then raise exception 'FREE_WARMUP_COUNT';end if;
 if actual->'time' is distinct from p#>'{blocks,0,time}' then raise exception 'FREE_WARMUP_TIME_DRIFT: % vs %',actual->'time',p#>'{blocks,0,time}';end if;
 result:=jsonb_build_object('warmup_count',10,'rounds',actual->'warmup_rounds','time',actual->'time','compile_status',c->>'status','preview_status',p->>'status');
 perform set_config('ugerod.qa_free_warmup',result::text,true);
end $warm$;
select current_setting('ugerod.qa_free_warmup')::jsonb result;

do $qa$
declare u uuid; eq text[]; b text; env text; m int; total int; n int:=0; ids jsonb:='[{"id":"EX009"},{"id":"EX033"},{"id":"EX051"},{"id":"EX084"},{"id":"EX093"},{"id":"EX095"},{"id":"EX301"},{"id":"EX307"},{"id":"EX309"},{"id":"EX321"}]'; draft jsonb; preview jsonb; compiled jsonb; again jsonb; item uuid; sid uuid; actual jsonb; e jsonb; persisted jsonb; result jsonb:='[]';
  phase_started timestamptz; preview_ms numeric; save_ms numeric; compile_ms numeric;
begin
 select array_agg(name order by id) into eq from public.equipment_catalog_v2;
 foreach b in array array['SKILL','STRENGTH'] loop
 foreach env in array array['HOME','BOX','GYM'] loop
 foreach m in array array[12,27,45] loop
   n:=n+1;total:=case when m=12 then 30 else 60 end;
   u:=gen_random_uuid();perform set_config('request.jwt.claim.sub','',true);
   insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at) values(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-free-series-e2e-'||u||'@example.invalid',now(),now());
   insert into public.profiles(id,weight,experience,subscription_tier) values(u,80,'intermediate','FREE') on conflict(id) do update set weight=80,experience='intermediate',subscription_tier='FREE';
   perform set_config('request.jwt.claim.sub',u::text,true);
   if env in ('BOX','GYM') then
     insert into public.user_environment_equipment_presets(user_id,environment_code,equipment_id,quantity)
     select u,env,id,2 from public.equipment_catalog_v2
     on conflict(user_id,environment_code,equipment_id) do update set quantity=excluded.quantity;
   end if;
   draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'free_selection_version','COMPOSER_FREE_SELECTION_V1','skill_engine_version','C4_COMPOSER_SKILL_V1','duration_minutes',total,'environment_code',env,'progression_intent','MAINTAIN','preferences','{"version":"composer-preferences-v1","preferred_regions":["Lower"]}'::jsonb,'intent','{"key":"STRENGTH","focus":"Strength"}'::jsonb,
    'architecture',jsonb_build_object('key','qa-free','blocks',jsonb_build_array(jsonb_build_object('type','WARMUP','minutes',5,'exercises','[{"id":"EX158"}]'::jsonb),jsonb_build_object('type','TABATA','minutes',4,'exercises','[{"id":"EX081"}]'::jsonb),jsonb_build_object('type',b,'minutes',m,'selection_mode','MANUAL','exercises',ids))));
   if m=27 then draft:=jsonb_set(draft,'{architecture,blocks,2,exercises,1,manual_dose}','{"sets":4,"reps":12,"rest_seconds":90}'::jsonb,true);end if;
   phase_started:=clock_timestamp();
   preview:=public.week_composer_prescription_preview_v1(u,draft,eq);
   preview_ms:=round(extract(epoch from clock_timestamp()-phase_started)*1000,1);
   if preview->>'status'<>'PREVIEW' or jsonb_array_length(preview#>'{blocks,2,exercises}')<>10 then raise exception 'FREE_PREVIEW_%: %',n,preview;end if;
   insert into public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json)
   values(u,0,current_date,'available',total,'Strength','MAINTAIN','{"w11":{}}'::jsonb) returning id into item;
   phase_started:=clock_timestamp();
   perform public.week_save_composer_draft_v1(u,item,draft);
   save_ms:=round(extract(epoch from clock_timestamp()-phase_started)*1000,1);
   phase_started:=clock_timestamp();
   compiled:=public.week_compile_composer_day_j_v1(u,item,current_date,6,array['Aucune'],eq,env);
   compile_ms:=round(extract(epoch from clock_timestamp()-phase_started)*1000,1);
   if compiled->>'status'<>'READY' then raise exception 'FREE_COMPILE_%: %',n,compiled;end if;
   sid:=(compiled->>'session_id')::uuid;
   select v into actual from public.workout_sessions ws,jsonb_array_elements(ws.generated_workout->'blocks') v where ws.id=sid and v->>'block_key'=lower(b);
   if (actual#>>'{time,prescribed_seconds}')::numeric is distinct from (preview#>>'{blocks,2,time,prescribed_seconds}')::numeric then raise exception 'FREE_TIME_PARITY_%',n;end if;
   if (select count(*) from public.workout_session_exercises where session_id=sid and block_key=lower(b))<>10 then raise exception 'FREE_COUNT_PARITY_%',n;end if;
   for e in select value from jsonb_array_elements(preview#>'{blocks,2,exercises}') loop
     select prescription_json into persisted from public.workout_session_exercises where session_id=sid and block_key=lower(b) and exercise_id=e->>'id';
     if persisted is distinct from e->'prescription_json' then raise exception 'FREE_DOSE_PARITY_%_%: % vs %',n,e->>'id',persisted,e->'prescription_json';end if;
   end loop;
   again:=public.week_compile_composer_day_j_v1(u,item,current_date,6,array['Aucune'],eq,env);
   if again->>'status'<>'ALREADY_READY' or again->>'session_id'<>sid::text then raise exception 'FREE_IDEMPOTENCE_%',n;end if;
   result:=result||jsonb_build_array(jsonb_build_object('block',b,'env',env,'minutes',m,'count',10,'seconds',actual#>'{time,prescribed_seconds}',
    'advisories',actual->'advisories','dose_parity',true,'time_parity',true,'idempotent',true,
    'preview_ms',preview_ms,'save_ms',save_ms,'compile_ms',compile_ms));
 end loop;end loop;end loop;
 perform set_config('ugerod.qa_free_e2e',result::text,true);
end $qa$;
select current_setting('ugerod.qa_free_e2e')::jsonb result;

-- Model round-trip uses the same free authority as preview and Jour J.
do $model_qa$
declare u uuid; a uuid; b uuid; env text; block_type text;
 eq text[]; d jsonb; p jsonb; saved jsonb; imported jsonb; reused jsonb; ca jsonb; cb jsonb; e jsonb; persisted jsonb; sid uuid; m uuid;
begin
 select array_agg(name order by id) into eq from public.equipment_catalog_v2;
 foreach env in array array['HOME','BOX','GYM'] loop
 u:=gen_random_uuid();
 block_type:=case env when 'GYM' then 'STRENGTH' else 'SKILL' end;
 perform set_config('request.jwt.claim.sub','',true);
 insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
 values(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-free-model-'||u||'@example.invalid',now(),now());
 insert into public.profiles(id,weight,experience,subscription_tier) values(u,80,'intermediate','FREE')
 on conflict(id) do update set weight=80,experience='intermediate',subscription_tier='FREE';
 if env<>'HOME' then
   insert into public.user_environment_equipment_presets(user_id,environment_code,equipment_id,quantity)
   select u,env,id,2 from public.equipment_catalog_v2 on conflict(user_id,environment_code,equipment_id) do update set quantity=excluded.quantity;
 end if;
 insert into public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json)
 values(u,0,current_date,'available',60,'Strength','MAINTAIN','{"w11":{}}') returning id into a;
 insert into public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json)
 values(u,1,current_date+1,'available',60,'Strength','MAINTAIN','{"w11":{}}') returning id into b;
 perform set_config('request.jwt.claim.sub',u::text,true);
 set local role authenticated;
 d:='{"version":"w11-composer-draft-v1","structure_stable":true,"free_selection_version":"COMPOSER_FREE_SELECTION_V1","skill_engine_version":"C4_COMPOSER_SKILL_V1","duration_minutes":60,"environment_code":"HOME","progression_intent":"MAINTAIN","preferences":{"version":"composer-preferences-v1","preferred_regions":["Lower"]},"intent":{"key":"STRENGTH","focus":"Strength"},"architecture":{"key":"qa-free-model","title":"QA free model","blocks":[{"type":"WARMUP","minutes":5,"exercises":[{"id":"EX158"}]},{"type":"TABATA","minutes":4,"exercises":[{"id":"EX081"}]},{"type":"SKILL","minutes":27,"selection_mode":"MANUAL","exercises":[{"id":"EX009"},{"id":"EX033","manual_dose":{"sets":4,"reps":12,"rest_seconds":90}},{"id":"EX051"},{"id":"EX084"},{"id":"EX093"},{"id":"EX095"},{"id":"EX301"},{"id":"EX307"},{"id":"EX309"},{"id":"EX321"}]}]}}';
 d:=jsonb_set(jsonb_set(d,'{environment_code}',to_jsonb(env)),'{architecture,blocks,2,type}',to_jsonb(block_type));
 p:=public.week_composer_prescription_preview_v1(u,d,eq);
 if p->>'status' is distinct from 'PREVIEW' or jsonb_array_length(p#>'{blocks,2,exercises}') is distinct from 10 then raise exception 'FREE_MODEL_PREVIEW_FAILED %',p; end if;
 d:=d||jsonb_build_object('prescription_preview',p);
 saved:=public.week_save_composer_with_model_v1(u,a,d,null,false);
 if saved->>'status' is distinct from 'SAVED' or saved->>'model_id' is null then raise exception 'FREE_MODEL_SAVE_FAILED %',saved; end if;
 m:=(saved->>'model_id')::uuid;
 select draft into imported from public.personal_workout_models where id=m;
 if imported->>'free_selection_version' is distinct from 'COMPOSER_FREE_SELECTION_V1'
 or imported->'architecture' is distinct from d->'architecture'
 or imported->'prescription_preview' is distinct from p then raise exception 'FREE_MODEL_SNAPSHOT_DRIFT'; end if;
 reused:=public.week_save_composer_with_model_v1(u,b,imported||jsonb_build_object('target_date',current_date+1),null,false);
 if reused->>'status' is distinct from 'SAVED' or reused->>'model_id' is distinct from m::text then raise exception 'FREE_MODEL_REUSE_FAILED %',reused; end if;
 ca:=public.week_compile_composer_day_j_v1(u,a,current_date,6,array['Aucune'],eq,env);
 cb:=public.week_compile_composer_day_j_v1(u,b,current_date+1,6,array['Aucune'],eq,env);
 if ca->>'status' is distinct from 'READY' or cb->>'status' is distinct from 'READY' or ca->>'session_id' is not distinct from cb->>'session_id' then raise exception 'FREE_MODEL_COMPILE_FAILED % %',ca,cb; end if;
 foreach sid in array array[(ca->>'session_id')::uuid,(cb->>'session_id')::uuid] loop
   if (select count(*) from public.workout_session_exercises where session_id=sid and block_key=lower(block_type))<>10 then raise exception 'FREE_MODEL_COUNT_DRIFT'; end if;
   for e in select value from jsonb_array_elements(p#>'{blocks,2,exercises}') loop
      select prescription_json into persisted from public.workout_session_exercises where session_id=sid and block_key=lower(block_type) and exercise_id=e->>'id';
      if persisted is distinct from e->'prescription_json' then raise exception 'FREE_MODEL_DOSE_DRIFT_%',e->>'id'; end if;
   end loop;
   if (select prescription_json->>'composer_series_version' from public.workout_session_exercises where session_id=sid and exercise_id='EX033' and block_key=lower(block_type)) is distinct from 'COMPOSER_FREE_SERIES_V1' then raise exception 'FREE_MODEL_VERSION_DRIFT';end if;
 end loop;
 reset role;
 end loop;
end $model_qa$;
select 'PASS free model: HOME Skill, BOX Skill, GYM Strength; six distinct sessions and 60 exact doses' result;


do $free_swap_qa$
declare
  u uuid; equipment_names text[]; draft jsonb; item uuid; compile jsonb; sid uuid; xid uuid;
  original jsonb; other_stations jsonb; b_dose jsonb; c_dose jsonb;
  env text; block_type text; v_direction text; results jsonb:='[]';
  answer jsonb; available jsonb; bulk_available jsonb; before_block jsonb; after_block jsonb; after_prescription jsonb;
  second jsonb; first jsonb; b_id text; c_id text; started_history_count integer; cases integer:=0;
  other_id uuid; contract_key text; checkpoint jsonb; rt jsonb; forbidden boolean;
  saved_state jsonb; history_payload jsonb; realized jsonb;
  started_at timestamptz;
begin
 select array_agg(name order by id) into equipment_names from public.equipment_catalog_v2;
 foreach env in array array['HOME','BOX','GYM'] loop
 foreach block_type in array array['SKILL','STRENGTH'] loop
   u:=gen_random_uuid();perform set_config('request.jwt.claim.sub','',true);
   insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
     values(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-lot1-swap-'||u||'@example.invalid',now(),now());
   insert into public.profiles(id,weight,experience,subscription_tier) values(u,80,'intermediate','FREE')
     on conflict(id) do update set weight=80,experience='intermediate',subscription_tier='FREE';
   perform set_config('request.jwt.claim.sub',u::text,true);
   if env in ('BOX','GYM') then
     insert into public.user_environment_equipment_presets(user_id,environment_code,equipment_id,quantity)
       select u,env,id,2 from public.equipment_catalog_v2
       on conflict(user_id,environment_code,equipment_id) do update set quantity=excluded.quantity;
   end if;
   draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,
     'free_selection_version','COMPOSER_FREE_SELECTION_V1','skill_engine_version','C4_COMPOSER_SKILL_V1',
     'duration_minutes',60,'environment_code',env,'progression_intent','MAINTAIN',
     'preferences','{"version":"composer-preferences-v1","preferred_regions":["Lower"]}'::jsonb,
     'intent','{"key":"STRENGTH","focus":"Strength"}'::jsonb,
     'architecture',jsonb_build_object('key','qa-lot1-swap','blocks',jsonb_build_array(
       jsonb_build_object('type','WARMUP','minutes',5,'exercises','[{"id":"EX158"}]'::jsonb),
       jsonb_build_object('type','TABATA','minutes',4,'exercises','[{"id":"EX081"}]'::jsonb),
       jsonb_build_object('type',block_type,'minutes',6,'selection_mode','MANUAL',
         'exercises','[{"id":"EX033","manual_dose":{"sets":4,"reps":12,"rest_seconds":90}},{"id":"EX009"}]'::jsonb))));
   insert into public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,
     planned_focus,planned_progression_intent,planning_context_json)
     values(u,0,current_date,'available',60,'Strength','MAINTAIN','{"w11":{}}') returning id into item;
   perform public.week_save_composer_draft_v1(u,item,draft);
   compile:=public.week_compile_composer_day_j_v1(u,item,current_date,6,array['Aucune'],equipment_names,env);
   if compile->>'status' is distinct from 'READY' then raise exception 'Lot 1 compile failed in %/%: %',env,block_type,compile; end if;
   sid:=(compile->>'session_id')::uuid;
   select w.id,to_jsonb(w)-'updated_at' into strict xid,original from public.workout_session_exercises w
     where session_id=sid and block_key=lower(block_type) and exercise_id='EX033';
   select jsonb_agg(to_jsonb(w) order by w.id) into other_stations from public.workout_session_exercises w where w.session_id=sid and w.id<>xid;
   select value into before_block from public.workout_sessions s,jsonb_array_elements(s.generated_workout->'blocks') b(value)
     where s.id=sid and value->>'block_key'=lower(block_type);
   select count(*) into started_history_count from public.workout_session_swap_history where session_id=sid;
   started_at:=clock_timestamp();
   set local role authenticated;
   available:=public.get_workout_swap_availability_for_exercise_v1(xid);
   first:=public.next_workout_swap_alternative_v1(xid,'EX033','easier','{}');
   bulk_available:=public.get_workout_swap_availability(sid);
   reset role;
   b_id:=first->>'candidate_exercise_id';
   if b_id is null or b_id is distinct from available#>>'{item,directions,easier,candidate_exercise_id}'
     or b_id is distinct from bulk_available#>>array['items',xid::text,'directions','easier','candidate_exercise_id']
     or first#>>'{prescription,sets}' is distinct from '4' or first#>>'{prescription,rest_seconds}' is distinct from '90'
     or (first#>>'{block_time,unused_seconds}')::numeric >= 0
     or (select to_jsonb(w)-'updated_at' from public.workout_session_exercises w where w.id=xid) is distinct from original
     or (select count(*) from public.workout_session_swap_history where session_id=sid) <> started_history_count then
     raise exception 'Lot 1 preview mismatched %/% % %',env,block_type,available,first;
   end if;
   answer:=public.confirm_workout_swap_candidate_v1(sid,xid,'EX033','EX009','easier','{}',false);
   if answer->>'status' is distinct from 'SWAP_CANDIDATE_CHANGED'
     or (select to_jsonb(w)-'updated_at' from public.workout_session_exercises w where w.id=xid) is distinct from original
     or (select count(*) from public.workout_session_swap_history where session_id=sid) <> started_history_count then
     raise exception 'Lot 1 stale candidate changed session %',answer;
   end if;
   set local role authenticated;
   answer:=public.confirm_workout_swap_candidate_v1(sid,xid,'EX033',b_id,'easier','{}',false);
   reset role;
   if answer->>'status' is distinct from 'APPLIED' then raise exception 'Lot 1 swap not applied: %',answer; end if;
   select prescription_json into b_dose from public.workout_session_exercises where id=xid;
   if b_dose is distinct from first->'prescription' then raise exception 'Lot 1 preview vs persisted dose'; end if;
   select value into after_block from public.workout_sessions s,jsonb_array_elements(s.generated_workout->'blocks') b(value)
     where s.id=sid and value->>'block_key'=lower(block_type);
   if after_block->'time' is distinct from first->'block_time'
     or after_block#>'{mechanic_json,parameters,time}' is distinct from first->'block_time'
     or after_block->'advisories' is distinct from first#>'{block_time,advisories}' then
     raise exception 'Lot 1 block timing drift (%/%): expected %, top-level %, mechanic %',env,block_type,
       first->'block_time',after_block->'time',after_block#>'{mechanic_json,parameters,time}';
   end if;

   set local role authenticated;
   foreach v_direction in array array['equivalent','harder','easier'] loop
     second:=public.next_workout_swap_alternative_v1(xid,b_id,v_direction,array['EX033']);
     exit when second->>'status'='AVAILABLE';
   end loop;
   c_id:=second->>'candidate_exercise_id';
   if c_id is null then raise exception 'Lot 1 no second candidate after %',b_id; end if;
   answer:=public.confirm_workout_swap_candidate_v1(sid,xid,b_id,c_id,second->>'direction',array['EX033'],false);
   reset role;
   if answer->>'status' is distinct from 'APPLIED' then raise exception 'Lot 1 second swap not applied: %',answer; end if;
   select prescription_json into c_dose from public.workout_session_exercises where id=xid;
   if c_dose is distinct from second->'prescription' then raise exception 'Lot 1 second preview did not match';end if;
   set local role authenticated;
   answer:=public.confirm_workout_swap_candidate_v1(sid,xid,c_id,b_id,'equivalent','{}',true);
   reset role;
   if answer->>'status' is distinct from 'APPLIED' or
     (select prescription_json from public.workout_session_exercises where id=xid) is distinct from b_dose then
     raise exception 'Lot 1 Undo C to B lost the exact dose: %',answer;
   end if;
   set local role authenticated;
   answer:=public.confirm_workout_swap_candidate_v1(sid,xid,b_id,'EX033','equivalent','{}',true);
   reset role;
   if answer->>'status' is distinct from 'APPLIED'
     or (select to_jsonb(w)-'updated_at' from public.workout_session_exercises w where w.id=xid) is distinct from original
     or (select jsonb_agg(to_jsonb(w) order by w.id) from public.workout_session_exercises w where w.session_id=sid and w.id<>xid)
       is distinct from other_stations then
     raise exception 'Lot 1 Undo B to A lost snapshot or changed other stations: %',answer;
   end if;
   if env='GYM' then
     perform set_config('request.jwt.claim.sub',gen_random_uuid()::text,true);
     set local role authenticated;
     forbidden:=false;
     begin perform public.get_workout_swap_availability_for_exercise_v1(xid);
     exception when raise_exception then
       if sqlerrm<>'Session exercise instance not found' then raise; end if;
       forbidden:=true;
     end;
     if not forbidden or public.confirm_workout_swap_candidate_v1(sid,xid,'EX033',b_id,'easier','{}',false)->>'status'
       is distinct from 'SESSION_EXERCISE_NOT_FOUND' then raise exception 'Foreign swap allowed';end if;
     reset role;
     perform set_config('request.jwt.claim.sub',u::text,true);
     perform public.e_mark_session_started(sid,current_date);
     select public.composer_player_contract_key_v1(generated_workout,mechanic_json) into contract_key
       from public.workout_sessions where id=sid;
     rt:='{"index":0,"elapsedSeconds":12,"runningSince":null,"actual":null,"load":0,"results":{}}';
     checkpoint:=jsonb_build_object('version','composer-player-progress-v1','sessionId',sid,'exercises','[]'::jsonb,
       'playerCursor',jsonb_build_object('sessionExerciseId',xid))||
       jsonb_build_object(case block_type when 'SKILL' then 'skillRuntime' else 'strengthRuntime' end,rt);
     answer:=public.composer_player_progress_save_v1(sid,contract_key,0,checkpoint);
     if answer->>'status' is distinct from 'SAVED' then raise exception 'Lot 1 checkpoint not saved: %',answer;end if;
     if public.get_workout_swap_availability_for_exercise_v1(xid)#>>'{item,status}' is distinct from 'NO_SAFE_SWAP'
       or public.confirm_workout_swap_candidate_v1(sid,xid,'EX033',b_id,'easier','{}',false)->>'status' is distinct from 'SWAP_CANDIDATE_CHANGED'
       or (select planning_context_json#>'{composer_player_progress_v1,progress}' from public.workout_sessions where id=sid)
         is distinct from checkpoint then raise exception 'Lot 1 paused/input checkpoint lost';end if;
     if block_type='STRENGTH' then
       select id into other_id from public.workout_session_exercises where session_id=sid and exercise_id='EX009' and block_key='strength';
       second:=public.next_workout_swap_alternative_v1(other_id,'EX009','easier','{}');
       c_id:=second->>'candidate_exercise_id';
       if c_id is null then raise exception 'Lot 1 strength future station not available: %',second;end if;
       answer:=public.confirm_workout_swap_candidate_v1(sid,other_id,'EX009',c_id,'easier','{}',false);
       if answer->>'status' is distinct from 'APPLIED'
         or (select planning_context_json#>'{composer_player_progress_v1,progress,strengthRuntime}' from public.workout_sessions where id=sid)
           is distinct from rt then raise exception 'Lot 1 future swap lost current runtime: %',answer;end if;
       answer:=public.confirm_workout_swap_candidate_v1(sid,other_id,c_id,'EX009','equivalent','{}',true);
       if answer->>'status' is distinct from 'APPLIED'
         or (select planning_context_json#>'{composer_player_progress_v1,progress,strengthRuntime}' from public.workout_sessions where id=sid)
           is distinct from rt then raise exception 'Lot 1 future Undo lost current runtime: %',answer;end if;

       realized:='{"source":"composer_skill_player_v1","protocol_completed":false,"skill_sets":[{"set_index":1,"reps":10,"status":"completed","load_kg":null}]}';
       saved_state:=public.composer_player_progress_read_v1(sid);
       checkpoint:=checkpoint||jsonb_build_object('exercises',jsonb_build_array(jsonb_build_object(
         'sessionExerciseId',xid,'status','pending','userExecutionStatus','pending','performanceActualJson',realized)));
       answer:=public.composer_player_progress_save_v1(sid,saved_state->>'contract_key',(saved_state->>'revision')::int,checkpoint);
       if answer->>'status' is distinct from 'SAVED'
         or public.composer_player_progress_read_v1(sid)->'progress' is distinct from checkpoint then
         raise exception 'Lot 1 partial set could not be saved and resumed: %',answer;
       end if;
       select jsonb_agg(jsonb_build_object('session_exercise_id',id,'exercise_id',exercise_id,
          'status',case when id=xid then 'completed' else 'skipped' end,
          'user_execution_status',case when id=xid then 'adapted' else 'not_completed' end,
          'reps_completed',case when id=xid then 10 end,
          'performance_actual_json',case when id=xid then realized else '{}'::jsonb end))
       into history_payload from public.workout_session_exercises where session_id=sid;
       perform public.complete_workout_session_v2(sid,6,3,'QA lot 1',history_payload,null);
       if (select status from public.workout_sessions where id=sid) is distinct from 'completed'
         or not exists(select 1 from public.exercise_logs where session_id=sid and session_exercise_id=xid
           and actual_json#>>'{skill_sets,0,reps}'='10' and actual_json->>'protocol_completed'='false')
         or (select prescription_json->>'execution_target_reps' from public.workout_session_exercises where id=xid) is distinct from '12'
         or public.composer_player_progress_read_v1(sid)->>'closed' is distinct from 'true'
         or public.get_workout_swap_availability_for_exercise_v1(xid)#>>'{item,status}'='AVAILABLE' then
         raise exception 'Lot 1 partial history did not preserve actual 10 and prescribed 12, or the completed session is still editable';
       end if;
       raise notice 'Lot 1: a stored partial set survived resume and became 10 actual reps in history while the dose remained 12';
     end if;
   end if;
   results:=results||jsonb_build_array(jsonb_build_object('environment',env,'block',block_type,
     'path',array['EX033',b_id,(select to_exercise_id from public.workout_session_swap_history where session_id=sid and session_exercise_id=xid and from_exercise_id=b_id order by id desc limit 1),b_id,'EX033'],
     'seconds',first#>'{block_time,prescribed_seconds}',
     'milliseconds',round(extract(epoch from clock_timestamp()-started_at)*1000,1)));
   cases:=cases+1;
 end loop; end loop;
 raise notice 'Lot 1: % swaps and round-trip Undo scenarios passed: %',cases,results;
end $free_swap_qa$;

do $lot1_count_checkpoint$
declare
  athlete uuid:=auth.uid();
  session_id uuid;
  instance_id uuid;
  contract_key text;
  workout jsonb:='{"blocks":[{"block_key":"warmup","warmup_rounds":1}]}';
  dose jsonb:='{"sets":1,"execution_target_count":7,"count_unit":"pas","count_semantics":"per_side","execution_side_mode":"successive"}';
  realized jsonb:='[{"set_index":1,"side":"left","count":7,"status":"completed"},{"set_index":1,"side":"right","count":7,"status":"completed"}]';
  progress jsonb;
  result jsonb;
  refused boolean:=false;
begin
  insert into public.workout_sessions(user_id,status,started_at,generated_workout,mechanic_json,planning_context_json)
    values(athlete,'in_progress',now(),workout,'{}','{"session_source":"W11_COMPOSER_DAY_J"}') returning id into session_id;
  insert into public.workout_session_exercises(session_id,exercise_id,exercise_name,block_key,prescription_json)
    values(session_id,'EXW026','Marche bras levé','warmup',dose) returning id into instance_id;
  contract_key:=public.composer_player_contract_key_v1(workout,'{}');
  progress:=jsonb_build_object('version','composer-player-progress-v1','sessionId',session_id,'exercises',
    jsonb_build_array(jsonb_build_object('sessionExerciseId',instance_id,'status','completed','userExecutionStatus','completed',
     'performanceActualJson',jsonb_build_object('warmup_sets',realized))));
  result:=public.composer_player_progress_save_v1(session_id,contract_key,0,progress);
  if result->>'status' is distinct from 'SAVED'
    or public.composer_player_progress_read_v1(session_id)->'progress' is distinct from progress then
    raise exception 'Lot 1: the two saved sides did not survive the checkpoint: %',result;
  end if;
  begin
    perform public.composer_player_progress_save_v1(session_id,contract_key,1,
      jsonb_set(progress,'{exercises,0,performanceActualJson,warmup_sets}',realized||jsonb_build_array(realized->0)));
  exception when raise_exception then
    if sqlerrm<>'PROGRESS_EXCEEDS_PRESCRIBED_SETS' then raise;end if;
    refused:=true;
  end;
  if not refused then raise exception 'Lot 1: an extra side was accepted';end if;
  raise notice 'Lot 1: EXW026 checkpoint retained both sides and refused an extra unit';
end $lot1_count_checkpoint$;

do $lot_outdoor$
declare
  u uuid; item uuid; sid uuid; i integer; draft jsonb; block_type text;
  equipment_names text[]; equipment_json jsonb; authored jsonb; actual jsonb;
  outdoor_context jsonb:='{"place_code":"PARK","surface_code":"ROAD","running_allowed":false,"reliable_distance":false}';
  preview jsonb; compiled jsonb; dose jsonb; guard jsonb; automatic_context jsonb; results jsonb:='[]';
  start_time timestamptz;
begin
 for i in 1..3 loop
  u:=gen_random_uuid();perform set_config('request.jwt.claim.sub','',true);
  insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
    values(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-lot1-outdoor-'||u||'@example.invalid',now(),now());
  insert into public.profiles(id,weight,experience,subscription_tier) values(u,80,'advanced','PREMIUM')
    on conflict(id) do update set weight=80,experience='advanced',subscription_tier='PREMIUM';
  perform set_config('request.jwt.claim.sub',u::text,true);
  select coalesce(array_agg(name order by id),'{}'),coalesce(jsonb_agg(name order by id),'[]')
    into equipment_names,equipment_json from public.equipment_catalog_v2 where i=2 and id in ('E07','E11');
  if i=2 then
    insert into public.user_environment_equipment_presets(user_id,environment_code,equipment_id,quantity)
      select u,'OUTDOOR',id,1 from public.equipment_catalog_v2 where id in ('E07','E11')
      on conflict(user_id,environment_code,equipment_id) do update set quantity=excluded.quantity;
  end if;
  block_type:=case when i=3 then 'STRENGTH' else 'SKILL' end;
  authored:=case i when 1 then '[{"id":"EX033","manual_dose":{"sets":4,"reps":12,"rest_seconds":90}}]'
     when 2 then '[{"id":"EX033"},{"id":"EX071"}]'
     else '[{"id":"EX033","manual_dose":{"sets":4,"reps":12,"rest_seconds":90}},{"id":"EX009"}]' end::jsonb;
  draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,
    'outdoor_engine_version','COMPOSER_OUTDOOR_V1','outdoor_context',outdoor_context,
    'free_selection_version','COMPOSER_FREE_SELECTION_V1','skill_engine_version','C4_COMPOSER_SKILL_V1',
    'duration_minutes',45,'environment_code','OUTDOOR','progression_intent','MAINTAIN',
    'intent','{"key":"STRENGTH","focus":"Strength"}'::jsonb,
    'architecture',jsonb_build_object('key','qa-lot1-outdoor','blocks',jsonb_build_array(
      jsonb_build_object('type','WARMUP','minutes',6,'exercises','[{"id":"EX158"}]'::jsonb),
      jsonb_build_object('type','TABATA','minutes',4,'exercises','[{"id":"EX087"}]'::jsonb),
      jsonb_build_object('type',block_type,'minutes',27,'selection_mode','MANUAL','exercises',authored))));
  start_time:=clock_timestamp();
  preview:=public.week_composer_prescription_preview_v1(u,draft,equipment_names);
  if preview->>'status' is distinct from 'PREVIEW' then raise exception 'Lot 1 Outdoor preview %: %',i,preview; end if;
  insert into public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,
    planned_focus,planned_progression_intent,planning_context_json)
    values(u,0,current_date,'available',45,'Strength','MAINTAIN','{"w11":{}}') returning id into item;
  guard:=public.week_save_composer_revision_v1(u,item,draft,jsonb_build_object('duration_minutes',45,
    'environment_code','OUTDOOR','surface_code','ROAD','outdoor_place_code','PARK','equipment',equipment_json),false);
  if guard->>'status' is distinct from 'SAVED' then raise exception 'Lot 1 Outdoor save %: %',i,guard; end if;
  compiled:=public.week_compile_composer_outdoor_day_j_v1(u,item,current_date,6,array['Aucune'],equipment_names,'OUTDOOR',outdoor_context);
  if compiled->>'status' is distinct from 'READY' then raise exception 'Lot 1 Outdoor compile %: %',i,compiled; end if;
  sid:=(compiled->>'session_id')::uuid;
  select value into actual from public.workout_sessions s,jsonb_array_elements(s.generated_workout->'blocks') b(value)
    where s.id=sid and value->>'block_key'=lower(block_type);
  for dose in select value from jsonb_array_elements(preview#>'{blocks,2,exercises}') loop
    if (select prescription_json from public.workout_session_exercises where session_id=sid and block_key=lower(block_type)
         and exercise_id=dose->>'id') is distinct from dose->'prescription_json'
      or dose#>>'{prescription_json,composer_series_version}' is distinct from 'COMPOSER_FREE_SERIES_V1' then
      raise exception 'Lot 1 Outdoor persisted dose drift: %',dose;
    end if;
  end loop;
  if actual->'time' is distinct from preview#>'{blocks,2,time}'
    or (select generated_workout#>'{blocks,0,time}' from public.workout_sessions where id=sid)
      is distinct from preview#>'{blocks,0,time}'
    or (select planning_context_json#>'{w11,composer_draft,outdoor_context}' from public.user_training_plan_items where id=item)
      is distinct from outdoor_context then raise exception 'Lot 1 Outdoor time or saved context drift'; end if;
  results:=results||jsonb_build_array(jsonb_build_object('case',i,'block',block_type,
    'milliseconds',round(extract(epoch from clock_timestamp()-start_time)*1000,1)));
  if i=2 then
    automatic_context:=public.week_composer_skill_context_v1(draft,draft#>'{architecture,blocks,2}',equipment_names)
      ||'{"propose":true,"selection_mode":"AUTOMATIC","exercises":[]}'::jsonb;
    guard:=public.week_composer_skill_authority_v1(u,automatic_context);
    if guard->>'status' is distinct from 'READY' or guard->>'selection_mode' is distinct from 'AUTOMATIC' then
      raise exception 'Lot 1 Outdoor automatic producer did not supply a feasible series: %',guard;
    end if;
    guard:=public.week_composer_skill_authority_v1(u,automatic_context||'{"candidates":[]}'::jsonb);
    if guard->>'reason' is distinct from 'OUTDOOR_GYM_UNAVAILABLE' then
      raise exception 'Lot 1 Outdoor automatic producer reused a protected movement: %',guard;
    end if;
  end if;
 end loop;
 guard:=public.week_composer_skill_authority_v1(u,public.week_composer_skill_context_v1(draft,
   (draft#>'{architecture,blocks,2}')||'{"exercises":[{"id":"EX313"}]}','{}'));
 if guard->>'reason' is distinct from 'OUTDOOR_CARDIO_REQUIRES_PROTOCOL' then raise exception 'Running accepted by free strength: %',guard;end if;
 guard:=public.week_composer_cardio_authority_v1(u,public.week_composer_outdoor_context_v1(draft)||jsonb_build_object(
   'environment_code','OUTDOOR','session_minutes',45,'block_minutes',15,'propose',true));
 if guard->>'reason' is distinct from 'OUTDOOR_RUNNING_UNAVAILABLE' then raise exception 'Outdoor no-running restriction failed: %',guard;end if;
 raise notice 'Lot 1 Outdoor: %',results;
end $lot_outdoor$;

rollback;
