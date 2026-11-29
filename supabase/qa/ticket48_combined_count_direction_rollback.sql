BEGIN;
CREATE TEMP TABLE qa_count ON COMMIT DROP AS
SELECT e.id,m.mechanic,ctx.stimulus,public.c2_solver_prescription(NULL,e.id,ctx.stimulus,m.mechanic,'MAINTAIN','[]') old
FROM public.exercises e CROSS JOIN (SELECT DISTINCT mechanic_key mechanic FROM public.workout_mechanic_composition_contracts WHERE active UNION SELECT unnest(ARRAY['WARMUP','SKILL','STRENGTH','TABATA'])) m
CROSS JOIN (VALUES ('{}'::jsonb),('{"preparation_context":"composer_mobility_v1"}'::jsonb)) ctx(stimulus);
-- #48: counting, anatomical side and direction remain independent.
CREATE FUNCTION public.exercise_preparation_count_projection_v1(p_id text,p_pres jsonb,p_count integer)
RETURNS jsonb LANGUAGE sql IMMUTABLE SET search_path TO 'public' AS $fn$
 SELECT CASE WHEN p_id IN ('EX432','EXW026') AND p_count>0
   AND p_pres->>'count_unit'='pas' AND p_pres->>'count_semantics'='total'
   THEN (p_pres-ARRAY['reps_min','reps_max','reps','execution_target_reps','reps_semantics'])||jsonb_build_object('execution_target_count',p_count)
   ELSE p_pres END
$fn$;
DO $guard$
DECLARE def text; patched text; anchor text;
BEGIN
 def:=pg_get_functiondef('public.exercise_repetition_execution_contract_v1(text)'::regprocedure);
 IF md5(def)<>'6e2ae23314d3ae765025f1253c812b5d' THEN RAISE EXCEPTION 'Unexpected modality contract';END IF;
 patched:=replace(def,$x$  ELSE '{}'::jsonb END$x$,$x$  WHEN p_id='EX426' THEN '{"direction_semantics":"total","execution_directions":["clockwise","counterclockwise"],"direction_instruction":"Pour chaque hanche, répartir les rotations dans les deux sens."}'::jsonb
  WHEN p_id='EX432' THEN '{"count_unit":"pas","count_semantics":"total","direction_semantics":"total","execution_directions":["left","right"],"direction_instruction":"Répartir les pas vers la gauche et vers la droite."}'::jsonb
  WHEN p_id='EXW026' THEN '{"count_unit":"pas","count_semantics":"total","movement_instruction":"Changer de bras pendant le comptage des pas."}'::jsonb
  ELSE '{}'::jsonb END$x$);
 IF patched=def THEN RAISE EXCEPTION 'Count contract anchor';END IF; EXECUTE patched;

 def:=pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure);
 IF md5(def)<>'eec92f218a3b8b5b22f71b34d888587e' THEN RAISE EXCEPTION 'Unexpected C2';END IF;
 patched:=replace(def,$x$    and v_repetition_contract->>'direction_semantics'='total'$x$,$x$    and p_exercise_id IN ('EXW034','EXW035','EXW039')
    and v_repetition_contract->>'direction_semantics'='total'$x$);
 anchor:='  -- A confirmed resolution';
 patched:=replace(patched,anchor,$x$  -- Keep the physical solver envelope. Only finalized step prescriptions use count units.
  if upper(p_mechanic_key)='WARMUP' and p_stimulus->>'preparation_context'='composer_mobility_v1'
    and p_exercise_id in ('EX426','EX432','EXW026') and r->>'reps_semantics'='per_side'
    and jsonb_typeof(r->'reps_min')='number' and jsonb_typeof(r->'reps_max')='number'
    and not (r?'duration_seconds_min' or r?'distance_meters_min') then
    r:=r||v_repetition_contract;
    if p_exercise_id in ('EX432','EXW026') then
      r:=r||jsonb_build_object('reps_semantics','total','reps_min',(r->>'reps_min')::numeric*2,'reps_max',(r->>'reps_max')::numeric*2);
    end if;
  end if;
$x$||anchor);
 IF patched=def THEN RAISE EXCEPTION 'C2 count anchor';END IF; EXECUTE patched;

 def:=pg_get_functiondef('public.c3_unit_estimate(text,jsonb,text)'::regprocedure);
 IF md5(def)<>'c34e72255059125e85fe34371db3e0ab' THEN RAISE EXCEPTION 'Unexpected C3';END IF;
 patched:=replace(def,'  v_reps_total numeric;','  v_reps_total numeric; v_is_step_count boolean:=false;');
 anchor:='  if v_reps_min is not null or v_reps_max is not null then';
 patched:=replace(patched,anchor,$x$  if p_exercise_id in ('EX432','EXW026') and p_prescription->>'count_unit'='pas'
    and jsonb_typeof(p_prescription->'execution_target_count')='number'
    and (p_prescription->>'execution_target_count')::numeric>0 and trunc((p_prescription->>'execution_target_count')::numeric)=(p_prescription->>'execution_target_count')::numeric
    and (p_prescription->>'count_semantics'='total' or (p_exercise_id='EXW026' and p_prescription->>'count_semantics'='per_side' and p_prescription->>'execution_side_mode'='successive'))
    and v_reps_min is null and v_reps_max is null and v_duration_min is null and v_duration_max is null and v_distance_min is null and v_distance_max is null then
    v_is_step_count:=true; v_reps_min:=(p_prescription->>'execution_target_count')::numeric; v_reps_max:=v_reps_min;
  end if;
$x$||anchor);
 patched:=replace(patched,$x$coalesce(p_prescription->>'reps_semantics','total')='per_side'$x$,$x$(case when v_is_step_count then p_prescription->>'count_semantics' else coalesce(p_prescription->>'reps_semantics','total') end)='per_side'$x$);
 patched:=replace(patched,$x$'reps_each',round(v_reps_each,2),
    'reps_total',round(v_reps_total,2),$x$,$x$'reps_each',case when not v_is_step_count then round(v_reps_each,2) end,
    'reps_total',case when not v_is_step_count then round(v_reps_total,2) end,
    'count_each',case when v_is_step_count then round(v_reps_each,2) end,
    'count_total',case when v_is_step_count then round(v_reps_total,2) end,
    'count_unit',case when v_is_step_count then 'pas' end,$x$);
 IF patched=def THEN RAISE EXCEPTION 'C3 count anchor';END IF; EXECUTE patched;

 def:=pg_get_functiondef('public.week_compile_composer_day_j_v1(uuid,uuid,date,integer,text[],text[],text)'::regprocedure);
 IF md5(def)<>'0f3932a2f2de4ca3277cac28a8c3eba3' THEN RAISE EXCEPTION 'Unexpected compiler';END IF;
 anchor:=$x$      if v_type='WARMUP' and v_solver->>'direction_semantics'='total' and v_pres->>'reps_semantics'='total' then$x$;
 patched:=replace(def,anchor,$x$      if v_type='WARMUP' and v_solver->>'count_unit'='pas' and v_solver->>'count_semantics'='total' and v_reps is not null then
        v_pres:=public.exercise_preparation_count_projection_v1(v_id,v_pres||jsonb_strip_nulls(jsonb_build_object('count_unit','pas','count_semantics','total','direction_semantics',v_solver->'direction_semantics','execution_directions',v_solver->'execution_directions','direction_instruction',v_solver->'direction_instruction','movement_instruction',v_solver->'movement_instruction')),v_reps)
          -ARRAY['target_rpe_min','target_rpe_max','target_duration_minutes'];
        v_pres:=v_pres||jsonb_build_object('text',case when v_sets is not null then v_sets||' × ' else '' end||v_reps||' pas au total · '||coalesce(v_solver->>'direction_instruction',v_solver->>'movement_instruction'));
      elsif v_type='WARMUP' and v_id='EX426' and v_solver->>'direction_semantics'='total' and v_pres->>'reps_semantics'='per_side' then
        v_pres:=(v_pres||jsonb_build_object('direction_semantics','total','execution_directions',v_solver->'execution_directions','direction_instruction',v_solver->'direction_instruction','text',(v_pres->>'text')||' / hanche · '||(v_solver->>'direction_instruction')))-ARRAY['target_rpe_min','target_rpe_max','target_duration_minutes'];
      els$x$||substring(anchor from 7));
 -- Do not reintroduce a repetitions scope on a count-only prescription.
 patched:=replace(patched,$x$          'reps_semantics',coalesce(v_pres->>'reps_semantics',v_solver->>'reps_semantics','total'));$x$,$x$          'reps_semantics',coalesce(v_pres->>'reps_semantics',v_solver->>'reps_semantics','total'));
        if v_pres?'execution_target_count' and v_pres?'count_semantics' then v_pres:=v_pres-'reps_semantics';end if;$x$);
 IF patched=def THEN RAISE EXCEPTION 'Compiler count anchor';END IF; EXECUTE patched;

 def:=pg_get_functiondef('public.week_composer_prescription_preview_v1(uuid,jsonb,text[])'::regprocedure);
 IF md5(def)<>'354be6782ea1197868674232ea023b19' THEN RAISE EXCEPTION 'Unexpected preview';END IF;
 patched:=replace(def,$x$       'reps',CASE WHEN k='TABATA' THEN NULL ELSE reps END,
       'reps_semantics',sol->>'reps_semantics',$x$,$x$       'reps',CASE WHEN k='TABATA' OR (k='WARMUP' AND sol->>'count_unit'='pas') THEN NULL ELSE reps END,
       'reps_semantics',CASE WHEN k='WARMUP' AND sol->>'count_unit'='pas' THEN NULL ELSE sol->>'reps_semantics' END,$x$);
 patched:=replace(patched,$x$       || CASE WHEN k='WARMUP' AND sol->>'direction_semantics'='total' THEN jsonb_build_object('direction_semantics','total','execution_directions',sol->'execution_directions','direction_instruction',sol->'direction_instruction') ELSE '{}'::jsonb END);$x$,$x$       || CASE WHEN k='WARMUP' AND sol->>'direction_semantics'='total' THEN jsonb_build_object('direction_semantics','total','execution_directions',sol->'execution_directions','direction_instruction',sol->'direction_instruction') ELSE '{}'::jsonb END
       || CASE WHEN k='WARMUP' AND sol->>'count_unit'='pas' THEN jsonb_strip_nulls(jsonb_build_object('execution_target_count',reps,'count_unit','pas','count_semantics','total','movement_instruction',sol->'movement_instruction')) ELSE '{}'::jsonb END);$x$);
 IF patched=def THEN RAISE EXCEPTION 'Preview count anchor';END IF; EXECUTE patched;

 def:=pg_get_functiondef('public.c4_non_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure);
 IF md5(def)<>'35e8f999dc6ecc39d632f64cd51f8849' THEN RAISE EXCEPTION 'Unexpected swap';END IF;
 anchor:=$x$    v_unit:=public.c3_unit_estimate(v_candidate.id,v_pres,'c3-sim-default');
    v_total:=v_rounds*$x$;
 patched:=replace(def,anchor,$x$    if v_pres->>'count_unit'='pas' then v_pres:=public.exercise_preparation_count_projection_v1(v_candidate.id,v_pres,v_scalar);end if;
$x$||anchor);
 patched:=replace(patched,$x$public.c4_prescription_text(v_pres)||case when v_pres->>'direction_semantics'='total' then ' au total · '||(v_pres->>'direction_instruction')$x$,$x$case when v_pres?'execution_target_count' and v_pres->>'count_unit'='pas' then (v_pres->>'execution_target_count')||' pas au total · '||coalesce(v_pres->>'direction_instruction',v_pres->>'movement_instruction')
      else public.c4_prescription_text(v_pres)||case when v_candidate.id='EX426' and v_pres->>'direction_semantics'='total' then ' · '||(v_pres->>'direction_instruction') when v_pres->>'direction_semantics'='total' then ' au total · '||(v_pres->>'direction_instruction')$x$);
 patched:=replace(patched,$x$then ' par côté' else '' end);
  end if;

  -- Structured practice$x$,$x$then ' par côté' else '' end end);
  end if;

  -- Structured practice$x$);
 IF patched=def THEN RAISE EXCEPTION 'Swap count anchor';END IF; EXECUTE patched;

 def:=pg_get_functiondef('public.week_personal_program_prescription_v1(text,jsonb,text)'::regprocedure);
 IF md5(def)<>'46ad24138a86e203be6068ebcbd26661' THEN RAISE EXCEPTION 'Unexpected personal contract';END IF;
 patched:=replace(def,$x$'instruction','per_side'))$x$,$x$'instruction','per_side','per_direction'))$x$);
 patched:=replace(patched,$x$ OR mode='count') THEN RAISE EXCEPTION 'PERSONAL_PROGRAM_INVALID_WARMUP_%'$x$,$x$ OR (mode='count' AND p_id NOT IN ('EX432','EXW026'))) THEN RAISE EXCEPTION 'PERSONAL_PROGRAM_INVALID_WARMUP_%'$x$);
 anchor:=$x$ ELSE RAISE EXCEPTION 'PERSONAL_PROGRAM_INVALID_TRACKING_%',p_id; END IF;$x$;
 patched:=replace(patched,anchor,$x$ ELSIF mode='count' AND p_block='WARMUP' AND p_id IN ('EX432','EXW026') AND unit='pas' THEN
  r:=jsonb_build_object('execution_target_count',n,'count_unit','pas','count_semantics','total')||v_repetition_contract; label:=n||' pas';
  IF p_id='EXW026' AND p_dose->'per_side'='true'::jsonb THEN
    r:=(r-'movement_instruction')||jsonb_build_object('count_semantics','per_side','execution_side_mode','successive','movement_instruction','Effectuer les pas avec le bras indiqué, puis changer de bras.');
  END IF;
$x$||anchor);
 patched:=replace(patched,$x$ sides:=r->>'duration_semantics'='per_side' OR r->>'reps_semantics'='per_side';$x$,$x$ sides:=r->>'duration_semantics'='per_side' OR r->>'reps_semantics'='per_side' OR r->>'count_semantics'='per_side';
 IF p_dose?'per_direction' AND (p_id<>'EX426' OR mode<>'reps' OR jsonb_typeof(p_dose->'per_direction') IS DISTINCT FROM 'boolean') THEN RAISE EXCEPTION 'PERSONAL_PROGRAM_INVALID_DIRECTION';END IF;
 IF mode='reps' AND p_id='EX426' THEN
  r:=r||v_repetition_contract;
  IF p_dose->'per_direction'='true'::jsonb THEN
    IF p_dose->'per_side'='false'::jsonb THEN RAISE EXCEPTION 'PERSONAL_PROGRAM_INVALID_DIRECTION';END IF;
    r:=r||jsonb_build_object('reps_min',n*2,'reps_max',n*2,'reps',n*2,'execution_target_reps',n*2,'direction_instruction',n||' rotations dans chaque sens, pour la hanche indiquée.');
    label:=n*2||' reps'; 
  END IF;
 END IF;$x$);
 patched:=replace(patched,$x$ IF p_id in ('EX474','EX481') AND mode='time' THEN$x$,$x$ IF mode='reps' AND p_id='EX426' THEN label:=label||' · '||(r->>'direction_instruction');END IF;
 IF mode='count' AND p_id IN ('EX432','EXW026') THEN label:=label||case when r->>'count_semantics'='total' then ' au total' else '' end||' · '||coalesce(r->>'direction_instruction',r->>'movement_instruction');END IF;
 IF p_id in ('EX474','EX481') AND mode='time' THEN$x$);
 patched:=replace(patched,$x$ IF mode='count' THEN work:=n*CASE WHEN unit='barreaux' THEN 4 ELSE 30 END; trans:=10;$x$,$x$ IF mode='count' AND p_id='EX583' THEN work:=n*CASE WHEN unit='barreaux' THEN 4 ELSE 30 END; trans:=10;$x$);
 patched:=replace(patched,$x$n*(tempo_down+tempo_pause+1)*CASE$x$,$x$(r->>'execution_target_reps')::numeric*(tempo_down+tempo_pause+1)*CASE$x$);
 patched:=replace(patched,$x$r:=r||jsonb_build_object('target_range_min',lo,'target_range_max',hi);$x$,$x$r:=r||jsonb_build_object('target_range_min',lo*case when p_id='EX426' and p_dose->'per_direction'='true'::jsonb then 2 else 1 end,'target_range_max',hi*case when p_id='EX426' and p_dose->'per_direction'='true'::jsonb then 2 else 1 end);$x$);
 IF patched=def THEN RAISE EXCEPTION 'Personal count anchor';END IF; EXECUTE patched;
 def:=pg_get_functiondef('public.routine_configuration_valid_v6(text,jsonb,jsonb,integer)'::regprocedure);
 IF md5(def)<>'ef1b48d62210a8bb6e98abd39783c582' THEN RAISE EXCEPTION 'Unexpected routine count validator';END IF;
 patched:=replace(def,$x$(e-array['name','exercise_id','sets','execution_target_count','count_unit'])<>'{}'::jsonb$x$,$x$(e-array['name','exercise_id','sets','execution_target_count','count_unit','execution_side_mode','count_semantics','rest_between_sides_seconds'])<>'{}'::jsonb
       or ((e?'execution_side_mode' or e?'count_semantics' or e?'rest_between_sides_seconds') and not coalesce(e->>'exercise_id'='EXW026' AND e->>'execution_side_mode'='successive' AND e->>'count_semantics'='per_side',false))$x$);
 patched:=replace(patched,$x$     x:=(e-array['execution_target_count','count_unit'])||'{"reps":1}'::jsonb;$x$,$x$     x:=(e-array['execution_target_count','count_unit','count_semantics'])||'{"reps":1}'::jsonb;
     if e->>'count_semantics'='per_side' then x:=x||'{"reps_semantics":"per_side"}'::jsonb;end if;$x$);
 IF patched=def THEN RAISE EXCEPTION 'Routine count anchor';END IF; EXECUTE patched;
END $guard$;
DO $qa$
DECLARE x record;r jsonb;a jsonb;b jsonb;c int:=0;n int:=0; e text;
BEGIN
 FOR x IN SELECT * FROM qa_count LOOP
  r:=public.c2_solver_prescription(NULL,x.id,x.stimulus,x.mechanic,'MAINTAIN','[]');
  IF x.id IN ('EX426','EX432','EXW026') AND x.mechanic='WARMUP' AND x.stimulus->>'preparation_context'='composer_mobility_v1' THEN
   IF x.id='EX426' THEN
    IF r-ARRAY['direction_semantics','direction_instruction','execution_directions'] IS DISTINCT FROM x.old THEN RAISE EXCEPTION 'Hip dose drift';END IF;
   ELSE
    IF r->>'count_unit'<>'pas' OR r->>'count_semantics'<>'total' OR (r->>'reps_min')::numeric<>(x.old->>'reps_min')::numeric*2 OR (r->>'reps_max')::numeric<>(x.old->>'reps_max')::numeric*2 THEN RAISE EXCEPTION 'Step dose drift %',x.id;END IF;
    a:=public.c3_unit_estimate(x.id,x.old,'c3-sim-default'); b:=public.c3_unit_estimate(x.id,r,'c3-sim-default');
    IF a-ARRAY['reps_each'] IS DISTINCT FROM b-ARRAY['reps_each'] THEN RAISE EXCEPTION 'Step C3 drift %',x.id;END IF;
    r:=public.exercise_preparation_count_projection_v1(x.id,r,(r->>'reps_min')::int);
    b:=public.c3_unit_estimate(x.id,r,'c3-sim-default');
    a:=public.c3_unit_estimate(x.id,x.old||jsonb_build_object('reps_max',x.old->'reps_min'),'c3-sim-default');
    IF a->'reps_total' IS DISTINCT FROM b->'count_total' OR a->'estimated_active_work_seconds' IS DISTINCT FROM b->'estimated_active_work_seconds' OR b?'reps_total' THEN RAISE EXCEPTION 'Count C3 drift % % %',x.id,a,b;END IF;
   END IF;c:=c+1;
  ELSIF r IS DISTINCT FROM x.old THEN RAISE EXCEPTION 'Unrelated C2 changed % %',x.id,x.mechanic;END IF;n:=n+1;
 END LOOP;
 r:=public.week_personal_program_prescription_v1('EX426','{"sets":2,"rest_seconds":0,"target":5,"mode":"reps","per_direction":true}','WARMUP');
 a:=public.c3_unit_estimate('EX426',r,'c3-sim-default');
 IF NOT r @> '{"execution_target_reps":10,"reps_semantics":"per_side"}' OR a->>'reps_total' IS DISTINCT FROM '20.00' THEN RAISE EXCEPTION '5 per hip/direction % %',r,a;END IF;
 r:=public.week_personal_program_prescription_v1('EX426','{"sets":2,"rest_seconds":0,"target":5,"mode":"reps"}','WARMUP');
 IF NOT r @> '{"execution_target_reps":5,"reps_semantics":"per_side"}' THEN RAISE EXCEPTION 'Manual hip target changed';END IF;
 r:=public.week_personal_program_prescription_v1('EXW026','{"sets":2,"rest_seconds":0,"target":7,"mode":"count","count_unit":"pas","per_side":true}','WARMUP');
 a:=public.c3_unit_estimate('EXW026',r,'c3-sim-default');
 IF NOT r @> '{"execution_target_count":7,"count_semantics":"per_side","execution_side_mode":"successive"}' OR a->>'count_total' IS DISTINCT FROM '14.00' OR r?'reps_min' THEN RAISE EXCEPTION 'Explicit count scope % %',r,a;END IF;
 r:=public.week_personal_program_prescription_v1('EX432','{"sets":2,"rest_seconds":0,"target":7,"mode":"count","count_unit":"pas"}','WARMUP');
 IF NOT r @> '{"execution_target_count":7,"count_semantics":"total"}' OR r?'reps_min' THEN RAISE EXCEPTION 'Manual step total';END IF;
 r:=public.week_personal_program_prescription_v1('EX426','{"sets":2,"rest_seconds":0,"target":5,"mode":"reps","per_direction":true,"range_min":4,"range_max":6}','WARMUP');
 IF NOT r @> '{"target_range_min":8,"target_range_max":12,"execution_target_reps":10}' THEN RAISE EXCEPTION 'Directional range drift';END IF;
 BEGIN
  PERFORM public.week_personal_program_prescription_v1('EX426','{"sets":2,"rest_seconds":0,"target":5,"mode":"reps","per_direction":true,"per_side":false}','WARMUP');
  RAISE EXCEPTION 'Contradictory hip scope accepted';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'PERSONAL_PROGRAM_INVALID_DIRECTION' THEN RAISE;END IF; END;
 BEGIN
  PERFORM public.week_personal_program_prescription_v1('EX432','{"sets":2,"rest_seconds":0,"target":7,"mode":"count","count_unit":"pas","per_side":true}','WARMUP');
  RAISE EXCEPTION 'Travel direction treated as anatomical side';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'PERSONAL_PROGRAM_INVALID_SIDE' THEN RAISE;END IF; END;
 IF c<>3 THEN RAISE EXCEPTION 'Coverage %',c;END IF;
 PERFORM set_config('qa.report',jsonb_build_object('matrix',n,'changed',c,'explicit_manual',7)::text,true);
END $qa$;
DO $flow$
DECLARE i int; e text; uid uuid; draft jsonb; pr jsonb; co jsonb; it uuid; sid uuid; actual jsonb; gen jsonb; eq text[]; report jsonb:='[]'; se uuid; replacement text; exclusions text[]; preview jsonb; swapped jsonb;
BEGIN
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 FOR i IN 1..3 LOOP
  e:=(ARRAY['EX426','EX432','EXW026'])[i];
  uid:=('00000000-0000-4000-8000-0000000499'||lpad(i::text,2,'0'))::uuid;
  PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(uid,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-count-direction-'||i||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(uid,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
  PERFORM set_config('request.jwt.claim.sub',uid::text,true);
  draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'skill_engine_version','C4_COMPOSER_SKILL_V1','duration_minutes',45,'environment_code','HOME','progression_intent','MAINTAIN','intent',jsonb_build_object('key','STRENGTH','focus','Strength'),'architecture',jsonb_build_object('key','direction-qa','blocks',jsonb_build_array(jsonb_build_object('type','WARMUP','minutes',6,'exercises',jsonb_build_array(jsonb_build_object('id',e))))));
  pr:=public.week_composer_prescription_preview_v1(uid,draft,eq);
  IF pr->>'status' IS DISTINCT FROM 'PREVIEW' OR (i=1 AND pr#>>'{blocks,0,exercises,0,direction_semantics}' IS DISTINCT FROM 'total') OR (i>1 AND pr#>>'{blocks,0,exercises,0,count_semantics}' IS DISTINCT FROM 'total') THEN RAISE EXCEPTION 'Preview direction missing %',e; END IF;
  INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(uid,0,current_date,'available',45,'Strength','MAINTAIN','{"w11":{}}') RETURNING id INTO it;
  PERFORM public.week_save_composer_draft_v1(uid,it,draft);
  co:=public.week_compile_composer_day_j_v1(uid,it,current_date,6,ARRAY['Aucune'],eq,'HOME');
  IF co->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Compile failed % %',e,co->>'status';END IF;
  sid:=(co->>'session_id')::uuid;
  SELECT prescription_json INTO actual FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=e;
  SELECT generated_workout#>'{blocks,0,exercises,0,prescription_json}' INTO gen FROM public.workout_sessions WHERE id=sid;
  IF actual IS DISTINCT FROM gen THEN RAISE EXCEPTION 'Transport drift % % %',e,actual,gen;END IF;
  IF i=1 THEN
   IF NOT actual @> '{"direction_semantics":"total","reps_semantics":"per_side","reps_min":8}' OR actual->'reps_min' IS DISTINCT FROM pr#>'{blocks,0,exercises,0,reps}' THEN RAISE EXCEPTION 'Hip dose drift %',actual;END IF;
  ELSE
   IF NOT actual @> '{"count_semantics":"total","count_unit":"pas","execution_target_count":16}' OR actual?'reps_min' OR actual?'reps_semantics' OR actual->'execution_target_count' IS DISTINCT FROM pr#>'{blocks,0,exercises,0,execution_target_count}' THEN RAISE EXCEPTION 'Step transport drift %',actual;END IF;
  END IF;
  SELECT id INTO se FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=e;
  replacement:=(ARRAY['EXW039','EX431','EX428'])[i];
  SELECT array_agg(id) INTO exclusions FROM public.exercises WHERE id<>replacement;
  preview:=public.c4_non_wod_swap_candidate_v3(uid,se,'equivalent',exclusions,NULL);
  IF i=1 THEN
   IF preview->>'status' IS DISTINCT FROM 'AVAILABLE' OR preview->>'new_exercise_id' IS DISTINCT FROM replacement THEN RAISE EXCEPTION 'Hip swap preview %',preview->>'status';END IF;
   swapped:=public.c4_swap_session_exercise_v3(uid,se,'equivalent',exclusions,false);
   IF swapped->>'status' IS DISTINCT FROM 'APPLIED' THEN RAISE EXCEPTION 'Hip apply %',swapped->>'status';END IF;
   IF (SELECT prescription_json FROM public.workout_session_exercises WHERE id=se) IS DISTINCT FROM preview#>'{substitute,prescription_json}' THEN RAISE EXCEPTION 'Hip swap transport';END IF;
   swapped:=public.c4_swap_session_exercise_v3(uid,se,'equivalent',ARRAY[]::text[],true);
   IF swapped->>'status' IS DISTINCT FROM 'APPLIED' OR swapped->>'new_exercise_id' IS DISTINCT FROM e OR NOT (SELECT prescription_json FROM public.workout_session_exercises WHERE id=se) @> '{"direction_semantics":"total","reps_semantics":"per_side","reps_min":8}'::jsonb THEN RAISE EXCEPTION 'Hip undo %',swapped->>'status';END IF;
  ELSE
   -- Same preparation role does not make different movement patterns equivalent.
   IF preview->>'status' IS DISTINCT FROM 'NO_SAFE_SWAP' THEN RAISE EXCEPTION 'Unrelated substitute accepted';END IF;
   IF public.c4_swap_session_exercise_v3(uid,se,'equivalent',exclusions,false)->>'status' IS DISTINCT FROM 'NO_SAFE_SWAP' THEN RAISE EXCEPTION 'Unsafe apply';END IF;
  END IF;
  report:=report||jsonb_build_array(jsonb_build_object('id',e,'count',actual->'execution_target_count','reps',actual->'reps_min','swap_check',CASE WHEN i=1 THEN 'PASS' ELSE 'EXPECTED_REFUSAL' END));
 END LOOP;
 PERFORM set_config('qa.flow',report::text,true);
END $flow$;
DO $program$
DECLARE i int; u uuid; model uuid; item uuid; sid uuid; d jsonb; pr jsonb; co jsonb; x jsonb; a jsonb; gen jsonb; report jsonb:='[]'; scope text; per_side boolean; e text;
BEGIN
 FOR i IN 1..4 LOOP
  u:=('00000000-0000-4000-8000-0000000500'||lpad(i::text,2,'0'))::uuid;
  PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-program-combined-'||i||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  INSERT INTO public.user_equipment_inventory(user_id,equipment_id,inventory_mode,quantity,load_kg) VALUES(u,'E03','fixed_load',2,8);
  per_side:=i=2;scope:=CASE WHEN per_side THEN 'per_side' ELSE 'total' END;
  e:=CASE WHEN i=1 THEN 'EX586' ELSE 'EX587' END;
  INSERT INTO public.personal_workout_models(user_id,name,origin,source_key,source_payload) VALUES(u,'QA alternance','PROGRAM','qa-alt-'||i,jsonb_build_object('environment_code','HOME','exercises',jsonb_build_array(jsonb_build_object('candidate_ids',jsonb_build_array(e)),jsonb_build_object('candidate_ids',jsonb_build_array('EX517'))))) RETURNING id INTO model;
  d:=jsonb_build_object('creation_request_id','qa-alt-'||i,'personal_program_version','PERSONAL_PROGRAM_V1','environment_code','HOME','target_region','Upper','intent',jsonb_build_object('focus','Strength'),'equipment_ids','["E03","E11","E05"]'::jsonb,'architecture',jsonb_build_object('title','QA alternance','blocks',jsonb_build_array(
  jsonb_build_object('type','WARMUP','minutes',5,'exercises',jsonb_build_array(jsonb_build_object('id',(ARRAY['EX426','EX432','EXW026','EXW026'])[i],'authored_dose',CASE WHEN i=1 THEN '{"sets":2,"target":5,"mode":"reps","per_direction":true,"rest_seconds":0}'::jsonb ELSE jsonb_build_object('sets',2,'target',7,'mode','count','count_unit','pas','per_side',i=4,'rest_seconds',0) END))),
  jsonb_build_object('type','STRENGTH','minutes',85,'exercises',jsonb_build_array(jsonb_build_object('id',e,'authored_dose',jsonb_build_object('sets',3,'target',7,'mode','reps','rest_seconds',60,'per_side',per_side)),jsonb_build_object('id','EX517','authored_dose',jsonb_build_object('sets',3,'target',7,'mode','reps','rest_seconds',60)))))));
  pr:=public.week_composer_prescription_preview_v1(u,d,ARRAY['E03','E11','E05']);
  IF pr->>'status'<>'PREVIEW' THEN RAISE EXCEPTION 'Preview failed';END IF;
  IF NOT pr#>'{blocks,0,exercises,0,prescription_json}' @> (CASE WHEN i=1 THEN '{"direction_semantics":"total","reps_semantics":"per_side","execution_target_reps":10}'::jsonb ELSE jsonb_build_object('count_unit','pas','count_semantics',CASE WHEN i=4 THEN 'per_side' ELSE 'total' END,'execution_target_count',7) END) OR NOT pr#>'{blocks,1,exercises,0,prescription_json}' @> jsonb_build_object('execution_side_mode','alternating','reps_semantics',scope,'execution_target_reps',7,'load_scope','per_implement') THEN RAISE EXCEPTION 'Preview lost scope';END IF;
  IF NOT pr#>'{blocks,1,exercises,1,prescription_json}' @> '{"execution_side_mode":"alternating","reps_semantics":"total","execution_target_reps":7}'::jsonb THEN RAISE EXCEPTION 'Historical step-up dose changed';END IF;
  co:=public.week_plan_personal_program_v1(model,current_date,d,NULL);
  IF co->>'status'<>'SAVED' THEN RAISE EXCEPTION 'Planning failed %',co->>'status';END IF;
  item:=(co->>'plan_item_id')::uuid;
  co:=public.week_compile_composer_day_j_v1(u,item,current_date,6,ARRAY['Aucune'],ARRAY['E03','E11','E05'],'HOME');
  IF co->>'status'<>'READY' THEN RAISE EXCEPTION 'Compile failed %',co->>'status';END IF;
  sid:=(co->>'session_id')::uuid;
  FOR x IN SELECT ex FROM jsonb_array_elements(pr->'blocks') b CROSS JOIN LATERAL jsonb_array_elements(b->'exercises') ex LOOP
   SELECT prescription_json INTO a FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=x->>'id';
   SELECT coalesce(ex->'prescription_json',ex->'prescription') INTO gen FROM public.workout_sessions ws CROSS JOIN LATERAL jsonb_array_elements(ws.generated_workout->'blocks') b CROSS JOIN LATERAL jsonb_array_elements(b->'exercises') ex WHERE ws.id=sid AND coalesce(ex->>'exercise_id',ex->>'id')=x->>'id';
   IF a IS DISTINCT FROM x->'prescription_json' OR gen IS DISTINCT FROM a THEN RAISE EXCEPTION 'Persisted program drift %',x->>'id';END IF;
  END LOOP;
  report:=report||jsonb_build_array(jsonb_build_object('exercise',(ARRAY['EX426','EX432','EXW026','EXW026'])[i],'case',i,'exercises',3,'status','PASS'));
 END LOOP;
 PERFORM set_config('qa.program',report::text,true);
END $program$;
DO $routine$
DECLARE e jsonb:='{"name":"Marche","exercise_id":"EXW026","sets":3,"execution_target_count":7,"count_unit":"pas","count_semantics":"per_side","execution_side_mode":"successive","rest_between_sides_seconds":5}'; x jsonb; m text; params jsonb; n int:=0;
BEGIN
 FOR m IN SELECT unnest(ARRAY['SETS_REPS','CIRCUIT']) LOOP
  params:=CASE WHEN m='CIRCUIT' THEN '{"rounds":3,"rest_seconds":10}'::jsonb ELSE '{}'::jsonb END;
  x:=e||jsonb_build_object('sets',CASE WHEN m='CIRCUIT' THEN 1 ELSE 3 END);
  IF NOT public.routine_configuration_valid_v6(m,params,jsonb_build_array(x),10) THEN RAISE EXCEPTION 'Explicit routine rejected %',m;END IF;
  IF NOT public.routine_configuration_valid_v6(m,params,jsonb_build_array(x-ARRAY['count_semantics','execution_side_mode','rest_between_sides_seconds']),10) THEN RAISE EXCEPTION 'Legacy routine rejected %',m;END IF;
  FOR x IN SELECT * FROM (VALUES(e||'{"exercise_id":"EX432"}'),(e||'{"count_semantics":"total"}'),(e||'{"execution_side_mode":"alternating"}'),(e||'{"rest_between_sides_seconds":9999}'),(e-'count_semantics'),(e||'{"reps":7}')) t(v) LOOP
   IF public.routine_configuration_valid_v6(m,params,jsonb_build_array(x),10) THEN RAISE EXCEPTION 'Invalid routine accepted %',x;END IF;n:=n+1;
  END LOOP;
 END LOOP;
 IF public.routine_configuration_valid_v6('HIIT','{"rounds":3,"work_seconds":20,"rest_seconds":10}',jsonb_build_array(e),10) THEN RAISE EXCEPTION 'Fixed interval count accepted';END IF;
 PERFORM set_config('qa.routine',jsonb_build_object('valid',4,'invalid',n+1)::text,true);
END $routine$;
DO $completion$
DECLARE x record; rows jsonb; j int; sides text[]; side text; payload jsonb; result jsonb; actual jsonb; lid bigint; saved_reps int; adapter jsonb; report jsonb:='[]';
BEGIN
 FOR x IN SELECT w.id,w.session_id,w.exercise_id,w.prescription_json,ws.user_id FROM public.workout_session_exercises w JOIN public.workout_sessions ws ON ws.id=w.session_id
 WHERE ws.user_id IN ('00000000-0000-4000-8000-000000050002','00000000-0000-4000-8000-000000050003','00000000-0000-4000-8000-000000050004') AND w.exercise_id IN ('EX432','EXW026') LOOP
  PERFORM set_config('request.jwt.claim.sub',x.user_id::text,true);
  IF public.e_mark_session_started(x.session_id,current_date)->>'status'<>'IN_PROGRESS' THEN RAISE EXCEPTION 'Start failed';END IF;
  rows:='[]'; sides:=CASE WHEN x.prescription_json->>'count_semantics'='per_side' THEN ARRAY['left','right'] ELSE ARRAY[NULL::text] END;
  FOR j IN 1..(x.prescription_json->>'sets')::int LOOP
   FOREACH side IN ARRAY sides LOOP
    rows:=rows||jsonb_build_array(jsonb_build_object('set_index',j,'side',side,'count_actual',(x.prescription_json->>'execution_target_count')::int,'count_unit','pas','status','completed'));
   END LOOP;
  END LOOP;
  SELECT jsonb_agg(CASE WHEN w.id=x.id THEN jsonb_build_object('session_exercise_id',w.id,'user_execution_status','completed','performance_actual_json',jsonb_build_object('warmup_sets',rows,'protocol_completed',true,'source','composer_skill_player_v1')) ELSE jsonb_build_object('session_exercise_id',w.id,'user_execution_status','not_completed') END ORDER BY w.id) INTO payload FROM public.workout_session_exercises w WHERE w.session_id=x.session_id;
  result:=public.complete_workout_session_v3(x.session_id,6,4,NULL,payload,NULL,'HOME',NULL,NULL,NULL);
  IF result->>'status' IS DISTINCT FROM 'COMPLETED' THEN RAISE EXCEPTION 'Count completion failed %',result->>'status';END IF;
  SELECT id,actual_json,reps_completed INTO lid,actual,saved_reps FROM public.exercise_logs WHERE session_exercise_id=x.id AND source_kind='internal';
  IF lid IS NULL OR saved_reps IS NOT NULL OR actual->'warmup_sets' IS DISTINCT FROM jsonb_strip_nulls(rows) THEN RAISE EXCEPTION 'Count history changed % reps % %',x.exercise_id,saved_reps,actual;END IF;
  adapter:=public.build_capability_observation_inputs(lid);
  IF adapter->>'excluded' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Prep count promoted to capacity';END IF;
  report:=report||jsonb_build_array(jsonb_build_object('id',x.exercise_id,'scope',x.prescription_json->'count_semantics','rows',jsonb_array_length(rows),'reps',saved_reps,'status','PASS'));
 END LOOP;
 IF jsonb_array_length(report)<>3 THEN RAISE EXCEPTION 'Count closure fixture missing %',report;END IF;
 PERFORM set_config('qa.complete',report::text,true);
END $completion$;
SELECT current_setting('qa.report')::jsonb report,current_setting('qa.flow')::jsonb flow,current_setting('qa.program')::jsonb programs,current_setting('qa.routine')::jsonb routines,current_setting('qa.complete')::jsonb completion;
ROLLBACK;