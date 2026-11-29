BEGIN;
DO $fixture$
DECLARE u uuid; eq text[]; draft jsonb; it uuid; co jsonb; sid uuid; se uuid; i int; oldid text; newid text; prev jsonb; oldpres jsonb; selected jsonb;
BEGIN
 CREATE TEMP TABLE qa_warm48(u uuid,sid uuid,se uuid,oldid text,newid text,oldpres jsonb,others jsonb) ON COMMIT DROP;
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 FOR i IN 1..4 LOOP
  u:=('00000000-0000-4000-8000-0000000488'||lpad(i::text,2,'0'))::uuid;
  PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-warm48-'||i||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  oldid:=(ARRAY['EX589','EX588','EX589','EX166'])[i];newid:=(ARRAY['EX588','EX589','EX588','EX161'])[i];
  selected:=jsonb_build_array(jsonb_build_object('id',oldid))||CASE WHEN i>=3 THEN '[{"id":"EX444"}]'::jsonb ELSE '[]'::jsonb END;
  draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'skill_engine_version','C4_COMPOSER_SKILL_V1','duration_minutes',45,'environment_code','HOME','progression_intent','MAINTAIN','intent',jsonb_build_object('key','STRENGTH','focus','Strength'),'architecture',jsonb_build_object('key','warm-swap-qa','blocks',jsonb_build_array(jsonb_build_object('type','WARMUP','minutes',5,'exercises',selected))));
  INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(u,0,current_date,'available',45,'Strength','MAINTAIN','{"w11":{}}') RETURNING id INTO it;
  PERFORM public.week_save_composer_draft_v1(u,it,draft);
  co:=public.week_compile_composer_day_j_v1(u,it,current_date,6,ARRAY['Aucune'],eq,'HOME');
  IF co->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Fixture compile failed %',co;END IF;
  sid:=(co->>'session_id')::uuid;
  SELECT id,prescription_json INTO se,oldpres FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=oldid;
  prev:=public.c4_non_wod_swap_candidate_v3(u,se,'equivalent',ARRAY[]::text[],newid);
  IF prev->>'status' IS DISTINCT FROM 'AVAILABLE' OR prev#>'{substitute,prescription_json}'?'sets' THEN RAISE EXCEPTION 'Baseline not reproduced %',prev;END IF;
  INSERT INTO qa_warm48 VALUES(u,sid,se,oldid,newid,oldpres,(SELECT coalesce(jsonb_agg(to_jsonb(w) ORDER BY w.id),'[]') FROM public.workout_session_exercises w WHERE w.session_id=sid AND w.id<>se));
 END LOOP;
END $fixture$;
-- #48: preserve structured warm-up rounds, use the same C2 preparation context and C3 time check.
DO $guard$
DECLARE def text; patched text; anchor text;
BEGIN
 def:=pg_get_functiondef('public.c4_non_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure);
 IF md5(def)<>'749144a5576bd42aaa075529ed0fa5bc' THEN RAISE EXCEPTION 'Unexpected swap source'; END IF;
 patched:=replace(def,'v_lesson_count int;','v_lesson_count int; v_rounds int; v_rest int; v_scalar int; v_unit jsonb; v_total numeric; v_other record; v_other_pres jsonb;');
 anchor:='  -- Structured practice is fitted inside the existing slot; other exercises are untouched.';
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Warmup anchor';END IF;
 patched:=replace(patched,anchor,$rule$  -- Structured automatic Composer warm-up only; authored and legacy blocks are unchanged.
  if v_block_key='warmup' and target.prescription_json->>'source'='w11_composer_day_j_v1'
     and target.prescription_json->>'finalized'='true' then
    v_rounds:=nullif(target.prescription_json->>'sets','')::int;
    v_rest:=nullif(target.prescription_json->>'rest_seconds','')::int;
    if v_rounds is null or v_rounds<1 or v_rest is null or v_rest<0 or v_block_minutes<1
      or not public.exercise_environment_eligible_v1(v_candidate.id,ws.planned_environment_code) then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','WARMUP_SWAP_SLOT_UNAVAILABLE','session_exercise_id',p_session_exercise_id);
    end if;
    v_unit:=public.c2_solver_prescription(p_user_id,v_candidate.id,'{"preparation_context":"composer_mobility_v1"}'::jsonb,'WARMUP',ws.progression_intent,v_inventory);
    v_pres:=v_unit;
    if jsonb_typeof(v_unit->'reps_min')='number' then
      v_scalar:=greatest(1,least(30,(v_unit->>'reps_min')::int));
      v_pres:=v_unit||jsonb_build_object('reps_min',v_scalar,'reps_max',v_scalar);
    elsif jsonb_typeof(v_unit->'duration_seconds_min')='number' then
      v_scalar:=case when v_unit->>'mobility_warmup_contract'='v1' then (v_unit->>'duration_seconds_min')::int else least(40,greatest(10,(v_unit->>'duration_seconds_min')::int)) end;
      v_pres:=v_unit||jsonb_build_object('duration_seconds',v_scalar,'duration_seconds_min',v_scalar,'duration_seconds_max',v_scalar);
    elsif jsonb_typeof(v_unit->'distance_meters_min')='number' then
      v_scalar:=(v_unit->>'distance_meters_min')::int;
      v_pres:=v_unit||jsonb_build_object('distance_meters',v_scalar,'distance_meters_min',v_scalar,'distance_meters_max',v_scalar);
    else
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','WARMUP_SWAP_DOSE_UNAVAILABLE','session_exercise_id',p_session_exercise_id);
    end if;
    v_pres:=(v_pres||jsonb_build_object('source','w11_composer_day_j_v1','finalized',true,'solver_reference',v_unit,
      'block_role','warmup','warmup_role',v_candidate.warmup_role,'duration_budget_minutes',v_block_minutes,
      'sets',v_rounds,'rest_seconds',v_rest)) - 'target_rpe_min' - 'target_rpe_max' - 'target_duration_minutes';
    v_unit:=public.c3_unit_estimate(v_candidate.id,v_pres,'c3-sim-default');
    v_total:=v_rounds*((v_unit->>'estimated_active_work_seconds')::numeric+(v_unit->>'estimated_transition_seconds')::numeric)+greatest(0,v_rounds-1)*v_rest;
    for v_other in select exercise_id,prescription_json from public.workout_session_exercises where session_id=target.session_id and id<>target.id and block_key in ('warmup','warm_up') loop
      v_other_pres:=v_other.prescription_json;
      if (v_other_pres->>'sets')::int is distinct from v_rounds or (v_other_pres->>'rest_seconds')::int is distinct from v_rest then
        return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','WARMUP_SWAP_SLOT_UNAVAILABLE','session_exercise_id',p_session_exercise_id);
      end if;
      if jsonb_typeof(v_other_pres->'duration_seconds')='number' then v_other_pres:=v_other_pres||jsonb_build_object('duration_seconds_min',v_other_pres->'duration_seconds','duration_seconds_max',v_other_pres->'duration_seconds');end if;
      if jsonb_typeof(v_other_pres->'distance_meters')='number' then v_other_pres:=v_other_pres||jsonb_build_object('distance_meters_min',v_other_pres->'distance_meters','distance_meters_max',v_other_pres->'distance_meters');end if;
      v_unit:=public.c3_unit_estimate(v_other.exercise_id,v_other_pres,'c3-sim-default');
      v_total:=v_total+v_rounds*((v_unit->>'estimated_active_work_seconds')::numeric+(v_unit->>'estimated_transition_seconds')::numeric)+greatest(0,v_rounds-1)*v_rest;
    end loop;
    if v_total>v_block_minutes*60 then return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,'reason','WARMUP_SWAP_DOSE_NOT_FEASIBLE','session_exercise_id',p_session_exercise_id);end if;
    v_pres:=v_pres||jsonb_build_object('text',public.c4_prescription_text(v_pres)||case when v_pres->>'duration_semantics'='per_side' or v_pres->>'distance_semantics'='per_side' then ' par côté' else '' end);
  end if;

$rule$||anchor);
 anchor:='  select coalesce(jsonb_build_object(''source'',''user_exercise_coach_state''';
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Expected outcome anchor';END IF;
 patched:=replace(patched,anchor,$rule$  if v_block_key='warmup' and v_pres->>'source'='w11_composer_day_j_v1' then
    v_expected:=v_pres||jsonb_build_object('block_key','warmup','rpe_target_applicable',false,'preparation_metadata_version','preparation-v1.1');
  end if;

$rule$||anchor);
 IF patched=def OR patched NOT LIKE '%v_rounds int;%' THEN RAISE EXCEPTION 'Unexpected warmup patch';END IF;
 EXECUTE patched;
END $guard$;

DO $test$
DECLARE x record; r jsonb; pr jsonb; stored jsonb; gen jsonb; report jsonb:='[]'; exclusions text[];
BEGIN
 FOR x IN SELECT * FROM qa_warm48 LOOP
  PERFORM set_config('request.jwt.claim.sub',x.u::text,true);
  SELECT array_agg(id) INTO exclusions FROM public.exercises WHERE id<>x.newid;
  r:=public.c4_non_wod_swap_candidate_v3(x.u,x.se,'equivalent',exclusions,NULL);
  pr:=r#>'{substitute,prescription_json}';
  IF r->>'status' IS DISTINCT FROM 'AVAILABLE' OR r->>'new_exercise_id' IS DISTINCT FROM x.newid OR pr->'sets' IS DISTINCT FROM x.oldpres->'sets' OR pr->'rest_seconds' IS DISTINCT FROM x.oldpres->'rest_seconds' THEN RAISE EXCEPTION 'Preview invalid %',r;END IF;
  IF x.newid='EX588' AND NOT pr @> '{"execution_side_mode":"alternating","reps_semantics":"per_side"}' THEN RAISE EXCEPTION 'Alternation lost';END IF;
  IF x.newid='EX589' AND (pr?'execution_side_mode' OR pr->>'reps_semantics'<>'total') THEN RAISE EXCEPTION 'Bilateral corrupted';END IF;
  IF x.newid='EX161' AND NOT pr @> '{"duration_seconds":10,"duration_semantics":"per_side","execution_side_mode":"successive"}' THEN RAISE EXCEPTION 'Mobility lost';END IF;
  r:=public.c4_swap_session_exercise_v3(x.u,x.se,'equivalent',exclusions,false);
  IF r->>'status' IS DISTINCT FROM 'APPLIED' OR r->>'new_exercise_id' IS DISTINCT FROM x.newid THEN RAISE EXCEPTION 'Apply mismatch %',r;END IF;
  SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE id=x.se AND exercise_id=x.newid;
  SELECT coalesce(e->'prescription_json',e->'prescription') INTO gen FROM public.workout_sessions ws CROSS JOIN LATERAL jsonb_array_elements(ws.generated_workout->'blocks') b CROSS JOIN LATERAL jsonb_array_elements(b->'exercises') e WHERE ws.id=x.sid AND coalesce(e->>'exercise_id',e->>'id')=x.newid;
  IF stored IS DISTINCT FROM pr OR gen IS DISTINCT FROM pr THEN RAISE EXCEPTION 'Transport mismatch % %',stored IS DISTINCT FROM pr,gen IS DISTINCT FROM pr;END IF;
  IF (SELECT coalesce(jsonb_agg(to_jsonb(w) ORDER BY w.id),'[]') FROM public.workout_session_exercises w WHERE w.session_id=x.sid AND w.id<>x.se) IS DISTINCT FROM x.others THEN RAISE EXCEPTION 'Other exercise modified';END IF;
  r:=public.c4_swap_session_exercise_v3(x.u,x.se,'equivalent',ARRAY[]::text[],true);
  IF r->>'status' IS DISTINCT FROM 'APPLIED' OR r->>'new_exercise_id' IS DISTINCT FROM x.oldid THEN RAISE EXCEPTION 'Undo mismatch %',r;END IF;
  SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE id=x.se AND exercise_id=x.oldid;
  IF stored->'sets' IS DISTINCT FROM x.oldpres->'sets' OR stored->'rest_seconds' IS DISTINCT FROM x.oldpres->'rest_seconds' THEN RAISE EXCEPTION 'Undo rounds lost';END IF;
  IF (SELECT coalesce(jsonb_agg(to_jsonb(w) ORDER BY w.id),'[]') FROM public.workout_session_exercises w WHERE w.session_id=x.sid AND w.id<>x.se) IS DISTINCT FROM x.others THEN RAISE EXCEPTION 'Other exercise modified';END IF;
  report:=report||jsonb_build_array(jsonb_build_object('from',x.oldid,'to',x.newid,'rounds',pr->'sets','reps',pr->'reps_min','seconds',pr->'duration_seconds','scope',coalesce(pr->'duration_semantics',pr->'reps_semantics'),'status','PASS'));
 END LOOP;
 PERFORM set_config('qa.report',report::text,true);
END $test$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;