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

