BEGIN;
CREATE TEMP TABLE qa_strength48(u uuid,sid uuid,se uuid,oldid text,newid text,oldpres jsonb,others jsonb,budget int) ON COMMIT DROP;
-- #48: narrowly allow an untouched future repetition station in the sequential Composer strength Player.
CREATE FUNCTION public.composer_strength_future_station_v1(p_block jsonb,p_progress jsonb,p_instance text,p_pres jsonb)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path TO 'public' AS $fn$
DECLARE e jsonb; oldp jsonb; rt jsonb:=p_progress->'strengthRuntime'; first_index int:=0; n int; found_target boolean:=false; idx int;
BEGIN
 IF p_block->>'block_key' IS DISTINCT FROM 'strength' OR p_block->>'mechanic' IS DISTINCT FROM 'SETS_REPS'
   OR jsonb_typeof(p_block->'exercises') IS DISTINCT FROM 'array' OR jsonb_typeof(rt->'index') IS DISTINCT FROM 'number'
   OR (rt->>'index')::numeric<0 OR trunc((rt->>'index')::numeric)<>(rt->>'index')::numeric
   OR (rt->>'index')::numeric>10000 OR p_progress#>>'{playerCursor,sessionExerciseId}'=p_instance
   OR coalesce(p_progress#>>'{timedRuntimes,strength,started}','false')='true'
   OR p_progress#>'{environmentPartialProgress,sessionExerciseIds}' ? p_instance THEN RETURN false;END IF;
 idx:=(rt->>'index')::int;
 IF EXISTS(SELECT 1 FROM jsonb_object_keys(coalesce(rt->'results','{}')) k WHERE split_part(k,':',1)=p_instance)
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(p_progress->'exercises','[]')) x WHERE x->>'sessionExerciseId'=p_instance
   AND (coalesce(x->>'status','pending')<>'pending' OR coalesce(x->>'userExecutionStatus','pending')<>'pending'
     OR (x->>'performanceActualJson') IS NOT NULL OR (x->>'repsCompleted') IS NOT NULL OR (x->>'durationSeconds') IS NOT NULL
     OR (x->>'distanceMeters') IS NOT NULL OR (x->>'rpe') IS NOT NULL))
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(p_progress#>array['strengthDrafts',p_instance,'sets'],'[]')) z WHERE z->>'done'='true')
 THEN RETURN false;END IF;
 -- Match the Player's stable :both keys. This first increment deliberately qualifies
 -- ordinary repetition sets and alternating repetition sets, not split-side/test/count units.
 FOR e IN SELECT value FROM jsonb_array_elements(p_block->'exercises') LOOP
   oldp:=coalesce(e->'prescription_json',e->'prescription');
   IF jsonb_typeof(oldp->'sets') IS DISTINCT FROM 'number' OR (oldp->>'sets')::numeric NOT BETWEEN 1 AND 100
     OR trunc((oldp->>'sets')::numeric)<>(oldp->>'sets')::numeric
     OR coalesce((oldp->>'execution_target_reps')::numeric,(oldp->>'reps_min')::numeric,0)<=0
     OR oldp?'test_attempts' OR coalesce(oldp->>'test_score_required','false')='true' OR oldp?'execution_target_count'
     OR (coalesce(oldp->>'execution_side_mode','') NOT IN ('','alternating'))
     OR (coalesce(oldp->>'execution_side_mode','')='' AND (oldp->>'reps_semantics'='per_side' OR oldp->>'duration_semantics'='per_side'))
     OR (oldp->>'execution_side_mode'='alternating' AND (coalesce(oldp->>'reps_semantics','') NOT IN ('total','per_side') OR coalesce((oldp->>'rest_between_sides_seconds')::numeric,0)>0))
     THEN RETURN false; END IF;
   n:=(oldp->>'sets')::int;
   IF e->>'session_exercise_id'=p_instance THEN
     IF found_target OR idx>=first_index OR jsonb_typeof(p_pres->'sets') IS DISTINCT FROM 'number' OR p_pres->'sets' IS DISTINCT FROM oldp->'sets'
       OR p_pres->'rest_seconds' IS DISTINCT FROM oldp->'rest_seconds'
       OR coalesce((p_pres->>'execution_target_reps')::numeric,(p_pres->>'reps_min')::numeric,0)<=0
       OR p_pres?'test_attempts' OR coalesce(p_pres->>'test_score_required','false')='true' OR p_pres?'execution_target_count'
       OR coalesce(p_pres->>'execution_side_mode','') NOT IN ('','alternating')
       OR (coalesce(p_pres->>'execution_side_mode','')='' AND (p_pres->>'reps_semantics'='per_side' OR p_pres->>'duration_semantics'='per_side'))
       OR (p_pres->>'execution_side_mode'='alternating' AND (coalesce(p_pres->>'reps_semantics','') NOT IN ('total','per_side') OR coalesce((p_pres->>'rest_between_sides_seconds')::numeric,0)>0))
       THEN RETURN false;END IF;
     found_target:=true;
   END IF;
   first_index:=first_index+n;
 END LOOP;
 RETURN found_target;
END $fn$;
DO $guard$
DECLARE def text; patched text; anchor text;
BEGIN
 def:=pg_get_functiondef('public.gym_strength_swap_candidate_v1(uuid,uuid,text,text[],text)'::regprocedure);
 IF md5(def)<>'6c9a2c0794e56e12279f54ac2469de11' THEN RAISE EXCEPTION 'Unexpected strength candidate';END IF;
 patched:=replace(def,'v_saved jsonb; v_progress jsonb;','v_saved jsonb; v_progress jsonb; v_partial boolean:=false;');
 patched:=replace(patched,$x$if v_structured and coalesce(target.user_execution_status,'pending')<>'pending' then$x$,$x$if v_structured and (coalesce(target.user_execution_status,'pending')<>'pending' OR coalesce(target.status,'pending')<>'pending') then$x$);
 anchor:=$x$        ))) then return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_REALIZED_BLOCK_PROTECTED','mutated',false);end if;$x$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Candidate progress anchor';END IF;
 patched:=replace(patched,anchor,$x$        ))) then v_partial:=true;end if;
      if v_progress#>'{strengthRuntime,index}' is not null and (coalesce((v_progress#>>'{strengthRuntime,index}')::numeric,0)>0 or v_progress#>>'{strengthRuntime,runningSince}' is not null or v_progress#>>'{strengthRuntime,actual}' is not null or nullif(v_progress#>>'{strengthRuntime,load}','') is not null or coalesce((v_progress#>>'{strengthRuntime,elapsedSeconds}')::numeric,0)>0 or v_progress#>>'{strengthRuntime,restUntil}' is not null) then v_partial:=true;end if;
      if v_progress#>'{environmentPartialProgress,sessionExerciseIds}' ? target.id::text then v_partial:=true;end if;$x$);
 anchor:=$x$    v_pres:=public.week_composer_manual_exercise_v1(v_candidate.id,v_pres,null,'STRENGTH',null);$x$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Candidate prescription anchor';END IF;
 patched:=replace(patched,anchor,anchor||$x$
    if v_partial and not public.composer_strength_future_station_v1(v_block,v_progress,target.id::text,v_pres) then
      return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_REALIZED_BLOCK_PROTECTED','mutated',false);
    end if;$x$);
 EXECUTE patched;

 def:=pg_get_functiondef('public.composer_player_progress_rebase_v1(uuid,text)'::regprocedure);
 IF md5(def)<>'0767c375dbb58c321711fb6112c9bc0b' THEN RAISE EXCEPTION 'Unexpected rebase source';END IF;
 patched:=replace(def,'newp jsonb; result jsonb;','newp jsonb; result jsonb; partial_strength boolean:=false; changed_instance text; changed_pres jsonb; n_changed int;');
 anchor:=$x$     return jsonb_build_object('status','INCOMPATIBLE_REALIZED_WORK');
   end if;
 end loop;
 select jsonb_agg$x$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Rebase protection anchor';END IF;
 patched:=replace(patched,anchor,$x$     -- Only a single future strength station may change. The rest of the block
     -- (including station order and all timing/protocol fields except recalculated time estimates) remains identical.
     if oldblock->>'block_key'='strength' and b is not null
       and (oldblock-'exercises')#-'{mechanic_json,parameters,time}'=(b-'exercises')#-'{mechanic_json,parameters,time}'
       and jsonb_array_length(oldblock->'exercises')=jsonb_array_length(b->'exercises') then
       select count(*) filter(where o.value is distinct from z.value),min(o.value->>'session_exercise_id') filter(where o.value is distinct from z.value)
       into n_changed,changed_instance from jsonb_array_elements(oldblock->'exercises') with ordinality o(value,ord)
       join jsonb_array_elements(b->'exercises') with ordinality z(value,ord) using(ord);
       select coalesce(z->'prescription_json',z->'prescription') into changed_pres from jsonb_array_elements(b->'exercises') z where z->>'session_exercise_id'=changed_instance;
       if n_changed=1 AND changed_instance is not null AND NOT (changed_instance=any(protected))
          AND public.composer_strength_future_station_v1(oldblock,p,changed_instance,changed_pres)
          AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(oldblock->'exercises') with ordinality o(value,ord) join jsonb_array_elements(b->'exercises') with ordinality z(value,ord) using(ord) WHERE o.value->>'session_exercise_id' IS DISTINCT FROM z.value->>'session_exercise_id') then
         partial_strength:=true; continue;
       end if;
     end if;
     return jsonb_build_object('status','INCOMPATIBLE_REALIZED_WORK');
   end if;
 end loop;
 select jsonb_agg$x$);
 patched:=replace(patched,$x$if b is distinct from oldblock and exists(select 1 from jsonb_array_elements(stored->'contract_instances') e
      where e->>'block_key'=oldblock->>'block_key' and e->>'id'=any(protected)) then$x$,$x$if b is distinct from oldblock and (exists(select 1 from jsonb_array_elements(stored->'contract_instances') e
      where e->>'block_key'=oldblock->>'block_key' and e->>'id'=any(protected)) OR (oldblock->>'block_key'='strength' and
        (coalesce((p#>>'{strengthRuntime,index}')::numeric,0)>0 OR p#>>'{strengthRuntime,runningSince}' is not null OR p#>>'{strengthRuntime,actual}' is not null OR nullif(p#>>'{strengthRuntime,load}','') is not null OR coalesce((p#>>'{strengthRuntime,elapsedSeconds}')::numeric,0)>0 OR p#>>'{strengthRuntime,restUntil}' is not null))) then$x$);
 patched:=replace(patched,$x$if oldblock->>'block_key'='strength' then newp:=jsonb_set(newp,'{strengthRuntime}','null'); end if;$x$,$x$if oldblock->>'block_key'='strength' and not partial_strength then newp:=jsonb_set(newp,'{strengthRuntime}','null'); end if;$x$);
 EXECUTE patched;
END $guard$;

DO $fixture$
DECLARE u uuid; eq text[]; draft jsonb; it uuid; co jsonb; sid uuid; se uuid; i int; oldid text; newid text; prev jsonb; selected jsonb; t int; strength jsonb; v_budget int; report jsonb:='[]'; decision jsonb;
BEGIN
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 FOR i IN 1..11 LOOP
  u:=('00000000-0000-4000-8000-0000000493'||lpad(i::text,2,'0'))::uuid;
  PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-strength48-'||i||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  INSERT INTO public.user_equipment_inventory(user_id,equipment_id,inventory_mode,quantity,load_kg) VALUES(u,'E03','fixed_load',2,8);
  oldid:=(ARRAY['GYM008','GYM021'])[1+mod(i-1,2)];newid:=(ARRAY['EX586','EX587'])[1+mod(i-1,2)];
  selected:=jsonb_build_array(jsonb_build_object('id',oldid),jsonb_build_object('id','GYM009'),jsonb_build_object('id','GYM010'));
  IF i>=7 THEN selected:=jsonb_build_array(jsonb_build_object('id','GYM009'),jsonb_build_object('id','GYM010'),jsonb_build_object('id',oldid));END IF;
  v_budget:=NULL;
  FOR t IN (CASE WHEN i IN (3,4) THEN 11 ELSE 13 END)..35 LOOP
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
  IF x.budget=11 OR case_no IN (6,8,9,11) THEN
   IF r->>'status' IS DISTINCT FROM 'NO_SAFE_SWAP' OR r->>'reason' IS DISTINCT FROM (CASE WHEN case_no IN (6,8,9,11) THEN 'STRENGTH_SWAP_REALIZED_BLOCK_PROTECTED' ELSE 'STRENGTH_SWAP_DOSE_NOT_FEASIBLE' END) THEN RAISE EXCEPTION 'Tight budget not refused %',r->>'status';END IF;
   r:=public.c4_swap_session_exercise_v3(x.u,x.se,'equivalent',exclusions,false);
   IF r->>'status' IS DISTINCT FROM 'NO_SAFE_SWAP' OR (SELECT to_jsonb(w) FROM public.workout_session_exercises w WHERE id=x.se) IS DISTINCT FROM oldrow OR (SELECT generated_workout FROM public.workout_sessions WHERE id=x.sid) IS DISTINCT FROM oldblock OR (SELECT planning_context_json->'composer_player_progress_v1' FROM public.workout_sessions WHERE id=x.sid) IS DISTINCT FROM progress_before OR EXISTS(SELECT 1 FROM public.workout_session_swap_history WHERE session_exercise_id=x.se) THEN RAISE EXCEPTION 'Rejected swap mutated session';END IF;
   report:=report||jsonb_build_array(jsonb_build_object('from',x.oldid,'to',x.newid,'budget',x.budget,'status','REFUSED_AS_EXPECTED','reason',r->>'reason'));
   CONTINUE;
  END IF;
  IF av#>>'{item,available}' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'No availability';END IF;
  time_before:=r->'block_time';
  pr:=r#>'{substitute,prescription_json}';
  IF r->>'status' IS DISTINCT FROM 'AVAILABLE' OR r->>'new_exercise_id' IS DISTINCT FROM x.newid OR NOT pr @> '{"execution_side_mode":"alternating","reps_semantics":"per_side","load_scope":"per_implement"}' OR pr?'load_kg' OR pr->'sets' IS DISTINCT FROM x.oldpres->'sets' OR pr->'rest_seconds' IS DISTINCT FROM x.oldpres->'rest_seconds' THEN RAISE EXCEPTION 'Preview invalid %',r;END IF;
  r:=public.c4_swap_session_exercise_v3(x.u,x.se,'equivalent',exclusions,false);
  IF r->>'status' IS DISTINCT FROM 'APPLIED' OR r->>'new_exercise_id' IS DISTINCT FROM x.newid THEN RAISE EXCEPTION 'Apply failed %',r;END IF;
  SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE id=x.se AND exercise_id=x.newid;
  SELECT coalesce(e->'prescription_json',e->'prescription') INTO gen FROM public.workout_sessions ws CROSS JOIN LATERAL jsonb_array_elements(ws.generated_workout->'blocks') b CROSS JOIN LATERAL jsonb_array_elements(b->'exercises') e WHERE ws.id=x.sid AND e->>'session_exercise_id'=x.se::text;
  IF stored IS DISTINCT FROM pr OR gen IS DISTINCT FROM pr THEN RAISE EXCEPTION 'Transport mismatch';END IF;
  IF (SELECT generated_workout#>'{blocks,0,mechanic_json,parameters,time}' FROM public.workout_sessions WHERE id=x.sid) IS DISTINCT FROM time_before OR (time_before->>'prescribed_seconds')::numeric>x.budget*60 THEN RAISE EXCEPTION 'Budget metadata mismatch';END IF;
  IF (SELECT jsonb_agg(e ORDER BY e->>'session_exercise_id') FROM public.workout_sessions s CROSS JOIN LATERAL jsonb_array_elements(s.generated_workout#>'{blocks,0,exercises}') e WHERE s.id=x.sid AND e->>'session_exercise_id'<>x.se::text) IS DISTINCT FROM (SELECT jsonb_agg(e ORDER BY e->>'session_exercise_id') FROM jsonb_array_elements(oldblock#>'{blocks,0,exercises}') e WHERE e->>'session_exercise_id'<>x.se::text) THEN RAISE EXCEPTION 'Other JSON station modified';END IF;
  IF (SELECT coalesce(jsonb_agg(to_jsonb(o) ORDER BY o.id),'[]') FROM public.workout_session_exercises o WHERE o.session_id=x.sid AND o.id<>x.se) IS DISTINCT FROM x.others THEN RAISE EXCEPTION 'Other rows changed';END IF;
  IF case_no IN (5,7,10) THEN player:=public.composer_player_progress_read_v1(x.sid); IF player->>'status'<>'READY' OR (player->>'revision')::int<>2 THEN RAISE EXCEPTION 'Player rebase missing %',player->>'status';END IF;IF case_no IN (7,10) AND player#>'{progress,strengthRuntime}' IS DISTINCT FROM progress->'strengthRuntime' THEN RAISE EXCEPTION 'Realized runtime lost';END IF;END IF;
  av:=public.get_workout_swap_availability_for_exercise_v1(x.se);
  IF av#>>'{item,can_undo}' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Undo availability missing %',av;END IF;
  r:=public.c4_swap_session_exercise_v3(x.u,x.se,'equivalent',ARRAY[]::text[],true);
  IF r->>'status' IS DISTINCT FROM 'APPLIED' OR r->>'new_exercise_id' IS DISTINCT FROM x.oldid THEN RAISE EXCEPTION 'Undo failed %',r;END IF;
  SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE id=x.se AND exercise_id=x.oldid;
  IF stored->'sets' IS DISTINCT FROM x.oldpres->'sets' OR stored->'rest_seconds' IS DISTINCT FROM x.oldpres->'rest_seconds' THEN RAISE EXCEPTION 'Undo structure drift';END IF;
  IF (SELECT coalesce(jsonb_agg(to_jsonb(o) ORDER BY o.id),'[]') FROM public.workout_session_exercises o WHERE o.session_id=x.sid AND o.id<>x.se) IS DISTINCT FROM x.others THEN RAISE EXCEPTION 'Other rows changed';END IF;
  IF case_no=5 THEN player:=public.composer_player_progress_read_v1(x.sid); IF player->>'status'<>'READY' OR (player->>'revision')::int<>3 THEN RAISE EXCEPTION 'Player undo rebase missing';END IF;IF case_no IN (7,10) AND player#>'{progress,strengthRuntime}' IS DISTINCT FROM progress->'strengthRuntime' THEN RAISE EXCEPTION 'Undo lost realized runtime';END IF;END IF;
  after_evidence:=jsonb_build_object('logs',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.id),'[]') FROM public.exercise_logs z WHERE z.user_id=x.u),'capabilities',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.exercise_id),'[]') FROM public.user_exercise_capabilities z WHERE z.user_id=x.u),'progress',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.exercise_id),'[]') FROM public.user_exercise_progress z WHERE z.user_id=x.u));
  IF evidence IS DISTINCT FROM after_evidence THEN RAISE EXCEPTION 'Swap created sport evidence';END IF;
  report:=report||jsonb_build_array(jsonb_build_object('from',x.oldid,'to',x.newid,'time',time_before->'prescribed_seconds','sets',pr->'sets','rest',pr->'rest_seconds','reps',pr->'reps_min','scope',pr->'load_scope','budget',x.budget,'status','PASS','started',case_no IN (5,7,10),'partial',case_no IN (7,10)));
 END LOOP;
 IF has_function_privilege('anon','public.gym_strength_swap_candidate_v1(uuid,uuid,text,text[],text)','EXECUTE') OR has_function_privilege('anon','public.gym_swap_session_exercise_v1(uuid,uuid,text,text[],boolean)','EXECUTE') OR NOT has_function_privilege('authenticated','public.gym_swap_session_exercise_v1(uuid,uuid,text,text[],boolean)','EXECUTE') THEN RAISE EXCEPTION 'Invalid execution grants';END IF;
 PERFORM set_config('qa.report',report::text,true);
END $test$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;