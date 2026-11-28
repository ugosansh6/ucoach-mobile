BEGIN;
DO $qa$
DECLARE u uuid:='00000000-0000-4000-8000-000000000048'; e text; d int; m text; r jsonb; a jsonb; n int:=0;
BEGIN
 FOR e IN SELECT unnest(ARRAY['EX166','EX518','EXW008','EXW032']) LOOP
  FOR d IN SELECT unnest(ARRAY[50,75]) LOOP
   FOR m IN SELECT unnest(ARRAY['WARMUP','AMRAP','EMOM','TABATA','SETS_REPS']) LOOP
    r:=public.c2_solver_prescription(u,e,jsonb_build_object('density',jsonb_build_object('score',d)),m,'MAINTAIN','[]');
    IF m='WARMUP' THEN
      IF r->>'reps_semantics' IS DISTINCT FROM 'total' OR (e<>'EXW032' AND r->>'execution_side_mode' IS DISTINCT FROM 'alternating') THEN RAISE EXCEPTION 'Missing scope/mode % %',e,r;END IF;
    ELSIF r?'execution_side_mode' OR (e='EXW032' AND r->>'reps_semantics' IS DISTINCT FROM 'per_side') THEN RAISE EXCEPTION 'Non-Warmup changed % %',e,r;END IF;
    n:=n+1;
   END LOOP;
  END LOOP;
 END LOOP;
 IF n<>40 THEN RAISE EXCEPTION 'Fixture count';END IF;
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
   movement_id:=(array['EX166','EX518','EXW008','EXW032'])[(i-1)%4+1];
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
   side_expected:=case when movement_id='EXW032' then '{"reps_min":16,"reps_semantics":"total"}'::jsonb else '{"reps_min":6,"reps_semantics":"total","execution_side_mode":"alternating"}'::jsonb end;
   preview_expected:=(side_expected-'reps_min')||jsonb_build_object('reps',side_expected->'reps_min');
   select prescription_json into stored_pres from public.workout_session_exercises where session_id=sid and block_key='warm_up' and exercise_id=movement_id;
   select generated_workout#>'{blocks,0,exercises,0,prescription_json}' into generated_pres from public.workout_sessions where id=sid;
   IF NOT coalesce(stored_pres @> side_expected,false) OR NOT coalesce(generated_pres @> side_expected,false) OR NOT coalesce((preview#>'{blocks,0,exercises,0}') @> preview_expected,false) THEN RAISE EXCEPTION 'ACTIVATION_TRANSPORT_LOST_%: % / % / %',i,side_expected,stored_pres,generated_pres;END IF;
   IF EXISTS(SELECT 1 FROM public.workout_session_exercises WHERE session_id=sid AND block_key='tabata' AND ((prescription_json->>'duration_seconds')::int IS DISTINCT FROM 20 OR prescription_json ? 'execution_side_mode' OR prescription_json ? 'duration_semantics')) THEN RAISE EXCEPTION 'FIXED_INTERVAL_CHANGED';END IF;
   report:=report||jsonb_build_array(jsonb_build_object('case',i,'mode',movement_id,'status','PASS'));
 END LOOP;
 IF jsonb_array_length(report)<>8 THEN RAISE EXCEPTION 'Fixture count';END IF;
 END;
 $qa$;

DO $qa$
DECLARE
 u uuid; draft jsonb; preview jsonb; model_id uuid; item uuid; compiled jsonb; sid uuid; actual jsonb; n int; original jsonb;
BEGIN
 FOR n IN 1..4 LOOP
  u:=('00000000-0000-0000-0000-00009448048'||n)::uuid;
  PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-ticket48-ex474-'||n||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO NOTHING;
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  INSERT INTO public.personal_workout_models(user_id,name,origin,source_key,source_payload) VALUES(u,'QA EX481','PROGRAM','qa-ex474','{"environment_code":"HOME","exercises":[{"candidate_ids":["EX481"],"name":"L-Sit une jambe"}]}'::jsonb) RETURNING id INTO model_id;
  draft:=jsonb_build_object('personal_program_version','PERSONAL_PROGRAM_V1','environment_code','HOME','target_region','Upper','intent','{"focus":"Strength"}'::jsonb,'equipment_ids','["E19"]'::jsonb,'creation_request_id','qa-ex474-'||n,
  'architecture',jsonb_build_object('title','QA EX481','blocks',jsonb_build_array(
    '{"type":"WARMUP","minutes":5,"exercises":[{"id":"EX444","authored_dose":{"sets":2,"target":10,"mode":"reps","rest_seconds":0}}]}'::jsonb,
    jsonb_build_object('type','STRENGTH','minutes',15,'exercises',jsonb_build_array(jsonb_build_object('id','EX481','authored_dose',jsonb_build_object('sets',n,'target',20,'mode','time','rest_seconds',30)))))));
  preview:=public.week_composer_prescription_preview_v1(u,draft,ARRAY['E19']);
  original:=preview#>'{blocks,1,exercises,0,prescription_json}';
  IF original->>'execution_side_mode' IS DISTINCT FROM 'alternate_sets' OR original->>'duration_semantics' IS DISTINCT FROM 'total' OR (original->>'sets')::int IS DISTINCT FROM n OR original->>'execution_target_duration_seconds' IS DISTINCT FROM '20' THEN RAISE EXCEPTION 'EX481 preview mismatch %',original;END IF;
  item:=(public.week_plan_personal_program_v1(model_id,current_date,draft,null)->>'plan_item_id')::uuid;
  compiled:=public.week_compile_composer_day_j_v1(u,item,current_date,6,ARRAY['Aucune'],ARRAY['E19'],'HOME');
  IF compiled->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'EX481 compile mismatch %',compiled;END IF;
  sid:=(compiled->>'session_id')::uuid;
  SELECT prescription_json INTO actual FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id='EX481';
  IF actual IS DISTINCT FROM original THEN RAISE EXCEPTION 'EX481 dose drift % / %',original,actual;END IF;
 END LOOP;
END $qa$;

SELECT 'PASS 40 solver checks, 8 actual warmup preview/save/compile and 4 L-Sit floor authored paths' AS result;
ROLLBACK;