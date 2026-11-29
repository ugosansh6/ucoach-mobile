BEGIN;
CREATE TEMP TABLE qa_strength48(u uuid,sid uuid,se uuid,oldid text,newid text,oldpres jsonb,others jsonb,budget int) ON COMMIT DROP;
DO $fixture$
DECLARE u uuid; eq text[]; draft jsonb; it uuid; co jsonb; sid uuid; se uuid; i int; oldid text; newid text; prev jsonb; selected jsonb; t int; strength jsonb; v_budget int; report jsonb:='[]'; decision jsonb;
BEGIN
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 FOR i IN 1..6 LOOP
  u:=('00000000-0000-4000-8000-0000000489'||lpad(i::text,2,'0'))::uuid;
  PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-strength48-'||i||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  INSERT INTO public.user_equipment_inventory(user_id,equipment_id,inventory_mode,quantity,load_kg) VALUES(u,'E03','fixed_load',2,8);
  oldid:=(ARRAY['GYM008','GYM021'])[1+mod(i-1,2)];newid:=(ARRAY['EX586','EX587'])[1+mod(i-1,2)];
  selected:=jsonb_build_array(jsonb_build_object('id',oldid),jsonb_build_object('id','GYM009'),jsonb_build_object('id','GYM010'));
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
  IF prev->>'status' IS DISTINCT FROM 'NOT_SUPPORTED' OR prev->>'reason' IS DISTINCT FROM 'GYM_STRENGTH_SWAP_REQUIRES_GYM_STRENGTH_INSTANCE' THEN RAISE EXCEPTION 'Baseline differs %',prev->>'status';END IF;
  INSERT INTO qa_strength48 SELECT u,sid,se,oldid,newid,w.prescription_json,(SELECT coalesce(jsonb_agg(to_jsonb(o) ORDER BY o.id),'[]') FROM public.workout_session_exercises o WHERE o.session_id=sid AND o.id<>se),v_budget FROM public.workout_session_exercises w WHERE w.id=se;
 END LOOP;
 PERFORM set_config('qa.report',report::text,true);
END $fixture$;
-- #48: route automatic structured GYM Composer strength blocks through the existing swap.
CREATE FUNCTION public.gym_composer_strength_swap_route_v1(p_env text,p_block text,p_decision jsonb,p_pres jsonb)
RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path TO 'public' AS $$
 SELECT coalesce(upper(p_env)='GYM' AND lower(p_block)='strength'
 AND p_decision->>'source'='w11_composer_day_j_v1' AND p_decision->>'original_block_type'='STRENGTH'
 AND p_pres->>'source'='w11_composer_day_j_v1' AND p_pres->>'finalized'='true'
 AND NOT (p_pres?'manual_dose'),false)
$$;
DO $guard$
DECLARE def text; patched text; anchor text; n text;
BEGIN
 def:=pg_get_functiondef('public.gym_strength_swap_candidate_v1(uuid,uuid,text,text[],text)'::regprocedure);
 IF md5(def)<>'59d2f7dfd52432f314dbd433e360a468' THEN RAISE EXCEPTION 'Unexpected strength candidate';END IF;
 patched:=replace(def,'  v_sets int;','  v_sets int; v_structured boolean; v_rest int; v_budget int; v_solver jsonb; v_block jsonb; v_rows jsonb; v_row record; v_timing jsonb; v_scalar jsonb; v_unit jsonb; v_est jsonb; v_actual_total numeric; v_active numeric; v_time jsonb; n text; v_saved jsonb; v_progress jsonb;');
 anchor:=$a$  if upper(coalesce(ws.planned_environment_code,'')) <> 'GYM'
     or upper(coalesce(target.solver_decision_json->>'module_code','')) <> 'STRENGTH' then$a$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Candidate route anchor';END IF;
 patched:=replace(patched,anchor,$a$  v_structured:=public.gym_composer_strength_swap_route_v1(ws.planned_environment_code,target.block_key,target.solver_decision_json,target.prescription_json);
  if v_structured and (auth.uid() is distinct from p_user_id or auth.uid() is null) then
    raise exception 'Forbidden user' using errcode='42501';
  end if;
  if v_structured and coalesce(target.user_execution_status,'pending')<>'pending' then
    return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_ALREADY_EXECUTED','mutated',false);
  end if;
  -- Match the existing Player rebase protection: do not invalidate realized strength work.
  if v_structured then
    v_saved:=ws.planning_context_json->'composer_player_progress_v1';
    if v_saved is not null then
      v_progress:=v_saved->'progress';
      if v_saved->>'contract_key' is distinct from public.composer_player_contract_key_v1(ws.generated_workout,ws.mechanic_json)
        or jsonb_typeof(v_saved->'contract_instances') is distinct from 'array' then
        return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_PROGRESS_CONTRACT_CHANGED','mutated',false);
      end if;
      if exists(select 1 from public.workout_session_exercises used where used.session_id=target.session_id and used.block_key='strength'
        and (used.user_execution_status<>'pending' or used.id::text in (
          select e->>'sessionExerciseId' from jsonb_array_elements(coalesce(v_progress->'exercises','[]')) e where e->>'status'<>'pending'
            or e->>'userExecutionStatus'<>'pending' or (jsonb_typeof(e#>'{performanceActualJson,gym_sets}')='array' and jsonb_array_length(e#>'{performanceActualJson,gym_sets}')>0)
          union select k from jsonb_each(coalesce(v_progress->'strengthDrafts','{}')) d(k,v) where exists(select 1 from jsonb_array_elements(coalesce(v->'sets','[]')) z where z->>'done'='true')
          union select split_part(k,':',1) from jsonb_object_keys(coalesce(v_progress#>'{strengthRuntime,results}','{}')) k
          union select v_progress#>>'{playerCursor,sessionExerciseId}' where v_progress#>>'{strengthRuntime,runningSince}' is not null
        ))) then return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_REALIZED_BLOCK_PROTECTED','mutated',false);end if;
    end if;
  end if;
  if not v_structured and (upper(coalesce(ws.planned_environment_code,'')) <> 'GYM'
     or upper(coalesce(target.solver_decision_json->>'module_code','')) <> 'STRENGTH') then$a$);
 patched:=replace(patched,$a$and upper(coalesce(used.solver_decision_json->>'module_code',''))='STRENGTH'$a$,$a$and (upper(coalesce(used.solver_decision_json->>'module_code',''))='STRENGTH' or (v_structured and used.block_key='strength'))$a$);
 anchor:=$a$  select coalesce(
    jsonb_build_object(
      'source','user_exercise_coach_state',$a$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Candidate fit anchor';END IF;
 patched:=replace(patched,anchor,$a$  if v_structured then
    select b into v_block from jsonb_array_elements(coalesce(ws.generated_workout->'blocks','[]')) b where b->>'block_key'='strength' limit 1;
    v_budget:=nullif(v_block->>'duration_minutes','')::int;
    v_rest:=nullif(target.prescription_json->>'rest_seconds','')::int;
    if v_block->>'mechanic' is distinct from 'SETS_REPS' or v_sets is null or v_sets<1 or v_rest is null or v_rest<0 or v_budget is null or v_budget<1 then
      return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_SLOT_UNAVAILABLE','mutated',false);
    end if;
    v_solver:=public.c2_solver_prescription(p_user_id,v_candidate.id,
      public.build_session_stimulus_target(coalesce(ws.focus,'Strength'),ws.duration_minutes,coalesce(ws.readiness,'normal'),ws.target_region,coalesce(ws.progression_intent,'MAINTAIN'),'c1-default'),
      'STRENGTH',ws.progression_intent,v_inventory);
    v_pres:=jsonb_strip_nulls(jsonb_build_object('source','w11_composer_day_j_v1','finalized',true,'solver_reference',v_solver,
      'tracking_modes',v_solver->'tracking_modes','target_rpe_min',v_solver->'target_rpe_min','target_rpe_max',v_solver->'target_rpe_max',
      'duration_budget_minutes',v_budget,'sets',v_sets,'rest_seconds',v_rest,'reps_semantics',coalesce(v_solver->>'reps_semantics','total'),
      'execution_side_mode',v_solver->'execution_side_mode','execution_side',v_solver->'execution_side','rest_between_sides_seconds',v_solver->'rest_between_sides_seconds',
      'load_scope',v_solver->'load_scope','load_kg',v_solver->'load_kg','band_resistance_label',v_solver->'band_resistance_label'));
    if jsonb_typeof(v_solver->'reps_min')='number' and (v_solver->>'reps_min')::numeric>0 then
      v_pres:=v_pres||jsonb_build_object('reps_min',v_solver->'reps_min','reps_max',v_solver->'reps_min');
    elsif jsonb_typeof(v_solver->'duration_seconds_min')='number' and (v_solver->>'duration_seconds_min')::numeric>0 then
      v_pres:=v_pres||jsonb_strip_nulls(jsonb_build_object('duration_seconds',v_solver->'duration_seconds_min','duration_semantics',v_solver->'duration_semantics'));
    elsif jsonb_typeof(v_solver->'distance_meters_min')='number' and (v_solver->>'distance_meters_min')::numeric>0 then
      v_pres:=v_pres||jsonb_strip_nulls(jsonb_build_object('distance_meters',v_solver->'distance_meters_min','distance_semantics',v_solver->'distance_semantics'));
    else return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_DOSE_UNAVAILABLE','mutated',false);end if;
    v_pres:=public.week_composer_manual_exercise_v1(v_candidate.id,v_pres,null,'STRENGTH',null);
    v_scalar:=v_pres;
    if v_scalar?'duration_seconds' then v_scalar:=v_scalar||jsonb_build_object('duration_seconds_min',v_scalar->'duration_seconds','duration_seconds_max',v_scalar->'duration_seconds');end if;
    if v_scalar?'distance_meters' then v_scalar:=v_scalar||jsonb_build_object('distance_meters_min',v_scalar->'distance_meters','distance_meters_max',v_scalar->'distance_meters');end if;
    v_pres:=v_pres||jsonb_build_object('text',v_sets||' × '||public.c4_prescription_text(v_scalar)||case when v_scalar->>'duration_semantics'='per_side' or v_scalar->>'distance_semantics'='per_side' then ' par côté' else '' end);
    -- Reuse C3 and the common elapsed engine on a timing-only copy of the actual block.
    v_rows:='[]';
    for v_row in select id,exercise_id,prescription_json from public.workout_session_exercises where session_id=target.session_id and block_key='strength' order by position loop
      v_timing:=case when v_row.id=target.id then v_pres else v_row.prescription_json end;
      n:=case when v_row.id=target.id then v_candidate.id else v_row.exercise_id end;
      if jsonb_typeof(v_timing->'sets') is distinct from 'number' or (v_timing->>'sets')::int<1 then return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_SLOT_UNAVAILABLE','mutated',false);end if;
      v_scalar:=v_timing;
      if jsonb_typeof(v_scalar->'execution_target_reps')='number' then v_scalar:=v_scalar||jsonb_build_object('reps_min',v_scalar->'execution_target_reps','reps_max',v_scalar->'execution_target_reps');end if;
      if jsonb_typeof(v_scalar->'duration_seconds')='number' then v_scalar:=v_scalar||jsonb_build_object('duration_seconds_min',v_scalar->'duration_seconds','duration_seconds_max',v_scalar->'duration_seconds');end if;
      if jsonb_typeof(v_scalar->'distance_meters')='number' then v_scalar:=v_scalar||jsonb_build_object('distance_meters_min',v_scalar->'distance_meters','distance_meters_max',v_scalar->'distance_meters');end if;
      v_unit:=public.c3_unit_estimate(n,v_scalar,'c3-sim-default');
      v_est:=public.ugerod_estimate_block_elapsed_v1(jsonb_build_object('block_key','strength','mechanic','SETS_REPS','exercises',jsonb_build_array(jsonb_build_object('exercise_id',n,'prescription',v_timing))));
      v_active:=greatest((v_unit->>'estimated_active_work_seconds')::numeric,(v_est->>'active_seconds')::numeric/(v_timing->>'sets')::int);
      v_timing:=v_timing||jsonb_build_object('duration_seconds',v_active);
      v_rows:=v_rows||jsonb_build_array(jsonb_build_object('exercise_id',n,'prescription',v_timing));
    end loop;
    v_est:=public.ugerod_estimate_block_elapsed_v1(v_block||jsonb_build_object('exercises',v_rows));
    v_actual_total:=coalesce((v_est->>'active_seconds')::numeric,0)+coalesce((v_est->>'rest_seconds')::numeric,0)+coalesce((v_est->>'setup_seconds')::numeric,0)+coalesce((v_est->>'transition_seconds')::numeric,0)+coalesce((v_est->>'load_adjustment_seconds')::numeric,0);
    if v_actual_total>v_budget*60 then return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_DOSE_NOT_FEASIBLE','mutated',false);end if;
    v_time:=jsonb_build_object('budget_seconds',v_budget*60,'prescribed_seconds',v_actual_total,'utilization_percent',round(v_actual_total/(v_budget*60)*100,2),
      'duration_is_maximum_not_fill_target',true,'components',jsonb_build_object('active',v_est->'active_seconds','rest',v_est->'rest_seconds','setup',v_est->'setup_seconds','transitions',v_est->'transition_seconds','load_adjustment',v_est->'load_adjustment_seconds'));
  end if;

$a$||anchor);
 patched:=replace(patched,$a$    'version','gym-strength-swap-candidate-v1'
  );$a$,$a$    'version','gym-strength-swap-candidate-v1'
  )||case when v_structured then jsonb_build_object('structured_composer',true,'block_time',v_time) else '{}'::jsonb end;$a$);
 IF patched=def OR patched NOT LIKE '%v_structured boolean;%' THEN RAISE EXCEPTION 'Candidate patch missing';END IF;
 EXECUTE patched;
 FOR n IN SELECT unnest(ARRAY['get_workout_swap_availability(uuid)','get_workout_swap_availability_for_exercise_v1(uuid)']) LOOP
  def:=pg_get_functiondef(('public.'||n)::regprocedure);
  IF md5(def) IS DISTINCT FROM (CASE WHEN n='get_workout_swap_availability(uuid)' THEN '7a0032777a56943a5f855ded4641338c' ELSE 'eeb33385a8384168e09a293c694ebae7' END) THEN RAISE EXCEPTION 'Availability source %',n;END IF;
  patched:=replace(def,'exercise_id,solver_decision_json','exercise_id,solver_decision_json,prescription_json');
  patched:=replace(patched,'wse.exercise_id,wse.solver_decision_json','wse.exercise_id,wse.solver_decision_json,wse.prescription_json');
  anchor:=$a$and upper(coalesce(r.solver_decision_json->>'module_code',''))='STRENGTH';$a$;
  IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Availability anchor';END IF;
  patched:=replace(patched,anchor,$a$and (upper(coalesce(r.solver_decision_json->>'module_code',''))='STRENGTH'
      or public.gym_composer_strength_swap_route_v1(v_session.planned_environment_code,r.block_key,r.solver_decision_json,r.prescription_json));$a$);
  EXECUTE patched;
 END LOOP;
 def:=pg_get_functiondef('public.gym_swap_session_exercise_v1(uuid,uuid,text,text[],boolean)'::regprocedure);
 IF md5(def)<>'bee5c4855610e2a9d347a7690dc07534' THEN RAISE EXCEPTION 'Gym apply source';END IF;
 patched:=replace(def,$a$      expected_rpe_min=nullif(v_pres->>'target_rpe_min','')::numeric,$a$,$a$      expected_outcome_json=case when v_preview->>'structured_composer'='true' then v_pres else expected_outcome_json end,
      expected_rpe_min=nullif(v_pres->>'target_rpe_min','')::numeric,$a$);
 patched:=replace(patched,$a$          jsonb_set(
            b,
            '{exercises}',$a$,$a$          jsonb_set(
            case when v_preview->>'structured_composer'='true' then jsonb_set(b,'{mechanic_json,parameters,time}',v_preview->'block_time',true) else b end,
            '{exercises}',$a$);
 patched:=replace(patched,$a$  if not public.c4_session_block_functionally_coherent_v1(target.session_id,'wod') then$a$,$a$  if not public.c4_session_block_functionally_coherent_v1(target.session_id,case when v_preview->>'structured_composer'='true' then 'strength' else 'wod' end) then$a$);
 -- Reuse the existing atomic Player rebase; a failed rebase rolls back the swap.
 patched:=replace(patched,'  v_blocks jsonb;','  v_blocks jsonb; v_rebase jsonb; v_key text;');
 anchor:=$a$  if p_undo then
    update public.workout_session_swap_history$a$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Rebase anchor';END IF;
 patched:=replace(patched,anchor,$a$  if v_preview->>'structured_composer'='true' and ws.planning_context_json?'composer_player_progress_v1' then
    select public.composer_player_contract_key_v1(generated_workout,mechanic_json) into v_key from public.workout_sessions where id=target.session_id;
    v_rebase:=public.composer_player_progress_rebase_v1(target.session_id,v_key);
    if coalesce(v_rebase->>'status','') not in ('REBASED','UNCHANGED') then raise exception 'STRENGTH_SWAP_PLAYER_REBASE_REFUSED';end if;
  end if;

$a$||anchor);
 EXECUTE patched;
 def:=pg_get_functiondef('public.c4_swap_session_exercise_v3(uuid,uuid,text,text[],boolean)'::regprocedure);
 IF md5(def)<>'fae0427116f0466aa68f73e34c679f28' THEN RAISE EXCEPTION 'Unified apply source';END IF;
 patched:=replace(def,'select wse.id,wse.session_id,wse.exercise_id,wse.selection_provenance','select wse.id,wse.session_id,wse.exercise_id,wse.selection_provenance,wse.block_key,wse.solver_decision_json,wse.prescription_json,ws.planned_environment_code');
 anchor:=$a$  v_result:=public.c4_swap_session_exercise_v3_pre_provenance_roundtrip(
    p_user_id,p_session_exercise_id,p_direction,p_excluded_exercise_ids,p_undo
  );$a$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Unified route anchor';END IF;
 patched:=replace(patched,anchor,$a$  if public.gym_composer_strength_swap_route_v1(v_before.planned_environment_code,v_before.block_key,v_before.solver_decision_json,v_before.prescription_json) then
    if auth.uid() is distinct from p_user_id or auth.uid() is null then raise exception 'Forbidden user' using errcode='42501';end if;
    v_result:=public.gym_swap_session_exercise_v1(p_user_id,p_session_exercise_id,p_direction,p_excluded_exercise_ids,p_undo);
  else
    v_result:=public.c4_swap_session_exercise_v3_pre_provenance_roundtrip(p_user_id,p_session_exercise_id,p_direction,p_excluded_exercise_ids,p_undo);
  end if;$a$);
 EXECUTE patched;
END $guard$;
-- Existing anonymous grants on these authenticated, owner-scoped operations are not needed.
REVOKE EXECUTE ON FUNCTION public.gym_strength_swap_candidate_v1(uuid,uuid,text,text[],text) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.gym_swap_session_exercise_v1(uuid,uuid,text,text[],boolean) FROM PUBLIC, anon;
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
     'strengthRuntime',jsonb_build_object('results',CASE WHEN case_no=6 THEN jsonb_build_object(otherid::text||':1:both',jsonb_build_object('reps',5)) ELSE '{}'::jsonb END),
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
  IF x.budget=11 OR case_no=6 THEN
   IF r->>'status' IS DISTINCT FROM 'NO_SAFE_SWAP' OR r->>'reason' IS DISTINCT FROM (CASE WHEN case_no=6 THEN 'STRENGTH_SWAP_REALIZED_BLOCK_PROTECTED' ELSE 'STRENGTH_SWAP_DOSE_NOT_FEASIBLE' END) THEN RAISE EXCEPTION 'Tight budget not refused %',r->>'status';END IF;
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
  IF case_no=5 THEN player:=public.composer_player_progress_read_v1(x.sid); IF player->>'status'<>'READY' OR (player->>'revision')::int<>2 THEN RAISE EXCEPTION 'Player rebase missing %',player->>'status';END IF;END IF;
  av:=public.get_workout_swap_availability_for_exercise_v1(x.se);
  IF av#>>'{item,can_undo}' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Undo availability missing %',av;END IF;
  r:=public.c4_swap_session_exercise_v3(x.u,x.se,'equivalent',ARRAY[]::text[],true);
  IF r->>'status' IS DISTINCT FROM 'APPLIED' OR r->>'new_exercise_id' IS DISTINCT FROM x.oldid THEN RAISE EXCEPTION 'Undo failed %',r;END IF;
  SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE id=x.se AND exercise_id=x.oldid;
  IF stored->'sets' IS DISTINCT FROM x.oldpres->'sets' OR stored->'rest_seconds' IS DISTINCT FROM x.oldpres->'rest_seconds' THEN RAISE EXCEPTION 'Undo structure drift';END IF;
  IF (SELECT coalesce(jsonb_agg(to_jsonb(o) ORDER BY o.id),'[]') FROM public.workout_session_exercises o WHERE o.session_id=x.sid AND o.id<>x.se) IS DISTINCT FROM x.others THEN RAISE EXCEPTION 'Other rows changed';END IF;
  IF case_no=5 THEN player:=public.composer_player_progress_read_v1(x.sid); IF player->>'status'<>'READY' OR (player->>'revision')::int<>3 THEN RAISE EXCEPTION 'Player undo rebase missing';END IF;END IF;
  after_evidence:=jsonb_build_object('logs',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.id),'[]') FROM public.exercise_logs z WHERE z.user_id=x.u),'capabilities',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.exercise_id),'[]') FROM public.user_exercise_capabilities z WHERE z.user_id=x.u),'progress',(SELECT coalesce(jsonb_agg(to_jsonb(z) ORDER BY z.exercise_id),'[]') FROM public.user_exercise_progress z WHERE z.user_id=x.u));
  IF evidence IS DISTINCT FROM after_evidence THEN RAISE EXCEPTION 'Swap created sport evidence';END IF;
  report:=report||jsonb_build_array(jsonb_build_object('from',x.oldid,'to',x.newid,'time',time_before->'prescribed_seconds','sets',pr->'sets','rest',pr->'rest_seconds','reps',pr->'reps_min','scope',pr->'load_scope','budget',x.budget,'status','PASS','started',case_no=5));
 END LOOP;
 IF has_function_privilege('anon','public.gym_strength_swap_candidate_v1(uuid,uuid,text,text[],text)','EXECUTE') OR has_function_privilege('anon','public.gym_swap_session_exercise_v1(uuid,uuid,text,text[],boolean)','EXECUTE') OR NOT has_function_privilege('authenticated','public.gym_swap_session_exercise_v1(uuid,uuid,text,text[],boolean)','EXECUTE') THEN RAISE EXCEPTION 'Invalid execution grants';END IF;
 PERFORM set_config('qa.report',report::text,true);
END $test$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;