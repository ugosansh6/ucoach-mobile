-- #48 P3: real authored EX474 preview -> saved plan -> compiled snapshot; rollback.
BEGIN;
DO $qa$
DECLARE
 u uuid; draft jsonb; preview jsonb; model_id uuid; item uuid; compiled jsonb; sid uuid; actual jsonb; n int; original jsonb;
BEGIN
 FOR n IN 1..4 LOOP
  u:=('00000000-0000-0000-0000-00009448047'||n)::uuid;
  PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-ticket48-ex474-'||n||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO NOTHING;
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  INSERT INTO public.personal_workout_models(user_id,name,origin,source_key,source_payload) VALUES(u,'QA EX474','PROGRAM','qa-ex474','{"environment_code":"HOME","exercises":[{"candidate_ids":["EX474"],"name":"L-Sit une jambe"}]}'::jsonb) RETURNING id INTO model_id;
  draft:=jsonb_build_object('personal_program_version','PERSONAL_PROGRAM_V1','environment_code','HOME','target_region','Upper','intent','{"focus":"Strength"}'::jsonb,'equipment_ids','["E19"]'::jsonb,'creation_request_id','qa-ex474-'||n,
  'architecture',jsonb_build_object('title','QA EX474','blocks',jsonb_build_array(
    '{"type":"WARMUP","minutes":5,"exercises":[{"id":"EX444","authored_dose":{"sets":2,"target":10,"mode":"reps","rest_seconds":0}}]}'::jsonb,
    jsonb_build_object('type','STRENGTH','minutes',15,'exercises',jsonb_build_array(jsonb_build_object('id','EX474','authored_dose',jsonb_build_object('sets',n,'target',20,'mode','time','rest_seconds',30)))))));
  preview:=public.week_composer_prescription_preview_v1(u,draft,ARRAY['E19']);
  original:=preview#>'{blocks,1,exercises,0,prescription_json}';
  IF original->>'execution_side_mode' IS DISTINCT FROM 'alternate_sets' OR original->>'duration_semantics' IS DISTINCT FROM 'total' OR (original->>'sets')::int IS DISTINCT FROM n OR original->>'execution_target_duration_seconds' IS DISTINCT FROM '20' THEN RAISE EXCEPTION 'EX474 preview mismatch %',original;END IF;
  item:=(public.week_plan_personal_program_v1(model_id,current_date,draft,null)->>'plan_item_id')::uuid;
  compiled:=public.week_compile_composer_day_j_v1(u,item,current_date,6,ARRAY['Aucune'],ARRAY['E19'],'HOME');
  IF compiled->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'EX474 compile mismatch %',compiled;END IF;
  sid:=(compiled->>'session_id')::uuid;
  SELECT prescription_json INTO actual FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id='EX474';
  IF actual IS DISTINCT FROM original THEN RAISE EXCEPTION 'EX474 dose drift % / %',original,actual;END IF;
 END LOOP;
END $qa$;
SELECT 'PASS EX474 actual authored program preview/save/compile, 1-4 sets exact JSON parity' AS result;
ROLLBACK;