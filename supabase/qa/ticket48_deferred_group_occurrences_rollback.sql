-- A paused group retains its effective assignment until the next confirmed boundary.
BEGIN;
DO $qa$
DECLARE
  enabled boolean; timed boolean; interval_seconds int;
  mechanic text; mode text:=coalesce(current_setting('qa.deferred_case',true),'resume');
  u uuid; opt jsonb; eq text[]; chosen jsonb; draft jsonb; item uuid; compiled jsonb; sid uuid;
  before_block jsonb; params jsonb; live_block jsonb; rt jsonb; progress jsonb; player jsonb;
  target record; candidate jsonb; change jsonb; archived jsonb; scopes jsonb; report jsonb:='[]';
  first_group jsonb; second_group jsonb; events jsonb; counter text; confirmation text;
  n int; payload jsonb; outcome jsonb; actuals jsonb; status jsonb; stale_payload jsonb;
  elapsed int; directions text; second_id text; old_instance uuid; confirmation_count int;
BEGIN
  SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
  FOREACH mechanic IN ARRAY ARRAY['AMRAP','FOR_TIME','CIRCUIT','LADDER','COUPLET','PYRAMID','EVERY_X_MINUTES','PROGRESSIVE_INTERVAL'] LOOP
    IF mechanic<>coalesce(nullif(current_setting('qa.deferred_mechanic',true),''),mechanic) THEN CONTINUE; END IF;
    timed:=mechanic IN ('EVERY_X_MINUTES','PROGRESSIVE_INTERVAL');
    enabled:=CASE WHEN timed THEN to_regprocedure('public.wod_group_clock_v1(text,jsonb)') IS NOT NULL
      ELSE to_regprocedure('public.wod_manual_schedule_limit_v1(integer[])') IS NOT NULL END;
    IF mode='feedback' AND mechanic<>'PROGRESSIVE_INTERVAL' THEN CONTINUE; END IF;
    u:=gen_random_uuid();
    PERFORM set_config('request.jwt.claim.sub','',true);
    INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at)
      VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-deferred-'||u||'@example.invalid',now(),now());
    INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM')
      ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
    PERFORM set_config('request.jwt.claim.sub',u::text,true);
    SELECT value INTO STRICT opt FROM jsonb_array_elements(public.week_composer_mechanic_catalog_v2(u)->'options')
      WHERE value->>'key'=mechanic AND value->>'variant_key' IS NULL;
    n:=least(4,(opt#>>'{contract,target_exercises}')::int);
    SELECT jsonb_agg(jsonb_build_object('id',id) ORDER BY ord) INTO chosen
      FROM unnest((ARRAY['EX153','EX006','EX033','EX104'])[1:n]) WITH ORDINALITY e(id,ord);
    draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'wod_engine_version','C4_COMPOSER_V2',
      'mechanic',jsonb_build_object('key',mechanic),'duration_minutes',45,'environment_code','BOX','progression_intent','MAINTAIN',
      'intent',jsonb_build_object('key','CONDITIONING','focus','Conditioning'),
      'architecture',jsonb_build_object('key','qa-deferred','blocks',jsonb_build_array(
        jsonb_build_object('type','WOD','minutes',12,'exercises',chosen))));
    INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,
      planned_focus,planned_progression_intent,planning_context_json)
      VALUES(u,0,current_date,'available',45,'Conditioning','MAINTAIN','{"w11":{}}') RETURNING id INTO item;
    PERFORM public.week_save_composer_draft_v1(u,item,draft);
    compiled:=public.week_compile_composer_day_j_v1(u,item,current_date,6,ARRAY['Aucune'],eq,'BOX');
    IF compiled->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Compile failed for %',mechanic; END IF;
    sid:=(compiled->>'session_id')::uuid;
    SELECT generated_workout#>'{blocks,0}' INTO STRICT before_block FROM public.workout_sessions WHERE id=sid;
    SELECT id,position,exercise_id INTO STRICT target FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id='EX153';
    params:=before_block#>'{mechanic_json,parameters}';
    interval_seconds:=coalesce((params->>'interval_seconds')::int,60);
    confirmation:=CASE WHEN mechanic IN ('AMRAP','FOR_TIME','CIRCUIT') THEN 'ROUND_COMPLETED' ELSE 'STEP_COMPLETED' END;
    counter:=CASE WHEN confirmation='ROUND_COMPLETED' THEN 'rounds_completed'
      WHEN mechanic='PYRAMID' THEN 'steps_completed' ELSE 'last_completed_stage' END;
    PERFORM public.e_mark_session_started(sid,current_date);
    PERFORM public.mark_wod_revealed(sid);
    IF public.mark_wod_started(sid)->>'status' IS DISTINCT FROM 'WOD_STARTED' THEN RAISE EXCEPTION 'WOD start failed'; END IF;
    events:='[{"event_type":"WOD_STARTED","idempotency_key":"start"}]';
    rt:=jsonb_build_object('version','play-013-wod-player-v3','occurrenceVersion','wod-occurrences-v1',
      'mechanic',mechanic,'started',true,'paused',true,'finished',false,'elapsedSeconds',20,
      'parameters',params,'completedRounds',0,'manualStep',1,'currentItemIndex',0,'restRemaining',0,'executionEvents',events);
    player:=public.composer_player_progress_read_v1(sid);
    progress:=jsonb_build_object('version','composer-player-progress-v1','sessionId',sid,'wodRuntime',rt,
      'exercises',(SELECT jsonb_agg(jsonb_build_object('sessionExerciseId',id,'status','pending','userExecutionStatus','pending'))
        FROM public.workout_session_exercises WHERE session_id=sid));
    IF public.composer_player_progress_save_v1(sid,player->>'contract_key',(player->>'revision')::int,progress)->>'status' IS DISTINCT FROM 'SAVED'
    THEN RAISE EXCEPTION 'Checkpoint failed for %',mechanic; END IF;
    IF public.composer_wod_future_station_v1(before_block,progress,target.id::text) IS DISTINCT FROM enabled
    THEN RAISE EXCEPTION 'Unexpected future decision for %, params %',mechanic,params; END IF;
    FOREACH directions IN ARRAY ARRAY['equivalent','easier','harder'] LOOP
      candidate:=public.c4_wod_swap_candidate_v3(u,target.id,directions,ARRAY[]::text[],NULL);
      EXIT WHEN candidate->>'status'='AVAILABLE';
    END LOOP;
    IF NOT enabled THEN
      IF candidate->>'reason' IS DISTINCT FROM 'WOD_SWAP_REALIZED_BLOCK_PROTECTED' THEN RAISE EXCEPTION 'Expected baseline refusal for %',mechanic; END IF;
      report:=report||jsonb_build_array(jsonb_build_object('mechanic',mechanic,'status','BASELINE_PROTECTED'));
      CONTINUE;
    END IF;
    IF candidate->>'status' IS DISTINCT FROM 'AVAILABLE' THEN RAISE EXCEPTION 'No safe candidate for %: %',mechanic,candidate; END IF;
    SELECT jsonb_agg(jsonb_build_object('session_exercise_id',id,'exercise_id',exercise_id) ORDER BY position)
      INTO first_group FROM public.workout_session_exercises WHERE session_id=sid;
    change:=public.c4_swap_session_exercise_v3(u,target.id,directions,ARRAY[]::text[],false);
    SELECT prescription_json->'wod_occurrence_assignments' INTO scopes FROM public.workout_session_exercises WHERE id=target.id;
    archived:=scopes->0;
    old_instance:=(archived->>'archive_id')::uuid;
    second_id:=change->>'new_exercise_id';
    SELECT generated_workout#>'{blocks,0}' INTO STRICT live_block FROM public.workout_sessions WHERE id=sid;
    IF change->>'status' IS DISTINCT FROM 'APPLIED' OR jsonb_array_length(scopes) IS DISTINCT FROM 1
      OR (archived->>'until_slot')::int IS DISTINCT FROM 1 OR archived->>'exercise_id' IS DISTINCT FROM target.exercise_id
      OR archived->>'exercise_name' IS NULL OR live_block-'exercises' IS DISTINCT FROM before_block-'exercises'
      OR public.composer_player_progress_read_v1(sid)#>'{progress,wodRuntime}' IS DISTINCT FROM rt
    THEN RAISE EXCEPTION 'Deferred swap changed the active group or its structure for %',mechanic; END IF;
    IF mode='stop' THEN
      IF public.c4_swap_session_exercise_v3(u,target.id,directions,ARRAY[]::text[],true)->>'status' IS DISTINCT FROM 'APPLIED'
      THEN RAISE EXCEPTION 'Undo before the next group failed for %',mechanic; END IF;
      SELECT exercise_id INTO second_id FROM public.workout_session_exercises WHERE id=target.id;
      IF second_id IS DISTINCT FROM target.exercise_id
        OR (SELECT prescription_json->'wod_occurrence_assignments' FROM public.workout_session_exercises WHERE id=target.id)
          IS DISTINCT FROM scopes
      THEN RAISE EXCEPTION 'Undo modified the retained group for %',mechanic; END IF;
    END IF;
    SELECT jsonb_agg(jsonb_build_object('session_exercise_id',id,'exercise_id',exercise_id) ORDER BY position)
      INTO second_group FROM public.workout_session_exercises WHERE session_id=sid;
    confirmation_count:=CASE WHEN mode='resume' AND NOT timed THEN 2 ELSE 0 END;
    elapsed:=CASE WHEN mode='resume' AND timed THEN interval_seconds+1 WHEN mode='resume' THEN 55 ELSE 20 END;
    IF mode='resume' AND NOT timed THEN
      events:=events||jsonb_build_array(
        jsonb_build_object('event_type',confirmation,'idempotency_key','group:0','payload',jsonb_build_object('occurrence',
          jsonb_build_object('version','wod-occurrences-v1','ordinal',0,'stations',first_group))),
        jsonb_build_object('event_type',confirmation,'idempotency_key','group:1','payload',jsonb_build_object('occurrence',
          jsonb_build_object('version','wod-occurrences-v1','ordinal',1,'stations',second_group))));
      actuals:=jsonb_build_array(jsonb_build_object('session_exercise_id',old_instance,'exercise_id',target.exercise_id,
        'session_total_reps',8,'capability_reps',8));
    ELSIF mode='feedback' THEN
      actuals:=jsonb_build_array(jsonb_build_object('session_exercise_id',old_instance,'exercise_id',target.exercise_id,
        'session_total_reps',3,'wod_partial_progressive_stage',1));
    ELSE
      actuals:='[]'::jsonb;
    END IF;
    outcome:=jsonb_build_object('mechanic_key',mechanic,'elapsed_seconds',elapsed,'finish_reason','manual_stop',
      counter,confirmation_count,'execution_events',events,'exercise_actuals',actuals,'manual_occurrence_scopes',
      jsonb_build_array(jsonb_build_object('session_exercise_id',target.id,'archive_ids',jsonb_build_array(old_instance))));
    IF mode='feedback' THEN outcome:=outcome||jsonb_build_object('finish_reason','observed_failure','failed_stage',1,
      'partial_reps_by_exercise',jsonb_build_object(target.exercise_id,3)); END IF;
    SELECT jsonb_agg(jsonb_build_object('session_exercise_id',id,'exercise_id',exercise_id,
      'user_execution_status',CASE WHEN mode='resume' THEN 'completed' ELSE 'not_completed' END,
      'reps_completed',CASE WHEN mode='resume' AND NOT timed AND id=target.id THEN 5 END)) INTO payload
    FROM public.workout_session_exercises WHERE session_id=sid;
    IF mode<>'resume' THEN
      SELECT jsonb_agg(CASE WHEN value->>'session_exercise_id'=target.id::text
        THEN value||'{"reps_completed":9}'::jsonb ELSE value END)
      INTO stale_payload FROM jsonb_array_elements(payload);
      BEGIN
        PERFORM public.complete_workout_session_v2(sid,6,3,NULL,stale_payload,outcome);
        RAISE EXCEPTION 'An exercise result went through before activation';
      EXCEPTION WHEN raise_exception THEN
        IF SQLERRM<>'WOD_OCCURRENCE_METRIC_BEFORE_FIRST_WINDOW' THEN RAISE; END IF;
      END;
      IF EXISTS(SELECT 1 FROM public.exercise_logs WHERE session_id=sid) THEN RAISE EXCEPTION 'Refused closure wrote history'; END IF;
    END IF;
    status:=public.complete_workout_session_v2(sid,6,3,NULL,payload,outcome);
    IF status->>'status' IS DISTINCT FROM 'COMPLETED'
      OR NOT EXISTS(SELECT 1 FROM public.exercise_logs WHERE session_id=sid AND session_exercise_id=old_instance
        AND exercise_id=target.exercise_id AND reps_completed IS NOT DISTINCT FROM
          (CASE WHEN mode='resume' AND NOT timed THEN 8 WHEN mode='feedback' THEN 3 END)
        AND ((mode='resume' AND NOT timed) OR mode='feedback' OR (observation_quality IS NULL AND NOT capability_eligible)))
      OR NOT EXISTS(SELECT 1 FROM public.exercise_logs WHERE session_id=sid AND session_exercise_id=target.id
        AND exercise_id=second_id AND reps_completed IS NOT DISTINCT FROM (CASE WHEN mode='resume' AND NOT timed THEN 5 END)
        AND (NOT timed OR NOT capability_eligible))
    THEN RAISE EXCEPTION 'Deferred closure reassigned or invented actuals for %',mechanic; END IF;
    report:=report||jsonb_build_array(jsonb_build_object('mechanic',mechanic,'status','PASS','case',mode));
  END LOOP;
  IF jsonb_array_length(report)=0 THEN RAISE EXCEPTION 'No deferred cases'; END IF;
  PERFORM set_config('qa.deferred_report',report::text,true);
END $qa$;
SELECT current_setting('qa.deferred_report')::jsonb AS report;
ROLLBACK;
