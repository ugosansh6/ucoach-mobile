BEGIN;
CREATE TEMP TABLE qa_load48 ON COMMIT DROP AS
SELECT e.id,m.mechanic,public.c2_solver_prescription(NULL,e.id,'{}',m.mechanic,'MAINTAIN','[]') old,
 (SELECT min(s.load_scope) FROM public.exercise_load_semantics s WHERE s.exercise_id=e.id HAVING count(*)=1) scope
FROM public.exercises e CROSS JOIN (SELECT DISTINCT mechanic_key mechanic FROM public.workout_mechanic_composition_contracts WHERE active UNION SELECT unnest(ARRAY['WARMUP','SKILL','STRENGTH','TABATA'])) m;
DO $test$
DECLARE x record; dose jsonb; expected jsonb; n int:=0; changed int:=0; eq text[]; u uuid; i int; e text; b jsonb; pr jsonb; co jsonb; it uuid; sid uuid; stored jsonb; gen jsonb; t int; selected jsonb; report jsonb:='[]'; scope text;
BEGIN
 FOR x IN SELECT * FROM qa_load48 LOOP
  dose:=public.c2_solver_prescription(NULL,x.id,'{}',x.mechanic,'MAINTAIN','[]');
  expected:=x.old;
  IF x.scope IN ('per_implement','single_implement','total_external') AND coalesce(expected->'tracking_modes','[]'::jsonb)?'load' AND expected->>'load_scope' IS DISTINCT FROM x.scope THEN RAISE EXCEPTION 'Missing live scope %',x.id; END IF;
  IF NOT (expected?'load_scope') AND NOT(expected?'load_kg') AND coalesce(expected->'tracking_modes','[]'::jsonb)?'load' AND x.scope IN ('per_implement','single_implement','total_external') THEN expected:=expected||jsonb_build_object('load_scope',x.scope);END IF;
  IF dose IS DISTINCT FROM expected THEN RAISE EXCEPTION 'Unexpected dose change % %',x.id,x.mechanic;END IF;
  IF dose IS DISTINCT FROM x.old THEN
   IF public.c3_unit_estimate(x.id,dose,'c3-sim-default') IS DISTINCT FROM public.c3_unit_estimate(x.id,x.old,'c3-sim-default') THEN RAISE EXCEPTION 'C3 changed %',x.id;END IF;
   changed:=changed+1;
  END IF;
  n:=n+1;
 END LOOP;
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 FOR i IN 1..3 LOOP
  u:=('00000000-0000-4000-8000-0000000483'||lpad(i::text,2,'0'))::uuid;
  PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-load48-'||i||'@example.invalid',now(),now());
  INSERT INTO profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  e:=(ARRAY['EX308','EX487','EX037'])[i];scope:=(ARRAY['per_implement','total_external','single_implement'])[i];
  selected:=jsonb_build_array(jsonb_build_object('id',e),jsonb_build_object('id','GYM009'),jsonb_build_object('id','GYM010'));
  FOR t IN 8..35 LOOP
   b:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'duration_minutes',45,'environment_code','GYM','target_region','Full Body','progression_intent','MAINTAIN','intent',jsonb_build_object('key','STRENGTH','focus','Strength'),'architecture',jsonb_build_object('key','load-qa','blocks',jsonb_build_array(jsonb_build_object('type','STRENGTH','minutes',t,'exercises',selected))));
   pr:=public.week_composer_prescription_preview_v1(u,b,eq);
   EXIT WHEN pr->>'status'='PREVIEW';
  END LOOP;
  IF pr->>'status'<>'PREVIEW' OR pr#>>'{blocks,0,exercises,0,load_scope}' IS DISTINCT FROM scope OR jsonb_typeof(pr#>'{blocks,0,exercises,0,load_kg}')='number' THEN RAISE EXCEPTION 'Preview mismatch % %',e,pr;END IF;
  INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(u,0,current_date,'available',45,'Strength','MAINTAIN','{"w11":{}}') RETURNING id INTO it;
  PERFORM public.week_save_composer_draft_v1(u,it,b);
  co:=public.week_compile_composer_day_j_v1(u,it,current_date,6,ARRAY['Aucune'],eq,'GYM');
  IF co->>'status'<>'READY' THEN RAISE EXCEPTION 'Compile mismatch % %',e,co;END IF;
  sid:=(co->>'session_id')::uuid;
  SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=e;
  SELECT coalesce(generated_workout#>'{blocks,0,exercises,0,prescription_json}',generated_workout#>'{blocks,0,exercises,0,prescription}') INTO gen FROM public.workout_sessions WHERE id=sid;
  IF stored->>'load_scope' IS DISTINCT FROM scope OR gen->>'load_scope' IS DISTINCT FROM scope OR stored?'load_kg' OR gen?'load_kg' THEN RAISE EXCEPTION 'Persist scope %',e;END IF;
  report:=report||jsonb_build_array(jsonb_build_object('id',e,'scope',scope,'budget',b#>'{architecture,blocks,0,minutes}','status','PASS'));
 END LOOP;
 PERFORM set_config('qa.report',jsonb_build_object('checked',n,'live_scope_prescriptions',(SELECT count(*) FROM qa_load48 WHERE old?'load_scope'),'stable_replay',n-changed,'flows',report)::text,true);
END $test$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;

