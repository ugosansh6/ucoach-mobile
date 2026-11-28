-- #48 P3.7/P3.8: partial WOD checkpoint -> real completion -> history -> coach.
BEGIN;
DO $qa$
DECLARE
 u uuid:='00000000-0000-4000-8000-000000000048'; sid uuid; eid uuid; lid bigint; key text; progress jsonb; actual jsonb; r jsonb; cap jsonb;
BEGIN
 INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-ticket48-partial-wod@example.invalid',now(),now());
 INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO NOTHING;
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 INSERT INTO public.workout_sessions(user_id,status,started_at,started_local_date,wod_revealed_at,wod_started_at,generated_workout,mechanic_json,planning_context_json)
 VALUES(u,'in_progress',now(),current_date,now(),now(),'{"blocks":[{"block_key":"wod"}]}','{"mechanic":"AMRAP"}','{"session_source":"W11_COMPOSER_DAY_J"}') RETURNING id INTO sid;
 INSERT INTO public.workout_session_exercises(session_id,exercise_id,exercise_name,block_key,prescription_json)
 VALUES(sid,'EX043','QA Pistol','wod','{"execution_target_reps":6,"reps_semantics":"per_side"}') RETURNING id INTO eid;
 key:=public.composer_player_contract_key_v1((select generated_workout from public.workout_sessions where id=sid),'{"mechanic":"AMRAP"}');
 progress:=jsonb_build_object('version','composer-player-progress-v1','sessionId',sid,'wodRuntime',
   jsonb_build_object('started',true,'elapsedSeconds',45,'mechanic','AMRAP','completedRounds',0,'sideConfirmations',jsonb_build_object('context','AMRAP:0','entries',jsonb_build_object(eid::text,jsonb_build_object('left',true)))),
   'exercises',jsonb_build_array(jsonb_build_object('sessionExerciseId',eid,'status','pending','userExecutionStatus','pending')));
 r:=public.composer_player_progress_save_v1(sid,key,0,progress);
 IF r->>'status' IS DISTINCT FROM 'SAVED' OR public.composer_player_progress_read_v1(sid)->'progress' IS DISTINCT FROM progress THEN RAISE EXCEPTION 'Checkpoint not restored %',r; END IF;
 actual:='{"performance_source":"ugerod_protocol_player","performance_actual_version":"m7.2-v1","session_total_reps":6,"wod_partial_side_only":true,"wod_partial_sides":{"context":"AMRAP:0","unit":"reps","quantity_per_side":6,"sides":["left"],"source":"explicit_side_confirmation"},"execution_status_origin":"PROTOCOL_RESULT","execution_detail":"PARTIAL"}'::jsonb;
 r:=public.complete_workout_session_v2(sid,6,3,'QA synthetic rollback',jsonb_build_array(jsonb_build_object('session_exercise_id',eid,'exercise_id','EX043','status','completed','user_execution_status','adapted','reps_completed',6,'performance_actual_json',actual)),jsonb_build_object('mechanic_key','AMRAP','finish_reason','manual_stop','elapsed_seconds',45,'planned_duration_seconds',480,'rounds_completed',0,'protocol_completed',false,'completion_ratio',0.09375));
 IF (select status from public.workout_sessions where id=sid) IS DISTINCT FROM 'completed' THEN RAISE EXCEPTION 'Completion failed %',r;END IF;
 SELECT id INTO lid FROM public.exercise_logs WHERE session_id=sid AND session_exercise_id=eid AND reps_completed=6 AND user_execution_status='adapted' AND actual_json @> jsonb_build_object('wod_partial_side_only',true,'wod_partial_sides',actual->'wod_partial_sides');
 IF lid IS NULL THEN RAISE EXCEPTION 'Partial history not saved %',(select jsonb_agg(to_jsonb(el)) from public.exercise_logs el where session_id=sid);END IF;
 cap:=public.build_capability_observation_inputs(lid);
 IF cap->>'excluded' IS DISTINCT FROM 'true' OR cap->'updates' IS DISTINCT FROM '[]'::jsonb THEN RAISE EXCEPTION 'Partial side learned as a complete unit %',cap;END IF;
 IF public.composer_player_progress_read_v1(sid)->>'closed' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Closed session checkpoint writable';END IF;
 IF (select prescription_json from public.workout_session_exercises where id=eid) IS DISTINCT FROM '{"execution_target_reps":6,"reps_semantics":"per_side"}'::jsonb THEN RAISE EXCEPTION 'Dose changed';END IF;
END $qa$;
SELECT 'PASS real WOD completion: one side, physical history, no capability update, closed checkpoint, immutable prescription' AS result;
ROLLBACK;