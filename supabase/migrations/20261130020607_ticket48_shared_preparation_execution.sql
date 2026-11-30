-- #48 P4: common prescription, durable execution and protected preparation swaps.
CREATE FUNCTION public.exercise_preparation_repetition_envelope_v1(p_exercise_id text, p_prescription jsonb)
RETURNS jsonb LANGUAGE sql IMMUTABLE SET search_path TO 'public' AS $function$
  SELECT CASE
    WHEN p_exercise_id NOT IN ('EXW034','EXW035','EXW039','EX426','EX432','EXW026')
      OR p_prescription->>'reps_semantics' IS DISTINCT FROM 'per_side'
      OR jsonb_typeof(p_prescription->'reps_min') IS DISTINCT FROM 'number'
      OR jsonb_typeof(p_prescription->'reps_max') IS DISTINCT FROM 'number'
      OR p_prescription ?| ARRAY['duration_seconds_min','distance_meters_min']
    THEN p_prescription
    WHEN p_exercise_id = 'EX426' THEN p_prescription || public.exercise_repetition_execution_contract_v1(p_exercise_id)
    ELSE p_prescription || public.exercise_repetition_execution_contract_v1(p_exercise_id) ||
      jsonb_build_object('reps_semantics','total',
        'reps_min',(p_prescription->>'reps_min')::numeric*2,
        'reps_max',(p_prescription->>'reps_max')::numeric*2)
  END
$function$;

CREATE FUNCTION public.exercise_finalize_preparation_v1(p_exercise_id text,p_prescription jsonb)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SET search_path TO 'public' AS $function$
DECLARE r jsonb:=public.exercise_preparation_repetition_envelope_v1(p_exercise_id,p_prescription);
  quantity integer; maximum integer;
BEGIN
  IF r->>'count_unit'='pas' AND jsonb_typeof(r->'reps_min')='number' THEN
    quantity:=(r->>'reps_min')::integer;
    maximum:=(r->>'reps_max')::integer;
    r:=public.exercise_preparation_count_projection_v1(p_exercise_id,r,quantity)||
      jsonb_build_object('target_range_min',quantity,'target_range_max',maximum,
        'text',quantity||' pas au total · '||coalesce(r->>'direction_instruction',r->>'movement_instruction'));
  END IF;
  IF NOT (r ?| ARRAY['reps_min','duration_seconds_min','distance_meters_min','execution_target_count']) THEN
    RETURN p_prescription;
  END IF;
  RETURN r||jsonb_build_object('sets',coalesce((r->>'warmup_rounds')::integer,1),
    'preparation_execution_version','preparation-execution-v1');
END
$function$;

DO $candidate$
DECLARE definition text; updated text; anchor text; start_at integer; end_at integer;
BEGIN
  definition:=pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure);
  IF md5(definition)<>'ad743e24f3952727ec28d401c92f80c0' THEN RAISE EXCEPTION 'Unexpected C2'; END IF;
  start_at:=strpos(definition,'  -- Only qualified Composer preparation.');
  end_at:=strpos(definition,'  -- A confirmed resolution');
  IF start_at=0 OR end_at<=start_at THEN RAISE EXCEPTION 'C2 preparation anchors missing'; END IF;
  updated:=overlay(definition placing $patch$
  IF upper(p_mechanic_key)='WARMUP' AND p_stimulus->>'preparation_context'='composer_mobility_v1' THEN
    r:=public.exercise_preparation_repetition_envelope_v1(p_exercise_id,r);
  END IF;
$patch$ from start_at for end_at-start_at);
  EXECUTE updated;

  definition:=pg_get_functiondef('public.c4_apply_preparation_quality_v3_pre_exercise_coherence_v1(uuid,jsonb,text[],jsonb,text,integer,text)'::regprocedure);
  IF md5(definition)<>'499b2ccab7ea81ba2335e1f979123c3d' THEN RAISE EXCEPTION 'Unexpected preparation producer'; END IF;
  anchor:='        v_new:=v_new||jsonb_build_array(jsonb_build_object(';
  IF (length(definition)-length(replace(definition,anchor,'')))/length(anchor)<>4 THEN
    RAISE EXCEPTION 'Historical preparation insertion anchors changed';
  END IF;
  updated:=replace(definition,anchor,
    '        v_pres:=public.exercise_finalize_preparation_v1(rec.id,v_pres);'||chr(10)||anchor);
  EXECUTE updated;
END $candidate$;

DO $checkpoint$
DECLARE routine text; signature text; expected_hash text; definition text; anchor text;
  eligibility text:=$eligible$(s.planning_context_json->>'session_source' IS DISTINCT FROM 'W11_COMPOSER_DAY_J'
    AND NOT EXISTS (SELECT 1 FROM public.workout_session_exercises e WHERE e.session_id=s.id
      AND e.block_key IN ('unlock','warm_up','warmup')
      AND e.prescription_json->>'preparation_execution_version'='preparation-execution-v1'))$eligible$;
BEGIN
  FOR routine,signature,expected_hash IN SELECT * FROM (VALUES
    ('composer_player_progress_read_v1','uuid','f0a5cc877ce8ed94ae77c9d86f64f75d'),
    ('composer_player_progress_save_v1','uuid,text,integer,jsonb','5682a04e1cb32d0f748c7d0f460cebd9'),
    ('composer_player_progress_rebase_v1','uuid,text','e3d19ccec37760063fc0fd645cb72e70')
  ) AS expected(routine,signature,hash) LOOP
    definition:=pg_get_functiondef(('public.'||routine||'('||signature||')')::regprocedure);
    IF md5(definition) IS DISTINCT FROM expected_hash THEN RAISE EXCEPTION 'Unexpected checkpoint definition %',routine; END IF;
    definition:=replace(definition,$src$s.planning_context_json->>'session_source' is distinct from 'W11_COMPOSER_DAY_J'$src$,eligibility);
    IF routine='composer_player_progress_rebase_v1' THEN
      anchor:=$src$   union select e->>'id' from jsonb_array_elements(stored->'contract_instances') e where$src$;
      definition:=replace(definition,anchor,$guard$   union select e->>'id'
     from jsonb_array_elements(stored->'contract_instances') e
     cross join lateral (select case e->>'block_key' when 'unlock' then p->'unlockRuntime'
       when 'warmup' then p->'warmupRuntime' when 'warm_up' then p->'warmupRuntime' end as runtime) r
     where e#>>'{prescription,preparation_execution_version}'='preparation-execution-v1'
       and (coalesce((r.runtime->>'index')::int,0)>0 or r.runtime->>'runningSince' is not null
         or coalesce((r.runtime->>'elapsedSeconds')::numeric,0)>0 or r.runtime->>'restUntil' is not null
         or r.runtime->>'actual' is not null)
$guard$||anchor);
    END IF;
    EXECUTE definition;
  END LOOP;
  definition:=pg_get_functiondef('public.c3_unit_estimate(text,jsonb,text)'::regprocedure);
  IF md5(definition)<>'b3571510b37e2af23ab9859ebfe0bb95' THEN RAISE EXCEPTION 'Unexpected C3'; END IF;
  anchor:='v_reps_max:=v_reps_min;';
  IF (length(definition)-length(replace(definition,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Missing count estimate anchor'; END IF;
  EXECUTE replace(definition,anchor,$patch$v_reps_max:=v_reps_min;
    if p_prescription->>'preparation_execution_version'='preparation-execution-v1'
       and jsonb_typeof(p_prescription->'target_range_max')='number' then
      v_reps_max:=greatest(v_reps_min,(p_prescription->>'target_range_max')::numeric);
    end if;$patch$);
END $checkpoint$;

DO $swap$
DECLARE d text; anchor text;
BEGIN
  d:=pg_get_functiondef('public.c4_non_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure);
  IF md5(d)<>'dac6d2c4b5a8c6594d64699d40f153a9' THEN RAISE EXCEPTION 'Unexpected warm-up Swap'; END IF;
  d:=replace(d,'v_lesson_count int;','v_lesson_count int; v_historical_preparation boolean:=false; v_preparation_runtime jsonb;');
  anchor:=$a$  select * into ws from public.workout_sessions where id=target.session_id and user_id=p_user_id;$a$;
  d:=replace(d,anchor,anchor||$a$
  v_historical_preparation:=v_block_key in ('warmup','unlock') and coalesce(
    target.prescription_json->>'preparation_execution_version'='preparation-execution-v1',false);
  if v_historical_preparation then
    v_saved:=ws.planning_context_json->'composer_player_progress_v1';
    v_progress:=v_saved->'progress';
    v_preparation_runtime:=v_progress->(case when v_block_key='unlock' then 'unlockRuntime' else 'warmupRuntime' end);
    if (v_saved is not null and (
        v_saved->>'contract_key' is distinct from public.composer_player_contract_key_v1(ws.generated_workout,ws.mechanic_json)
        or jsonb_typeof(v_saved->'contract_instances') is distinct from 'array'))
      or coalesce((v_preparation_runtime->>'index')::int,0)>0
      or v_preparation_runtime->>'runningSince' is not null
      or coalesce((v_preparation_runtime->>'elapsedSeconds')::numeric,0)>0
      or v_preparation_runtime->>'restUntil' is not null
      or v_preparation_runtime->>'actual' is not null
      or exists(select 1 from public.workout_session_exercises e where e.session_id=ws.id
        and (case e.block_key when 'warm_up' then 'warmup' else e.block_key end)=v_block_key and (e.status<>'pending' or e.user_execution_status<>'pending'))
      or exists(select 1 from jsonb_array_elements(coalesce(v_progress->'exercises','[]')) e
        join public.workout_session_exercises w on w.id::text=e->>'sessionExerciseId'
        where w.session_id=ws.id and (case w.block_key when 'warm_up' then 'warmup' else w.block_key end)=v_block_key
          and (e->>'status'<>'pending' or e->>'userExecutionStatus'<>'pending')) then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,
        'reason','WARMUP_SWAP_REALIZED_BLOCK_PROTECTED','session_exercise_id',p_session_exercise_id);
    end if;
  end if;
$a$);
  anchor:=$a$  if v_block_key='warmup' and target.prescription_json->>'source'='w11_composer_day_j_v1'
     and target.prescription_json->>'finalized'='true' then$a$;
  IF strpos(d,anchor)=0 THEN RAISE EXCEPTION 'Warm-up Swap branch missing'; END IF;
  d:=replace(d,anchor,$a$  if v_historical_preparation or (v_block_key='warmup' and target.prescription_json->>'source'='w11_composer_day_j_v1'
     and target.prescription_json->>'finalized'='true') then$a$);
  d:=replace(d,$a$    v_rest:=nullif(target.prescription_json->>'rest_seconds','')::int;$a$,
    $a$    v_rest:=coalesce(nullif(target.prescription_json->>'rest_seconds','')::int,case when v_historical_preparation then 0 end);$a$);
  anchor:=$a$    v_unit:=public.c3_unit_estimate(v_candidate.id,v_pres,'c3-sim-default');
    v_total:=v_rounds*$a$;
  IF strpos(d,anchor)=0 THEN RAISE EXCEPTION 'Warm-up Swap estimate missing'; END IF;
  d:=replace(d,anchor,$a$    if v_historical_preparation then
      v_pres:=(v_pres-'source')||jsonb_strip_nulls(jsonb_build_object(
        'warmup_rounds',target.prescription_json->'warmup_rounds',
        'warmup_role',coalesce(v_candidate.warmup_role,target.old_warmup_role,target.prescription_json->>'warmup_role'),
        'block_role',v_block_key,
        'unlock_role',target.prescription_json->'unlock_role',
        'activation_counts_as_unlock',target.prescription_json->'activation_counts_as_unlock',
        'allocated_duration_seconds',target.prescription_json->'allocated_duration_seconds',
        'per_round_target_seconds',target.prescription_json->'per_round_target_seconds',
        'warmup_target_exercise_id',target.prescription_json->'warmup_target_exercise_id',
        'warmup_target_block',target.prescription_json->'warmup_target_block',
        'fatigue_target',target.prescription_json->'fatigue_target',
        'effort_semantics',target.prescription_json->'effort_semantics',
        'preparation_quality_version',target.prescription_json->'preparation_quality_version',
        'preparation_execution_version',target.prescription_json->'preparation_execution_version'));
    end if;
$a$||anchor);
  d:=replace(d,$a$    for v_other in select exercise_id,prescription_json$a$,$a$    if v_historical_preparation and (nullif(target.prescription_json->>'allocated_duration_seconds','') is null
      or v_total>(target.prescription_json->>'allocated_duration_seconds')::numeric) then
      return jsonb_build_object('status','NO_SAFE_SWAP','mutated',false,
        'reason','WARMUP_SWAP_SLOT_UNAVAILABLE','session_exercise_id',p_session_exercise_id);
    end if;
    for v_other in select exercise_id,prescription_json$a$);
  d:=replace(d,$a$or (v_other_pres->>'rest_seconds')::int is distinct from v_rest$a$,
    $a$or coalesce((v_other_pres->>'rest_seconds')::int,case when v_historical_preparation then 0 end) is distinct from v_rest$a$);
  anchor:=$a$  if v_block_key not in ('warmup','tabata','skill') then$a$;
  d:=replace(d,anchor,$a$  if v_block_key not in ('warmup','tabata','skill')
    and not (v_block_key='unlock' and target.prescription_json->>'preparation_execution_version' IS NOT DISTINCT FROM 'preparation-execution-v1') then$a$);
  anchor:=$a$      or (v_block_key='tabata' and 'Core'=any(e.usable_for)$a$;
  d:=replace(d,anchor,$a$      or (v_block_key='unlock' and 'Warm-up'=any(e.usable_for) and coalesce(e.warmup_eligible,false)
        and e.warmup_role=target.prescription_json->>'unlock_role'
        and coalesce(e.warmup_intensity,99)<=2 and coalesce(e.fatigue_score,99)<=2 and coalesce(e.joint_impact,99)<=2)
$a$||anchor);
  d:=replace(d,$a$block_key in ('warmup','warm_up') loop$a$,
    $a$(case block_key when 'warm_up' then 'warmup' else block_key end)=v_block_key loop$a$);
  EXECUTE d;
END $swap$;
DO $routes$
DECLARE definition text;
BEGIN
 definition:=pg_get_functiondef('public.c4_swap_session_exercise_v3_pre_provenance_roundtrip(uuid,uuid,text,text[],boolean)'::regprocedure);
 IF md5(definition)<>'d8c5d46d950d3d8f05db519c878701d8' THEN RAISE EXCEPTION 'Unexpected Swap mutation'; END IF;
 definition:=replace(definition,$a$elsif v_block_key in ('warmup','tabata','skill') then$a$,$a$elsif v_block_key in ('unlock','warmup','tabata','skill') then$a$);
 definition:=replace(definition,$a$if v_block_key='tabata' and v_pres->>'source'='w11_composer_day_j_v1' and ws.planning_context_json?'composer_player_progress_v1' then$a$,
   $a$if ((v_block_key='tabata' and v_pres->>'source'='w11_composer_day_j_v1') or
       (v_block_key in ('unlock','warmup') and v_pres->>'preparation_execution_version'='preparation-execution-v1'))
      and ws.planning_context_json?'composer_player_progress_v1' then$a$);
 EXECUTE definition;

 definition:=pg_get_functiondef('public.get_workout_swap_availability(uuid)'::regprocedure);
 IF md5(definition)<>'27e4fd824c3b050029a9d174d2699282' THEN RAISE EXCEPTION 'Unexpected session Swap availability'; END IF;
 EXECUTE replace(definition,$a$v_block_key in ('warmup','tabata','skill','wod')$a$,$a$v_block_key in ('unlock','warmup','tabata','skill','wod')$a$);
 definition:=pg_get_functiondef('public.get_workout_swap_availability_for_exercise_v1(uuid)'::regprocedure);
 IF md5(definition)<>'a52ba762d89e9b716a5fe26e6b64a524' THEN RAISE EXCEPTION 'Unexpected station Swap availability'; END IF;
 EXECUTE replace(definition,$a$v_block_key in ('warmup','tabata','skill','wod')$a$,$a$v_block_key in ('unlock','warmup','tabata','skill','wod')$a$);
END $routes$;
