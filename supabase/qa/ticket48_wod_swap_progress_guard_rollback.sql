BEGIN;
-- #48: the full-block WOD resimulation must not invalidate an engaged Composer protocol.
DO $guard$
DECLARE def text; patched text; anchor text;
BEGIN
 def:=pg_get_functiondef('public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure);
 IF md5(def)<>'cabbb0dc3d0bdc08ed4666f5e323c730' THEN RAISE EXCEPTION 'Unexpected WOD candidate';END IF;
 patched:=replace(def,'  v_manual_direct_progression boolean:=false;','  v_saved jsonb; v_progress jsonb; v_manual_direct_progression boolean:=false;');
 anchor:='  if v_direction=''harder''';
 IF strpos(def,anchor)=0 THEN RAISE EXCEPTION 'WOD guard anchor';END IF;
 -- insert only before the first readiness guard
 patched:=substring(patched from 1 for strpos(patched,anchor)-1)||$rule$  if ws.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J' then
    v_saved:=ws.planning_context_json->'composer_player_progress_v1'; v_progress:=v_saved->'progress';
    if ws.wod_started_at is not null
      or coalesce(v_progress#>>'{wodRuntime,started}','false')='true'
      or coalesce(v_progress#>>'{timedRuntimes,wod,started}','false')='true'
      or exists(select 1 from public.workout_session_exercises where session_id=target.session_id and block_key='wod' and (status<>'pending' or user_execution_status<>'pending'))
      or exists(select 1 from jsonb_array_elements(coalesce(v_progress->'exercises','[]')) e join public.workout_session_exercises w on w.id::text=e->>'sessionExerciseId'
        where w.session_id=target.session_id and w.block_key='wod' and (e->>'status'<>'pending' or e->>'userExecutionStatus'<>'pending')) then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','WOD_SWAP_REALIZED_BLOCK_PROTECTED','session_exercise_id',p_session_exercise_id);
    end if;
    if v_saved is not null and (v_saved->>'contract_key' is distinct from public.composer_player_contract_key_v1(ws.generated_workout,ws.mechanic_json)
      or jsonb_typeof(v_saved->'contract_instances') is distinct from 'array') then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','WOD_SWAP_PROGRESS_CONTRACT_CHANGED','session_exercise_id',p_session_exercise_id);
    end if;
  end if;

$rule$||substring(patched from strpos(patched,anchor));
 EXECUTE patched;
 def:=pg_get_functiondef('public.c4_swap_session_exercise_v3_pre_provenance_roundtrip(uuid,uuid,text,text[],boolean)'::regprocedure);
 IF md5(def)<>'818aaaaacf4f01b78f046aa8537e7844' THEN RAISE EXCEPTION 'Unexpected mutation source';END IF;
 patched:=replace(def,'v_tab_key text;','v_tab_key text; v_wod_rebase jsonb; v_wod_key text;');
 anchor:='    select value into v_applied_sub';
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'WOD rebase anchor';END IF;
 patched:=replace(patched,anchor,$rule$    if ws.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J' and ws.planning_context_json?'composer_player_progress_v1' then
      select public.composer_player_contract_key_v1(generated_workout,mechanic_json) into v_wod_key from public.workout_sessions where id=target.session_id;
      v_wod_rebase:=public.composer_player_progress_rebase_v1(target.session_id,v_wod_key);
      if coalesce(v_wod_rebase->>'status','') not in ('REBASED','UNCHANGED') then raise exception 'WOD_SWAP_PLAYER_REBASE_REFUSED';end if;
    end if;

$rule$||anchor);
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
   IF r#>>'{candidate,exercises,0,prescription,execution_side_mode}' IS DISTINCT FROM 'alternating' THEN RAISE EXCEPTION 'Mode lost %',ctx->>'mechanic_key';END IF;
   n_case:=n_case+1;
   u:=('00000000-0000-4000-8000-0000000489'||lpad(n_case::text,2,'0'))::uuid;
   PERFORM set_config('request.jwt.claim.sub','',true);
   INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-transverse-48-'||n_case||'@example.invalid',now(),now());
   INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
   PERFORM set_config('request.jwt.claim.sub',u::text,true);
   draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'wod_engine_version','C4_COMPOSER_V2','mechanic',jsonb_strip_nulls(jsonb_build_object('key',ctx->>'mechanic_key','variant_key',ctx->>'variant_key')),'duration_minutes',45,'environment_code','BOX','progression_intent','MAINTAIN','intent',jsonb_build_object('key','CONDITIONING','focus','Conditioning'),'architecture',jsonb_build_object('key','transverse-qa','blocks',jsonb_build_array(jsonb_build_object('type','WOD','minutes',12,'exercises',ctx->'exercises'))));
   preview:=public.week_composer_prescription_preview_v1(u,draft,eq);
   IF preview->>'status' IS DISTINCT FROM 'PREVIEW' OR preview#>>'{blocks,0,exercises,0,prescription_json,execution_side_mode}' IS DISTINCT FROM 'alternating' THEN RAISE EXCEPTION 'Preview lost mode % %',ctx->>'mechanic_key',preview;END IF;
   INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(u,0,current_date,'available',45,'Conditioning','MAINTAIN','{"w11":{}}') RETURNING id INTO item;
   PERFORM public.week_save_composer_draft_v1(u,item,draft);
   compiled:=public.week_compile_composer_day_j_v1(u,item,current_date,6,ARRAY['Aucune'],eq,'BOX');
   IF compiled->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Compile failed % %',ctx->>'mechanic_key',compiled;END IF;
   sid:=(compiled->>'session_id')::uuid;
   SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id='EX153';
   SELECT coalesce(generated_workout#>'{blocks,0,exercises,0,prescription_json}',generated_workout#>'{blocks,0,exercises,0,prescription}') INTO generated FROM public.workout_sessions WHERE id=sid;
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


