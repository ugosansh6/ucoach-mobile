BEGIN;
DO $flow$
DECLARE i int; u uuid; model uuid; item uuid; sid uuid; d jsonb; pr jsonb; co jsonb; x jsonb; a jsonb; gen jsonb; report jsonb:='[]'; scope text; per_side boolean; e text;
BEGIN
 FOR i IN 1..3 LOOP
  u:=('00000000-0000-4000-8000-0000000498'||lpad(i::text,2,'0'))::uuid;
  PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-program-direction-'||i||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  INSERT INTO public.user_equipment_inventory(user_id,equipment_id,inventory_mode,quantity,load_kg) VALUES(u,'E03','fixed_load',2,8);
  per_side:=i=2;scope:=CASE WHEN per_side THEN 'per_side' ELSE 'total' END;
  e:=CASE WHEN i=1 THEN 'EX586' ELSE 'EX587' END;
  INSERT INTO public.personal_workout_models(user_id,name,origin,source_key,source_payload) VALUES(u,'QA alternance','PROGRAM','qa-alt-'||i,jsonb_build_object('environment_code','HOME','exercises',jsonb_build_array(jsonb_build_object('candidate_ids',jsonb_build_array(e)),jsonb_build_object('candidate_ids',jsonb_build_array('EX517'))))) RETURNING id INTO model;
  d:=jsonb_build_object('creation_request_id','qa-alt-'||i,'personal_program_version','PERSONAL_PROGRAM_V1','environment_code','HOME','target_region','Upper','intent',jsonb_build_object('focus','Strength'),'equipment_ids','["E03","E11"]'::jsonb,'architecture',jsonb_build_object('title','QA alternance','blocks',jsonb_build_array(
  jsonb_build_object('type','WARMUP','minutes',5,'exercises',jsonb_build_array(jsonb_build_object('id',(ARRAY['EXW034','EXW035','EXW039'])[i],'authored_dose',jsonb_build_object('sets',2,'target',7,'mode','reps','rest_seconds',0)))),
  jsonb_build_object('type','STRENGTH','minutes',85,'exercises',jsonb_build_array(jsonb_build_object('id',e,'authored_dose',jsonb_build_object('sets',3,'target',7,'mode','reps','rest_seconds',60,'per_side',per_side)),jsonb_build_object('id','EX517','authored_dose',jsonb_build_object('sets',3,'target',7,'mode','reps','rest_seconds',60)))))));
  pr:=public.week_composer_prescription_preview_v1(u,d,ARRAY['E03','E11']);
  IF pr->>'status'<>'PREVIEW' THEN RAISE EXCEPTION 'Preview failed';END IF;
  IF NOT pr#>'{blocks,0,exercises,0,prescription_json}' @> jsonb_build_object('direction_semantics','total','reps_semantics','total','execution_target_reps',7) OR NOT pr#>'{blocks,1,exercises,0,prescription_json}' @> jsonb_build_object('execution_side_mode','alternating','reps_semantics',scope,'execution_target_reps',7,'load_scope','per_implement') THEN RAISE EXCEPTION 'Preview lost scope';END IF;
  IF NOT pr#>'{blocks,1,exercises,1,prescription_json}' @> '{"execution_side_mode":"alternating","reps_semantics":"total","execution_target_reps":7}'::jsonb THEN RAISE EXCEPTION 'Historical step-up dose changed';END IF;
  co:=public.week_plan_personal_program_v1(model,current_date,d,NULL);
  IF co->>'status'<>'SAVED' THEN RAISE EXCEPTION 'Planning failed %',co->>'status';END IF;
  item:=(co->>'plan_item_id')::uuid;
  co:=public.week_compile_composer_day_j_v1(u,item,current_date,6,ARRAY['Aucune'],ARRAY['E03','E11'],'HOME');
  IF co->>'status'<>'READY' THEN RAISE EXCEPTION 'Compile failed %',co->>'status';END IF;
  sid:=(co->>'session_id')::uuid;
  FOR x IN SELECT ex FROM jsonb_array_elements(pr->'blocks') b CROSS JOIN LATERAL jsonb_array_elements(b->'exercises') ex LOOP
   SELECT prescription_json INTO a FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=x->>'id';
   SELECT coalesce(ex->'prescription_json',ex->'prescription') INTO gen FROM public.workout_sessions ws CROSS JOIN LATERAL jsonb_array_elements(ws.generated_workout->'blocks') b CROSS JOIN LATERAL jsonb_array_elements(b->'exercises') ex WHERE ws.id=sid AND coalesce(ex->>'exercise_id',ex->>'id')=x->>'id';
   IF a IS DISTINCT FROM x->'prescription_json' OR gen IS DISTINCT FROM a THEN RAISE EXCEPTION 'Persisted program drift %',x->>'id';END IF;
  END LOOP;
  report:=report||jsonb_build_array(jsonb_build_object('rotation',(ARRAY['EXW034','EXW035','EXW039'])[i],'reps',7,'exercises',3,'status','PASS'));
 END LOOP;
 PERFORM set_config('qa.program',report::text,true);
END $flow$;
SELECT current_setting('qa.program')::jsonb programs;
ROLLBACK;