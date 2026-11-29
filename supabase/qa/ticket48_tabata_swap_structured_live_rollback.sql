BEGIN;
DO $fixture$
DECLARE u uuid; eq text[]; draft jsonb; it uuid; co jsonb; sid uuid; se uuid; i int; oldid text; newid text; prev jsonb; oldpres jsonb; selected jsonb;
BEGIN
 CREATE TEMP TABLE qa_tab48(u uuid,sid uuid,se uuid,oldid text,newid text,oldpres jsonb,others jsonb) ON COMMIT DROP;
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 FOR i IN 1..4 LOOP
  u:=('00000000-0000-4000-8000-0000000491'||lpad(i::text,2,'0'))::uuid;
  PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-tab48-'||i||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  oldid:=(ARRAY['EX095','EX414','EX095','EX414'])[i];newid:=(ARRAY['EX414','EX095','EX414','EX095'])[i];
  selected:=jsonb_build_array(jsonb_build_object('id',oldid))||'[{"id":"EX084"}]'::jsonb;
  draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'skill_engine_version','C4_COMPOSER_SKILL_V1','duration_minutes',45,'environment_code','HOME','progression_intent','MAINTAIN','intent',jsonb_build_object('key','STRENGTH','focus','Strength'),'architecture',jsonb_build_object('key','warm-swap-qa','blocks',jsonb_build_array(jsonb_build_object('type','TABATA','minutes',4,'exercises',selected))));
  INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(u,0,current_date,'available',45,'Strength','MAINTAIN','{"w11":{}}') RETURNING id INTO it;
  PERFORM public.week_save_composer_draft_v1(u,it,draft);
  co:=public.week_compile_composer_day_j_v1(u,it,current_date,6,ARRAY['Aucune'],eq,'HOME');
  IF co->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Fixture compile failed %',co;END IF;
  sid:=(co->>'session_id')::uuid;
  SELECT id,prescription_json INTO se,oldpres FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=oldid;
  prev:=public.c4_non_wod_swap_candidate_v3(u,se,'equivalent',ARRAY[]::text[],newid);
  IF prev->>'status' IS DISTINCT FROM 'AVAILABLE' OR prev#>>'{substitute,prescription_json,source}' IS DISTINCT FROM 'w11_composer_day_j_v1' THEN RAISE EXCEPTION 'Live fixed interval lost %',prev;END IF;
  INSERT INTO qa_tab48 VALUES(u,sid,se,oldid,newid,oldpres,(SELECT coalesce(jsonb_agg(to_jsonb(w) ORDER BY w.id),'[]') FROM public.workout_session_exercises w WHERE w.session_id=sid AND w.id<>se));
 END LOOP;
END $fixture$;
DO $verify$ BEGIN IF md5(pg_get_functiondef('public.c4_non_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure))<>'27d91278d32993a08573fbcc91948f2c' OR md5(pg_get_functiondef('public.c4_swap_session_exercise_v3_pre_provenance_roundtrip(uuid,uuid,text,text[],boolean)'::regprocedure))<>'818aaaaacf4f01b78f046aa8537e7844' THEN RAISE EXCEPTION 'Unexpected live Tabata';END IF;END $verify$;
DO $test$
DECLARE x record;r jsonb;pr jsonb;stored jsonb;gen jsonb;report jsonb:='[]';exclusions text[];oldblock jsonb;player jsonb;progress jsonb;case_no int;before_progress jsonb;
BEGIN
 FOR x IN SELECT * FROM qa_tab48 LOOP
  PERFORM set_config('request.jwt.claim.sub',x.u::text,true);
  case_no:=right(x.u::text,2)::int;
  IF case_no>=3 THEN
   IF public.e_mark_session_started(x.sid,current_date)->>'status'<>'IN_PROGRESS' THEN RAISE EXCEPTION 'Start failed';END IF;
   player:=public.composer_player_progress_read_v1(x.sid);
   progress:=jsonb_build_object('version','composer-player-progress-v1','sessionId',x.sid,'exercises',(SELECT jsonb_agg(jsonb_build_object('sessionExerciseId',id,'status','pending','userExecutionStatus','pending') ORDER BY position) FROM public.workout_session_exercises WHERE session_id=x.sid),'tabataRuntime',jsonb_build_object('started',case_no=4));
   IF public.composer_player_progress_save_v1(x.sid,player->>'contract_key',(player->>'revision')::int,progress)->>'status'<>'SAVED' THEN RAISE EXCEPTION 'Save failed';END IF;
  END IF;
  SELECT generated_workout,planning_context_json->'composer_player_progress_v1' INTO oldblock,before_progress FROM public.workout_sessions WHERE id=x.sid;
  SELECT array_agg(id) INTO exclusions FROM public.exercises WHERE id<>x.newid;
  r:=public.c4_non_wod_swap_candidate_v3(x.u,x.se,'equivalent',exclusions,NULL);
  IF case_no=4 THEN
   IF r->>'reason'<>'TABATA_SWAP_REALIZED_BLOCK_PROTECTED' THEN RAISE EXCEPTION 'Started Tabata not protected %',r->>'reason';END IF;
   r:=public.c4_swap_session_exercise_v3(x.u,x.se,'equivalent',exclusions,false);
   IF r->>'status'<>'NO_SAFE_SWAP' OR (SELECT generated_workout FROM public.workout_sessions WHERE id=x.sid) IS DISTINCT FROM oldblock OR (SELECT planning_context_json->'composer_player_progress_v1' FROM public.workout_sessions WHERE id=x.sid) IS DISTINCT FROM before_progress OR EXISTS(SELECT 1 FROM public.workout_session_swap_history WHERE session_exercise_id=x.se) THEN RAISE EXCEPTION 'Refusal mutated';END IF;
   report:=report||jsonb_build_array(jsonb_build_object('case',case_no,'status','PROTECTED'));CONTINUE;
  END IF;
  pr:=r#>'{substitute,prescription_json}';
  IF r->>'status' IS DISTINCT FROM 'AVAILABLE' OR r->>'new_exercise_id' IS DISTINCT FROM x.newid OR pr->'protocol' IS DISTINCT FROM x.oldpres->'protocol' OR pr->>'duration_seconds'<>'20' OR pr?'reps_min' OR pr?'duration_semantics' OR pr->>'source'<>'w11_composer_day_j_v1' THEN RAISE EXCEPTION 'Preview invalid %',r;END IF;
  r:=public.c4_swap_session_exercise_v3(x.u,x.se,'equivalent',exclusions,false);
  IF r->>'status'<>'APPLIED' OR r->>'new_exercise_id'<>x.newid THEN RAISE EXCEPTION 'Apply failed %',r->>'status';END IF;
  SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE id=x.se;
  SELECT generated_workout INTO gen FROM public.workout_sessions WHERE id=x.sid;
  IF stored IS DISTINCT FROM pr OR gen#>'{blocks,0,exercises,0,prescription_json}' IS DISTINCT FROM pr OR gen#>'{blocks,0,mechanic_json}' IS DISTINCT FROM oldblock#>'{blocks,0,mechanic_json}' OR gen#>'{blocks,0,exercises,1}' IS DISTINCT FROM oldblock#>'{blocks,0,exercises,1}' THEN RAISE EXCEPTION 'Transport or block mismatch';END IF;
  IF case_no=3 AND public.composer_player_progress_read_v1(x.sid)->>'status'<>'READY' THEN RAISE EXCEPTION 'Rebase failed';END IF;
  r:=public.c4_swap_session_exercise_v3(x.u,x.se,'equivalent',ARRAY[]::text[],true);
  IF r->>'status'<>'APPLIED' OR r->>'new_exercise_id'<>x.oldid THEN RAISE EXCEPTION 'Undo failed %',r->>'status';END IF;
  SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE id=x.se;
  IF stored->'protocol' IS DISTINCT FROM x.oldpres->'protocol' OR stored->>'duration_seconds'<>'20' THEN RAISE EXCEPTION 'Undo protocol drift';END IF;
  IF (SELECT coalesce(jsonb_agg(to_jsonb(w) ORDER BY w.id),'[]') FROM public.workout_session_exercises w WHERE w.session_id=x.sid AND w.id<>x.se) IS DISTINCT FROM x.others THEN RAISE EXCEPTION 'Other rows modified';END IF;
  IF case_no=3 AND (public.composer_player_progress_read_v1(x.sid)->>'revision')::int<>3 THEN RAISE EXCEPTION 'Undo rebase failed';END IF;
  report:=report||jsonb_build_array(jsonb_build_object('case',case_no,'from',x.oldid,'to',x.newid,'protocol',pr->'protocol','status','PASS'));
 END LOOP;
 PERFORM set_config('qa.report',report::text,true);
END $test$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;