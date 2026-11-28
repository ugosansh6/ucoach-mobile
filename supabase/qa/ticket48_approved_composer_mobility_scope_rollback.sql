BEGIN;
DO $qa$
DECLARE u uuid:='00000000-0000-4000-8000-000000000048'; e text; d int; m text; r jsonb; b jsonb; estimate jsonb; n int:=0; side_secs int; tot numeric:=0;
BEGIN
 FOR e IN SELECT unnest(ARRAY['EX161','EX163','EX519','EX520','EX159','EX158']) LOOP
  FOR d IN SELECT unnest(ARRAY[50,75]) LOOP
   FOR m IN SELECT unnest(ARRAY['WARMUP','AMRAP','EMOM','TABATA','SETS_REPS']) LOOP
    b:=public.c2_solver_prescription(u,e,jsonb_build_object('density',jsonb_build_object('score',d)),m,'MAINTAIN','[]');
    r:=public.c2_solver_prescription(u,e,jsonb_build_object('density',jsonb_build_object('score',d),'preparation_context','composer_mobility_v1'),m,'MAINTAIN','[]');
    IF m='WARMUP' AND e IN ('EX161','EX163','EX519','EX520') THEN
      side_secs:=case when e in ('EX161','EX163') then 10 else floor((b->>'duration_seconds_min')::numeric/2)::int end;
      IF NOT r @> jsonb_build_object('duration_seconds_min',side_secs,'duration_seconds_max',side_secs,'duration_semantics','per_side','execution_side_mode','successive','tracking_modes','["time"]'::jsonb) OR r?'reps_min' OR r?'reps_max' THEN RAISE EXCEPTION 'Mobility dose mismatch % %',e,r;END IF;
      estimate:=public.c3_unit_estimate(e,r,'c3-sim-default');
      IF (estimate->>'estimated_active_work_seconds')::numeric IS DISTINCT FROM side_secs*2 THEN RAISE EXCEPTION 'Physical work mismatch';END IF;
      IF d=50 THEN tot:=tot+3*((estimate->>'estimated_active_work_seconds')::numeric+(estimate->>'estimated_transition_seconds')::numeric);END IF;
    ELSIF r IS DISTINCT FROM b THEN RAISE EXCEPTION 'Unexpected non-context change % %',e,m;
    END IF;
    n:=n+1;
   END LOOP;
  END LOOP;
 END LOOP;
 IF n<>60 OR tot>300 THEN RAISE EXCEPTION 'Fixture count or combined 5 minute budget % %',n,tot;END IF;
 IF (select tracking_modes from public.exercises where id='EX161') IS DISTINCT FROM ARRAY['reps']::text[] THEN RAISE EXCEPTION 'Catalog changed';END IF;
END $qa$;
do $qa$
declare
 side_expected jsonb; preview_expected jsonb; stored_pres jsonb; generated_pres jsonb; movement_id text;
 athlete uuid; equipment text[]; equipment_json jsonb; target text; env text;
 ctx jsonb; prefs jsonb; proposal jsonb; draft jsonb; blocks jsonb; selected jsonb;
 preview jsonb; compiled jsonb; again jsonb; actual jsonb; planned jsonb; dose jsonb;
 saved_progress jsonb; progress_state jsonb; progress_result jsonb; original_contract jsonb; original_pres jsonb; protected_id uuid; completion jsonb; completed_payload jsonb; item uuid; sid uuid; i int; report jsonb:='[]'; failed boolean;
begin
 select array_agg(name),jsonb_agg(name) into equipment,equipment_json from public.equipment_catalog_v2;
 for i in 1..8 loop
   athlete:=('00000000-0000-0000-0000-00009424310'||i)::uuid;
   perform set_config('request.jwt.claim.sub','',true);
   insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
   values(athlete,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-composer-skill-'||i||'@example.invalid',now(),now());
   insert into public.profiles(id,weight,experience,subscription_tier) values(athlete,80,'advanced','PREMIUM')
     on conflict(id) do update set weight=80,experience='advanced',subscription_tier='PREMIUM';
   perform set_config('request.jwt.claim.sub',athlete::text,true);
   env:=case when i<=4 then 'HOME' else 'BOX' end;
   target:=case (i-1)%4 when 1 then 'HANDSTAND_HSPU' when 2 then 'PULL_UP_MUSCLE_UP' when 3 then 'BAR_MUSCLE_UP' else null end;
   prefs:=jsonb_build_object('version','composer-preferences-v1','preferred_regions',
     case when target is null then '["Upper","Core"]'::jsonb else '[]'::jsonb end,'skill_target_path_key',target);
   ctx:=jsonb_build_object('preferences',prefs,'session_minutes',45,'block_minutes',12,'environment_code',env,
     'focus','Strength','equipment_names',equipment_json,'readiness','normal','propose',true,
     'exercises',jsonb_build_array(jsonb_build_object('id','EX087')));
   proposal:=public.week_composer_skill_authority_v1(athlete,ctx);
   if proposal->>'status' is distinct from 'READY' then raise exception 'PROPOSAL_%: %',i,proposal; end if;
   select jsonb_agg(jsonb_build_object('id',e->'id','name',e->'name') order by ord) into selected
     from jsonb_array_elements(proposal->'exercises') with ordinality e(e,ord);
   movement_id:=(array['EX161','EX163','EX519','EX520'])[(i-1)%4+1];
   blocks:=jsonb_build_array(
     jsonb_build_object('type','WARMUP','minutes',5,'exercises',jsonb_build_array(jsonb_build_object('id',movement_id))),
     jsonb_build_object('type','TABATA','minutes',4,'exercises',jsonb_build_array(jsonb_build_object('id','EX087'))),
     jsonb_build_object('type','SKILL','minutes',12,'exercises',selected));
   if i=8 then blocks:=blocks||jsonb_build_array(jsonb_build_object('type','WOD','minutes',8,
     'exercises',jsonb_build_array(jsonb_build_object('id','EX033'),jsonb_build_object('id','EX006')))); end if;
   draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'skill_engine_version','C4_COMPOSER_SKILL_V1',
     'wod_engine_version','C4_COMPOSER_V2','mechanic',jsonb_build_object('key','AMRAP'),
     'duration_minutes',45,'environment_code',env,'progression_intent','MAINTAIN','preferences',prefs,
     'intent',jsonb_build_object('key',case when target is null then 'STRENGTH' else 'TECHNIQUE' end,'focus','Strength'),
     'architecture',jsonb_build_object('key','shared-skill-qa','blocks',blocks));

   preview:=public.week_composer_prescription_preview_v1(athlete,draft,equipment);
   if preview->>'status' is distinct from 'PREVIEW' then raise exception 'PREVIEW_%: %',i,preview; end if;
   insert into public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,
     planned_focus,planned_progression_intent,planning_context_json)
   values(athlete,0,current_date,'available',45,'Strength','MAINTAIN','{"w11":{}}'::jsonb) returning id into item;
   perform public.week_save_composer_draft_v1(athlete,item,draft);
   compiled:=public.week_compile_composer_day_j_v1(athlete,item,current_date,6,array['Aucune'],equipment,env);
   if compiled->>'status' is distinct from 'READY' then raise exception 'COMPILE_%: %',i,compiled; end if;
   sid:=(compiled->>'session_id')::uuid;
   side_expected:=jsonb_build_object('duration_seconds',case when movement_id in ('EX161','EX163') then 10 else 8 end,'duration_semantics','per_side','execution_side_mode','successive');
   select prescription_json into stored_pres from public.workout_session_exercises where session_id=sid and block_key='warm_up' and exercise_id=movement_id;
   select generated_workout#>'{blocks,0,exercises,0,prescription_json}' into generated_pres from public.workout_sessions where id=sid;
   IF NOT coalesce(stored_pres @> (side_expected||'{"tracking_modes":["time"],"sets":3}'::jsonb),false)
     OR stored_pres ? 'reps_min' OR NOT coalesce(generated_pres @> side_expected,false)
     OR NOT coalesce((preview#>'{blocks,0,exercises,0}') @> side_expected,false)
     OR (preview#>'{blocks,0,exercises,0,reps}') IS DISTINCT FROM 'null'::jsonb THEN
     RAISE EXCEPTION 'MOBILITY_TRANSPORT_LOST_%: % / % / %',i,side_expected,stored_pres,generated_pres;END IF;
   IF EXISTS(SELECT 1 FROM public.workout_session_exercises WHERE session_id=sid AND block_key='tabata' AND ((prescription_json->>'duration_seconds')::int IS DISTINCT FROM 20 OR prescription_json ? 'execution_side_mode' OR prescription_json ? 'duration_semantics')) THEN RAISE EXCEPTION 'FIXED_INTERVAL_CHANGED';END IF;
   report:=report||jsonb_build_array(jsonb_build_object('case',i,'mode',movement_id,'status','PASS'));
 END LOOP;
 IF jsonb_array_length(report)<>8 THEN RAISE EXCEPTION 'Fixture count';END IF;
 END;
 $qa$;
do $qa$
declare
 side_expected jsonb; preview_expected jsonb; stored_pres jsonb; generated_pres jsonb; movement_id text;
 u uuid; i int; n int; ord int; mins int; t text; target text; equipment text[]; eq jsonb;
 ctx jsonb; proposal jsonb; draft jsonb; blocks jsonb; selected jsonb; preview jsonb; compiled jsonb;
 actual jsonb; planned jsonb; dose jsonb; results jsonb; completion jsonb; item uuid; sid uuid; again jsonb; old_draft jsonb;
 report jsonb:='[]'; has_cardio boolean; has_gym boolean; has_wod boolean; wanted text[]; got text[];
 failed boolean; context jsonb:='{"place_code":"PARK","surface_code":"ROAD","running_allowed":true,"reliable_distance":false}';
begin
 -- Outdoor fixture uses a bounded inventory, not all 52 catalogue items.
 select array_agg(name order by id),jsonb_agg(name order by id) into equipment,eq from public.equipment_catalog_v2 where id in ('E01','E02','E03','E04','E05','E06','E07','E08','E09','E10','E11','E12','E13','E18','E19','E20','E21','E22','E29','E49','E50','E51','E52');
 for i in 1..8 loop
   u:=('00000000-0000-0000-0000-00009429010'||i)::uuid;
   perform set_config('request.jwt.claim.sub','',true);
   insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
   values(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-outdoor-'||i||'@example.invalid',now(),now());
   insert into public.profiles(id,weight,experience,subscription_tier) values(u,80,'advanced','PREMIUM')
     on conflict(id) do update set weight=80,experience='advanced',subscription_tier='PREMIUM';
   perform set_config('request.jwt.claim.sub',u::text,true);
   has_cardio:=i in (1,4,5,7,8); has_gym:=i in (2,4,6,7,8); has_wod:=i in (3,5,6,7);
   n:=has_cardio::int+has_gym::int+has_wod::int;
   movement_id:=(array['EX161','EX163','EX519','EX520'])[(i-1)%4+1];
   blocks:=jsonb_build_array(jsonb_build_object('type','WARMUP','minutes',6,'exercises',jsonb_build_array(jsonb_build_object('id',movement_id))),'{"type":"TABATA","minutes":4,"exercises":[{"id":"EX087"}]}'::jsonb);
   wanted:=array['warm_up','tabata']; ord:=0;
   target:=case when i=8 then 'HANDSTAND_HSPU' else null end;
   -- Reverse order for selected compositions, not only the default arrangement.
   for t in select typ from unnest(case when i in (4,7) then array['WOD','SKILL','CARDIO'] else array['CARDIO','SKILL','WOD'] end) typ loop
     if t='CARDIO' and not has_cardio or t='SKILL' and not has_gym or t='WOD' and not has_wod then continue; end if;
     ord:=ord+1; mins:=45/n + case when ord=1 then 45%n else 0 end;
     ctx:=jsonb_build_object('outdoor_engine_version','COMPOSER_OUTDOOR_V1','outdoor_context',context,
       'environment_code','OUTDOOR','session_minutes',60,'block_minutes',mins,'equipment_names',eq,
       'readiness','normal','progression_intent','MAINTAIN','focus','Conditioning','propose',true,
       'automatic_selection',true,'exercises','[]'::jsonb,
       'preferences',jsonb_build_object('version','composer-preferences-v1','preferred_regions','[]'::jsonb,'skill_target_path_key',target));
     if t='CARDIO' then
       proposal:=public.week_composer_cardio_authority_v1(u,ctx);
       if proposal->>'status' is distinct from 'READY' or proposal#>>'{block,block_key}' is distinct from 'cardio' then raise exception 'CARDIO_%: %',i,proposal; end if;
       if (proposal#>>'{block,mechanic_json,parameters,duration_seconds}')::int is distinct from (proposal#>>'{block,running_protocol,predicted_elapsed_seconds}')::int then raise exception 'CARDIO_DURATION_%: %',i,proposal; end if;
       select jsonb_agg(jsonb_build_object('id',e->>'exercise_id','name',e->>'name')) into selected from jsonb_array_elements(proposal#>'{block,exercises}') e;
     elsif t='SKILL' then
       proposal:=public.week_composer_skill_authority_v1(u,ctx);
       if proposal->>'status' is distinct from 'READY' then raise exception 'GYM_%: %',i,proposal; end if;
       select jsonb_agg(jsonb_build_object('id',e->>'id','name',e->>'name')) into selected from jsonb_array_elements(proposal->'exercises') e;
     else selected:='[{"id":"EX033"},{"id":"EX006"}]';
     end if;
     wanted:=array_append(wanted,case t when 'SKILL' then 'skill' when 'CARDIO' then 'cardio' else 'wod' end);
     blocks:=blocks||jsonb_build_array(jsonb_build_object('type',t,'minutes',mins,'exercises',selected));
   end loop;
   draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'outdoor_engine_version','COMPOSER_OUTDOOR_V1',
     'outdoor_context',context,'skill_engine_version','C4_COMPOSER_SKILL_V1','wod_engine_version','C4_COMPOSER_V2',
     'mechanic',jsonb_build_object('key','AMRAP'),'duration_minutes',60,'environment_code','OUTDOOR','progression_intent','MAINTAIN',
     'preferences',jsonb_build_object('version','composer-preferences-v1','preferred_regions','[]'::jsonb,'skill_target_path_key',target),
     'intent','{"key":"CONDITIONING","focus":"Conditioning"}'::jsonb,
     'architecture',jsonb_build_object('key','outdoor-qa','blocks',blocks));

   preview:=public.week_composer_prescription_preview_v1(u,draft,equipment);
   if preview->>'status' is distinct from 'PREVIEW' then raise exception 'PREVIEW_%: %',i,preview; end if;
   insert into public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,
     planned_focus,planned_progression_intent,planning_context_json)
   values(u,0,current_date,'available',60,'Conditioning','MAINTAIN','{"w11":{}}'::jsonb) returning id into item;
   proposal:=public.week_save_composer_revision_v1(u,item,draft,jsonb_build_object('duration_minutes',60,'environment_code','OUTDOOR',
     'surface_code','ROAD','outdoor_place_code','PARK','equipment',eq),false);
   if proposal->>'status'<>'SAVED' then raise exception 'SAVE_%: %',i,proposal; end if;
   old_draft:=draft;
   compiled:=public.week_compile_composer_outdoor_day_j_v1(u,item,current_date,6,array['Aucune'],equipment,'OUTDOOR',case when i=8 then context||'{"surface_code":"TRAIL"}'::jsonb else context end);
   if compiled->>'status' is distinct from 'READY' then raise exception 'COMPILE_%: %',i,compiled; end if;
   sid:=(compiled->>'session_id')::uuid;
   side_expected:=jsonb_build_object('duration_seconds',case when movement_id in ('EX161','EX163') then 10 else 8 end,'duration_semantics','per_side','execution_side_mode','successive');
   select prescription_json into stored_pres from public.workout_session_exercises where session_id=sid and block_key='warm_up' and exercise_id=movement_id;
   select generated_workout#>'{blocks,0,exercises,0,prescription_json}' into generated_pres from public.workout_sessions where id=sid;
   IF NOT coalesce(stored_pres @> (side_expected||'{"tracking_modes":["time"],"sets":3}'::jsonb),false)
     OR stored_pres ? 'reps_min' OR NOT coalesce(generated_pres @> side_expected,false)
     OR NOT coalesce((preview#>'{blocks,0,exercises,0}') @> side_expected,false)
     OR (preview#>'{blocks,0,exercises,0,reps}') IS DISTINCT FROM 'null'::jsonb THEN
     RAISE EXCEPTION 'MOBILITY_TRANSPORT_LOST_%: % / % / %',i,side_expected,stored_pres,generated_pres;END IF;
   IF EXISTS(SELECT 1 FROM public.workout_session_exercises WHERE session_id=sid AND block_key='tabata' AND ((prescription_json->>'duration_seconds')::int IS DISTINCT FROM 20 OR prescription_json ? 'execution_side_mode' OR prescription_json ? 'duration_semantics')) THEN RAISE EXCEPTION 'FIXED_INTERVAL_CHANGED';END IF;
   report:=report||jsonb_build_array(jsonb_build_object('case',i,'mode',movement_id,'status','PASS'));
 END LOOP;
 IF jsonb_array_length(report)<>8 THEN RAISE EXCEPTION 'Fixture count';END IF;
 END;
 $qa$;

SELECT 'PASS 60 scoped C2 checks and 16 actual HOME/BOX/OUTDOOR mobility transports; fixed interval guard; rollback' AS result;
ROLLBACK;