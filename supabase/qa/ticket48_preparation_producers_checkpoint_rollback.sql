-- Compare actual Today generation and a personal program compiled for Day J.
-- All fixture writes roll back. One equivalent preparation station is followed through checkpoint, completion and evidence.
BEGIN;
SET LOCAL statement_timeout='55s';
DO $qa$
DECLARE u uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); x uuid:=gen_random_uuid(); r jsonb; c jsonb; equipment text[]:=array['Tapis','Élastiques']; inventory jsonb;
  auto_session uuid; planned_session uuid; station record; planned_station record;
  model uuid; draft jsonb; planned jsonb; authored jsonb; sid uuid; target_instance uuid; initial jsonb;
  saved jsonb; progress jsonb; rows jsonb; final jsonb; n int; sets int; producer int; log_payload jsonb; lid bigint;
  other_owner uuid:=gen_random_uuid(); swap_station record; preparation_block text; swap_progress jsonb; candidate jsonb; swap_result jsonb; other_stations jsonb; swap_exercise text; last_result jsonb; compare jsonb:='[]';
BEGIN
 INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at)
 VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-generate-day-'||u::text||'@example.invalid',now(),now());
 INSERT INTO public.profiles(id,weight) VALUES(u,80) ON CONFLICT DO NOTHING;
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 INSERT INTO public.workout_sessions(id,user_id,status,duration_minutes,readiness,focus,target_region,generated_at,generation_local_date,planned_environment_code,progression_intent,generated_workout)
 VALUES(s,u,'generated',45,'6','Strength','Core',now(),current_date,'HOME','MAINTAIN','{}'::jsonb);
 INSERT INTO public.workout_session_exercises(id,session_id,exercise_id,exercise_name,block_key,position,status,prescription_json,expected_outcome_json,user_execution_status)
 VALUES(x,s,'EX087','Hollow Hold','skill',1,'pending','{"duration_seconds":30}'::jsonb,'{"duration_seconds":30}'::jsonb,'pending');
 PERFORM public.e_mark_session_started(s,current_date);
 r:=public.complete_workout_session_v2(s,10,3,'Synthetic first session',jsonb_build_array(jsonb_build_object('session_exercise_id',x,'exercise_id','EX087','user_execution_status','completed','duration_seconds',30)),null);
 IF r->>'status'<>'COMPLETED' THEN RAISE EXCEPTION 'First completion failed %',r; END IF;
 inventory:=public.resolve_user_equipment_inventory(u,equipment,'c4-final-default');
 r:=public.d_generate_adaptive_session_v3(p_user_id=>u,p_focus_override=>'Strength',p_duration_minutes=>90,p_readiness=>'normal',p_target_region_override=>'Full Body',p_zone_terms=>'{}'::text[],p_inventory=>inventory,p_available_equipment=>equipment,p_candidate_count=>3,p_anchor_date=>current_date,p_environment_code=>'HOME');
 c:=coalesce(r->'weekly_loop','{}'::jsonb);
 IF r->>'status'<>'generated' OR r->>'session_id'=s::text OR r->>'session_id' IS NULL THEN RAISE EXCEPTION 'Second generation failed: %',jsonb_build_object('status',r->>'status','reason',r->>'reason_code','context',c->>'status'); END IF;
 IF (c->'previous_session'->>'session_id')=s::text OR coalesce(c->'reason_codes','[]'::jsonb) ?| array['intent:high_rpe_low_post_feeling','intent:previous_session_many_exceptions','intent:recovery_guard','intent:extra_session_after_week_target'] THEN RAISE EXCEPTION 'Same-day fatigue/count penalty persisted: %',c->'reason_codes'; END IF;
 IF (SELECT count(*) FROM public.workout_sessions WHERE user_id=u AND id=s AND status='completed')<>1 THEN RAISE EXCEPTION 'First session lost'; END IF;
 IF (SELECT duration_minutes FROM public.workout_sessions WHERE id=(r->>'session_id')::uuid) IS DISTINCT FROM 90 THEN RAISE EXCEPTION 'Requested second duration lost'; END IF;
 IF coalesce(current_setting('ugerod.daily_generation_anchor',true),'')<>'' THEN RAISE EXCEPTION 'Generation scope leaked'; END IF;

 auto_session:=(r->>'session_id')::uuid;
 IF (SELECT count(*) FROM public.workout_session_exercises WHERE session_id=auto_session AND block_key IN ('unlock','warm_up','warmup')
      AND prescription_json->>'preparation_execution_version'='preparation-execution-v1')<2 THEN RAISE EXCEPTION 'Missing preparation contracts'; END IF;
 BEGIN
   PERFORM public.composer_player_progress_read_v1(s);
   RAISE EXCEPTION 'Legacy session must keep its old runtime';
 EXCEPTION WHEN raise_exception THEN
   IF SQLERRM<>'NOT_A_COMPOSER_SESSION' THEN RAISE; END IF;
 END;
 SELECT e.id,e.exercise_id,e.prescription_json p INTO station FROM public.workout_session_exercises e
 JOIN public.exercises catalog ON catalog.id=e.exercise_id
 WHERE e.session_id=auto_session AND e.block_key IN ('warm_up','warmup')
   AND e.prescription_json->>'reps_semantics'='total' AND jsonb_typeof(e.prescription_json->'reps_min')='number'
   AND catalog.movement_side IS DISTINCT FROM 'unilateral' AND 'reps'=ANY(catalog.tracking_modes)
 ORDER BY e.position LIMIT 1;
 IF NOT FOUND THEN RAISE EXCEPTION 'No comparable automatic warm-up station'; END IF;
 FOREACH preparation_block IN ARRAY ARRAY['warm_up','unlock'] LOOP
   IF preparation_block='unlock' THEN
     SELECT e.id,e.exercise_id,e.prescription_json p INTO swap_station FROM public.workout_session_exercises e
       WHERE e.session_id=auto_session AND e.block_key='unlock' ORDER BY e.position LIMIT 1;
   ELSE swap_station:=station; END IF;
 BEGIN
   IF preparation_block='unlock' THEN
     initial:=public.composer_player_progress_read_v1(auto_session);
     IF public.e_mark_session_started(auto_session,current_date)->>'status'<>'IN_PROGRESS' THEN RAISE EXCEPTION 'Unlock checkpoint start failed'; END IF;
     swap_progress:=jsonb_build_object('version','composer-player-progress-v1','sessionId',auto_session,'exercises','[]'::jsonb);
     saved:=public.composer_player_progress_save_v1(auto_session,initial->>'contract_key',0,swap_progress);
     IF saved->>'status'<>'SAVED' THEN RAISE EXCEPTION 'Unlock pre-Swap checkpoint failed'; END IF;
   END IF;
   candidate:=public.c4_non_wod_swap_candidate_v3(u,swap_station.id,'equivalent',ARRAY[]::text[],NULL);
   IF candidate->>'status' IS DISTINCT FROM 'AVAILABLE' THEN RAISE EXCEPTION 'Warm-up fixture has no valid Swap %',candidate; END IF;
   swap_exercise:=candidate->>'new_exercise_id';
   SELECT jsonb_agg(to_jsonb(e) ORDER BY e.id) INTO other_stations FROM public.workout_session_exercises e WHERE e.session_id=auto_session AND e.id<>swap_station.id;
   swap_result:=public.c4_swap_session_exercise_v3(u,swap_station.id,'equivalent',ARRAY[]::text[],false);
   IF swap_result->>'status' IS DISTINCT FROM 'APPLIED' OR swap_result->>'new_exercise_id' IS DISTINCT FROM swap_exercise THEN RAISE EXCEPTION 'Historical Swap not applied %',swap_result; END IF;
   IF NOT EXISTS(SELECT 1 FROM public.workout_session_exercises e WHERE e.id=swap_station.id AND e.exercise_id=swap_exercise
     AND e.prescription_json->'sets'=swap_station.p->'sets' AND e.prescription_json->'allocated_duration_seconds'=swap_station.p->'allocated_duration_seconds'
     AND e.prescription_json->>'preparation_execution_version'='preparation-execution-v1') THEN RAISE EXCEPTION 'Historical Swap lost the slot or contract'; END IF;
   swap_result:=public.c4_swap_session_exercise_v3(u,swap_station.id,'equivalent',ARRAY[]::text[],true);
   IF swap_result->>'status' IS DISTINCT FROM 'APPLIED' OR swap_result->>'new_exercise_id' IS DISTINCT FROM swap_station.exercise_id THEN RAISE EXCEPTION 'Historical Undo not applied %',swap_result; END IF;
   IF NOT EXISTS(SELECT 1 FROM public.workout_session_exercises e WHERE e.id=swap_station.id AND e.exercise_id=swap_station.exercise_id
     AND e.prescription_json->'sets'=swap_station.p->'sets' AND e.prescription_json->'allocated_duration_seconds'=swap_station.p->'allocated_duration_seconds'
     AND e.prescription_json->>'preparation_execution_version'='preparation-execution-v1') OR
     (SELECT jsonb_agg(to_jsonb(e) ORDER BY e.id) FROM public.workout_session_exercises e WHERE e.session_id=auto_session AND e.id<>swap_station.id)
      IS DISTINCT FROM other_stations THEN RAISE EXCEPTION 'Historical Undo changed timing or other stations'; END IF;
   IF preparation_block='unlock' THEN
     saved:=public.composer_player_progress_read_v1(auto_session);
     IF (saved->>'status',saved->>'revision',saved->'progress'->'exercises') IS DISTINCT FROM ('READY','3','[]'::jsonb) THEN
       RAISE EXCEPTION 'Unlock Swap did not atomically rebase checkpoint %',saved;
     END IF;
     swap_progress:=jsonb_set(saved->'progress','{unlockRuntime}','{"index":1,"elapsedSeconds":10}'::jsonb,true);
     saved:=public.composer_player_progress_save_v1(auto_session,saved->>'contract_key',3,swap_progress);
     candidate:=public.c4_non_wod_swap_candidate_v3(u,swap_station.id,'equivalent',ARRAY[]::text[],NULL);
     IF saved->>'status' IS DISTINCT FROM 'SAVED' OR candidate->>'reason'
         IS DISTINCT FROM 'WARMUP_SWAP_REALIZED_BLOCK_PROTECTED' THEN
       RAISE EXCEPTION 'Engaged Unlock Swap protection % %',saved,candidate;
     END IF;
   END IF;
   -- Restore the original generated dose for the independent cross-producer comparison.
   RAISE EXCEPTION USING ERRCODE='P4048',MESSAGE='Swap and Undo qualified';
 EXCEPTION WHEN SQLSTATE 'P4048' THEN NULL;
 END;
 END LOOP;
 n:=(station.p->>'reps_min')::int; sets:=(station.p->>'sets')::int;
 authored:=jsonb_build_object('sets',sets,'target',n,'mode','reps','rest_seconds',coalesce((station.p->>'rest_seconds')::int,0));
 INSERT INTO public.personal_workout_models(user_id,name,origin,source_key,source_payload)
 VALUES(u,'QA P4 comparaison','PROGRAM','p4-compare-'||u,jsonb_build_object('environment_code','HOME','exercises',
   jsonb_build_array(jsonb_build_object('candidate_ids',jsonb_build_array('EX006'))))) RETURNING id INTO model;
 draft:=jsonb_build_object('creation_request_id','p4-equivalent','personal_program_version','PERSONAL_PROGRAM_V1','environment_code','HOME','target_region','Full Body','equipment_ids','["E05","E11"]'::jsonb,
   'intent',jsonb_build_object('focus','Strength'),'architecture',jsonb_build_object('title','QA P4 comparaison','blocks',jsonb_build_array(
     jsonb_build_object('type','WARMUP','minutes',5,'exercises',jsonb_build_array(jsonb_build_object('id',station.exercise_id,'authored_dose',authored))),
     jsonb_build_object('type','STRENGTH','minutes',85,'exercises',jsonb_build_array(jsonb_build_object('id','EX006','authored_dose',
       '{"sets":3,"rest_seconds":60,"mode":"reps","target":7}'::jsonb))))));
 planned:=public.week_plan_personal_program_v1(model,current_date,draft,NULL);
 IF planned->>'status' IS DISTINCT FROM 'SAVED' THEN RAISE EXCEPTION 'Plan refused %',planned; END IF;
 FOR producer IN 1..2 LOOP
   IF producer=2 THEN
 planned:=public.week_compile_composer_day_j_v1(u,(planned->>'plan_item_id')::uuid,current_date,6,ARRAY['Aucune'],equipment,'HOME');
 IF planned->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Compile refused %',planned; END IF;
 planned_session:=(planned->>'session_id')::uuid;
 SELECT e.id,e.prescription_json p INTO planned_station FROM public.workout_session_exercises e
   WHERE e.session_id=planned_session AND e.exercise_id=station.exercise_id AND e.block_key IN ('warm_up','warmup');
 IF NOT FOUND OR (planned_station.p->>'execution_target_reps')::int IS DISTINCT FROM n
   OR (planned_station.p->>'sets')::int IS DISTINCT FROM sets
   OR planned_station.p->>'reps_semantics' IS DISTINCT FROM station.p->>'reps_semantics'
   OR coalesce((planned_station.p->>'rest_seconds')::int,0) <> coalesce((station.p->>'rest_seconds')::int,0)
 THEN RAISE EXCEPTION 'Preparation meaning differs % %',station.p,planned_station.p; END IF;
   END IF;
   sid:=case when producer=1 then auto_session else planned_session end;
   IF producer=1 THEN target_instance:=station.id; ELSE target_instance:=planned_station.id; END IF;
   initial:=public.composer_player_progress_read_v1(sid);
   IF (initial->>'status',initial->>'revision') IS DISTINCT FROM ('READY','0') THEN RAISE EXCEPTION 'Checkpoint initialization %',initial; END IF;
   IF public.e_mark_session_started(sid,current_date)->>'status'<>'IN_PROGRESS' THEN RAISE EXCEPTION 'Start failed'; END IF;
   rows:=jsonb_build_array(jsonb_build_object('set_index',1,'reps',n,'status','completed'));
   progress:=jsonb_build_object('version','composer-player-progress-v1','sessionId',sid,'validatedBlocks','[]'::jsonb,'warmupRuntime',
     jsonb_build_object('sessionId',sid,'index',1,'restUntil',1800000030,'results',jsonb_build_object(target_instance::text||':1:both',rows->0)),
     'exercises',jsonb_build_array(jsonb_build_object('sessionExerciseId',target_instance,'status','pending','userExecutionStatus','pending')));
   saved:=public.composer_player_progress_save_v1(sid,initial->>'contract_key',0,progress);
   IF saved->>'status' IS DISTINCT FROM 'SAVED'
      OR public.composer_player_progress_read_v1(sid)->'progress' IS DISTINCT FROM progress
      OR public.composer_player_progress_save_v1(sid,initial->>'contract_key',0,progress)->>'status' IS DISTINCT FROM 'REVISION_CONFLICT'
      OR public.composer_player_progress_save_v1(sid,'obsolete',1,progress)->>'status' IS DISTINCT FROM 'CONTRACT_CHANGED'
   THEN RAISE EXCEPTION 'Progress round trip failed %',saved; END IF;
   PERFORM set_config('request.jwt.claim.sub',other_owner::text,true);
   BEGIN
     PERFORM public.composer_player_progress_read_v1(sid);
     RAISE EXCEPTION 'Cross-owner read accepted';
   EXCEPTION WHEN insufficient_privilege THEN
     IF SQLERRM<>'SESSION_NOT_ACCESSIBLE' THEN RAISE; END IF;
   END;
   BEGIN
     PERFORM public.composer_player_progress_save_v1(sid,initial->>'contract_key',1,progress);
     RAISE EXCEPTION 'Cross-owner write accepted';
   EXCEPTION WHEN insufficient_privilege THEN
     IF SQLERRM<>'SESSION_NOT_ACCESSIBLE' THEN RAISE; END IF;
   END;
   PERFORM set_config('request.jwt.claim.sub',u::text,true);
   IF producer=1 AND public.c4_non_wod_swap_candidate_v3(u,target_instance,'equivalent',ARRAY[]::text[],NULL)->>'reason'
        IS DISTINCT FROM 'WARMUP_SWAP_REALIZED_BLOCK_PROTECTED' THEN
     RAISE EXCEPTION 'Historical warm-up progress did not protect Swap';
   END IF;
   IF EXISTS(SELECT 1 FROM public.workout_session_exercises WHERE session_id=sid AND block_key='wod') THEN
     IF public.mark_wod_revealed(sid)->>'status' IS DISTINCT FROM 'WOD_REVEALED'
        OR public.mark_wod_started(sid)->>'status' IS DISTINCT FROM 'WOD_STARTED' THEN RAISE EXCEPTION 'WOD lifecycle failed'; END IF;
   END IF;
   log_payload:=jsonb_build_object('warmup_sets',rows,'protocol_completed',false,'source','composer_skill_player_v1');
   final:=public.complete_workout_session_v2(sid,6,3,NULL,(SELECT jsonb_agg(
     CASE WHEN e.id=target_instance THEN jsonb_build_object('session_exercise_id',e.id,'user_execution_status','adapted',
       'reps_completed',n,'performance_actual_json',log_payload)
     ELSE jsonb_build_object('session_exercise_id',e.id,'user_execution_status','not_completed') END ORDER BY e.position,e.id
   ) FROM public.workout_session_exercises e WHERE e.session_id=sid),NULL);
   IF final->>'status' IS DISTINCT FROM 'COMPLETED' THEN RAISE EXCEPTION 'Completion failed %',final; END IF;
   SELECT l.id,jsonb_build_object('actual',l.actual_json,'reps',l.reps_completed,
     'status',l.user_execution_status) INTO lid,last_result FROM public.exercise_logs l WHERE l.session_exercise_id=target_instance;
   IF NOT FOUND OR NOT ((last_result->'actual') @> log_payload) OR (last_result->>'reps')::int IS DISTINCT FROM n
     OR jsonb_array_length(coalesce(public.build_capability_observation_inputs(lid)->'updates','[]'))<>0
     OR public.composer_player_progress_read_v1(sid)->>'closed' IS DISTINCT FROM 'true'
   THEN RAISE EXCEPTION 'Lost historical proof or learned from preparation %',last_result; END IF;
   compare:=compare||jsonb_build_array(jsonb_build_object('station',station.exercise_id,'reps',n,'rounds',sets,'result',last_result));
 END LOOP;
 IF compare->0 IS DISTINCT FROM compare->1 THEN RAISE EXCEPTION 'Producer realized mismatch %',compare; END IF;
 PERFORM set_config('ugerod.qa_daily_generation_result',jsonb_build_object('status','PASS','second_duration',90,'intent',c->>'progression_intent','reasons',c->'reason_codes','first_preserved',true,'scope_restored',true,'comparison',compare)::text,true);
END $qa$;
SELECT current_setting('ugerod.qa_daily_generation_result')::jsonb result;
ROLLBACK;
