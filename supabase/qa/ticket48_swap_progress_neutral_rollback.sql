BEGIN;
DO $fixture$
DECLARE u uuid; eq text[]; draft jsonb; item uuid; co jsonb; sid uuid; se uuid; i int; oldid text; newid text; r jsonb; oldpres jsonb;
BEGIN
 CREATE TEMP TABLE qa_swap48(u uuid, sid uuid,se uuid,oldid text,newid text,oldpres jsonb, other_rows jsonb) ON COMMIT DROP;
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 FOR i IN 1..4 LOOP
  u:=('00000000-0000-4000-8000-0000000485'||lpad(i::text,2,'0'))::uuid;
  PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-swap-skill-'||i||'@example.invalid',now(),now());
  INSERT INTO profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  oldid:=(ARRAY['EX473','EX480'])[(i-1)%2+1];newid:=(ARRAY['EX474','EX481'])[(i-1)%2+1];
  draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'skill_engine_version','C4_COMPOSER_SKILL_V1','duration_minutes',45,'environment_code','BOX','progression_intent','MAINTAIN','intent',jsonb_build_object('key','STRENGTH','focus','Strength'),'architecture',jsonb_build_object('key','skill-swap-qa','blocks',jsonb_build_array(jsonb_build_object('type','SKILL','minutes',12,'exercises',(jsonb_build_array(jsonb_build_object('id',oldid))||CASE WHEN i>2 THEN '[{"id":"EX027"}]'::jsonb ELSE '[]'::jsonb END)))));
  INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(u,0,current_date,'available',45,'Strength','MAINTAIN','{"w11":{}}') RETURNING id INTO item;
  PERFORM public.week_save_composer_draft_v1(u,item,draft);
  co:=public.week_compile_composer_day_j_v1(u,item,current_date,6,ARRAY['Aucune'],eq,'BOX');
  IF co->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Fixture compile failed %',co;END IF;
  sid:=(co->>'session_id')::uuid;
  SELECT id,prescription_json INTO se,oldpres FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=oldid;
  r:=public.c4_non_wod_swap_candidate_v3(u,se,'harder',ARRAY[]::text[],newid);
  IF r->>'status' IS DISTINCT FROM 'AVAILABLE' OR NOT coalesce((r#>'{substitute,prescription_json}') @> '{"execution_side_mode":"alternate_sets","duration_fit_status":"FIT"}',false) THEN RAISE EXCEPTION 'Live preview invalid %',r; END IF;
  INSERT INTO qa_swap48 VALUES(u,sid,se,oldid,newid,oldpres,(SELECT coalesce(jsonb_agg(to_jsonb(w) ORDER BY w.id),'[]') FROM public.workout_session_exercises w WHERE w.session_id=sid AND w.id<>se));
 END LOOP;
 PERFORM set_config('request.jwt.claim.sub','',true);
END $fixture$;
DO $test$
DECLARE x record; r jsonb; pr jsonb; stored jsonb; gen jsonb; report jsonb:='[]'; initial_state jsonb;
BEGIN
 FOR x IN SELECT * FROM qa_swap48 LOOP
  PERFORM set_config('request.jwt.claim.sub',x.u::text,true);
  initial_state:=jsonb_build_object('logs',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.id),'[]') FROM public.exercise_logs z WHERE z.user_id=x.u),'progress',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.exercise_id),'[]') FROM public.user_exercise_progress z WHERE z.user_id=x.u),'capabilities',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.exercise_id),'[]') FROM public.user_exercise_capabilities z WHERE z.user_id=x.u));
  r:=public.c4_non_wod_swap_candidate_v3(x.u,x.se,'harder',ARRAY[]::text[],x.newid);
  pr:=r#>'{substitute,prescription_json}';
  IF r->>'status' IS DISTINCT FROM 'AVAILABLE' OR NOT coalesce(pr @> '{"execution_side_mode":"alternate_sets","duration_semantics":"total","duration_fit_status":"FIT","practice_only":true}',false) OR coalesce((pr->>'sets')::int,0)<1 OR coalesce((pr->>'rest_seconds')::int,0)<1 OR (pr->>'predicted_elapsed_seconds')::int>(x.oldpres->>'allocated_duration_seconds')::int THEN RAISE EXCEPTION 'Invalid preview %',r;END IF;
  IF jsonb_build_object('logs',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.id),'[]') FROM public.exercise_logs z WHERE z.user_id=x.u),'progress',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.exercise_id),'[]') FROM public.user_exercise_progress z WHERE z.user_id=x.u),'capabilities',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.exercise_id),'[]') FROM public.user_exercise_capabilities z WHERE z.user_id=x.u)) IS DISTINCT FROM initial_state THEN RAISE EXCEPTION 'Preview changed sport evidence';END IF;
  r:=public.c4_swap_session_exercise_v3(x.u,x.se,'harder',ARRAY[]::text[],false);
  IF r->>'status' IS DISTINCT FROM 'APPLIED' OR r->>'new_exercise_id' IS DISTINCT FROM x.newid THEN RAISE EXCEPTION 'Apply mismatch %',r;END IF;
  SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE id=x.se AND exercise_id=x.newid;
  SELECT coalesce(e->'prescription_json',e->'prescription') INTO gen FROM public.workout_sessions ws CROSS JOIN LATERAL jsonb_array_elements(ws.generated_workout->'blocks') b CROSS JOIN LATERAL jsonb_array_elements(b->'exercises') e WHERE ws.id=x.sid AND coalesce(e->>'exercise_id',e->>'id')=x.newid;
  IF stored IS DISTINCT FROM pr OR gen IS DISTINCT FROM pr THEN RAISE EXCEPTION 'Transport mismatch % % %',pr,stored,gen;END IF;
  IF (SELECT coalesce(jsonb_agg(to_jsonb(w) ORDER BY w.id),'[]') FROM public.workout_session_exercises w WHERE w.session_id=x.sid AND w.id<>x.se) IS DISTINCT FROM x.other_rows THEN RAISE EXCEPTION 'Other exercises modified';END IF;
  IF (SELECT sum((prescription_json->>'predicted_elapsed_seconds')::int) FROM public.workout_session_exercises WHERE session_id=x.sid AND block_key='skill')>720 THEN RAISE EXCEPTION 'Skill budget exceeded';END IF;
  IF jsonb_build_object('logs',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.id),'[]') FROM public.exercise_logs z WHERE z.user_id=x.u),'progress',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.exercise_id),'[]') FROM public.user_exercise_progress z WHERE z.user_id=x.u),'capabilities',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.exercise_id),'[]') FROM public.user_exercise_capabilities z WHERE z.user_id=x.u)) IS DISTINCT FROM initial_state THEN RAISE EXCEPTION 'Swap changed sport evidence';END IF;
  r:=public.c4_swap_session_exercise_v3(x.u,x.se,'equivalent',ARRAY[]::text[],true);
  IF r->>'status' IS DISTINCT FROM 'APPLIED' OR r->>'new_exercise_id' IS DISTINCT FROM x.oldid THEN RAISE EXCEPTION 'Undo mismatch %',r;END IF;
  SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE id=x.se AND exercise_id=x.oldid;
  IF stored->>'duration_fit_status' IS DISTINCT FROM 'FIT' OR stored?'execution_side_mode' OR coalesce((stored->>'sets')::int,0)<1 THEN RAISE EXCEPTION 'Undo structure mismatch %',stored;END IF;
  IF (SELECT coalesce(jsonb_agg(to_jsonb(w) ORDER BY w.id),'[]') FROM public.workout_session_exercises w WHERE w.session_id=x.sid AND w.id<>x.se) IS DISTINCT FROM x.other_rows THEN RAISE EXCEPTION 'Other exercises modified on undo';END IF;
  IF jsonb_build_object('logs',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.id),'[]') FROM public.exercise_logs z WHERE z.user_id=x.u),'progress',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.exercise_id),'[]') FROM public.user_exercise_progress z WHERE z.user_id=x.u),'capabilities',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.exercise_id),'[]') FROM public.user_exercise_capabilities z WHERE z.user_id=x.u)) IS DISTINCT FROM initial_state THEN RAISE EXCEPTION 'Undo changed sport evidence';END IF;
  report:=report||jsonb_build_array(jsonb_build_object('from',x.oldid,'to',x.newid,'sets',pr->'sets','duration',pr->'execution_target_duration_seconds','other_exercises',jsonb_array_length(x.other_rows),'preview_apply_undo','PASS','sport_evidence_unchanged',true));
 END LOOP;
 PERFORM set_config('qa.report',report::text,true);
END $test$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;


