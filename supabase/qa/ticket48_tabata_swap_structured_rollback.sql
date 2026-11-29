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
  IF prev->>'status' IS DISTINCT FROM 'AVAILABLE' OR prev#>>'{substitute,prescription_json,source}'='w11_composer_day_j_v1' THEN RAISE EXCEPTION 'Baseline not reproduced %',prev;END IF;
  INSERT INTO qa_tab48 VALUES(u,sid,se,oldid,newid,oldpres,(SELECT coalesce(jsonb_agg(to_jsonb(w) ORDER BY w.id),'[]') FROM public.workout_session_exercises w WHERE w.session_id=sid AND w.id<>se));
 END LOOP;
END $fixture$;
-- #48: fixed interval is the dose authority in structured Composer Tabata.
DO $guard$
DECLARE def text; patched text; anchor text;
BEGIN
 def:=pg_get_functiondef('public.c4_non_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure);
 IF md5(def)<>'7e89704dcc8608cbdcddaf982161e7ee' THEN RAISE EXCEPTION 'Unexpected non-WOD swap source';END IF;
 patched:=replace(def,'v_other_pres jsonb;','v_other_pres jsonb; v_tab_block jsonb; v_tab_protocol jsonb; v_saved jsonb; v_progress jsonb;');
 anchor:='  -- Structured automatic Composer warm-up only; authored and legacy blocks are unchanged.';
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Tabata anchor';END IF;
 patched:=replace(patched,anchor,$rule$  if v_block_key='tabata' and target.prescription_json->>'source'='w11_composer_day_j_v1' and target.prescription_json->>'finalized'='true' then
    select b into v_tab_block from jsonb_array_elements(coalesce(ws.generated_workout->'blocks','[]')) b where b->>'block_key'='tabata' limit 1;
    v_tab_protocol:=target.prescription_json->'protocol';
    if v_tab_block->>'mechanic' is distinct from 'TABATA' or v_block_minutes<>4
      or not coalesce(v_tab_protocol @> '{"rounds":8,"work_seconds":20,"rest_seconds":10}',false)
      or not coalesce(v_tab_block#>'{mechanic_json,parameters}' @> '{"rounds":8,"work_seconds":20,"rest_seconds":10,"exercise_count":2}',false)
      or not public.exercise_environment_eligible_v1(v_candidate.id,ws.planned_environment_code)
      or (select count(*) from public.workout_session_exercises where session_id=target.session_id and block_key='tabata')<>2 then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','TABATA_SWAP_PROTOCOL_UNAVAILABLE','session_exercise_id',p_session_exercise_id);
    end if;
    v_saved:=ws.planning_context_json->'composer_player_progress_v1'; v_progress:=v_saved->'progress';
    if exists(select 1 from public.workout_session_exercises where session_id=target.session_id and block_key='tabata' and user_execution_status<>'pending')
      or coalesce(v_progress#>>'{tabataRuntime,started}','false')='true'
      or coalesce(v_progress#>>'{timedRuntimes,tabata,started}','false')='true'
      or exists(select 1 from jsonb_array_elements(coalesce(v_progress->'exercises','[]')) e join public.workout_session_exercises w on w.id::text=e->>'sessionExerciseId' where w.session_id=target.session_id and w.block_key='tabata' and (e->>'status'<>'pending' or e->>'userExecutionStatus'<>'pending')) then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','TABATA_SWAP_REALIZED_BLOCK_PROTECTED','session_exercise_id',p_session_exercise_id);
    end if;
    if v_saved is not null and (v_saved->>'contract_key' is distinct from public.composer_player_contract_key_v1(ws.generated_workout,ws.mechanic_json) or jsonb_typeof(v_saved->'contract_instances') is distinct from 'array') then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','TABATA_SWAP_PROGRESS_CONTRACT_CHANGED','session_exercise_id',p_session_exercise_id);
    end if;
    -- The compiler uses a fixed effort window, not C2 repetition targets or a second per-side timer.
    v_unit:=public.c2_solver_prescription(p_user_id,v_candidate.id,'{}'::jsonb,'TABATA',ws.progression_intent,v_inventory);
    v_pres:=jsonb_build_object('source','w11_composer_day_j_v1','finalized',true,'tracking_modes',coalesce(to_jsonb(v_candidate.tracking_modes),'[]'::jsonb),
      'target_rpe_min',v_unit->'target_rpe_min','target_rpe_max',v_unit->'target_rpe_max','solver_reference',v_unit,
      'duration_budget_minutes',v_block_minutes,'mechanic','TABATA','protocol',v_tab_protocol,'duration_seconds',v_tab_protocol->'work_seconds','text',target.prescription_json->'text');
  end if;

$rule$||anchor);
 anchor:='  select coalesce(jsonb_build_object(''source'',''user_exercise_coach_state''';
 patched:=replace(patched,anchor,$rule$  if v_block_key='tabata' and v_pres->>'source'='w11_composer_day_j_v1' then
    v_expected:=v_pres||jsonb_build_object('block_key','tabata','core_only',true);
  end if;

$rule$||anchor);
 EXECUTE patched;
 def:=pg_get_functiondef('public.c4_swap_session_exercise_v3_pre_provenance_roundtrip(uuid,uuid,text,text[],boolean)'::regprocedure);
 IF md5(def)<>'eeb7015368dc95acc6406755a76688aa' THEN RAISE EXCEPTION 'Unexpected mutation source';END IF;
 patched:=replace(def,'  v_manual_history_used boolean:=false;','  v_manual_history_used boolean:=false; v_tab_rebase jsonb; v_tab_key text;');
 anchor:='    v_result:=jsonb_build_object(''status'',''APPLIED'',''session_id'',target.session_id,''session_exercise_id'',p_session_exercise_id,''block_key'',v_block_key,''exercises'',jsonb_build_array(v_sub));';
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Tabata rebase anchor';END IF;
 patched:=replace(patched,anchor,$rule$    if v_block_key='tabata' and v_pres->>'source'='w11_composer_day_j_v1' and ws.planning_context_json?'composer_player_progress_v1' then
      select public.composer_player_contract_key_v1(generated_workout,mechanic_json) into v_tab_key from public.workout_sessions where id=target.session_id;
      v_tab_rebase:=public.composer_player_progress_rebase_v1(target.session_id,v_tab_key);
      if coalesce(v_tab_rebase->>'status','') not in ('REBASED','UNCHANGED') then raise exception 'TABATA_SWAP_PLAYER_REBASE_REFUSED';end if;
    end if;
$rule$||anchor);
 EXECUTE patched;
END $guard$;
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