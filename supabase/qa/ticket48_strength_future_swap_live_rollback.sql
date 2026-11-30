BEGIN;
CREATE TEMP TABLE qa_strength48(u uuid,sid uuid,se uuid,oldid text,newid text,oldpres jsonb,others jsonb,budget int) ON COMMIT DROP;
DO $verify2$ BEGIN
 IF md5(pg_get_functiondef('public.gym_strength_swap_candidate_v1(uuid,uuid,text,text[],text)'::regprocedure))<>'5fc9067b2ed68e8fd849ec9cc25cab4e' OR md5(pg_get_functiondef('public.composer_player_progress_rebase_v1(uuid,text)'::regprocedure))<>'2ff4b58beb063bf982c66af07d4a2fef' OR md5(pg_get_functiondef('public.composer_strength_future_station_v1(jsonb,jsonb,text,jsonb)'::regprocedure))<>'3ba31110859dfc6cd6ab5f440c1189af' THEN RAISE EXCEPTION 'Unexpected live strength future swap';END IF;
 END $verify2$;
DO $fixture$
DECLARE u uuid; eq text[]; draft jsonb; it uuid; co jsonb; sid uuid; se uuid; i int; oldid text; newid text; prev jsonb; selected jsonb; t int; strength jsonb; v_budget int; report jsonb:='[]'; decision jsonb;
BEGIN
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 FOR i IN 1..17 LOOP
  u:=('00000000-0000-4000-8000-0000000493'||lpad(i::text,2,'0'))::uuid;
  PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-strength48-'||i||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  INSERT INTO public.user_equipment_inventory(user_id,equipment_id,inventory_mode,quantity,load_kg) VALUES(u,'E03','fixed_load',2,8);
  oldid:=(ARRAY['GYM008','GYM021'])[1+mod(i-1,2)];newid:=(ARRAY['EX586','EX587'])[1+mod(i-1,2)];
  selected:=jsonb_build_array(jsonb_build_object('id',oldid),jsonb_build_object('id','GYM009'),jsonb_build_object('id','GYM010'));
  IF i BETWEEN 7 AND 11 THEN selected:=jsonb_build_array(jsonb_build_object('id',CASE WHEN oldid='GYM008' THEN 'EX587' ELSE 'EX586' END),jsonb_build_object('id','GYM010'),jsonb_build_object('id',oldid));END IF;
  IF i>=13 THEN
    newid:=CASE oldid WHEN 'GYM008' THEN 'GYM021' ELSE 'GYM008' END;
    selected:=jsonb_build_array(jsonb_build_object('id','GYM009'),jsonb_build_object('id',oldid),jsonb_build_object('id','GYM010'));
  END IF;
  v_budget:=NULL;
  FOR t IN (CASE WHEN i IN (3,4) THEN 11 WHEN i BETWEEN 7 AND 11 THEN 16 WHEN i>=13 THEN 24 ELSE 13 END)..35 LOOP
   strength:=public.week_composer_strength_authority_v2(u,selected,45,t,'MAINTAIN',eq,'Strength','Upper','normal','GYM');
   IF strength->>'status'='READY' THEN v_budget:=t;EXIT;END IF;
  END LOOP;
  IF v_budget IS NULL THEN RAISE EXCEPTION 'No feasible fixture';END IF;
  IF i IN (3,4) THEN selected:=jsonb_set(selected,'{1,manual_dose}','{"rest_seconds":105}'::jsonb,true);END IF;
  draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'duration_minutes',45,'environment_code','GYM','progression_intent','MAINTAIN','intent',jsonb_build_object('key','STRENGTH','focus','Strength'),'architecture',jsonb_build_object('key','gym-swap-qa','blocks',jsonb_build_array(jsonb_build_object('type','STRENGTH','minutes',v_budget,'exercises',selected))));
  INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(u,0,current_date,'available',45,'Strength','MAINTAIN','{"w11":{}}') RETURNING id INTO it;
  PERFORM public.week_save_composer_draft_v1(u,it,draft);
  co:=public.week_compile_composer_day_j_v1(u,it,current_date,6,ARRAY['Aucune'],eq,'GYM');
  IF co->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Fixture compile failed %',co->>'status';END IF;
  sid:=(co->>'session_id')::uuid;
  SELECT id,solver_decision_json INTO se,decision FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=oldid;
  prev:=public.gym_strength_swap_candidate_v1(u,se,'equivalent',ARRAY[]::text[],newid);
  IF prev->>'status' NOT IN ('AVAILABLE','NO_SAFE_SWAP') THEN RAISE EXCEPTION 'Live route not recognized %',prev->>'status';END IF;
  INSERT INTO qa_strength48 SELECT u,sid,se,oldid,newid,w.prescription_json,(SELECT coalesce(jsonb_agg(to_jsonb(o) ORDER BY o.id),'[]') FROM public.workout_session_exercises o WHERE o.session_id=sid AND o.id<>se),v_budget FROM public.workout_session_exercises w WHERE w.id=se;
 END LOOP;
 PERFORM set_config('qa.report',report::text,true);
END $fixture$;
DO $verify$ BEGIN IF md5(pg_get_functiondef('public.c4_swap_session_exercise_v3(uuid,uuid,text,text[],boolean)'::regprocedure))<>'8fa5b1a800b7eca2014f33b9e745a345' OR md5(pg_get_functiondef('public.gym_swap_session_exercise_v1(uuid,uuid,text,text[],boolean)'::regprocedure))<>'179c47290d67cd6980d28521ca0e0943' THEN RAISE EXCEPTION 'Unexpected live strength swap';END IF;END $verify$;
DO $test$
DECLARE x record; r jsonb; pr jsonb; stored jsonb; gen jsonb; av jsonb; allav jsonb; report jsonb:='[]'; exclusions text[]; oldrow jsonb; oldblock jsonb; time_before jsonb; evidence jsonb; after_evidence jsonb; progress jsonb; player jsonb; progress_before jsonb; otherid uuid; case_no int; saved jsonb;
BEGIN
 FOR x IN SELECT * FROM qa_strength48 LOOP
  PERFORM set_config('request.jwt.claim.sub',x.u::text,true);
  case_no:=right(x.u::text,2)::int;
  IF case_no>=5 THEN
   IF public.e_mark_session_started(x.sid,current_date)->>'status'<>'IN_PROGRESS' THEN RAISE EXCEPTION 'Start failed';END IF;
   player:=public.composer_player_progress_read_v1(x.sid);
   SELECT id INTO otherid FROM public.workout_session_exercises WHERE session_id=x.sid AND id<>x.se ORDER BY position LIMIT 1;
   progress:=jsonb_build_object('version','composer-player-progress-v1','sessionId',x.sid,'exercises',(SELECT jsonb_agg(jsonb_build_object('sessionExerciseId',id,'status','pending','userExecutionStatus','pending') ORDER BY position) FROM public.workout_session_exercises WHERE session_id=x.sid),
     'playerCursor',jsonb_build_object('sessionExerciseId',CASE WHEN case_no IN (9,11) THEN x.se ELSE otherid END),'strengthRuntime',jsonb_build_object('index',CASE WHEN case_no=9 THEN 4 WHEN case_no>=6 THEN 1 ELSE 0 END,'results',CASE WHEN case_no BETWEEN 6 AND 9 THEN jsonb_build_object((CASE WHEN case_no=8 THEN x.se ELSE otherid END)::text||':1:both',jsonb_build_object('reps',5,'load_kg',8)) ELSE '{}'::jsonb END),
     'strengthDrafts','{}'::jsonb,'timedRuntimes','{}'::jsonb);
   IF case_no=12 THEN progress:=(progress-'strengthRuntime')||jsonb_build_object('strengthDrafts',jsonb_build_object(otherid::text,jsonb_build_object('sets',jsonb_build_array(jsonb_build_object('done',true,'reps',5,'load',8)))));END IF;
   IF case_no>=13 THEN
     SELECT w.id INTO otherid FROM public.workout_session_exercises w
       WHERE w.session_id=x.sid AND w.exercise_id=CASE WHEN case_no=17 THEN 'GYM010' ELSE 'GYM009' END;
     progress:=(progress-'strengthRuntime')||jsonb_build_object(
       'playerCursor',jsonb_build_object('blockId','strength','sessionExerciseId',CASE WHEN case_no=15 THEN x.se ELSE otherid END),
       'setRestRuntime',jsonb_build_object('sessionExerciseId',CASE WHEN case_no=16 THEN x.se ELSE otherid END,'until',1800000000000,'seconds',75),
       'strengthDrafts',jsonb_build_object(otherid::text,jsonb_build_object('sets',jsonb_build_array(jsonb_build_object('done',true,'reps',5,'load','8'))))
         || CASE WHEN case_no=14 THEN jsonb_build_object(x.se::text,jsonb_build_object('sets',jsonb_build_array(jsonb_build_object('done',false,'load','10')))) ELSE '{}'::jsonb END);
   END IF;
   IF case_no BETWEEN 7 AND 11 AND NOT EXISTS(SELECT 1 FROM public.workout_session_exercises WHERE session_id=x.sid AND id<>x.se AND prescription_json->>'execution_side_mode'='alternating') THEN RAISE EXCEPTION 'Sequential Player not selected';END IF;
   saved:=public.composer_player_progress_save_v1(x.sid,player->>'contract_key',(player->>'revision')::int,progress);
   IF saved->>'status' IS DISTINCT FROM 'SAVED' THEN RAISE EXCEPTION 'Save failed';END IF;
  END IF;
  SELECT planning_context_json->'composer_player_progress_v1' INTO progress_before FROM public.workout_sessions WHERE id=x.sid;
  SELECT to_jsonb(w) INTO oldrow FROM public.workout_session_exercises w WHERE id=x.se;
  SELECT generated_workout INTO oldblock FROM public.workout_sessions WHERE id=x.sid;
  evidence:=jsonb_build_object('logs',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.id),'[]') FROM public.exercise_logs z WHERE z.user_id=x.u),'capabilities',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.exercise_id),'[]') FROM public.user_exercise_capabilities z WHERE z.user_id=x.u),'progress',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.exercise_id),'[]') FROM public.user_exercise_progress z WHERE z.user_id=x.u));
  av:=public.get_workout_swap_availability_for_exercise_v1(x.se);
  allav:=public.get_workout_swap_availability(x.sid);
  IF av#>>'{item,block_key}' IS DISTINCT FROM 'strength' OR allav#>ARRAY['items',x.se::text] IS DISTINCT FROM av->'item' THEN RAISE EXCEPTION 'Availability missing %',av;END IF;
  SELECT array_agg(id) INTO exclusions FROM public.exercises WHERE id<>x.newid;
  r:=public.gym_strength_swap_candidate_v1(x.u,x.se,'equivalent',exclusions,NULL);
  IF x.budget=11 OR case_no IN (6,8,9,11,12,14,15,16,17) THEN
   IF r->>'status' IS DISTINCT FROM 'NO_SAFE_SWAP' OR r->>'reason' IS DISTINCT FROM (CASE WHEN case_no IN (6,8,9,11,12,14,15,16,17) THEN 'STRENGTH_SWAP_REALIZED_BLOCK_PROTECTED' ELSE 'STRENGTH_SWAP_DOSE_NOT_FEASIBLE' END) THEN RAISE EXCEPTION 'Tight budget not refused %',r->>'status';END IF;
   r:=public.c4_swap_session_exercise_v3(x.u,x.se,'equivalent',exclusions,false);
   IF r->>'status' IS DISTINCT FROM 'NO_SAFE_SWAP' OR (SELECT to_jsonb(w) FROM public.workout_session_exercises w WHERE id=x.se) IS DISTINCT FROM oldrow OR (SELECT generated_workout FROM public.workout_sessions WHERE id=x.sid) IS DISTINCT FROM oldblock OR (SELECT planning_context_json->'composer_player_progress_v1' FROM public.workout_sessions WHERE id=x.sid) IS DISTINCT FROM progress_before OR EXISTS(SELECT 1 FROM public.workout_session_swap_history WHERE session_exercise_id=x.se) THEN RAISE EXCEPTION 'Rejected swap mutated session';END IF;
   report:=report||jsonb_build_array(jsonb_build_object('from',x.oldid,'to',x.newid,'budget',x.budget,'status','REFUSED_AS_EXPECTED','reason',r->>'reason'));
   CONTINUE;
  END IF;
  IF av#>>'{item,available}' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'No availability on strength case %',case_no;END IF;
  time_before:=r->'block_time';
  pr:=r#>'{substitute,prescription_json}';
  IF r->>'status' IS DISTINCT FROM 'AVAILABLE' OR r->>'new_exercise_id' IS DISTINCT FROM x.newid OR (case_no<13 AND NOT pr @> '{"execution_side_mode":"alternating","reps_semantics":"per_side","load_scope":"per_implement"}') OR pr?'load_kg' OR pr->'sets' IS DISTINCT FROM x.oldpres->'sets' OR pr->'rest_seconds' IS DISTINCT FROM x.oldpres->'rest_seconds' THEN RAISE EXCEPTION 'Preview invalid %',r;END IF;
  r:=public.c4_swap_session_exercise_v3(x.u,x.se,'equivalent',exclusions,false);
  IF r->>'status' IS DISTINCT FROM 'APPLIED' OR r->>'new_exercise_id' IS DISTINCT FROM x.newid THEN RAISE EXCEPTION 'Apply failed %',r;END IF;
  SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE id=x.se AND exercise_id=x.newid;
  SELECT coalesce(e->'prescription_json',e->'prescription') INTO gen FROM public.workout_sessions ws CROSS JOIN LATERAL jsonb_array_elements(ws.generated_workout->'blocks') b CROSS JOIN LATERAL jsonb_array_elements(b->'exercises') e WHERE ws.id=x.sid AND e->>'session_exercise_id'=x.se::text;
  IF stored IS DISTINCT FROM pr OR gen IS DISTINCT FROM pr THEN RAISE EXCEPTION 'Transport mismatch';END IF;
  IF (SELECT generated_workout#>'{blocks,0,mechanic_json,parameters,time}' FROM public.workout_sessions WHERE id=x.sid) IS DISTINCT FROM time_before OR (time_before->>'prescribed_seconds')::numeric>x.budget*60 THEN RAISE EXCEPTION 'Budget metadata mismatch';END IF;
  IF (SELECT jsonb_agg(e ORDER BY e->>'session_exercise_id') FROM public.workout_sessions s CROSS JOIN LATERAL jsonb_array_elements(s.generated_workout#>'{blocks,0,exercises}') e WHERE s.id=x.sid AND e->>'session_exercise_id'<>x.se::text) IS DISTINCT FROM (SELECT jsonb_agg(e ORDER BY e->>'session_exercise_id') FROM jsonb_array_elements(oldblock#>'{blocks,0,exercises}') e WHERE e->>'session_exercise_id'<>x.se::text) THEN RAISE EXCEPTION 'Other JSON station modified';END IF;
  IF (SELECT coalesce(jsonb_agg(to_jsonb(o) ORDER BY o.id),'[]') FROM public.workout_session_exercises o WHERE o.session_id=x.sid AND o.id<>x.se) IS DISTINCT FROM x.others THEN RAISE EXCEPTION 'Other rows changed';END IF;
  IF case_no IN (5,7,10) THEN player:=public.composer_player_progress_read_v1(x.sid); IF player->>'status'<>'READY' OR (player->>'revision')::int<>2 THEN RAISE EXCEPTION 'Player rebase missing %',player->>'status';END IF;IF case_no IN (7,10) AND player#>'{progress,strengthRuntime}' IS DISTINCT FROM progress->'strengthRuntime' THEN RAISE EXCEPTION 'Realized runtime lost';END IF;END IF;
  IF case_no=13 THEN
    player:=public.composer_player_progress_read_v1(x.sid);
    IF player->>'status' IS DISTINCT FROM 'READY' OR player->>'revision' IS DISTINCT FROM '2'
      OR player#>'{progress,strengthDrafts}' IS DISTINCT FROM progress->'strengthDrafts'
      OR player#>'{progress,setRestRuntime}' IS DISTINCT FROM progress->'setRestRuntime'
      OR player#>'{progress,playerCursor}' IS DISTINCT FROM progress->'playerCursor'
    THEN RAISE EXCEPTION 'Legacy checkpoint changed on Swap %',player; END IF;
  END IF;
  av:=public.get_workout_swap_availability_for_exercise_v1(x.se);
  IF av#>>'{item,can_undo}' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Undo availability missing %',av;END IF;
  r:=public.c4_swap_session_exercise_v3(x.u,x.se,'equivalent',ARRAY[]::text[],true);
  IF r->>'status' IS DISTINCT FROM 'APPLIED' OR r->>'new_exercise_id' IS DISTINCT FROM x.oldid THEN RAISE EXCEPTION 'Undo failed %',r;END IF;
  SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE id=x.se AND exercise_id=x.oldid;
  IF stored->'sets' IS DISTINCT FROM x.oldpres->'sets' OR stored->'rest_seconds' IS DISTINCT FROM x.oldpres->'rest_seconds' THEN RAISE EXCEPTION 'Undo structure drift';END IF;
  IF (SELECT coalesce(jsonb_agg(to_jsonb(o) ORDER BY o.id),'[]') FROM public.workout_session_exercises o WHERE o.session_id=x.sid AND o.id<>x.se) IS DISTINCT FROM x.others THEN RAISE EXCEPTION 'Other rows changed';END IF;
  IF case_no=5 THEN player:=public.composer_player_progress_read_v1(x.sid); IF player->>'status'<>'READY' OR (player->>'revision')::int<>3 THEN RAISE EXCEPTION 'Player undo rebase missing';END IF;IF case_no IN (7,10) AND player#>'{progress,strengthRuntime}' IS DISTINCT FROM progress->'strengthRuntime' THEN RAISE EXCEPTION 'Undo lost realized runtime';END IF;END IF;
  IF case_no=13 THEN
    player:=public.composer_player_progress_read_v1(x.sid);
    IF player->>'status' IS DISTINCT FROM 'READY' OR player->>'revision' IS DISTINCT FROM '3'
      OR player#>'{progress,strengthDrafts}' IS DISTINCT FROM progress->'strengthDrafts'
      OR player#>'{progress,setRestRuntime}' IS DISTINCT FROM progress->'setRestRuntime'
      OR player#>'{progress,playerCursor}' IS DISTINCT FROM progress->'playerCursor'
    THEN RAISE EXCEPTION 'Legacy checkpoint changed on Undo %',player; END IF;
  END IF;
  after_evidence:=jsonb_build_object('logs',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.id),'[]') FROM public.exercise_logs z WHERE z.user_id=x.u),'capabilities',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.exercise_id),'[]') FROM public.user_exercise_capabilities z WHERE z.user_id=x.u),'progress',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.exercise_id),'[]') FROM public.user_exercise_progress z WHERE z.user_id=x.u));
  IF evidence IS DISTINCT FROM after_evidence THEN RAISE EXCEPTION 'Swap created sport evidence';END IF;
  report:=report||jsonb_build_array(jsonb_build_object('from',x.oldid,'to',x.newid,'time',time_before->'prescribed_seconds','sets',pr->'sets','rest',pr->'rest_seconds','reps',pr->'reps_min','scope',pr->'load_scope','budget',x.budget,'status','PASS','started',case_no IN (5,7,10,13),'partial',case_no IN (7,10,13),'case',case_no));
 END LOOP;
 IF has_function_privilege('anon','public.gym_strength_swap_candidate_v1(uuid,uuid,text,text[],text)','EXECUTE') OR has_function_privilege('anon','public.gym_swap_session_exercise_v1(uuid,uuid,text,text[],boolean)','EXECUTE') OR NOT has_function_privilege('authenticated','public.gym_swap_session_exercise_v1(uuid,uuid,text,text[],boolean)','EXECUTE') THEN RAISE EXCEPTION 'Invalid execution grants';END IF;
 PERFORM set_config('qa.report',report::text,true);
END $test$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;
