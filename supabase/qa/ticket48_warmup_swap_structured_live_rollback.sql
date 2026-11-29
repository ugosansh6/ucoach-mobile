BEGIN;
DO $fixture$
DECLARE u uuid; eq text[]; draft jsonb; it uuid; co jsonb; sid uuid; se uuid; i int; oldid text; newid text; prev jsonb; oldpres jsonb; selected jsonb;
BEGIN
 CREATE TEMP TABLE qa_warm48(u uuid,sid uuid,se uuid,oldid text,newid text,oldpres jsonb,others jsonb) ON COMMIT DROP;
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 FOR i IN 1..4 LOOP
  u:=('00000000-0000-4000-8000-0000000488'||lpad(i::text,2,'0'))::uuid;
  PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-warm48-'||i||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  oldid:=(ARRAY['EX589','EX588','EX589','EX166'])[i];newid:=(ARRAY['EX588','EX589','EX588','EX161'])[i];
  selected:=jsonb_build_array(jsonb_build_object('id',oldid))||CASE WHEN i>=3 THEN '[{"id":"EX444"}]'::jsonb ELSE '[]'::jsonb END;
  draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'skill_engine_version','C4_COMPOSER_SKILL_V1','duration_minutes',45,'environment_code','HOME','progression_intent','MAINTAIN','intent',jsonb_build_object('key','STRENGTH','focus','Strength'),'architecture',jsonb_build_object('key','warm-swap-qa','blocks',jsonb_build_array(jsonb_build_object('type','WARMUP','minutes',5,'exercises',selected))));
  INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(u,0,current_date,'available',45,'Strength','MAINTAIN','{"w11":{}}') RETURNING id INTO it;
  PERFORM public.week_save_composer_draft_v1(u,it,draft);
  co:=public.week_compile_composer_day_j_v1(u,it,current_date,6,ARRAY['Aucune'],eq,'HOME');
  IF co->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Fixture compile failed %',co;END IF;
  sid:=(co->>'session_id')::uuid;
  SELECT id,prescription_json INTO se,oldpres FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=oldid;
  prev:=public.c4_non_wod_swap_candidate_v3(u,se,'equivalent',ARRAY[]::text[],newid);
  IF prev->>'status' IS DISTINCT FROM 'AVAILABLE' OR prev#>'{substitute,prescription_json,sets}' IS DISTINCT FROM oldpres->'sets' THEN RAISE EXCEPTION 'Live rounds lost %',prev;END IF;
  INSERT INTO qa_warm48 VALUES(u,sid,se,oldid,newid,oldpres,(SELECT coalesce(jsonb_agg(to_jsonb(w) ORDER BY w.id),'[]') FROM public.workout_session_exercises w WHERE w.session_id=sid AND w.id<>se));
 END LOOP;
END $fixture$;
DO $verify$ BEGIN IF md5(pg_get_functiondef('public.c4_non_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure))<>'7e89704dcc8608cbdcddaf982161e7ee' THEN RAISE EXCEPTION 'Unexpected live swap';END IF;END $verify$;
DO $test$
DECLARE x record; r jsonb; pr jsonb; stored jsonb; gen jsonb; report jsonb:='[]'; exclusions text[];
BEGIN
 FOR x IN SELECT * FROM qa_warm48 LOOP
  PERFORM set_config('request.jwt.claim.sub',x.u::text,true);
  SELECT array_agg(id) INTO exclusions FROM public.exercises WHERE id<>x.newid;
  r:=public.c4_non_wod_swap_candidate_v3(x.u,x.se,'equivalent',exclusions,NULL);
  pr:=r#>'{substitute,prescription_json}';
  IF r->>'status' IS DISTINCT FROM 'AVAILABLE' OR r->>'new_exercise_id' IS DISTINCT FROM x.newid OR pr->'sets' IS DISTINCT FROM x.oldpres->'sets' OR pr->'rest_seconds' IS DISTINCT FROM x.oldpres->'rest_seconds' THEN RAISE EXCEPTION 'Preview invalid %',r;END IF;
  IF x.newid='EX588' AND NOT pr @> '{"execution_side_mode":"alternating","reps_semantics":"per_side"}' THEN RAISE EXCEPTION 'Alternation lost';END IF;
  IF x.newid='EX589' AND (pr?'execution_side_mode' OR pr->>'reps_semantics'<>'total') THEN RAISE EXCEPTION 'Bilateral corrupted';END IF;
  IF x.newid='EX161' AND NOT pr @> '{"duration_seconds":10,"duration_semantics":"per_side","execution_side_mode":"successive"}' THEN RAISE EXCEPTION 'Mobility lost';END IF;
  r:=public.c4_swap_session_exercise_v3(x.u,x.se,'equivalent',exclusions,false);
  IF r->>'status' IS DISTINCT FROM 'APPLIED' OR r->>'new_exercise_id' IS DISTINCT FROM x.newid THEN RAISE EXCEPTION 'Apply mismatch %',r;END IF;
  SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE id=x.se AND exercise_id=x.newid;
  SELECT coalesce(e->'prescription_json',e->'prescription') INTO gen FROM public.workout_sessions ws CROSS JOIN LATERAL jsonb_array_elements(ws.generated_workout->'blocks') b CROSS JOIN LATERAL jsonb_array_elements(b->'exercises') e WHERE ws.id=x.sid AND coalesce(e->>'exercise_id',e->>'id')=x.newid;
  IF stored IS DISTINCT FROM pr OR gen IS DISTINCT FROM pr THEN RAISE EXCEPTION 'Transport mismatch % %',stored IS DISTINCT FROM pr,gen IS DISTINCT FROM pr;END IF;
  IF (SELECT coalesce(jsonb_agg(to_jsonb(w) ORDER BY w.id),'[]') FROM public.workout_session_exercises w WHERE w.session_id=x.sid AND w.id<>x.se) IS DISTINCT FROM x.others THEN RAISE EXCEPTION 'Other exercise modified';END IF;
  r:=public.c4_swap_session_exercise_v3(x.u,x.se,'equivalent',ARRAY[]::text[],true);
  IF r->>'status' IS DISTINCT FROM 'APPLIED' OR r->>'new_exercise_id' IS DISTINCT FROM x.oldid THEN RAISE EXCEPTION 'Undo mismatch %',r;END IF;
  SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE id=x.se AND exercise_id=x.oldid;
  IF stored->'sets' IS DISTINCT FROM x.oldpres->'sets' OR stored->'rest_seconds' IS DISTINCT FROM x.oldpres->'rest_seconds' THEN RAISE EXCEPTION 'Undo rounds lost';END IF;
  IF (SELECT coalesce(jsonb_agg(to_jsonb(w) ORDER BY w.id),'[]') FROM public.workout_session_exercises w WHERE w.session_id=x.sid AND w.id<>x.se) IS DISTINCT FROM x.others THEN RAISE EXCEPTION 'Other exercise modified';END IF;
  report:=report||jsonb_build_array(jsonb_build_object('from',x.oldid,'to',x.newid,'rounds',pr->'sets','reps',pr->'reps_min','seconds',pr->'duration_seconds','scope',coalesce(pr->'duration_semantics',pr->'reps_semantics'),'status','PASS'));
 END LOOP;
 PERFORM set_config('qa.report',report::text,true);
END $test$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;