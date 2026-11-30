BEGIN;
CREATE TEMP TABLE qa_count ON COMMIT DROP AS
SELECT e.id,m.mechanic,ctx.stimulus,public.c2_solver_prescription(NULL,e.id,ctx.stimulus,m.mechanic,'MAINTAIN','[]') old
FROM public.exercises e CROSS JOIN (SELECT DISTINCT mechanic_key mechanic FROM public.workout_mechanic_composition_contracts WHERE active UNION SELECT unnest(ARRAY['WARMUP','SKILL','STRENGTH','TABATA'])) m
CROSS JOIN (VALUES ('{}'::jsonb),('{"preparation_context":"composer_mobility_v1"}'::jsonb)) ctx(stimulus);
DO $verify$ BEGIN
 IF md5(pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure))<>'9bd4cea3bba88ec9f0d649d555dce9eb' OR md5(pg_get_functiondef('public.c3_unit_estimate(text,jsonb,text)'::regprocedure))<>'4d1872841e077df93a16936b4d3c6408' OR md5(pg_get_functiondef('public.c4_non_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure))<>'d907c9bcf37aef298cc5e3f19582742d' OR md5(pg_get_functiondef('public.exercise_repetition_execution_contract_v1(text)'::regprocedure))<>'f22bae146dfcefd69fbd4d5275910213' OR md5(pg_get_functiondef('public.exercise_preparation_count_projection_v1(text,jsonb,integer)'::regprocedure))<>'a57abd208d3c9bfff96bb99a28461a14' OR md5(pg_get_functiondef('public.week_compile_composer_day_j_v1(uuid,uuid,date,integer,text[],text[],text)'::regprocedure))<>'540ff741fa7b4e1dbd653ced339951a7' OR md5(pg_get_functiondef('public.week_composer_prescription_preview_v1(uuid,jsonb,text[])'::regprocedure))<>'c62f433c052e0ec39a4f73cd00031883' OR md5(pg_get_functiondef('public.week_personal_program_prescription_v1(text,jsonb,text)'::regprocedure))<>'02144cd538344fb24be796d3856d7485' OR md5(pg_get_functiondef('public.routine_configuration_valid_v6(text,jsonb,jsonb,integer)'::regprocedure))<>'724b5d0ba563ff4da20f17845befaf2e' THEN RAISE EXCEPTION 'Unexpected live count contract';END IF;END $verify$;
-- Before/after comparison is in the migration fixture; reconstruct old envelope here for live physical metrics.
UPDATE qa_count SET old=old-ARRAY['direction_semantics','execution_directions','direction_instruction'] WHERE id='EX426' AND mechanic='WARMUP' AND stimulus->>'preparation_context'='composer_mobility_v1';
UPDATE qa_count SET old=(old-ARRAY['direction_semantics','execution_directions','direction_instruction','count_unit','count_semantics','movement_instruction'])||jsonb_build_object('reps_semantics','per_side','reps_min',(old->>'reps_min')::numeric/2,'reps_max',(old->>'reps_max')::numeric/2) WHERE id IN ('EX432','EXW026') AND mechanic='WARMUP' AND stimulus->>'preparation_context'='composer_mobility_v1';
DO $qa$
DECLARE x record;r jsonb;a jsonb;b jsonb;c int:=0;n int:=0; e text;
BEGIN
 FOR x IN SELECT * FROM qa_count LOOP
  r:=public.c2_solver_prescription(NULL,x.id,x.stimulus,x.mechanic,'MAINTAIN','[]');
  IF x.id IN ('EX426','EX432','EXW026') AND x.mechanic='WARMUP' AND x.stimulus->>'preparation_context'='composer_mobility_v1' THEN
   IF x.id='EX426' THEN
    IF r-ARRAY['direction_semantics','direction_instruction','execution_directions'] IS DISTINCT FROM x.old THEN RAISE EXCEPTION 'Hip dose drift';END IF;
   ELSE
    IF r->>'count_unit'<>'pas' OR r->>'count_semantics'<>'total' OR (r->>'reps_min')::numeric<>(x.old->>'reps_min')::numeric*2 OR (r->>'reps_max')::numeric<>(x.old->>'reps_max')::numeric*2 THEN RAISE EXCEPTION 'Step dose drift %',x.id;END IF;
    a:=public.c3_unit_estimate(x.id,x.old,'c3-sim-default'); b:=public.c3_unit_estimate(x.id,r,'c3-sim-default');
    IF a-ARRAY['reps_each'] IS DISTINCT FROM b-ARRAY['reps_each'] THEN RAISE EXCEPTION 'Step C3 drift %',x.id;END IF;
    r:=public.exercise_preparation_count_projection_v1(x.id,r,(r->>'reps_min')::int);
    b:=public.c3_unit_estimate(x.id,r,'c3-sim-default');
    a:=public.c3_unit_estimate(x.id,x.old||jsonb_build_object('reps_max',x.old->'reps_min'),'c3-sim-default');
    IF a->'reps_total' IS DISTINCT FROM b->'count_total' OR a->'estimated_active_work_seconds' IS DISTINCT FROM b->'estimated_active_work_seconds' OR b?'reps_total' THEN RAISE EXCEPTION 'Count C3 drift % % %',x.id,a,b;END IF;
   END IF;c:=c+1;
  ELSIF r IS DISTINCT FROM x.old THEN RAISE EXCEPTION 'Unrelated C2 changed % %',x.id,x.mechanic;END IF;n:=n+1;
 END LOOP;
 r:=public.week_personal_program_prescription_v1('EX426','{"sets":2,"rest_seconds":0,"target":5,"mode":"reps","per_direction":true}','WARMUP');
 a:=public.c3_unit_estimate('EX426',r,'c3-sim-default');
 IF NOT r @> '{"execution_target_reps":10,"reps_semantics":"per_side"}' OR a->>'reps_total' IS DISTINCT FROM '20.00' THEN RAISE EXCEPTION '5 per hip/direction % %',r,a;END IF;
 r:=public.week_personal_program_prescription_v1('EX426','{"sets":2,"rest_seconds":0,"target":5,"mode":"reps"}','WARMUP');
 IF NOT r @> '{"execution_target_reps":5,"reps_semantics":"per_side"}' THEN RAISE EXCEPTION 'Manual hip target changed';END IF;
 r:=public.week_personal_program_prescription_v1('EXW026','{"sets":2,"rest_seconds":0,"target":7,"mode":"count","count_unit":"pas","per_side":true}','WARMUP');
 a:=public.c3_unit_estimate('EXW026',r,'c3-sim-default');
 IF NOT r @> '{"execution_target_count":7,"count_semantics":"per_side","execution_side_mode":"successive"}' OR a->>'count_total' IS DISTINCT FROM '14.00' OR r?'reps_min' THEN RAISE EXCEPTION 'Explicit count scope % %',r,a;END IF;
 r:=public.week_personal_program_prescription_v1('EX432','{"sets":2,"rest_seconds":0,"target":7,"mode":"count","count_unit":"pas"}','WARMUP');
 IF NOT r @> '{"execution_target_count":7,"count_semantics":"total"}' OR r?'reps_min' THEN RAISE EXCEPTION 'Manual step total';END IF;
 r:=public.week_personal_program_prescription_v1('EX426','{"sets":2,"rest_seconds":0,"target":5,"mode":"reps","per_direction":true,"range_min":4,"range_max":6}','WARMUP');
 IF NOT r @> '{"target_range_min":8,"target_range_max":12,"execution_target_reps":10}' THEN RAISE EXCEPTION 'Directional range drift';END IF;
 BEGIN
  PERFORM public.week_personal_program_prescription_v1('EX426','{"sets":2,"rest_seconds":0,"target":5,"mode":"reps","per_direction":true,"per_side":false}','WARMUP');
  RAISE EXCEPTION 'Contradictory hip scope accepted';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'PERSONAL_PROGRAM_INVALID_DIRECTION' THEN RAISE;END IF; END;
 BEGIN
  PERFORM public.week_personal_program_prescription_v1('EX432','{"sets":2,"rest_seconds":0,"target":7,"mode":"count","count_unit":"pas","per_side":true}','WARMUP');
  RAISE EXCEPTION 'Travel direction treated as anatomical side';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'PERSONAL_PROGRAM_INVALID_SIDE' THEN RAISE;END IF; END;
 IF c<>3 THEN RAISE EXCEPTION 'Coverage %',c;END IF;
 PERFORM set_config('qa.report',jsonb_build_object('matrix',n,'changed',c,'explicit_manual',7)::text,true);
END $qa$;
DO $flow$
DECLARE i int; e text; uid uuid; draft jsonb; pr jsonb; co jsonb; it uuid; sid uuid; actual jsonb; gen jsonb; eq text[]; report jsonb:='[]'; se uuid; replacement text; exclusions text[]; preview jsonb; swapped jsonb;
BEGIN
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 FOR i IN 1..3 LOOP
  e:=(ARRAY['EX426','EX432','EXW026'])[i];
  uid:=('00000000-0000-4000-8000-0000000499'||lpad(i::text,2,'0'))::uuid;
  PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(uid,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-count-direction-'||i||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(uid,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
  PERFORM set_config('request.jwt.claim.sub',uid::text,true);
  draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'skill_engine_version','C4_COMPOSER_SKILL_V1','duration_minutes',45,'environment_code','HOME','progression_intent','MAINTAIN','intent',jsonb_build_object('key','STRENGTH','focus','Strength'),'architecture',jsonb_build_object('key','direction-qa','blocks',jsonb_build_array(jsonb_build_object('type','WARMUP','minutes',6,'exercises',jsonb_build_array(jsonb_build_object('id',e))))));
  pr:=public.week_composer_prescription_preview_v1(uid,draft,eq);
  IF pr->>'status' IS DISTINCT FROM 'PREVIEW' OR (i=1 AND pr#>>'{blocks,0,exercises,0,direction_semantics}' IS DISTINCT FROM 'total') OR (i>1 AND pr#>>'{blocks,0,exercises,0,count_semantics}' IS DISTINCT FROM 'total') THEN RAISE EXCEPTION 'Preview direction missing %',e; END IF;
  INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(uid,0,current_date,'available',45,'Strength','MAINTAIN','{"w11":{}}') RETURNING id INTO it;
  PERFORM public.week_save_composer_draft_v1(uid,it,draft);
  co:=public.week_compile_composer_day_j_v1(uid,it,current_date,6,ARRAY['Aucune'],eq,'HOME');
  IF co->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Compile failed % %',e,co->>'status';END IF;
  sid:=(co->>'session_id')::uuid;
  SELECT prescription_json INTO actual FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=e;
  SELECT generated_workout#>'{blocks,0,exercises,0,prescription_json}' INTO gen FROM public.workout_sessions WHERE id=sid;
  IF actual IS DISTINCT FROM gen THEN RAISE EXCEPTION 'Transport drift % % %',e,actual,gen;END IF;
  IF i=1 THEN
   IF NOT actual @> '{"direction_semantics":"total","reps_semantics":"per_side","reps_min":8}' OR actual->'reps_min' IS DISTINCT FROM pr#>'{blocks,0,exercises,0,reps}' THEN RAISE EXCEPTION 'Hip dose drift %',actual;END IF;
  ELSE
   IF NOT actual @> '{"count_semantics":"total","count_unit":"pas","execution_target_count":16}' OR actual?'reps_min' OR actual?'reps_semantics' OR actual->'execution_target_count' IS DISTINCT FROM pr#>'{blocks,0,exercises,0,execution_target_count}' THEN RAISE EXCEPTION 'Step transport drift %',actual;END IF;
  END IF;
  SELECT id INTO se FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=e;
  replacement:=(ARRAY['EXW039','EX431','EX428'])[i];
  SELECT array_agg(id) INTO exclusions FROM public.exercises WHERE id<>replacement;
  preview:=public.c4_non_wod_swap_candidate_v3(uid,se,'equivalent',exclusions,NULL);
  IF i=1 THEN
   IF preview->>'status' IS DISTINCT FROM 'AVAILABLE' OR preview->>'new_exercise_id' IS DISTINCT FROM replacement THEN RAISE EXCEPTION 'Hip swap preview %',preview->>'status';END IF;
   swapped:=public.c4_swap_session_exercise_v3(uid,se,'equivalent',exclusions,false);
   IF swapped->>'status' IS DISTINCT FROM 'APPLIED' THEN RAISE EXCEPTION 'Hip apply %',swapped->>'status';END IF;
   IF (SELECT prescription_json FROM public.workout_session_exercises WHERE id=se) IS DISTINCT FROM preview#>'{substitute,prescription_json}' THEN RAISE EXCEPTION 'Hip swap transport';END IF;
   swapped:=public.c4_swap_session_exercise_v3(uid,se,'equivalent',ARRAY[]::text[],true);
   IF swapped->>'status' IS DISTINCT FROM 'APPLIED' OR swapped->>'new_exercise_id' IS DISTINCT FROM e OR NOT (SELECT prescription_json FROM public.workout_session_exercises WHERE id=se) @> '{"direction_semantics":"total","reps_semantics":"per_side","reps_min":8}'::jsonb THEN RAISE EXCEPTION 'Hip undo %',swapped->>'status';END IF;
  ELSE
   -- Same preparation role does not make different movement patterns equivalent.
   IF preview->>'status' IS DISTINCT FROM 'NO_SAFE_SWAP' THEN RAISE EXCEPTION 'Unrelated substitute accepted';END IF;
   IF public.c4_swap_session_exercise_v3(uid,se,'equivalent',exclusions,false)->>'status' IS DISTINCT FROM 'NO_SAFE_SWAP' THEN RAISE EXCEPTION 'Unsafe apply';END IF;
  END IF;
  report:=report||jsonb_build_array(jsonb_build_object('id',e,'count',actual->'execution_target_count','reps',actual->'reps_min','swap_check',CASE WHEN i=1 THEN 'PASS' ELSE 'EXPECTED_REFUSAL' END));
 END LOOP;
 PERFORM set_config('qa.flow',report::text,true);
END $flow$;
DO $program$
DECLARE i int; u uuid; model uuid; item uuid; sid uuid; d jsonb; pr jsonb; co jsonb; x jsonb; a jsonb; gen jsonb; report jsonb:='[]'; scope text; per_side boolean; e text;
BEGIN
 FOR i IN 1..4 LOOP
  u:=('00000000-0000-4000-8000-0000000500'||lpad(i::text,2,'0'))::uuid;
  PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-program-combined-'||i||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  INSERT INTO public.user_equipment_inventory(user_id,equipment_id,inventory_mode,quantity,load_kg) VALUES(u,'E03','fixed_load',2,8);
  per_side:=i=2;scope:=CASE WHEN per_side THEN 'per_side' ELSE 'total' END;
  e:=CASE WHEN i=1 THEN 'EX586' ELSE 'EX587' END;
  INSERT INTO public.personal_workout_models(user_id,name,origin,source_key,source_payload) VALUES(u,'QA alternance','PROGRAM','qa-alt-'||i,jsonb_build_object('environment_code','HOME','exercises',jsonb_build_array(jsonb_build_object('candidate_ids',jsonb_build_array(e)),jsonb_build_object('candidate_ids',jsonb_build_array('EX517'))))) RETURNING id INTO model;
  d:=jsonb_build_object('creation_request_id','qa-alt-'||i,'personal_program_version','PERSONAL_PROGRAM_V1','environment_code','HOME','target_region','Upper','intent',jsonb_build_object('focus','Strength'),'equipment_ids','["E03","E11","E05"]'::jsonb,'architecture',jsonb_build_object('title','QA alternance','blocks',jsonb_build_array(
  jsonb_build_object('type','WARMUP','minutes',5,'exercises',jsonb_build_array(jsonb_build_object('id',(ARRAY['EX426','EX432','EXW026','EXW026'])[i],'authored_dose',CASE WHEN i=1 THEN '{"sets":2,"target":5,"mode":"reps","per_direction":true,"rest_seconds":0}'::jsonb ELSE jsonb_build_object('sets',2,'target',7,'mode','count','count_unit','pas','per_side',i=4,'rest_seconds',0) END))),
  jsonb_build_object('type','STRENGTH','minutes',85,'exercises',jsonb_build_array(jsonb_build_object('id',e,'authored_dose',jsonb_build_object('sets',3,'target',7,'mode','reps','rest_seconds',60,'per_side',per_side)),jsonb_build_object('id','EX517','authored_dose',jsonb_build_object('sets',3,'target',7,'mode','reps','rest_seconds',60)))))));
  pr:=public.week_composer_prescription_preview_v1(u,d,ARRAY['E03','E11','E05']);
  IF pr->>'status'<>'PREVIEW' THEN RAISE EXCEPTION 'Preview failed';END IF;
  IF NOT pr#>'{blocks,0,exercises,0,prescription_json}' @> (CASE WHEN i=1 THEN '{"direction_semantics":"total","reps_semantics":"per_side","execution_target_reps":10}'::jsonb ELSE jsonb_build_object('count_unit','pas','count_semantics',CASE WHEN i=4 THEN 'per_side' ELSE 'total' END,'execution_target_count',7) END) OR NOT pr#>'{blocks,1,exercises,0,prescription_json}' @> jsonb_build_object('execution_side_mode','alternating','reps_semantics',scope,'execution_target_reps',7,'load_scope','per_implement') THEN RAISE EXCEPTION 'Preview lost scope';END IF;
  IF NOT pr#>'{blocks,1,exercises,1,prescription_json}' @> '{"execution_side_mode":"alternating","reps_semantics":"total","execution_target_reps":7}'::jsonb THEN RAISE EXCEPTION 'Historical step-up dose changed';END IF;
  co:=public.week_plan_personal_program_v1(model,current_date,d,NULL);
  IF co->>'status'<>'SAVED' THEN RAISE EXCEPTION 'Planning failed %',co->>'status';END IF;
  item:=(co->>'plan_item_id')::uuid;
  co:=public.week_compile_composer_day_j_v1(u,item,current_date,6,ARRAY['Aucune'],ARRAY['E03','E11','E05'],'HOME');
  IF co->>'status'<>'READY' THEN RAISE EXCEPTION 'Compile failed %',co->>'status';END IF;
  sid:=(co->>'session_id')::uuid;
  FOR x IN SELECT ex FROM jsonb_array_elements(pr->'blocks') b CROSS JOIN LATERAL jsonb_array_elements(b->'exercises') ex LOOP
   SELECT prescription_json INTO a FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=x->>'id';
   SELECT coalesce(ex->'prescription_json',ex->'prescription') INTO gen FROM public.workout_sessions ws CROSS JOIN LATERAL jsonb_array_elements(ws.generated_workout->'blocks') b CROSS JOIN LATERAL jsonb_array_elements(b->'exercises') ex WHERE ws.id=sid AND coalesce(ex->>'exercise_id',ex->>'id')=x->>'id';
   IF a IS DISTINCT FROM x->'prescription_json' OR gen IS DISTINCT FROM a THEN RAISE EXCEPTION 'Persisted program drift %',x->>'id';END IF;
  END LOOP;
  report:=report||jsonb_build_array(jsonb_build_object('exercise',(ARRAY['EX426','EX432','EXW026','EXW026'])[i],'case',i,'exercises',3,'status','PASS'));
 END LOOP;
 PERFORM set_config('qa.program',report::text,true);
END $program$;
DO $routine$
DECLARE e jsonb:='{"name":"Marche","exercise_id":"EXW026","sets":3,"execution_target_count":7,"count_unit":"pas","count_semantics":"per_side","execution_side_mode":"successive","rest_between_sides_seconds":5}'; x jsonb; m text; params jsonb; n int:=0;
BEGIN
 FOR m IN SELECT unnest(ARRAY['SETS_REPS','CIRCUIT']) LOOP
  params:=CASE WHEN m='CIRCUIT' THEN '{"rounds":3,"rest_seconds":10}'::jsonb ELSE '{}'::jsonb END;
  x:=e||jsonb_build_object('sets',CASE WHEN m='CIRCUIT' THEN 1 ELSE 3 END);
  IF NOT public.routine_configuration_valid_v6(m,params,jsonb_build_array(x),10) THEN RAISE EXCEPTION 'Explicit routine rejected %',m;END IF;
  IF NOT public.routine_configuration_valid_v6(m,params,jsonb_build_array(x-ARRAY['count_semantics','execution_side_mode','rest_between_sides_seconds']),10) THEN RAISE EXCEPTION 'Legacy routine rejected %',m;END IF;
  FOR x IN SELECT * FROM (VALUES(e||'{"exercise_id":"EX432"}'),(e||'{"count_semantics":"total"}'),(e||'{"execution_side_mode":"alternating"}'),(e||'{"rest_between_sides_seconds":9999}'),(e-'count_semantics'),(e||'{"reps":7}')) t(v) LOOP
   IF public.routine_configuration_valid_v6(m,params,jsonb_build_array(x),10) THEN RAISE EXCEPTION 'Invalid routine accepted %',x;END IF;n:=n+1;
  END LOOP;
 END LOOP;
 IF public.routine_configuration_valid_v6('HIIT','{"rounds":3,"work_seconds":20,"rest_seconds":10}',jsonb_build_array(e),10) THEN RAISE EXCEPTION 'Fixed interval count accepted';END IF;
 PERFORM set_config('qa.routine',jsonb_build_object('valid',4,'invalid',n+1)::text,true);
END $routine$;
DO $completion$
DECLARE x record; rows jsonb; j int; sides text[]; side text; payload jsonb; result jsonb; actual jsonb; lid bigint; saved_reps int; adapter jsonb; report jsonb:='[]';
BEGIN
 FOR x IN SELECT w.id,w.session_id,w.exercise_id,w.prescription_json,ws.user_id FROM public.workout_session_exercises w JOIN public.workout_sessions ws ON ws.id=w.session_id
 WHERE ws.user_id IN ('00000000-0000-4000-8000-000000050002','00000000-0000-4000-8000-000000050003','00000000-0000-4000-8000-000000050004') AND w.exercise_id IN ('EX432','EXW026') LOOP
  PERFORM set_config('request.jwt.claim.sub',x.user_id::text,true);
  IF public.e_mark_session_started(x.session_id,current_date)->>'status'<>'IN_PROGRESS' THEN RAISE EXCEPTION 'Start failed';END IF;
  rows:='[]'; sides:=CASE WHEN x.prescription_json->>'count_semantics'='per_side' THEN ARRAY['left','right'] ELSE ARRAY[NULL::text] END;
  FOR j IN 1..(x.prescription_json->>'sets')::int LOOP
   FOREACH side IN ARRAY sides LOOP
    rows:=rows||jsonb_build_array(jsonb_build_object('set_index',j,'side',side,'count_actual',(x.prescription_json->>'execution_target_count')::int,'count_unit','pas','status','completed'));
   END LOOP;
  END LOOP;
  SELECT jsonb_agg(CASE WHEN w.id=x.id THEN jsonb_build_object('session_exercise_id',w.id,'user_execution_status','completed','performance_actual_json',jsonb_build_object('warmup_sets',rows,'protocol_completed',true,'source','composer_skill_player_v1')) ELSE jsonb_build_object('session_exercise_id',w.id,'user_execution_status','not_completed') END ORDER BY w.id) INTO payload FROM public.workout_session_exercises w WHERE w.session_id=x.session_id;
  result:=public.complete_workout_session_v3(x.session_id,6,4,NULL,payload,NULL,'HOME',NULL,NULL,NULL);
  IF result->>'status' IS DISTINCT FROM 'COMPLETED' THEN RAISE EXCEPTION 'Count completion failed %',result->>'status';END IF;
  SELECT id,actual_json,reps_completed INTO lid,actual,saved_reps FROM public.exercise_logs WHERE session_exercise_id=x.id AND source_kind='internal';
  IF lid IS NULL OR saved_reps IS NOT NULL OR actual->'warmup_sets' IS DISTINCT FROM jsonb_strip_nulls(rows) THEN RAISE EXCEPTION 'Count history changed % reps % %',x.exercise_id,saved_reps,actual;END IF;
  adapter:=public.build_capability_observation_inputs(lid);
  IF adapter->>'excluded' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Prep count promoted to capacity';END IF;
  report:=report||jsonb_build_array(jsonb_build_object('id',x.exercise_id,'scope',x.prescription_json->'count_semantics','rows',jsonb_array_length(rows),'reps',saved_reps,'status','PASS'));
 END LOOP;
 IF jsonb_array_length(report)<>3 THEN RAISE EXCEPTION 'Count closure fixture missing %',report;END IF;
 PERFORM set_config('qa.complete',report::text,true);
END $completion$;
SELECT current_setting('qa.report')::jsonb report,current_setting('qa.flow')::jsonb flow,current_setting('qa.program')::jsonb programs,current_setting('qa.routine')::jsonb routines,current_setting('qa.complete')::jsonb completion;
ROLLBACK;