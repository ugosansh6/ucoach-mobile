-- #48: closed assignments, future timed WOD swaps and the canonical completion path.
-- Set qa.wod_occurrence_mechanic to EMOM, ODD_EVEN or HIIT to replay one family.
BEGIN;
DO $verify$ BEGIN
 IF md5(pg_get_functiondef('public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure))<>'c9cfa7c9b65d9158507c7a05d9b2607f' OR md5(pg_get_functiondef('public.c4_swap_session_exercise_v3_pre_provenance_roundtrip(uuid,uuid,text,text[],boolean)'::regprocedure))<>'e679070e3408162a9dd52d8ee8a0d1be' OR md5(pg_get_functiondef('public.composer_player_progress_rebase_v1(uuid,text)'::regprocedure))<>'2ff4b58beb063bf982c66af07d4a2fef' OR md5(pg_get_functiondef('public.c4_finalize_chipper_candidate_m41(jsonb,jsonb,integer,integer,text,text)'::regprocedure))<>'25e7cf7fe842e303fdc9174918b47ed2' OR md5(pg_get_functiondef('public.c4_finalize_rep_target_candidate_m41(jsonb,jsonb,integer,integer,text,text)'::regprocedure))<>'c73ba9ac5ac301bc1c7350176a09a768' OR md5(pg_get_functiondef('public.composer_wod_future_station_v1(jsonb,jsonb,text)'::regprocedure))<>'64dfd61beb1c5904070fba6a6dd9582c' THEN RAISE EXCEPTION 'Unexpected live WOD future swap';END IF;END $verify$;
DO $qa$
DECLARE def text; patched text; u uuid:='00000000-0000-4000-8000-000000004959'; eq text[]; opt jsonb; ex_id text; ctx jsonb; r jsonb; b jsonb; rec record; n int; count_ex int; chosen jsonb; report jsonb:='[]'; t int; preview jsonb; draft jsonb; item uuid; compiled jsonb; sid uuid; stored jsonb; generated jsonb; n_case int:=0; station_count int; stage_grid jsonb; slot_seconds int; target_phase int; checkpoint_slot int; cutover_slot int; finish_clock int; payload jsonb; completed jsonb; archive uuid; first_station uuid; stale_payload jsonb; saved_log jsonb; substitute_archive uuid; se uuid; before_block jsonb; after_block jsonb; prev jsonb; swapped jsonb; target_id text; old_rows jsonb; new_rows jsonb; player jsonb; progress jsonb; oldprogress jsonb; before_rows jsonb; after_rows jsonb; base_user uuid:='00000000-0000-4000-8000-000000004959';
BEGIN
 def:=pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure);
 IF md5(def)<>'9bd4cea3bba88ec9f0d649d555dce9eb' THEN RAISE EXCEPTION 'Unexpected C2 source';END IF;
 IF has_table_privilege('anon','ugerod_private.wod_occurrence_assignments','SELECT')
    OR has_table_privilege('authenticated','ugerod_private.wod_occurrence_assignments','INSERT')
    OR has_function_privilege('authenticated','ugerod_private.apply_timed_wod_assignments_v1(uuid,jsonb,jsonb)','EXECUTE')
 THEN RAISE EXCEPTION 'Occurrence assignment ACL mismatch'; END IF;
 PERFORM set_config('request.jwt.claim.sub','',true);
 INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-wod-future-48@example.invalid',now(),now());
 INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 CREATE TEMP TABLE t48_context(ctx jsonb,b jsonb) ON COMMIT DROP;
 FOR opt IN SELECT value FROM jsonb_array_elements(public.week_composer_mechanic_catalog_v2(u)->'options') WHERE value->>'entitled'='true' AND value#>>'{contract,found}'='true' AND value->>'key' IN ('EMOM','HIIT','ODD_EVEN')
   AND value->>'key'=coalesce(nullif(current_setting('qa.wod_occurrence_mechanic',true),''),value->>'key') LOOP
   count_ex:=least(4,greatest(1,(opt#>>'{contract,target_exercises}')::int));
   IF count_ex NOT IN (2,3) OR count_ex NOT BETWEEN (opt#>>'{contract,min_exercises}')::int AND (opt#>>'{contract,max_exercises}')::int THEN CONTINUE;END IF;
   chosen:=(SELECT jsonb_agg(jsonb_build_object('id',id) ORDER BY ord) FROM unnest((CASE WHEN count_ex=2 THEN ARRAY['EX006','EX153'] ELSE ARRAY['EX006','EX033','EX153'] END)) WITH ORDINALITY t(id,ord));
   ctx:=jsonb_build_object('mechanic_key',opt->>'key','variant_key',opt->>'variant_key','session_minutes',45,'block_minutes',12,'exercises',chosen,'equipment_names',to_jsonb(eq),'environment_code','BOX','focus','Conditioning','progression_intent','MAINTAIN','readiness','normal','pain_zones','["Aucune"]'::jsonb);
   b:=public.week_composer_wod_authority_v2(u,ctx);
   INSERT INTO t48_context VALUES(ctx,b);
 END LOOP;
 PERFORM set_config('request.jwt.claim.sub','',true);
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 FOR rec IN SELECT c.*,g.case_no FROM t48_context c CROSS JOIN generate_series(3,11) g(case_no) LOOP
   u:=base_user; PERFORM set_config('request.jwt.claim.sub',u::text,true);
   ctx:=rec.ctx;station_count:=jsonb_array_length(ctx->'exercises');b:=rec.b;r:=public.week_composer_wod_authority_v2(u,ctx);
   IF r->>'status' IS DISTINCT FROM b->>'status' OR r->'time' IS DISTINCT FROM b->'time' OR r->'parameters' IS DISTINCT FROM b->'parameters' OR r->'reasons' IS DISTINCT FROM b->'reasons' THEN RAISE EXCEPTION 'Protocol changed % % before % after %',ctx->>'mechanic_key',ctx->>'variant_key',b->'reasons',r->'reasons';END IF;
   IF r->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Fixture not feasible %',ctx->>'mechanic_key'; END IF;
   IF r#>>ARRAY['candidate','exercises',(station_count-1)::text,'prescription','execution_side_mode'] IS DISTINCT FROM 'alternating' THEN RAISE EXCEPTION 'Mode lost %',ctx->>'mechanic_key';END IF;
   n_case:=n_case+1;
   u:=('00000000-0000-4000-8000-0000000495'||lpad(n_case::text,2,'0'))::uuid;
   PERFORM set_config('request.jwt.claim.sub','',true);
   INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-wod-future-48-'||n_case||'@example.invalid',now(),now());
   INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
   PERFORM set_config('request.jwt.claim.sub',u::text,true);
   draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'wod_engine_version','C4_COMPOSER_V2','mechanic',jsonb_strip_nulls(jsonb_build_object('key',ctx->>'mechanic_key','variant_key',ctx->>'variant_key')),'duration_minutes',45,'environment_code','BOX','progression_intent','MAINTAIN','intent',jsonb_build_object('key','CONDITIONING','focus','Conditioning'),'architecture',jsonb_build_object('key','transverse-qa','blocks',jsonb_build_array(jsonb_build_object('type','WOD','minutes',12,'exercises',ctx->'exercises'))));
   preview:=public.week_composer_prescription_preview_v1(u,draft,eq);
   IF preview->>'status' IS DISTINCT FROM 'PREVIEW' OR preview#>>ARRAY['blocks','0','exercises',(station_count-1)::text,'prescription_json','execution_side_mode'] IS DISTINCT FROM 'alternating' THEN RAISE EXCEPTION 'Preview lost mode % %',ctx->>'mechanic_key',preview;END IF;
   INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(u,0,current_date,'available',45,'Conditioning','MAINTAIN','{"w11":{}}') RETURNING id INTO item;
   PERFORM public.week_save_composer_draft_v1(u,item,draft);
   compiled:=public.week_compile_composer_day_j_v1(u,item,current_date,6,ARRAY['Aucune'],eq,'BOX');
   IF compiled->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Compile failed % %',ctx->>'mechanic_key',compiled;END IF;
   sid:=(compiled->>'session_id')::uuid;
   SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id='EX153';
   SELECT coalesce(generated_workout#>ARRAY['blocks','0','exercises',(station_count-1)::text,'prescription_json'],generated_workout#>ARRAY['blocks','0','exercises',(station_count-1)::text,'prescription']) INTO generated FROM public.workout_sessions WHERE id=sid;
   IF stored->>'execution_side_mode' IS DISTINCT FROM 'alternating' OR generated->>'execution_side_mode' IS DISTINCT FROM 'alternating' THEN RAISE EXCEPTION 'Stored mode lost % % %',ctx->>'mechanic_key',stored,generated;END IF;
   SELECT id INTO se FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id='EX153';
   SELECT generated_workout#>'{blocks,0}' INTO before_block FROM public.workout_sessions WHERE id=sid;
   stage_grid:=public.wod_timed_occurrence_grid_v1(before_block->>'mechanic',before_block#>'{mechanic_json,parameters}',station_count);
   IF stage_grid IS NULL THEN RAISE EXCEPTION 'Unqualified schedule % %',before_block->>'mechanic',before_block#>'{mechanic_json,parameters}'; END IF;
   slot_seconds:=(stage_grid->>'seconds')::int;
   SELECT ord::int-1 INTO STRICT target_phase FROM jsonb_array_elements_text(stage_grid->'order') WITH ORDINALITY g(v,ord)
     WHERE g.v=(station_count-1)::text;
   checkpoint_slot:=station_count+mod(target_phase+1,station_count);
   cutover_slot:=checkpoint_slot+station_count-1;
   SELECT jsonb_agg(jsonb_build_object('id',exercise_id,'prescription',prescription_json) ORDER BY position) INTO old_rows FROM public.workout_session_exercises WHERE session_id=sid AND id<>se;
   IF rec.case_no>=2 THEN
     IF public.e_mark_session_started(sid,current_date)->>'status'<>'IN_PROGRESS' THEN RAISE EXCEPTION 'Start failed';END IF;
     IF rec.case_no>=3 THEN
       PERFORM public.mark_wod_revealed(sid);
       IF public.mark_wod_started(sid)->>'status'<>'WOD_STARTED' THEN RAISE EXCEPTION 'WOD start failed';END IF;
     END IF;
     player:=public.composer_player_progress_read_v1(sid);
     progress:=jsonb_build_object('version','composer-player-progress-v1','sessionId',sid,'exercises',(SELECT jsonb_agg(CASE WHEN position=1 THEN
       jsonb_build_object('sessionExerciseId',id,'status','adapted','userExecutionStatus','adapted','repsCompleted',7)
       ELSE jsonb_build_object('sessionExerciseId',id,'status','pending','userExecutionStatus','pending') END ORDER BY position)
       FROM public.workout_session_exercises WHERE session_id=sid),'wodRuntime',case when rec.case_no=2 then jsonb_build_object('started',false) else jsonb_build_object('version','play-013-wod-player-v3','mechanic',ctx->>'mechanic_key','started',true,'paused',rec.case_no<>5,'finished',false,'finishReason',null,'elapsedSeconds',case when rec.case_no=4 then (before_block#>>'{mechanic_json,parameters,station_seconds}')::int*3 when rec.case_no=8 then (before_block#>>'{mechanic_json,parameters,station_seconds}')::int*2 else 65 end,'parameters',before_block#>'{mechanic_json,parameters}','currentItemIndex',0,'sideConfirmations',case when rec.case_no=6 then jsonb_build_object('entries',jsonb_build_object(se::text,jsonb_build_object('left',true))) else null end,'holdTimers',case when rec.case_no=7 then jsonb_build_object('entries',jsonb_build_object(se::text||':both',jsonb_build_object('completedAt',60))) else null end,'executionEvents',jsonb_build_array(jsonb_build_object('event_type','WOD_STARTED','payload',jsonb_build_object('elapsed_seconds',0)))) end);
     progress:=jsonb_set(progress,'{wodRuntime,elapsedSeconds}',to_jsonb(
       slot_seconds * (CASE WHEN rec.case_no=8 THEN station_count+target_phase ELSE checkpoint_slot END)+1),true);
     IF rec.case_no<>4 THEN progress:=jsonb_set(progress,'{wodRuntime,occurrenceVersion}','"wod-occurrences-v1"',true); END IF;
     IF rec.case_no=3 THEN
       progress:=jsonb_set(progress,'{wodRuntime,executionEvents}','[{"event_type":"WOD_PLAYER_START","payload":{"elapsed_seconds":0}}]',true);
     END IF;
     IF public.composer_player_progress_save_v1(sid,player->>'contract_key',(player->>'revision')::int,progress)->>'status'<>'SAVED' THEN RAISE EXCEPTION 'Save failed';END IF;

   END IF;
   SELECT planning_context_json->'composer_player_progress_v1' INTO oldprogress FROM public.workout_sessions WHERE id=sid;
   SELECT jsonb_agg(to_jsonb(w) ORDER BY w.id) INTO before_rows FROM public.workout_session_exercises w WHERE session_id=sid;
   prev:=public.c4_wod_swap_candidate_v3(u,se,'equivalent',ARRAY[]::text[],NULL);
   IF rec.case_no IN (4,5,6,7,8) THEN
     IF prev->>'reason' IS DISTINCT FROM 'WOD_SWAP_REALIZED_BLOCK_PROTECTED' THEN RAISE EXCEPTION 'Engaged WOD not protected in case %: %',rec.case_no,prev->>'reason';END IF;
     swapped:=public.c4_swap_session_exercise_v3(u,se,'equivalent',ARRAY[]::text[],false);
     SELECT jsonb_agg(to_jsonb(w) ORDER BY w.id) INTO after_rows FROM public.workout_session_exercises w WHERE session_id=sid;
     IF swapped->>'status'<>'NO_SAFE_SWAP' OR before_rows IS DISTINCT FROM after_rows OR (SELECT generated_workout#>'{blocks,0}' FROM public.workout_sessions WHERE id=sid) IS DISTINCT FROM before_block OR (SELECT planning_context_json->'composer_player_progress_v1' FROM public.workout_sessions WHERE id=sid) IS DISTINCT FROM oldprogress OR EXISTS(SELECT 1 FROM public.workout_session_swap_history WHERE session_exercise_id=se) THEN RAISE EXCEPTION 'Refusal mutated';END IF;
     report:=report||jsonb_build_array(jsonb_build_object('mechanic',ctx->>'mechanic_key','case',rec.case_no,'status','PROTECTED'));
     CONTINUE;
   END IF;
   IF prev->>'status'<>'AVAILABLE' THEN RAISE EXCEPTION 'EMOM candidate denied % %',prev->>'reason',before_block#>'{mechanic_json,parameters}';END IF;
   target_id:=prev->>'new_exercise_id';
   IF rec.case_no IN (3,9,10,11) AND prev->>'future_station_swap' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Missing targeted route';END IF;
   IF rec.case_no IN (3,9,10,11) AND public.get_workout_swap_availability_for_exercise_v1(se)#>>'{item,directions,equivalent,available}' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Future availability missing';END IF;
   swapped:=public.c4_swap_session_exercise_v3(u,se,'equivalent',(SELECT array_agg(id) FROM public.exercises WHERE id<>target_id),false);
   IF swapped->>'status'<>'APPLIED' THEN RAISE EXCEPTION 'Apply failed %',swapped->>'status';END IF;
   IF rec.case_no IN (3,9,10,11) THEN
     SELECT jsonb_agg(to_jsonb(w) ORDER BY w.id) INTO after_rows FROM public.workout_session_exercises w WHERE session_id=sid;
     IF (SELECT jsonb_agg(z ORDER BY z->>'id') FROM jsonb_array_elements(before_rows) z WHERE z->>'id'<>se::text) IS DISTINCT FROM (SELECT jsonb_agg(z ORDER BY z->>'id') FROM jsonb_array_elements(after_rows) z WHERE z->>'id'<>se::text) THEN RAISE EXCEPTION 'Unchanged station mutated';END IF;
     IF (SELECT (generated_workout#>'{blocks,0}')-'exercises' FROM public.workout_sessions WHERE id=sid) IS DISTINCT FROM before_block-'exercises' THEN RAISE EXCEPTION 'Live protocol changed';END IF;
     IF public.composer_player_progress_read_v1(sid)#>'{progress,wodRuntime}' IS DISTINCT FROM progress->'wodRuntime' THEN RAISE EXCEPTION 'Live runtime lost';END IF;
     IF public.composer_player_progress_read_v1(sid)#>'{progress,exercises}' IS DISTINCT FROM progress->'exercises' THEN RAISE EXCEPTION 'Observed prefix changed'; END IF;
     IF swapped->>'full_wod_resimulated' IS DISTINCT FROM 'false' OR public.get_workout_swap_availability_for_exercise_v1(se)#>>'{item,can_undo}' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Targeted route or undo availability incorrect';END IF;
     IF (SELECT generated_workout#>ARRAY['blocks','0','exercises',(station_count-1)::text,'prescription_json'] FROM public.workout_sessions WHERE id=sid) IS DISTINCT FROM (SELECT prescription_json FROM public.workout_session_exercises WHERE id=se) THEN RAISE EXCEPTION 'Transport drift';END IF;
     IF (SELECT mechanic_json FROM public.workout_sessions WHERE id=sid) IS DISTINCT FROM before_block->'mechanic_json' THEN RAISE EXCEPTION 'Session protocol drift';END IF;
   END IF;
   IF rec.case_no IN (3,9,10,11) AND (public.composer_player_progress_read_v1(sid)->>'revision')::int<>2 THEN RAISE EXCEPTION 'Rebase not saved';END IF;
   SELECT archive_id INTO archive FROM ugerod_private.wod_occurrence_assignments
     WHERE station_id=se AND exercise_id='EX153' AND first_slot=0 AND until_slot=cutover_slot;
   IF archive IS NULL OR (SELECT count(*) FROM public.workout_session_exercises WHERE session_id=sid)<>station_count THEN
     RAISE EXCEPTION 'Prior assignment missing or changed the active block';
   END IF;
   IF rec.case_no=11 THEN
     player:=public.composer_player_progress_read_v1(sid);
     progress:=jsonb_set(player->'progress','{wodRuntime,elapsedSeconds}',to_jsonb((cutover_slot+1)*slot_seconds+1),true);
     IF public.composer_player_progress_save_v1(sid,player->>'contract_key',(player->>'revision')::int,progress)->>'status'<>'SAVED'
     THEN RAISE EXCEPTION 'Later checkpoint could not be saved'; END IF;
     swapped:=public.c4_swap_session_exercise_v3(u,se,'equivalent',ARRAY[]::text[],true);
     IF swapped->>'status'<>'APPLIED' OR swapped->>'new_exercise_id'<>'EX153' THEN RAISE EXCEPTION 'Later Undo failed %',swapped->>'status'; END IF;
     SELECT archive_id INTO substitute_archive FROM ugerod_private.wod_occurrence_assignments
     WHERE station_id=se AND exercise_id=target_id AND first_slot=cutover_slot AND until_slot=cutover_slot+station_count;
     IF substitute_archive IS NULL OR (SELECT count(*) FROM ugerod_private.wod_occurrence_assignments WHERE station_id=se)<>2
     THEN RAISE EXCEPTION 'Later Undo did not preserve both assignments'; END IF;
     finish_clock:=(cutover_slot+station_count+1)*slot_seconds;
     SELECT jsonb_agg(jsonb_build_object('session_exercise_id',id,'exercise_id',exercise_id,
       'user_execution_status',case when id=se then 'adapted' else 'not_completed' end,
       'reps_completed',case when id=se then 5 end))
     INTO payload FROM public.workout_session_exercises WHERE session_id=sid;
     completed:=public.complete_workout_session_v2(sid,6,3,NULL,payload,
       jsonb_build_object('mechanic_key',ctx->>'mechanic_key','elapsed_seconds',finish_clock,'finish_reason','manual_stop'));
     IF completed->>'status' IS DISTINCT FROM 'COMPLETED'
        OR (SELECT count(*) FROM public.exercise_logs WHERE session_id=sid
            AND ((session_exercise_id=archive AND exercise_id='EX153')
                OR (session_exercise_id=substitute_archive AND exercise_id=target_id))
            AND reps_completed IS NULL AND observation_quality IS NULL)<>2
        OR NOT EXISTS(SELECT 1 FROM public.exercise_logs WHERE session_exercise_id=se
            AND exercise_id='EX153' AND reps_completed=5
            AND actual_json#>>'{wod_occurrence_scope,first_slot}'=(cutover_slot+station_count)::text)
     THEN RAISE EXCEPTION 'Later Undo closure reassigned or lost an occurrence'; END IF;
     report:=report||jsonb_build_array(jsonb_build_object('mechanic',ctx->>'mechanic_key','case',rec.case_no,'status','LATE_UNDO'));
     CONTINUE;
   END IF;
   IF rec.case_no IN (9,10) THEN
     finish_clock:=(CASE WHEN rec.case_no=9 THEN checkpoint_slot+1 ELSE cutover_slot+1 END)*slot_seconds;
     SELECT id INTO first_station FROM public.workout_session_exercises WHERE session_id=sid AND position=1;
     SELECT jsonb_agg(jsonb_build_object('session_exercise_id',id,'exercise_id',exercise_id,
       'user_execution_status',case when id=se OR id=first_station then 'adapted' else 'not_completed' end,
       'reps_completed',case when id=first_station then 7 when rec.case_no=10 AND id=se then 4 end))
     INTO payload FROM public.workout_session_exercises WHERE session_id=sid;
     IF rec.case_no=10 THEN
       SELECT jsonb_agg(CASE WHEN value->>'session_exercise_id'=se::text THEN jsonb_set(value,'{exercise_id}','"EX153"') ELSE value END)
       INTO stale_payload FROM jsonb_array_elements(payload);
       BEGIN
         PERFORM public.complete_workout_session_v2(sid,6,3,NULL,stale_payload,
           jsonb_build_object('mechanic_key',ctx->>'mechanic_key','elapsed_seconds',finish_clock,'finish_reason','manual_stop'));
         RAISE EXCEPTION 'Stale exercise identity was accepted';
       EXCEPTION WHEN raise_exception THEN
         IF SQLERRM<>'WOD_OCCURRENCE_EXERCISE_CHANGED' THEN RAISE; END IF;
       END;
       IF EXISTS(SELECT 1 FROM public.exercise_logs WHERE session_id=sid)
          OR EXISTS(SELECT 1 FROM public.workout_session_exercises WHERE id=archive) THEN
         RAISE EXCEPTION 'Refused stale closure mutated history';
       END IF;
     END IF;
     IF rec.case_no=9 THEN
       SELECT jsonb_agg(CASE WHEN value->>'session_exercise_id'=se::text
         THEN value||'{"performance_actual_json":{"session_total_reps":4}}'::jsonb ELSE value END)
       INTO stale_payload FROM jsonb_array_elements(payload);
       BEGIN
         PERFORM public.complete_workout_session_v2(sid,6,3,NULL,stale_payload,
           jsonb_build_object('mechanic_key',ctx->>'mechanic_key','elapsed_seconds',finish_clock,'finish_reason','manual_stop'));
         RAISE EXCEPTION 'Nested metric before the first window was accepted';
       EXCEPTION WHEN raise_exception THEN
         IF SQLERRM<>'WOD_OCCURRENCE_METRIC_BEFORE_FIRST_WINDOW' THEN RAISE; END IF;
       END;
     END IF;
     BEGIN
       PERFORM public.complete_workout_session_v1(sid,6,3,NULL,payload,NULL);
       RAISE EXCEPTION 'Legacy direct closure bypassed occurrence protection';
     EXCEPTION WHEN raise_exception THEN
       IF SQLERRM<>'WOD_OCCURRENCE_COMPLETION_REQUIRES_V2' THEN RAISE; END IF;
     END;
     completed:=public.complete_workout_session_v2(sid,6,3,NULL,payload,
       jsonb_build_object('mechanic_key',ctx->>'mechanic_key','elapsed_seconds',finish_clock,'finish_reason','manual_stop'));
     IF completed->>'status' IS DISTINCT FROM 'COMPLETED' THEN RAISE EXCEPTION 'Occurrence completion failed %',completed; END IF;
     IF NOT EXISTS(SELECT 1 FROM public.exercise_logs WHERE session_exercise_id=archive AND exercise_id='EX153'
       AND reps_completed IS NULL AND weight_kg IS NULL AND duration_seconds IS NULL AND distance_meters IS NULL
       AND observation_quality IS NULL AND NOT capability_eligible
       AND actual_json#>>'{wod_occurrence_scope,observation}'='timed_window_only'
       AND jsonb_array_length(coalesce(public.build_capability_observation_inputs(id)->'updates','[]'))=0)
        OR NOT EXISTS(SELECT 1 FROM public.exercise_logs WHERE session_exercise_id=first_station AND exercise_id='EX006' AND reps_completed=7)
        OR NOT EXISTS(SELECT 1 FROM public.exercise_logs WHERE session_exercise_id=se AND exercise_id=target_id
          AND reps_completed IS NOT DISTINCT FROM (CASE WHEN rec.case_no=10 THEN 4 END)
          AND user_execution_status=CASE WHEN rec.case_no=10 THEN 'adapted' ELSE 'not_completed' END)
     THEN RAISE EXCEPTION 'Occurrence history attribution drift on case %: %',rec.case_no,
       (SELECT jsonb_agg(jsonb_build_object('exercise',exercise_id,'reps',reps_completed,'actual',actual_json,'status',user_execution_status)) FROM public.exercise_logs WHERE session_id=sid); END IF;
     SELECT to_jsonb(l) INTO STRICT saved_log FROM public.exercise_logs l WHERE session_exercise_id=se;
     SELECT jsonb_agg(CASE WHEN value->>'session_exercise_id'=se::text
       THEN value||'{"exercise_id":"EX153","performance_actual_json":{"session_total_reps":99,"wod_occurrence_scope":{}}}'::jsonb
       ELSE value END)
     INTO stale_payload FROM jsonb_array_elements(payload);
     completed:=public.complete_workout_session_v2(sid,6,3,NULL,stale_payload,
       jsonb_build_object('mechanic_key',ctx->>'mechanic_key','elapsed_seconds',finish_clock,'finish_reason','manual_stop'));
     IF completed->>'status' IS DISTINCT FROM 'ALREADY_COMPLETED'
       OR (SELECT count(*) FROM public.exercise_logs WHERE session_id=sid)<>station_count+1
       OR (SELECT to_jsonb(l) FROM public.exercise_logs l WHERE session_exercise_id=se) IS DISTINCT FROM saved_log
     THEN RAISE EXCEPTION 'Occurrence completion replay drift %',completed; END IF;
     report:=report||jsonb_build_array(jsonb_build_object('mechanic',ctx->>'mechanic_key','case',rec.case_no,'status','CLOSED'));
     CONTINUE;
   END IF;
   swapped:=public.c4_swap_session_exercise_v3(u,se,'equivalent',ARRAY[]::text[],true);
   IF swapped->>'status'<>'APPLIED' OR swapped->>'new_exercise_id'<>'EX153' THEN RAISE EXCEPTION 'Undo failed %',swapped->>'status';END IF;
   IF rec.case_no IN (3,9,10,11) AND public.composer_player_progress_read_v1(sid)#>'{progress,wodRuntime}' IS DISTINCT FROM progress->'wodRuntime' THEN RAISE EXCEPTION 'Undo runtime lost';END IF;
   IF rec.case_no IN (3,9,10,11) AND (public.composer_player_progress_read_v1(sid)->>'revision')::int<>3 THEN RAISE EXCEPTION 'Undo rebase not saved';END IF;
   IF (SELECT count(*) FROM ugerod_private.wod_occurrence_assignments WHERE station_id=se)<>1 THEN RAISE EXCEPTION 'Undo duplicated prior occurrence assignment'; END IF;
   report:=report||jsonb_build_array(jsonb_build_object('mechanic',ctx->>'mechanic_key','case',rec.case_no,'status','PASS','substitute',target_id));
 END LOOP;
 IF n_case<>(CASE WHEN nullif(current_setting('qa.wod_occurrence_mechanic',true),'') IS NULL THEN 27 ELSE 9 END) THEN RAISE EXCEPTION 'No EMOM fixtures'; END IF;
 PERFORM set_config('qa.report',report::text,true);
END $qa$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;
