BEGIN;
DO $verify$ BEGIN IF md5(pg_get_functiondef('public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure))<>'61cef200acf77883bb7e2c9f07ca2e40' OR md5(pg_get_functiondef('public.c4_swap_session_exercise_v3_pre_provenance_roundtrip(uuid,uuid,text,text[],boolean)'::regprocedure))<>'ecf73f81a20a82dc95b6b10b4fc4f065' THEN RAISE EXCEPTION 'Unexpected live WOD guard';END IF;END $verify$;
-- #48: one untouched future station in a paused, single-pass Composer WOD.
CREATE FUNCTION public.composer_wod_future_station_v1(p_block jsonb,p_progress jsonb,p_instance text)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path TO 'public' AS $fn$
DECLARE rt jsonb:=p_progress->'wodRuntime'; idx int; pos int; n int; events jsonb;
BEGIN
 IF p_block->>'block_key' IS DISTINCT FROM 'wod' OR coalesce(p_block->>'mechanic','') NOT IN ('CHIPPER','REP_TARGET')
 OR jsonb_typeof(p_block->'exercises') IS DISTINCT FROM 'array'
 OR rt->>'version' IS DISTINCT FROM 'play-013-wod-player-v3'
 OR rt->>'mechanic' IS DISTINCT FROM p_block->>'mechanic'
 OR rt->>'started' IS DISTINCT FROM 'true' OR rt->>'paused' IS DISTINCT FROM 'true'
 OR rt->>'finished' IS DISTINCT FROM 'false' OR rt->>'finishReason' IS NOT NULL
 OR rt->'parameters' IS DISTINCT FROM p_block#>'{mechanic_json,parameters}'
 OR jsonb_typeof(rt->'currentItemIndex') IS DISTINCT FROM 'number'
 OR (rt->>'currentItemIndex')::numeric<0 OR trunc((rt->>'currentItemIndex')::numeric)<>(rt->>'currentItemIndex')::numeric
 OR (rt->>'currentItemIndex')::numeric>=jsonb_array_length(p_block->'exercises')
 OR jsonb_typeof(rt->'elapsedSeconds') IS DISTINCT FROM 'number' OR (rt->>'elapsedSeconds')::numeric<0
 OR coalesce(p_progress#>>'{timedRuntimes,wod,started}','false')='true'
 OR p_progress#>'{environmentPartialProgress,sessionExerciseIds}' ? p_instance THEN RETURN false;END IF;
 idx:=(rt->>'currentItemIndex')::int;
 SELECT min(ord)::int-1,count(*) INTO pos,n FROM jsonb_array_elements(p_block->'exercises') WITH ORDINALITY t(e,ord) WHERE e->>'session_exercise_id'=p_instance;
 IF n<>1 OR pos<=idx THEN RETURN false;END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(p_progress->'exercises','[]')) x WHERE x->>'sessionExerciseId'=p_instance
 AND (coalesce(x->>'status','pending')<>'pending' OR coalesce(x->>'userExecutionStatus','pending')<>'pending'
 OR x->>'repsCompleted' IS NOT NULL OR x->>'durationSeconds' IS NOT NULL OR x->>'distanceMeters' IS NOT NULL
 OR x->>'performanceActualJson' IS NOT NULL OR x->>'rpe' IS NOT NULL)) THEN RETURN false;END IF;
 events:=rt->'executionEvents';
 IF jsonb_typeof(events) IS DISTINCT FROM 'array' OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(events) e WHERE e->>'event_type'='WOD_STARTED')
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(events) e WHERE e->>'event_type'='WOD_FINISHED')
 OR (SELECT coalesce(jsonb_agg(e#>'{payload,item_index}' ORDER BY ord),'[]') FROM jsonb_array_elements(events) WITH ORDINALITY t(e,ord) WHERE e->>'event_type'='ITEM_COMPLETED')
 IS DISTINCT FROM (SELECT coalesce(jsonb_agg(to_jsonb(g) ORDER BY g),'[]') FROM generate_series(0,idx-1) g) THEN RETURN false;END IF;
 IF coalesce(rt#>'{sideConfirmations,entries}','{}') ? p_instance THEN RETURN false;END IF;
 RETURN true;
END $fn$;
DO $guard$
DECLARE def text; patched text; anchor text; n text;
BEGIN
 FOR n IN SELECT unnest(ARRAY['c4_finalize_chipper_candidate_m41','c4_finalize_rep_target_candidate_m41']) LOOP
  def:=pg_get_functiondef(('public.'||n||'(jsonb,jsonb,integer,integer,text,text)')::regprocedure);
  IF md5(def) IS DISTINCT FROM (CASE WHEN n='c4_finalize_chipper_candidate_m41' THEN '931076b4b0c6743bdf57e91f24492152' ELSE '6bb941c2c572267b461f8d54feb0c142' END) THEN RAISE EXCEPTION 'Unexpected finalizer';END IF;
  anchor:=$x$        and s.status in ('generated','in_progress') and s.wod_started_at is null
        and s.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J'
        and w.block_key='wod' and w.status='pending' and w.user_execution_status='pending'
        and w.exercise_id=v_ex->>'exercise_id' and w.id<>(p_candidate#>>'{c4_swap_preserve,target_id}')::uuid
        and exists(select 1 from public.workout_session_exercises t where t.id=(p_candidate#>>'{c4_swap_preserve,target_id}')::uuid and t.session_id=s.id and t.block_key='wod')
        and not exists(select 1 from public.workout_session_exercises t where t.session_id=s.id and t.block_key='wod' and (t.status<>'pending' or t.user_execution_status<>'pending'));$x$;
  IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Finalizer lock anchor';END IF;
  patched:=replace(def,anchor,$x$        and s.status in ('generated','in_progress')
        and s.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J'
        and w.block_key='wod'
        and w.exercise_id=v_ex->>'exercise_id' and w.id<>(p_candidate#>>'{c4_swap_preserve,target_id}')::uuid
        and exists(select 1 from public.workout_session_exercises t where t.id=(p_candidate#>>'{c4_swap_preserve,target_id}')::uuid and t.session_id=s.id and t.block_key='wod' and t.status='pending' and t.user_execution_status='pending')
        and ((s.wod_started_at is null and w.status='pending' and w.user_execution_status='pending'
        and not exists(select 1 from public.workout_session_exercises t where t.session_id=s.id and t.block_key='wod' and (t.status<>'pending' or t.user_execution_status<>'pending')))
        or (s.wod_started_at is not null and s.planning_context_json#>>'{composer_player_progress_v1,contract_key}'=public.composer_player_contract_key_v1(s.generated_workout,s.mechanic_json)
        and public.composer_wod_future_station_v1((select b from jsonb_array_elements(s.generated_workout->'blocks') b where b->>'block_key'='wod' limit 1),s.planning_context_json#>'{composer_player_progress_v1,progress}',p_candidate#>>'{c4_swap_preserve,target_id}')));$x$);
  EXECUTE patched;
 END LOOP;
 def:=pg_get_functiondef('public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure);
 IF md5(def)<>'61cef200acf77883bb7e2c9f07ca2e40' THEN RAISE EXCEPTION 'Unexpected WOD candidate';END IF;
 patched:=replace(def,'v_saved jsonb; v_progress jsonb;','v_saved jsonb; v_progress jsonb; v_partial boolean:=false; v_block jsonb;');
 anchor:=$x$      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','WOD_SWAP_REALIZED_BLOCK_PROTECTED','session_exercise_id',p_session_exercise_id);$x$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Candidate guard anchor';END IF;
 patched:=replace(patched,anchor,$x$      select b into v_block from jsonb_array_elements(ws.generated_workout->'blocks') b where b->>'block_key'='wod' limit 1;
      v_partial:=ws.wod_started_at is not null AND auth.uid()=p_user_id AND target.status='pending' AND target.user_execution_status='pending'
        AND target.reps_completed is null AND target.duration_seconds is null AND target.distance_meters is null AND target.weight_kg is null AND target.rpe is null
        AND coalesce(target.actual_attempts_json,'{}') IN ('{}','[]') AND target.execution_reason_code is null
        AND public.composer_wod_future_station_v1(v_block,v_progress,target.id::text);
      if not coalesce(v_partial,false) then
        return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','WOD_SWAP_REALIZED_BLOCK_PROTECTED','session_exercise_id',p_session_exercise_id);
      end if;$x$);
 anchor:=$x$    v_gate:=public.c4_candidate_quality_gate_v2(v_final,$x$;
 patched:=replace(patched,anchor,$x$    if v_partial then
      if not public.exercise_environment_eligible_v1(r.exercise_id,ws.planned_environment_code)
        or v_final->>'mechanic' is distinct from v_block->>'mechanic'
        or (v_final->>'mechanic'='REP_TARGET' and v_final#>'{c4_final,mechanic_json,parameters,total_rep_target}' is distinct from v_block#>'{mechanic_json,parameters,total_rep_target}')
        or exists(select 1 from jsonb_array_elements(v_final->'exercises') with ordinality t(e,ord)
          where ord<>target.position and (e->'prescription')-ARRAY['block_parameters'] is distinct from (v_base->'exercises'->((ord-1)::int)->'prescription')-ARRAY['block_parameters'])
        then continue;end if;
      -- Keep the live protocol and all unaffected prescriptions exactly. The finalizer's
      -- prediction still describes the proposed workload; the original clock/parameters remain authoritative.
      select jsonb_agg(case when ord=target.position then jsonb_set(e,'{prescription,block_parameters}',v_block#>'{mechanic_json,parameters}',true)
        else v_base->'exercises'->((ord-1)::int) end order by ord) into v_out from jsonb_array_elements(v_final->'exercises') with ordinality t(e,ord);
      v_final:=jsonb_set(v_final,'{exercises}',v_out,true);
    end if;
$x$||anchor);
 patched:=replace(patched,$x$    'candidate',v_best
  );$x$,$x$    'candidate',v_best
  )||case when v_partial then jsonb_build_object('future_station_swap',true) else '{}'::jsonb end;$x$);
 EXECUTE patched;

 def:=pg_get_functiondef('public.c4_swap_session_exercise_v3_pre_provenance_roundtrip(uuid,uuid,text,text[],boolean)'::regprocedure);
 IF md5(def)<>'ecf73f81a20a82dc95b6b10b4fc4f065' THEN RAISE EXCEPTION 'Unexpected swap mutation';END IF;
 patched:=replace(def,'v_wod_key text;','v_wod_key text; v_future_ex jsonb; v_future_block jsonb; v_future_cap jsonb; v_future_sub jsonb; v_future_blocks jsonb;');
 anchor:=$x$    v_result:=public.c4_apply_wod_candidate(
      p_user_id,target.session_id,v_preview->'candidate',coalesce(v_preview->'quality_gate','{}'::jsonb),
      case when p_undo then 'SWAP_UNDO:'||p_session_exercise_id::text else 'SWAP_'||upper(v_direction)||':'||p_session_exercise_id::text end
    );$x$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Targeted apply anchor';END IF;
 patched:=replace(patched,anchor,$x$    if v_preview->>'future_station_swap'='true' then
      if auth.uid() is distinct from p_user_id or auth.uid() is null then raise exception 'Forbidden user' using errcode='42501';end if;
      v_future_ex:=v_preview#>array['candidate','exercises',(target.position-1)::text];
      v_pres:=v_future_ex->'prescription';
      select b into v_future_block from jsonb_array_elements(ws.generated_workout->'blocks') b where b->>'block_key'='wod' limit 1;
      if not public.composer_wod_future_station_v1(v_future_block,ws.planning_context_json#>'{composer_player_progress_v1,progress}',target.id::text)
        or v_future_ex->>'exercise_id' is distinct from v_preview->>'new_exercise_id' then raise exception 'WOD_FUTURE_SWAP_CONTRACT_CHANGED';end if;
      select coalesce(jsonb_build_object('source','user_exercise_coach_state','state',s.state,'recommendation',s.recommendation,'reps_envelope',s.reps_envelope,'load_envelope',s.load_envelope,'time_envelope',s.time_envelope,'distance_envelope',s.distance_envelope,'pace_envelope',s.pace_envelope,'capability_confidence',s.capability_confidence,'capability_freshness',s.capability_freshness,'valid_evidence_count',s.valid_evidence_count),'{}') into v_future_cap from public.user_exercise_coach_state s where s.user_id=p_user_id and s.exercise_id=v_future_ex->>'exercise_id';
      select jsonb_build_object('id',e.id,'exercise_id',e.id,'session_exercise_id',target.id,'name',e.name,'pattern',e.movement_pattern,'region',e.body_region,'prescription',public.c4_prescription_text(v_pres),'prescription_json',v_pres,'tracking_modes',to_jsonb(e.tracking_modes)) into v_future_sub from public.exercises e where e.id=v_future_ex->>'exercise_id';
      update public.workout_session_exercises set exercise_id=v_future_ex->>'exercise_id',exercise_name=v_future_sub->>'name',
        prescription=public.c4_prescription_text(v_pres),prescription_json=v_pres,
        expected_outcome_json=jsonb_build_object('mechanic',v_future_block->'mechanic','block_parameters',v_future_block#>'{mechanic_json,parameters}','predicted_block_volume',v_preview#>'{candidate,c4_final,predicted_volume}','whole_wod_metrics',v_preview#>'{candidate,c4_final,whole_wod_metrics}'),
        expected_rpe_min=nullif(v_pres->>'target_rpe_min','')::numeric,expected_rpe_max=nullif(v_pres->>'target_rpe_max','')::numeric,
        capacity_snapshot_json=coalesce(v_future_cap,'{}'),solver_decision_json=jsonb_build_object('engine_version','c4-full-backend-v2','action','SWAP_FUTURE_STATION','quality_gate',v_preview->'quality_gate','exercise_candidate_score',v_future_ex->'candidate_score','score_components',v_future_ex->'components','mechanic',v_future_block->'mechanic'),updated_at=now()
      where id=target.id and session_id=target.session_id and status='pending' and user_execution_status='pending';
      if not found then raise exception 'WOD_FUTURE_SWAP_TARGET_CHANGED';end if;
      select jsonb_agg(case when b->>'block_key'='wod' then jsonb_set(b,'{exercises}',(select jsonb_agg(case when e->>'session_exercise_id'=target.id::text then e||v_future_sub else e end order by ord) from jsonb_array_elements(b->'exercises') with ordinality x(e,ord)),true) else b end order by bord) into v_future_blocks
      from jsonb_array_elements(ws.generated_workout->'blocks') with ordinality z(b,bord);
      update public.workout_sessions set generated_workout=jsonb_set(generated_workout,'{blocks}',v_future_blocks,true),updated_at=now() where id=target.session_id and user_id=p_user_id;
      v_result:=jsonb_build_object('status','APPLIED','exercises',jsonb_build_array(v_future_sub),'future_station_swap',true);
    else
$x$||anchor||$x$
    end if;$x$);
 patched:=replace(patched,$x
DECLARE def text; patched text; u uuid:='00000000-0000-4000-8000-000000004959'; eq text[]; opt jsonb; ex_id text; ctx jsonb; r jsonb; b jsonb; rec record; n int; count_ex int; chosen jsonb; report jsonb:='[]'; t int; preview jsonb; draft jsonb; item uuid; compiled jsonb; sid uuid; stored jsonb; generated jsonb; n_case int:=0; se uuid; before_block jsonb; after_block jsonb; prev jsonb; swapped jsonb; target_id text; old_rows jsonb; new_rows jsonb; player jsonb; progress jsonb; oldprogress jsonb; before_rows jsonb; after_rows jsonb; base_user uuid:='00000000-0000-4000-8000-000000004899';
BEGIN
 def:=pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure);
 IF md5(def)<>'eb51262876023989b9eb54b09fac17be' THEN RAISE EXCEPTION 'Unexpected C2 source';END IF;
 PERFORM set_config('request.jwt.claim.sub','',true);
 INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-transverse-48@example.invalid',now(),now());
 INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 CREATE TEMP TABLE t48_context(ctx jsonb,b jsonb) ON COMMIT DROP;
 FOR opt IN SELECT value FROM jsonb_array_elements(public.week_composer_mechanic_catalog_v2(u)->'options') WHERE value->>'entitled'='true' AND value#>>'{contract,found}'='true' AND value->>'key' IN ('CHIPPER','REP_TARGET') LOOP
   count_ex:=least(4,greatest(1,(opt#>>'{contract,target_exercises}')::int));
   IF count_ex NOT BETWEEN (opt#>>'{contract,min_exercises}')::int AND (opt#>>'{contract,max_exercises}')::int THEN CONTINUE;END IF;
   chosen:=(SELECT jsonb_agg(jsonb_build_object('id',id) ORDER BY ord) FROM unnest((ARRAY['EX006','EX033','EX104','EX153'])[1:count_ex]) WITH ORDINALITY t(id,ord));
   ctx:=jsonb_build_object('mechanic_key',opt->>'key','variant_key',opt->>'variant_key','session_minutes',45,'block_minutes',12,'exercises',chosen,'equipment_names',to_jsonb(eq),'environment_code','BOX','focus','Conditioning','progression_intent','MAINTAIN','readiness','normal','pain_zones','["Aucune"]'::jsonb);
   b:=public.week_composer_wod_authority_v2(u,ctx);
   INSERT INTO t48_context VALUES(ctx,b);
 END LOOP;
 PERFORM set_config('request.jwt.claim.sub','',true);
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 FOR rec IN SELECT c.*,g.case_no FROM t48_context c CROSS JOIN generate_series(1,5) g(case_no) LOOP
   u:=base_user; PERFORM set_config('request.jwt.claim.sub',u::text,true);
   ctx:=rec.ctx;b:=rec.b;r:=public.week_composer_wod_authority_v2(u,ctx);
   IF r->>'status' IS DISTINCT FROM b->>'status' OR r->'time' IS DISTINCT FROM b->'time' OR r->'parameters' IS DISTINCT FROM b->'parameters' OR r->'reasons' IS DISTINCT FROM b->'reasons' THEN RAISE EXCEPTION 'Protocol changed % % before % after %',ctx->>'mechanic_key',ctx->>'variant_key',b->'reasons',r->'reasons';END IF;
   IF r->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Fixture not feasible %',ctx->>'mechanic_key'; END IF;
   IF r#>>'{candidate,exercises,3,prescription,execution_side_mode}' IS DISTINCT FROM 'alternating' THEN RAISE EXCEPTION 'Mode lost %',ctx->>'mechanic_key';END IF;
   n_case:=n_case+1;
   u:=('00000000-0000-4000-8000-0000000489'||lpad(n_case::text,2,'0'))::uuid;
   PERFORM set_config('request.jwt.claim.sub','',true);
   INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-transverse-48-'||n_case||'@example.invalid',now(),now());
   INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
   PERFORM set_config('request.jwt.claim.sub',u::text,true);
   draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'wod_engine_version','C4_COMPOSER_V2','mechanic',jsonb_strip_nulls(jsonb_build_object('key',ctx->>'mechanic_key','variant_key',ctx->>'variant_key')),'duration_minutes',45,'environment_code','BOX','progression_intent','MAINTAIN','intent',jsonb_build_object('key','CONDITIONING','focus','Conditioning'),'architecture',jsonb_build_object('key','transverse-qa','blocks',jsonb_build_array(jsonb_build_object('type','WOD','minutes',12,'exercises',ctx->'exercises'))));
   preview:=public.week_composer_prescription_preview_v1(u,draft,eq);
   IF preview->>'status' IS DISTINCT FROM 'PREVIEW' OR preview#>>'{blocks,0,exercises,3,prescription_json,execution_side_mode}' IS DISTINCT FROM 'alternating' THEN RAISE EXCEPTION 'Preview lost mode % %',ctx->>'mechanic_key',preview;END IF;
   INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(u,0,current_date,'available',45,'Conditioning','MAINTAIN','{"w11":{}}') RETURNING id INTO item;
   PERFORM public.week_save_composer_draft_v1(u,item,draft);
   compiled:=public.week_compile_composer_day_j_v1(u,item,current_date,6,ARRAY['Aucune'],eq,'BOX');
   IF compiled->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Compile failed % %',ctx->>'mechanic_key',compiled;END IF;
   sid:=(compiled->>'session_id')::uuid;
   SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id='EX153';
   SELECT coalesce(generated_workout#>'{blocks,0,exercises,3,prescription_json}',generated_workout#>'{blocks,0,exercises,3,prescription}') INTO generated FROM public.workout_sessions WHERE id=sid;
   IF stored->>'execution_side_mode' IS DISTINCT FROM 'alternating' OR generated->>'execution_side_mode' IS DISTINCT FROM 'alternating' THEN RAISE EXCEPTION 'Stored mode lost % % %',ctx->>'mechanic_key',stored,generated;END IF;
   SELECT id INTO se FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id='EX153';
   SELECT generated_workout#>'{blocks,0}' INTO before_block FROM public.workout_sessions WHERE id=sid;
   SELECT jsonb_agg(jsonb_build_object('id',exercise_id,'prescription',prescription_json) ORDER BY position) INTO old_rows FROM public.workout_session_exercises WHERE session_id=sid AND id<>se;
   IF rec.case_no>=2 THEN
     IF public.e_mark_session_started(sid,current_date)->>'status'<>'IN_PROGRESS' THEN RAISE EXCEPTION 'Start failed';END IF;
     IF rec.case_no>=3 THEN
       PERFORM public.mark_wod_revealed(sid);
       IF public.mark_wod_started(sid)->>'status'<>'WOD_STARTED' THEN RAISE EXCEPTION 'WOD start failed';END IF;
     END IF;
     player:=public.composer_player_progress_read_v1(sid);
     progress:=jsonb_build_object('version','composer-player-progress-v1','sessionId',sid,'exercises',(SELECT jsonb_agg(jsonb_build_object('sessionExerciseId',id,'status','pending','userExecutionStatus','pending') ORDER BY position) FROM public.workout_session_exercises WHERE session_id=sid),'wodRuntime',case when rec.case_no=2 then jsonb_build_object('started',false) else jsonb_build_object('version','play-013-wod-player-v3','mechanic',ctx->>'mechanic_key','started',true,'paused',rec.case_no<>5,'finished',false,'finishReason',null,'elapsedSeconds',60,'parameters',before_block#>'{mechanic_json,parameters}','currentItemIndex',case when rec.case_no=4 then 3 else 1 end,'executionEvents',jsonb_build_array(jsonb_build_object('event_type','WOD_STARTED','payload',jsonb_build_object('elapsed_seconds',0)),jsonb_build_object('event_type','ITEM_COMPLETED','payload',jsonb_build_object('item_index',0,'elapsed_seconds',40)))||case when rec.case_no=4 then '[{"event_type":"ITEM_COMPLETED","payload":{"item_index":1}},{"event_type":"ITEM_COMPLETED","payload":{"item_index":2}}]'::jsonb else '[]'::jsonb end) end);
     IF public.composer_player_progress_save_v1(sid,player->>'contract_key',(player->>'revision')::int,progress)->>'status'<>'SAVED' THEN RAISE EXCEPTION 'Save failed';END IF;

   END IF;
   SELECT planning_context_json->'composer_player_progress_v1' INTO oldprogress FROM public.workout_sessions WHERE id=sid;
   SELECT jsonb_agg(to_jsonb(w) ORDER BY w.id) INTO before_rows FROM public.workout_session_exercises w WHERE session_id=sid;
   prev:=public.c4_wod_swap_candidate_v3(u,se,'equivalent',ARRAY[]::text[],NULL);
   IF rec.case_no IN (4,5) THEN
     IF prev->>'reason' IS DISTINCT FROM 'WOD_SWAP_REALIZED_BLOCK_PROTECTED' THEN RAISE EXCEPTION 'Engaged WOD not protected %',prev->>'reason';END IF;
     swapped:=public.c4_swap_session_exercise_v3(u,se,'equivalent',ARRAY[]::text[],false);
     SELECT jsonb_agg(to_jsonb(w) ORDER BY w.id) INTO after_rows FROM public.workout_session_exercises w WHERE session_id=sid;
     IF swapped->>'status'<>'NO_SAFE_SWAP' OR before_rows IS DISTINCT FROM after_rows OR (SELECT generated_workout#>'{blocks,0}' FROM public.workout_sessions WHERE id=sid) IS DISTINCT FROM before_block OR (SELECT planning_context_json->'composer_player_progress_v1' FROM public.workout_sessions WHERE id=sid) IS DISTINCT FROM oldprogress OR EXISTS(SELECT 1 FROM public.workout_session_swap_history WHERE session_exercise_id=se) THEN RAISE EXCEPTION 'Refusal mutated';END IF;
     report:=report||jsonb_build_array(jsonb_build_object('mechanic',ctx->>'mechanic_key','case',rec.case_no,'status','PROTECTED'));
     CONTINUE;
   END IF;
   IF prev->>'status'<>'AVAILABLE' THEN RAISE EXCEPTION 'Prestart denied %',prev->>'reason';END IF;
   target_id:=prev->>'new_exercise_id';
   IF rec.case_no=3 AND prev->>'future_station_swap' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Missing targeted route';END IF;
   swapped:=public.c4_swap_session_exercise_v3(u,se,'equivalent',(SELECT array_agg(id) FROM public.exercises WHERE id<>target_id),false);
   IF swapped->>'status'<>'APPLIED' THEN RAISE EXCEPTION 'Apply failed %',swapped->>'status';END IF;
   IF rec.case_no=3 THEN
     SELECT jsonb_agg(to_jsonb(w) ORDER BY w.id) INTO after_rows FROM public.workout_session_exercises w WHERE session_id=sid;
     IF (SELECT jsonb_agg(z ORDER BY z->>'id') FROM jsonb_array_elements(before_rows) z WHERE z->>'id'<>se::text) IS DISTINCT FROM (SELECT jsonb_agg(z ORDER BY z->>'id') FROM jsonb_array_elements(after_rows) z WHERE z->>'id'<>se::text) THEN RAISE EXCEPTION 'Unchanged station mutated';END IF;
     IF (SELECT generated_workout#>'{blocks,0}'-'exercises' FROM public.workout_sessions WHERE id=sid) IS DISTINCT FROM before_block-'exercises' THEN RAISE EXCEPTION 'Live protocol changed';END IF;
     IF public.composer_player_progress_read_v1(sid)#>'{progress,wodRuntime}' IS DISTINCT FROM progress->'wodRuntime' THEN RAISE EXCEPTION 'Live runtime lost';END IF;
   END IF;
   IF rec.case_no IN (2,3) AND (public.composer_player_progress_read_v1(sid)->>'revision')::int<>2 THEN RAISE EXCEPTION 'Rebase not saved';END IF;
   swapped:=public.c4_swap_session_exercise_v3(u,se,'equivalent',ARRAY[]::text[],true);
   IF swapped->>'status'<>'APPLIED' OR swapped->>'new_exercise_id'<>'EX153' THEN RAISE EXCEPTION 'Undo failed %',swapped->>'status';END IF;
   IF rec.case_no=3 AND public.composer_player_progress_read_v1(sid)#>'{progress,wodRuntime}' IS DISTINCT FROM progress->'wodRuntime' THEN RAISE EXCEPTION 'Undo runtime lost';END IF;
   IF rec.case_no IN (2,3) AND (public.composer_player_progress_read_v1(sid)->>'revision')::int<>3 THEN RAISE EXCEPTION 'Undo rebase not saved';END IF;
   report:=report||jsonb_build_array(jsonb_build_object('case',rec.case_no,'status','PASS','substitute',target_id));
 END LOOP;
 PERFORM set_config('qa.report',report::text,true);
END $qa$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;


full_wod_resimulated',v_block_key='wod'$x$,$x
DECLARE def text; patched text; u uuid:='00000000-0000-4000-8000-000000004899'; eq text[]; opt jsonb; ex_id text; ctx jsonb; r jsonb; b jsonb; rec record; n int; count_ex int; chosen jsonb; report jsonb:='[]'; t int; preview jsonb; draft jsonb; item uuid; compiled jsonb; sid uuid; stored jsonb; generated jsonb; n_case int:=0; se uuid; before_block jsonb; after_block jsonb; prev jsonb; swapped jsonb; target_id text; old_rows jsonb; new_rows jsonb; player jsonb; progress jsonb; oldprogress jsonb; before_rows jsonb; after_rows jsonb; base_user uuid:='00000000-0000-4000-8000-000000004899';
BEGIN
 def:=pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure);
 IF md5(def)<>'eb51262876023989b9eb54b09fac17be' THEN RAISE EXCEPTION 'Unexpected C2 source';END IF;
 PERFORM set_config('request.jwt.claim.sub','',true);
 INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-transverse-48@example.invalid',now(),now());
 INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 CREATE TEMP TABLE t48_context(ctx jsonb,b jsonb) ON COMMIT DROP;
 FOR opt IN SELECT value FROM jsonb_array_elements(public.week_composer_mechanic_catalog_v2(u)->'options') WHERE value->>'entitled'='true' AND value#>>'{contract,found}'='true' AND value->>'key'='AMRAP' LOOP
   count_ex:=least(4,greatest(1,(opt#>>'{contract,target_exercises}')::int));
   IF count_ex NOT BETWEEN (opt#>>'{contract,min_exercises}')::int AND (opt#>>'{contract,max_exercises}')::int THEN CONTINUE;END IF;
   chosen:=(SELECT jsonb_agg(jsonb_build_object('id',id) ORDER BY ord) FROM unnest((ARRAY['EX153','EX006','EX033','EX104'])[1:count_ex]) WITH ORDINALITY t(id,ord));
   ctx:=jsonb_build_object('mechanic_key',opt->>'key','variant_key',opt->>'variant_key','session_minutes',45,'block_minutes',12,'exercises',chosen,'equipment_names',to_jsonb(eq),'environment_code','BOX','focus','Conditioning','progression_intent','MAINTAIN','readiness','normal','pain_zones','["Aucune"]'::jsonb);
   b:=public.week_composer_wod_authority_v2(u,ctx);
   INSERT INTO t48_context VALUES(ctx,b);
 END LOOP;
 PERFORM set_config('request.jwt.claim.sub','',true);
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 FOR rec IN SELECT c.*,g.case_no FROM t48_context c CROSS JOIN generate_series(1,3) g(case_no) LOOP
   u:=base_user; PERFORM set_config('request.jwt.claim.sub',u::text,true);
   ctx:=rec.ctx;b:=rec.b;r:=public.week_composer_wod_authority_v2(u,ctx);
   IF r->>'status' IS DISTINCT FROM b->>'status' OR r->'time' IS DISTINCT FROM b->'time' OR r->'parameters' IS DISTINCT FROM b->'parameters' OR r->'reasons' IS DISTINCT FROM b->'reasons' THEN RAISE EXCEPTION 'Protocol changed % % before % after %',ctx->>'mechanic_key',ctx->>'variant_key',b->'reasons',r->'reasons';END IF;
   IF r->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Fixture not feasible %',ctx->>'mechanic_key'; END IF;
   IF r#>>'{candidate,exercises,3,prescription,execution_side_mode}' IS DISTINCT FROM 'alternating' THEN RAISE EXCEPTION 'Mode lost %',ctx->>'mechanic_key';END IF;
   n_case:=n_case+1;
   u:=('00000000-0000-4000-8000-0000000489'||lpad(n_case::text,2,'0'))::uuid;
   PERFORM set_config('request.jwt.claim.sub','',true);
   INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-transverse-48-'||n_case||'@example.invalid',now(),now());
   INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
   PERFORM set_config('request.jwt.claim.sub',u::text,true);
   draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'wod_engine_version','C4_COMPOSER_V2','mechanic',jsonb_strip_nulls(jsonb_build_object('key',ctx->>'mechanic_key','variant_key',ctx->>'variant_key')),'duration_minutes',45,'environment_code','BOX','progression_intent','MAINTAIN','intent',jsonb_build_object('key','CONDITIONING','focus','Conditioning'),'architecture',jsonb_build_object('key','transverse-qa','blocks',jsonb_build_array(jsonb_build_object('type','WOD','minutes',12,'exercises',ctx->'exercises'))));
   preview:=public.week_composer_prescription_preview_v1(u,draft,eq);
   IF preview->>'status' IS DISTINCT FROM 'PREVIEW' OR preview#>>'{blocks,0,exercises,3,prescription_json,execution_side_mode}' IS DISTINCT FROM 'alternating' THEN RAISE EXCEPTION 'Preview lost mode % %',ctx->>'mechanic_key',preview;END IF;
   INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(u,0,current_date,'available',45,'Conditioning','MAINTAIN','{"w11":{}}') RETURNING id INTO item;
   PERFORM public.week_save_composer_draft_v1(u,item,draft);
   compiled:=public.week_compile_composer_day_j_v1(u,item,current_date,6,ARRAY['Aucune'],eq,'BOX');
   IF compiled->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Compile failed % %',ctx->>'mechanic_key',compiled;END IF;
   sid:=(compiled->>'session_id')::uuid;
   SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id='EX153';
   SELECT coalesce(generated_workout#>'{blocks,0,exercises,3,prescription_json}',generated_workout#>'{blocks,0,exercises,3,prescription}') INTO generated FROM public.workout_sessions WHERE id=sid;
   IF stored->>'execution_side_mode' IS DISTINCT FROM 'alternating' OR generated->>'execution_side_mode' IS DISTINCT FROM 'alternating' THEN RAISE EXCEPTION 'Stored mode lost % % %',ctx->>'mechanic_key',stored,generated;END IF;
   SELECT id INTO se FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id='EX153';
   SELECT generated_workout#>'{blocks,0}' INTO before_block FROM public.workout_sessions WHERE id=sid;
   SELECT jsonb_agg(jsonb_build_object('id',exercise_id,'prescription',prescription_json) ORDER BY position) INTO old_rows FROM public.workout_session_exercises WHERE session_id=sid AND id<>se;
   IF rec.case_no>=2 THEN
     IF public.e_mark_session_started(sid,current_date)->>'status'<>'IN_PROGRESS' THEN RAISE EXCEPTION 'Start failed';END IF;
     player:=public.composer_player_progress_read_v1(sid);
     progress:=jsonb_build_object('version','composer-player-progress-v1','sessionId',sid,'exercises',(SELECT jsonb_agg(jsonb_build_object('sessionExerciseId',id,'status','pending','userExecutionStatus','pending') ORDER BY position) FROM public.workout_session_exercises WHERE session_id=sid),'wodRuntime',jsonb_build_object('started',false));
     IF public.composer_player_progress_save_v1(sid,player->>'contract_key',(player->>'revision')::int,progress)->>'status'<>'SAVED' THEN RAISE EXCEPTION 'Save failed';END IF;
     IF rec.case_no=3 THEN
       PERFORM public.mark_wod_revealed(sid);
       IF public.mark_wod_started(sid)->>'status'<>'WOD_STARTED' THEN RAISE EXCEPTION 'WOD start failed';END IF;
     END IF;
   END IF;
   SELECT planning_context_json->'composer_player_progress_v1' INTO oldprogress FROM public.workout_sessions WHERE id=sid;
   SELECT jsonb_agg(to_jsonb(w) ORDER BY w.id) INTO before_rows FROM public.workout_session_exercises w WHERE session_id=sid;
   prev:=public.c4_wod_swap_candidate_v3(u,se,'equivalent',ARRAY[]::text[],NULL);
   IF rec.case_no=3 THEN
     IF prev->>'reason' IS DISTINCT FROM 'WOD_SWAP_REALIZED_BLOCK_PROTECTED' THEN RAISE EXCEPTION 'Engaged WOD not protected %',prev->>'reason';END IF;
     swapped:=public.c4_swap_session_exercise_v3(u,se,'equivalent',ARRAY[]::text[],false);
     SELECT jsonb_agg(to_jsonb(w) ORDER BY w.id) INTO after_rows FROM public.workout_session_exercises w WHERE session_id=sid;
     IF swapped->>'status'<>'NO_SAFE_SWAP' OR before_rows IS DISTINCT FROM after_rows OR (SELECT generated_workout#>'{blocks,0}' FROM public.workout_sessions WHERE id=sid) IS DISTINCT FROM before_block OR (SELECT planning_context_json->'composer_player_progress_v1' FROM public.workout_sessions WHERE id=sid) IS DISTINCT FROM oldprogress OR EXISTS(SELECT 1 FROM public.workout_session_swap_history WHERE session_exercise_id=se) THEN RAISE EXCEPTION 'Refusal mutated';END IF;
     report:=report||jsonb_build_array(jsonb_build_object('case',rec.case_no,'status','PROTECTED'));
     CONTINUE;
   END IF;
   IF prev->>'status'<>'AVAILABLE' THEN RAISE EXCEPTION 'Prestart denied %',prev->>'reason';END IF;
   target_id:=prev->>'new_exercise_id';
   swapped:=public.c4_swap_session_exercise_v3(u,se,'equivalent',(SELECT array_agg(id) FROM public.exercises WHERE id<>target_id),false);
   IF swapped->>'status'<>'APPLIED' THEN RAISE EXCEPTION 'Apply failed %',swapped->>'status';END IF;
   IF rec.case_no=2 AND (public.composer_player_progress_read_v1(sid)->>'revision')::int<>2 THEN RAISE EXCEPTION 'Rebase not saved';END IF;
   swapped:=public.c4_swap_session_exercise_v3(u,se,'equivalent',ARRAY[]::text[],true);
   IF swapped->>'status'<>'APPLIED' OR swapped->>'new_exercise_id'<>'EX153' THEN RAISE EXCEPTION 'Undo failed %',swapped->>'status';END IF;
   IF rec.case_no=2 AND (public.composer_player_progress_read_v1(sid)->>'revision')::int<>3 THEN RAISE EXCEPTION 'Undo rebase not saved';END IF;
   report:=report||jsonb_build_array(jsonb_build_object('case',rec.case_no,'status','PASS','substitute',target_id));
 END LOOP;
 PERFORM set_config('qa.report',report::text,true);
END $qa$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;


full_wod_resimulated',v_block_key='wod' and not coalesce((v_preview->>'future_station_swap')::boolean,false)$x$);
 EXECUTE patched;

 def:=pg_get_functiondef('public.composer_player_progress_rebase_v1(uuid,text)'::regprocedure);
 IF md5(def)<>'a99292307c4db8b3d645bf70b587e126' THEN RAISE EXCEPTION 'Unexpected rebase';END IF;
 patched:=replace(def,'partial_strength boolean:=false;','partial_strength boolean:=false; partial_wod boolean:=false;');
 anchor:=$x$ if exists(select 1 from jsonb_array_elements(stored->'contract_instances') old$x$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Rebase future anchor';END IF;
 patched:=replace(patched,anchor,$x$ -- Verify the exact single-station delta before relaxing only that station's protection.
 select value into oldblock from jsonb_array_elements(coalesce(stored->'contract_blocks','[]')) where value->>'block_key'='wod';
 select value into b from jsonb_array_elements(coalesce(s.generated_workout->'blocks','[]')) where value->>'block_key'='wod';
 if s.wod_started_at is not null and oldblock is not null and b is not null and oldblock is distinct from b
   and (oldblock-'exercises')=(b-'exercises') and jsonb_array_length(oldblock->'exercises')=jsonb_array_length(b->'exercises') then
   select count(*) filter(where o.value is distinct from z.value),min(o.value->>'session_exercise_id') filter(where o.value is distinct from z.value)
   into n_changed,changed_instance from jsonb_array_elements(oldblock->'exercises') with ordinality o(value,ord)
   join jsonb_array_elements(b->'exercises') with ordinality z(value,ord) using(ord);
   if n_changed=1 AND public.composer_wod_future_station_v1(oldblock,p,changed_instance)
     AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(oldblock->'exercises') with ordinality o(value,ord) join jsonb_array_elements(b->'exercises') with ordinality z(value,ord) using(ord) WHERE o.value->>'session_exercise_id' IS DISTINCT FROM z.value->>'session_exercise_id')
     AND EXISTS(SELECT 1 FROM public.workout_session_exercises w WHERE w.session_id=s.id AND w.id::text=changed_instance AND w.status='pending' AND w.user_execution_status='pending') then
     partial_wod:=true; protected:=array_remove(protected,changed_instance);
   end if;
 end if;
$x$||anchor);
 patched:=replace(patched,$x$     -- Only a single future strength station may change.$x$,$x$     if oldblock->>'block_key'='wod' and partial_wod then continue;end if;
     -- Only a single future strength station may change.$x$);
 patched:=replace(patched,$x$if oldblock->>'block_key'='wod' then newp:=jsonb_set(newp,'{wodRuntime}','null'); end if;$x$,$x$if oldblock->>'block_key'='wod' and not partial_wod then newp:=jsonb_set(newp,'{wodRuntime}','null'); end if;$x$);
 EXECUTE patched;
END $guard$;

DO $qa$
DECLARE def text; patched text; u uuid:='00000000-0000-4000-8000-000000004899'; eq text[]; opt jsonb; ex_id text; ctx jsonb; r jsonb; b jsonb; rec record; n int; count_ex int; chosen jsonb; report jsonb:='[]'; t int; preview jsonb; draft jsonb; item uuid; compiled jsonb; sid uuid; stored jsonb; generated jsonb; n_case int:=0; se uuid; before_block jsonb; after_block jsonb; prev jsonb; swapped jsonb; target_id text; old_rows jsonb; new_rows jsonb; player jsonb; progress jsonb; oldprogress jsonb; before_rows jsonb; after_rows jsonb; base_user uuid:='00000000-0000-4000-8000-000000004899';
BEGIN
 def:=pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure);
 IF md5(def)<>'eb51262876023989b9eb54b09fac17be' THEN RAISE EXCEPTION 'Unexpected C2 source';END IF;
 PERFORM set_config('request.jwt.claim.sub','',true);
 INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-transverse-48@example.invalid',now(),now());
 INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 CREATE TEMP TABLE t48_context(ctx jsonb,b jsonb) ON COMMIT DROP;
 FOR opt IN SELECT value FROM jsonb_array_elements(public.week_composer_mechanic_catalog_v2(u)->'options') WHERE value->>'entitled'='true' AND value#>>'{contract,found}'='true' AND value->>'key'='AMRAP' LOOP
   count_ex:=least(4,greatest(1,(opt#>>'{contract,target_exercises}')::int));
   IF count_ex NOT BETWEEN (opt#>>'{contract,min_exercises}')::int AND (opt#>>'{contract,max_exercises}')::int THEN CONTINUE;END IF;
   chosen:=(SELECT jsonb_agg(jsonb_build_object('id',id) ORDER BY ord) FROM unnest((ARRAY['EX153','EX006','EX033','EX104'])[1:count_ex]) WITH ORDINALITY t(id,ord));
   ctx:=jsonb_build_object('mechanic_key',opt->>'key','variant_key',opt->>'variant_key','session_minutes',45,'block_minutes',12,'exercises',chosen,'equipment_names',to_jsonb(eq),'environment_code','BOX','focus','Conditioning','progression_intent','MAINTAIN','readiness','normal','pain_zones','["Aucune"]'::jsonb);
   b:=public.week_composer_wod_authority_v2(u,ctx);
   INSERT INTO t48_context VALUES(ctx,b);
 END LOOP;
 PERFORM set_config('request.jwt.claim.sub','',true);
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 FOR rec IN SELECT c.*,g.case_no FROM t48_context c CROSS JOIN generate_series(1,3) g(case_no) LOOP
   u:=base_user; PERFORM set_config('request.jwt.claim.sub',u::text,true);
   ctx:=rec.ctx;b:=rec.b;r:=public.week_composer_wod_authority_v2(u,ctx);
   IF r->>'status' IS DISTINCT FROM b->>'status' OR r->'time' IS DISTINCT FROM b->'time' OR r->'parameters' IS DISTINCT FROM b->'parameters' OR r->'reasons' IS DISTINCT FROM b->'reasons' THEN RAISE EXCEPTION 'Protocol changed % % before % after %',ctx->>'mechanic_key',ctx->>'variant_key',b->'reasons',r->'reasons';END IF;
   IF r->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Fixture not feasible %',ctx->>'mechanic_key'; END IF;
   IF r#>>'{candidate,exercises,3,prescription,execution_side_mode}' IS DISTINCT FROM 'alternating' THEN RAISE EXCEPTION 'Mode lost %',ctx->>'mechanic_key';END IF;
   n_case:=n_case+1;
   u:=('00000000-0000-4000-8000-0000000489'||lpad(n_case::text,2,'0'))::uuid;
   PERFORM set_config('request.jwt.claim.sub','',true);
   INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-transverse-48-'||n_case||'@example.invalid',now(),now());
   INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
   PERFORM set_config('request.jwt.claim.sub',u::text,true);
   draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'wod_engine_version','C4_COMPOSER_V2','mechanic',jsonb_strip_nulls(jsonb_build_object('key',ctx->>'mechanic_key','variant_key',ctx->>'variant_key')),'duration_minutes',45,'environment_code','BOX','progression_intent','MAINTAIN','intent',jsonb_build_object('key','CONDITIONING','focus','Conditioning'),'architecture',jsonb_build_object('key','transverse-qa','blocks',jsonb_build_array(jsonb_build_object('type','WOD','minutes',12,'exercises',ctx->'exercises'))));
   preview:=public.week_composer_prescription_preview_v1(u,draft,eq);
   IF preview->>'status' IS DISTINCT FROM 'PREVIEW' OR preview#>>'{blocks,0,exercises,3,prescription_json,execution_side_mode}' IS DISTINCT FROM 'alternating' THEN RAISE EXCEPTION 'Preview lost mode % %',ctx->>'mechanic_key',preview;END IF;
   INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(u,0,current_date,'available',45,'Conditioning','MAINTAIN','{"w11":{}}') RETURNING id INTO item;
   PERFORM public.week_save_composer_draft_v1(u,item,draft);
   compiled:=public.week_compile_composer_day_j_v1(u,item,current_date,6,ARRAY['Aucune'],eq,'BOX');
   IF compiled->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Compile failed % %',ctx->>'mechanic_key',compiled;END IF;
   sid:=(compiled->>'session_id')::uuid;
   SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id='EX153';
   SELECT coalesce(generated_workout#>'{blocks,0,exercises,3,prescription_json}',generated_workout#>'{blocks,0,exercises,3,prescription}') INTO generated FROM public.workout_sessions WHERE id=sid;
   IF stored->>'execution_side_mode' IS DISTINCT FROM 'alternating' OR generated->>'execution_side_mode' IS DISTINCT FROM 'alternating' THEN RAISE EXCEPTION 'Stored mode lost % % %',ctx->>'mechanic_key',stored,generated;END IF;
   SELECT id INTO se FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id='EX153';
   SELECT generated_workout#>'{blocks,0}' INTO before_block FROM public.workout_sessions WHERE id=sid;
   SELECT jsonb_agg(jsonb_build_object('id',exercise_id,'prescription',prescription_json) ORDER BY position) INTO old_rows FROM public.workout_session_exercises WHERE session_id=sid AND id<>se;
   IF rec.case_no>=2 THEN
     IF public.e_mark_session_started(sid,current_date)->>'status'<>'IN_PROGRESS' THEN RAISE EXCEPTION 'Start failed';END IF;
     player:=public.composer_player_progress_read_v1(sid);
     progress:=jsonb_build_object('version','composer-player-progress-v1','sessionId',sid,'exercises',(SELECT jsonb_agg(jsonb_build_object('sessionExerciseId',id,'status','pending','userExecutionStatus','pending') ORDER BY position) FROM public.workout_session_exercises WHERE session_id=sid),'wodRuntime',jsonb_build_object('started',false));
     IF public.composer_player_progress_save_v1(sid,player->>'contract_key',(player->>'revision')::int,progress)->>'status'<>'SAVED' THEN RAISE EXCEPTION 'Save failed';END IF;
     IF rec.case_no=3 THEN
       PERFORM public.mark_wod_revealed(sid);
       IF public.mark_wod_started(sid)->>'status'<>'WOD_STARTED' THEN RAISE EXCEPTION 'WOD start failed';END IF;
     END IF;
   END IF;
   SELECT planning_context_json->'composer_player_progress_v1' INTO oldprogress FROM public.workout_sessions WHERE id=sid;
   SELECT jsonb_agg(to_jsonb(w) ORDER BY w.id) INTO before_rows FROM public.workout_session_exercises w WHERE session_id=sid;
   prev:=public.c4_wod_swap_candidate_v3(u,se,'equivalent',ARRAY[]::text[],NULL);
   IF rec.case_no=3 THEN
     IF prev->>'reason' IS DISTINCT FROM 'WOD_SWAP_REALIZED_BLOCK_PROTECTED' THEN RAISE EXCEPTION 'Engaged WOD not protected %',prev->>'reason';END IF;
     swapped:=public.c4_swap_session_exercise_v3(u,se,'equivalent',ARRAY[]::text[],false);
     SELECT jsonb_agg(to_jsonb(w) ORDER BY w.id) INTO after_rows FROM public.workout_session_exercises w WHERE session_id=sid;
     IF swapped->>'status'<>'NO_SAFE_SWAP' OR before_rows IS DISTINCT FROM after_rows OR (SELECT generated_workout#>'{blocks,0}' FROM public.workout_sessions WHERE id=sid) IS DISTINCT FROM before_block OR (SELECT planning_context_json->'composer_player_progress_v1' FROM public.workout_sessions WHERE id=sid) IS DISTINCT FROM oldprogress OR EXISTS(SELECT 1 FROM public.workout_session_swap_history WHERE session_exercise_id=se) THEN RAISE EXCEPTION 'Refusal mutated';END IF;
     report:=report||jsonb_build_array(jsonb_build_object('case',rec.case_no,'status','PROTECTED'));
     CONTINUE;
   END IF;
   IF prev->>'status'<>'AVAILABLE' THEN RAISE EXCEPTION 'Prestart denied %',prev->>'reason';END IF;
   target_id:=prev->>'new_exercise_id';
   swapped:=public.c4_swap_session_exercise_v3(u,se,'equivalent',(SELECT array_agg(id) FROM public.exercises WHERE id<>target_id),false);
   IF swapped->>'status'<>'APPLIED' THEN RAISE EXCEPTION 'Apply failed %',swapped->>'status';END IF;
   IF rec.case_no=2 AND (public.composer_player_progress_read_v1(sid)->>'revision')::int<>2 THEN RAISE EXCEPTION 'Rebase not saved';END IF;
   swapped:=public.c4_swap_session_exercise_v3(u,se,'equivalent',ARRAY[]::text[],true);
   IF swapped->>'status'<>'APPLIED' OR swapped->>'new_exercise_id'<>'EX153' THEN RAISE EXCEPTION 'Undo failed %',swapped->>'status';END IF;
   IF rec.case_no=2 AND (public.composer_player_progress_read_v1(sid)->>'revision')::int<>3 THEN RAISE EXCEPTION 'Undo rebase not saved';END IF;
   report:=report||jsonb_build_array(jsonb_build_object('case',rec.case_no,'status','PASS','substitute',target_id));
 END LOOP;
 PERFORM set_config('qa.report',report::text,true);
END $qa$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;


