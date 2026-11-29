BEGIN;
CREATE TEMP TABLE qa_rotation ON COMMIT DROP AS
SELECT e.id,m.mechanic,ctx.stimulus,public.c2_solver_prescription(NULL,e.id,ctx.stimulus,m.mechanic,'MAINTAIN','[]') old
FROM public.exercises e CROSS JOIN (SELECT DISTINCT mechanic_key mechanic FROM public.workout_mechanic_composition_contracts WHERE active UNION SELECT unnest(ARRAY['WARMUP','SKILL','STRENGTH','TABATA'])) m
CROSS JOIN (VALUES ('{}'::jsonb),('{"preparation_context":"composer_mobility_v1"}'::jsonb)) ctx(stimulus);
-- #48: direction is not anatomical laterality. Preserve physical repetition volume.
DO $guard$
DECLARE def text; patched text; anchor text;
BEGIN
 def:=pg_get_functiondef('public.exercise_repetition_execution_contract_v1(text)'::regprocedure);
 IF md5(def)<>'52034321dba52c79967bef292d17a3f5' THEN RAISE EXCEPTION 'Unexpected modality contract';END IF;
 patched:=replace(def,$x$  ELSE '{}'::jsonb END$x$,$x$  WHEN p_id IN ('EXW034','EXW039') THEN '{"direction_semantics":"total","execution_directions":["clockwise","counterclockwise"],"direction_instruction":"Répartir les répétitions dans les deux sens."}'::jsonb
  WHEN p_id='EXW035' THEN '{"direction_semantics":"total","execution_directions":["forward","backward"],"direction_instruction":"Répartir les répétitions vers l’avant et vers l’arrière."}'::jsonb
  ELSE '{}'::jsonb END$x$);
 IF patched=def THEN RAISE EXCEPTION 'Direction contract anchor';END IF; EXECUTE patched;

 def:=pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure);
 IF md5(def)<>'eb51262876023989b9eb54b09fac17be' THEN RAISE EXCEPTION 'Unexpected C2';END IF;
 anchor:='  -- A confirmed resolution';
 patched:=replace(def,anchor,$x$  -- Only qualified Composer preparation. Old per-side numbers already count two physical doses in C3.
  if upper(p_mechanic_key)='WARMUP' and p_stimulus->>'preparation_context'='composer_mobility_v1'
    and v_repetition_contract->>'direction_semantics'='total'
    and r->>'reps_semantics'='per_side' and jsonb_typeof(r->'reps_min')='number' and jsonb_typeof(r->'reps_max')='number'
    and not (r?'duration_seconds_min' or r?'distance_meters_min') then
    r:=r||v_repetition_contract||jsonb_build_object('reps_semantics','total','reps_min',(r->>'reps_min')::numeric*2,'reps_max',(r->>'reps_max')::numeric*2);
  end if;
$x$||anchor);
 IF patched=def THEN RAISE EXCEPTION 'C2 direction anchor';END IF; EXECUTE patched;

 def:=pg_get_functiondef('public.week_compile_composer_day_j_v1(uuid,uuid,date,integer,text[],text[],text)'::regprocedure);
 IF md5(def)<>'f4913f3bcff5b582c269aa685620e6fc' THEN RAISE EXCEPTION 'Unexpected compiler';END IF;
 anchor:='      -- Preserve explicit unit in structured strength';
 patched:=replace(def,anchor,$x$      if v_type='WARMUP' and v_solver->>'direction_semantics'='total' and v_pres->>'reps_semantics'='total' then
        v_pres:=(v_pres||jsonb_build_object('direction_semantics','total','execution_directions',v_solver->'execution_directions','direction_instruction',v_solver->'direction_instruction','text',(v_pres->>'text')||' au total · '||(v_solver->>'direction_instruction')))-ARRAY['target_rpe_min','target_rpe_max','target_duration_minutes'];
      end if;
$x$||anchor);
 IF patched=def THEN RAISE EXCEPTION 'Compiler direction anchor';END IF; EXECUTE patched;

 def:=pg_get_functiondef('public.week_composer_prescription_preview_v1(uuid,jsonb,text[])'::regprocedure);
 IF md5(def)<>'fd0680096f3ad939d2fd7779feb88248' THEN RAISE EXCEPTION 'Unexpected preview';END IF;
 anchor:=$x$'rest_between_sides_seconds',sol->'rest_between_sides_seconds')) ELSE '{}'::jsonb END);$x$;
 patched:=replace(def,anchor,$x$'rest_between_sides_seconds',sol->'rest_between_sides_seconds')) ELSE '{}'::jsonb END
       || CASE WHEN k='WARMUP' AND sol->>'direction_semantics'='total' THEN jsonb_build_object('direction_semantics','total','execution_directions',sol->'execution_directions','direction_instruction',sol->'direction_instruction') ELSE '{}'::jsonb END);$x$);
 IF patched=def THEN RAISE EXCEPTION 'Preview direction anchor';END IF; EXECUTE patched;

 def:=pg_get_functiondef('public.week_personal_program_prescription_v1(text,jsonb,text)'::regprocedure);
 IF md5(def)<>'9699942dc7f9dd712b2e6f0f8b693d6f' THEN RAISE EXCEPTION 'Unexpected authored contract';END IF;
 anchor:=$x$ IF p_id in ('EX474','EX481') AND mode='time' THEN$x$;
 patched:=replace(def,anchor,$x$ IF mode='reps' AND v_repetition_contract->>'direction_semantics'='total' AND r->>'reps_semantics'='total' THEN
  r:=r||v_repetition_contract;
  label:=label||' au total · '||(v_repetition_contract->>'direction_instruction');
 END IF;
$x$||anchor);
 IF patched=def THEN RAISE EXCEPTION 'Authored direction anchor';END IF; EXECUTE patched;
 def:=pg_get_functiondef('public.c4_non_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure);
 IF md5(def)<>'27d91278d32993a08573fbcc91948f2c' THEN RAISE EXCEPTION 'Unexpected warmup swap';END IF;
 anchor:=$x$v_pres:=v_pres||jsonb_build_object('text',public.c4_prescription_text(v_pres)||case when v_pres->>'duration_semantics'='per_side' or v_pres->>'distance_semantics'='per_side' then ' par côté' else '' end);$x$;
 patched:=replace(def,anchor,$x$v_pres:=v_pres||jsonb_build_object('text',public.c4_prescription_text(v_pres)||case when v_pres->>'direction_semantics'='total' then ' au total · '||(v_pres->>'direction_instruction') when v_pres->>'duration_semantics'='per_side' or v_pres->>'distance_semantics'='per_side' then ' par côté' else '' end);$x$);
 IF patched=def THEN RAISE EXCEPTION 'Swap direction anchor';END IF; EXECUTE patched;
END $guard$;
DO $qa$
DECLARE x record; r jsonb; a jsonb; b jsonb; n int:=0; c int:=0; i int; e text; uid uuid; draft jsonb; pr jsonb; co jsonb; it uuid; sid uuid; actual jsonb; gen jsonb; eq text[]; report jsonb:='[]'; se uuid; replacement text; exclusions text[]; preview jsonb; swapped jsonb;
BEGIN
 FOR x IN SELECT * FROM qa_rotation LOOP
  r:=public.c2_solver_prescription(NULL,x.id,x.stimulus,x.mechanic,'MAINTAIN','[]');
  IF x.id IN ('EXW034','EXW035','EXW039') AND x.mechanic='WARMUP' AND x.stimulus->>'preparation_context'='composer_mobility_v1' THEN
   IF NOT r @> '{"direction_semantics":"total","reps_semantics":"total"}' OR (r->>'reps_min')::numeric<>(x.old->>'reps_min')::numeric*2 OR (r->>'reps_max')::numeric<>(x.old->>'reps_max')::numeric*2 THEN RAISE EXCEPTION 'Dose drift %',x.id; END IF;
   a:=public.c3_unit_estimate(x.id,x.old,'c3-sim-default'); b:=public.c3_unit_estimate(x.id,r,'c3-sim-default');
   IF a-ARRAY['reps_each'] IS DISTINCT FROM b-ARRAY['reps_each'] THEN RAISE EXCEPTION 'C3 changed %',x.id; END IF; c:=c+1;
  ELSIF r IS DISTINCT FROM x.old THEN RAISE EXCEPTION 'Unrelated C2 changed % %',x.id,x.mechanic;END IF;
  n:=n+1;
 END LOOP;
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 FOR i IN 1..3 LOOP
  e:=(ARRAY['EXW034','EXW035','EXW039'])[i];
  uid:=('00000000-0000-4000-8000-0000000497'||lpad(i::text,2,'0'))::uuid;
  PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(uid,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-direction-'||i||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(uid,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
  PERFORM set_config('request.jwt.claim.sub',uid::text,true);
  draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'skill_engine_version','C4_COMPOSER_SKILL_V1','duration_minutes',45,'environment_code','HOME','progression_intent','MAINTAIN','intent',jsonb_build_object('key','STRENGTH','focus','Strength'),'architecture',jsonb_build_object('key','direction-qa','blocks',jsonb_build_array(jsonb_build_object('type','WARMUP','minutes',6,'exercises',jsonb_build_array(jsonb_build_object('id',e))))));
  pr:=public.week_composer_prescription_preview_v1(uid,draft,eq);
  IF pr->>'status' IS DISTINCT FROM 'PREVIEW' OR pr#>>'{blocks,0,exercises,0,direction_semantics}' IS DISTINCT FROM 'total' THEN RAISE EXCEPTION 'Preview direction missing %',e; END IF;
  INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(uid,0,current_date,'available',45,'Strength','MAINTAIN','{"w11":{}}') RETURNING id INTO it;
  PERFORM public.week_save_composer_draft_v1(uid,it,draft);
  co:=public.week_compile_composer_day_j_v1(uid,it,current_date,6,ARRAY['Aucune'],eq,'HOME');
  IF co->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Compile failed % %',e,co->>'status';END IF;
  sid:=(co->>'session_id')::uuid;
  SELECT prescription_json INTO actual FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=e;
  SELECT generated_workout#>'{blocks,0,exercises,0,prescription_json}' INTO gen FROM public.workout_sessions WHERE id=sid;
  IF actual IS DISTINCT FROM gen OR actual->'reps_min' IS DISTINCT FROM pr#>'{blocks,0,exercises,0,reps}' OR actual->'execution_directions' IS DISTINCT FROM pr#>'{blocks,0,exercises,0,execution_directions}' OR actual->>'direction_semantics' IS DISTINCT FROM 'total' OR actual->>'reps_semantics' IS DISTINCT FROM 'total' THEN RAISE EXCEPTION 'Transport drift %',e;END IF;
  r:=public.week_personal_program_prescription_v1(e,'{"sets":2,"rest_seconds":0,"target":7,"mode":"reps"}','WARMUP');
  IF r->>'execution_target_reps' IS DISTINCT FROM '7' OR NOT r @> '{"direction_semantics":"total","reps_semantics":"total"}' THEN RAISE EXCEPTION 'Authored dose changed %',e;END IF;
  SELECT id INTO se FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=e;
  replacement:=(ARRAY['EXW035','EXW039','EXW034'])[i];
  SELECT array_agg(id) INTO exclusions FROM public.exercises WHERE id<>replacement;
  preview:=public.c4_non_wod_swap_candidate_v3(uid,se,'equivalent',exclusions,NULL);
  IF preview->>'status' IS DISTINCT FROM 'AVAILABLE' OR preview->>'new_exercise_id' IS DISTINCT FROM replacement OR NOT preview#>'{substitute,prescription_json}' @> '{"direction_semantics":"total","reps_semantics":"total"}'::jsonb OR preview#>>'{substitute,prescription_json,reps_min}' IS DISTINCT FROM '16' THEN RAISE EXCEPTION 'Direction swap preview % %',e,preview->>'status';END IF;
  swapped:=public.c4_swap_session_exercise_v3(uid,se,'equivalent',exclusions,false);
  IF swapped->>'status' IS DISTINCT FROM 'APPLIED' THEN RAISE EXCEPTION 'Direction apply % %',e,swapped->>'status';END IF;
  IF (SELECT prescription_json FROM public.workout_session_exercises WHERE id=se) IS DISTINCT FROM preview#>'{substitute,prescription_json}' THEN RAISE EXCEPTION 'Direction swap transport';END IF;
  swapped:=public.c4_swap_session_exercise_v3(uid,se,'equivalent',ARRAY[]::text[],true);
  IF swapped->>'status' IS DISTINCT FROM 'APPLIED' OR swapped->>'new_exercise_id' IS DISTINCT FROM e THEN RAISE EXCEPTION 'Direction undo % %',e,swapped->>'status';END IF;
  report:=report||jsonb_build_array(jsonb_build_object('swap',replacement,'undo','PASS','id',e,'reps',actual->'reps_min','sets',actual->'sets','directions',actual->'execution_directions','manual_reps',r->'execution_target_reps'));
 END LOOP;
 IF c<>3 THEN RAISE EXCEPTION 'Unexpected changed count %',c;END IF;
 PERFORM set_config('qa.report',jsonb_build_object('matrix',n,'changed',c,'paths',report)::text,true);
END $qa$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;