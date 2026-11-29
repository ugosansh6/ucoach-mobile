BEGIN;
CREATE TEMP TABLE qa_rotation ON COMMIT DROP AS
SELECT e.id,m.mechanic,ctx.stimulus,public.c2_solver_prescription(NULL,e.id,ctx.stimulus,m.mechanic,'MAINTAIN','[]') old
FROM public.exercises e CROSS JOIN (SELECT DISTINCT mechanic_key mechanic FROM public.workout_mechanic_composition_contracts WHERE active UNION SELECT unnest(ARRAY['WARMUP','SKILL','STRENGTH','TABATA'])) m
CROSS JOIN (VALUES ('{}'::jsonb),('{"preparation_context":"composer_mobility_v1"}'::jsonb)) ctx(stimulus);
DO $verify$ BEGIN
 IF md5(pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure))<>'eec92f218a3b8b5b22f71b34d888587e' OR md5(pg_get_functiondef('public.c4_non_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure))<>'35e8f999dc6ecc39d632f64cd51f8849' OR md5(pg_get_functiondef('public.exercise_repetition_execution_contract_v1(text)'::regprocedure))<>'6e2ae23314d3ae765025f1253c812b5d' OR md5(pg_get_functiondef('public.week_compile_composer_day_j_v1(uuid,uuid,date,integer,text[],text[],text)'::regprocedure))<>'0f3932a2f2de4ca3277cac28a8c3eba3' OR md5(pg_get_functiondef('public.week_composer_prescription_preview_v1(uuid,jsonb,text[])'::regprocedure))<>'354be6782ea1197868674232ea023b19' OR md5(pg_get_functiondef('public.week_personal_program_prescription_v1(text,jsonb,text)'::regprocedure))<>'46ad24138a86e203be6068ebcbd26661' THEN RAISE EXCEPTION 'Unexpected live direction contract';END IF;END $verify$;
-- The pre/post matrix was tested in the migration fixture. Reconstruct the prior scope for the live physical-volume check.
UPDATE qa_rotation SET old=(old-ARRAY['direction_semantics','execution_directions','direction_instruction'])||jsonb_build_object('reps_semantics','per_side','reps_min',(old->>'reps_min')::numeric/2,'reps_max',(old->>'reps_max')::numeric/2) WHERE id IN ('EXW034','EXW035','EXW039') AND mechanic='WARMUP' AND stimulus->>'preparation_context'='composer_mobility_v1';
DO $qa$
DECLARE x record; r jsonb; a jsonb; b jsonb; n int:=0; c int:=0; i int; e text; uid uuid; draft jsonb; pr jsonb; co jsonb; it uuid; sid uuid; actual jsonb; gen jsonb; eq text[]; report jsonb:='[]'; se uuid; replacement text; exclusions text[]; preview jsonb; swapped jsonb;
BEGIN
 FOR x IN SELECT * FROM qa_rotation LOOP
  r:=public.c2_solver_prescription(NULL,x.id,x.stimulus,x.mechanic,'MAINTAIN','[]');
  IF x.id IN ('EXW034','EXW035','EXW039') AND x.mechanic='WARMUP' AND x.stimulus->>'preparation_context'='composer_mobility_v1' THEN
   IF NOT r @> '{"direction_semantics":"total","reps_semantics":"total"}' OR (r->>'reps_min')::numeric<>(x.old->>'reps_min')::numeric*2 OR (r->>'reps_max')::numeric<>(x.old->>'reps_max')::numeric*2 THEN RAISE EXCEPTION 'Dose drift %',x.id; END IF;
   a:=public.c3_unit_estimate(x.id,x.old,'c3-sim-default'); b:=public.c3_unit_estimate(x.id,r,'c3-sim-default');
   IF a-ARRAY['reps_each'] IS DISTINCT FROM b-ARRAY['reps_each'] THEN RAISE EXCEPTION 'C3 changed %',x.id; END IF; c:=c+1;
  ELSIF r IS DISTINCT FROM x.old THEN RAISE EXCEPTION 'Unrelated C2 changed % %',x.id,x.mechanic;END IF;
  n:=n+1;
 END LOOP;
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 FOR i IN 1..3 LOOP
  e:=(ARRAY['EXW034','EXW035','EXW039'])[i];
  uid:=('00000000-0000-4000-8000-0000000497'||lpad(i::text,2,'0'))::uuid;
  PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(uid,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-direction-'||i||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(uid,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
  PERFORM set_config('request.jwt.claim.sub',uid::text,true);
  draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'skill_engine_version','C4_COMPOSER_SKILL_V1','duration_minutes',45,'environment_code','HOME','progression_intent','MAINTAIN','intent',jsonb_build_object('key','STRENGTH','focus','Strength'),'architecture',jsonb_build_object('key','direction-qa','blocks',jsonb_build_array(jsonb_build_object('type','WARMUP','minutes',6,'exercises',jsonb_build_array(jsonb_build_object('id',e))))));
  pr:=public.week_composer_prescription_preview_v1(uid,draft,eq);
  IF pr->>'status' IS DISTINCT FROM 'PREVIEW' OR pr#>>'{blocks,0,exercises,0,direction_semantics}' IS DISTINCT FROM 'total' THEN RAISE EXCEPTION 'Preview direction missing %',e; END IF;
  INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(uid,0,current_date,'available',45,'Strength','MAINTAIN','{"w11":{}}') RETURNING id INTO it;
  PERFORM public.week_save_composer_draft_v1(uid,it,draft);
  co:=public.week_compile_composer_day_j_v1(uid,it,current_date,6,ARRAY['Aucune'],eq,'HOME');
  IF co->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Compile failed % %',e,co->>'status';END IF;
  sid:=(co->>'session_id')::uuid;
  SELECT prescription_json INTO actual FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=e;
  SELECT generated_workout#>'{blocks,0,exercises,0,prescription_json}' INTO gen FROM public.workout_sessions WHERE id=sid;
  IF actual IS DISTINCT FROM gen OR actual->'reps_min' IS DISTINCT FROM pr#>'{blocks,0,exercises,0,reps}' OR actual->'execution_directions' IS DISTINCT FROM pr#>'{blocks,0,exercises,0,execution_directions}' OR actual->>'direction_semantics' IS DISTINCT FROM 'total' OR actual->>'reps_semantics' IS DISTINCT FROM 'total' THEN RAISE EXCEPTION 'Transport drift %',e;END IF;
  r:=public.week_personal_program_prescription_v1(e,'{"sets":2,"rest_seconds":0,"target":7,"mode":"reps"}','WARMUP');
  IF r->>'execution_target_reps' IS DISTINCT FROM '7' OR NOT r @> '{"direction_semantics":"total","reps_semantics":"total"}' THEN RAISE EXCEPTION 'Authored dose changed %',e;END IF;
  SELECT id INTO se FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=e;
  replacement:=(ARRAY['EXW035','EXW039','EXW034'])[i];
  SELECT array_agg(id) INTO exclusions FROM public.exercises WHERE id<>replacement;
  preview:=public.c4_non_wod_swap_candidate_v3(uid,se,'equivalent',exclusions,NULL);
  IF preview->>'status' IS DISTINCT FROM 'AVAILABLE' OR preview->>'new_exercise_id' IS DISTINCT FROM replacement OR NOT preview#>'{substitute,prescription_json}' @> '{"direction_semantics":"total","reps_semantics":"total"}'::jsonb OR preview#>>'{substitute,prescription_json,reps_min}' IS DISTINCT FROM '16' THEN RAISE EXCEPTION 'Direction swap preview % %',e,preview->>'status';END IF;
  swapped:=public.c4_swap_session_exercise_v3(uid,se,'equivalent',exclusions,false);
  IF swapped->>'status' IS DISTINCT FROM 'APPLIED' THEN RAISE EXCEPTION 'Direction apply % %',e,swapped->>'status';END IF;
  IF (SELECT prescription_json FROM public.workout_session_exercises WHERE id=se) IS DISTINCT FROM preview#>'{substitute,prescription_json}' THEN RAISE EXCEPTION 'Direction swap transport';END IF;
  swapped:=public.c4_swap_session_exercise_v3(uid,se,'equivalent',ARRAY[]::text[],true);
  IF swapped->>'status' IS DISTINCT FROM 'APPLIED' OR swapped->>'new_exercise_id' IS DISTINCT FROM e THEN RAISE EXCEPTION 'Direction undo % %',e,swapped->>'status';END IF;
  report:=report||jsonb_build_array(jsonb_build_object('swap',replacement,'undo','PASS','id',e,'reps',actual->'reps_min','sets',actual->'sets','directions',actual->'execution_directions','manual_reps',r->'execution_target_reps'));
 END LOOP;
 IF c<>3 THEN RAISE EXCEPTION 'Unexpected changed count %',c;END IF;
 PERFORM set_config('qa.report',jsonb_build_object('matrix',n,'changed',c,'paths',report)::text,true);
END $qa$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;