-- #48 lot 4: reuse the automatic preparation envelope after historical slot dosing.
-- Candidate only. Rollback allows comparing the actual C2/C3 definitions in DEV.
BEGIN;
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
    '        v_pres:=public.exercise_preparation_repetition_envelope_v1(rec.id,v_pres);'||chr(10)||anchor);
  EXECUTE updated;
END $candidate$;
DO $qa$
DECLARE id text; original jsonb; projected jsonb; pre jsonb; post jsonb;
BEGIN
 FOR id IN SELECT unnest(ARRAY['EXW034','EXW035','EXW039','EX426','EX432','EXW026','EX421']) LOOP
  original:='{"mechanic":"WARMUP","reps_semantics":"per_side","reps_min":6,"reps_max":10,"allocated_duration_seconds":140,"per_round_target_seconds":46,"warmup_rounds":3}'::jsonb;
  projected:=public.exercise_preparation_repetition_envelope_v1(id,original);
  pre:=public.c3_unit_estimate(id,original,'c3-sim-default');
  post:=public.c3_unit_estimate(id,projected,'c3-sim-default');
  IF pre-ARRAY['reps_each'] IS DISTINCT FROM post-ARRAY['reps_each'] THEN
    RAISE EXCEPTION 'Physical estimate drift % % %',id,pre,post;
  END IF;
  IF id='EX421' AND projected IS DISTINCT FROM original THEN RAISE EXCEPTION 'Unrelated dose changed'; END IF;
  IF id<>'EX421' AND NOT projected @> public.exercise_repetition_execution_contract_v1(id) THEN
    RAISE EXCEPTION 'Missing modality contract %',id;
  END IF;
  IF (projected->>'reps_semantics',projected->>'reps_min',projected->>'reps_max')
    IS DISTINCT FROM (CASE WHEN id IN ('EX421','EX426') THEN 'per_side' ELSE 'total' END,
      CASE WHEN id IN ('EX421','EX426') THEN '6' ELSE '12' END,
      CASE WHEN id IN ('EX421','EX426') THEN '10' ELSE '20' END) THEN
    RAISE EXCEPTION 'Wrong anatomical scope % %',id,projected;
  END IF;
  IF (projected->'allocated_duration_seconds',projected->'per_round_target_seconds',projected->'warmup_rounds')
    IS DISTINCT FROM (original->'allocated_duration_seconds',original->'per_round_target_seconds',original->'warmup_rounds') THEN
    RAISE EXCEPTION 'Preparation slots changed %',id;
  END IF;
  IF public.exercise_preparation_repetition_envelope_v1(id,original||'{"duration_seconds_min":20}'::jsonb)
    IS DISTINCT FROM original||'{"duration_seconds_min":20}'::jsonb THEN RAISE EXCEPTION 'Hold changed %',id; END IF;
 END LOOP;
END $qa$;
SELECT 'PASS 7 candidate envelopes and hold guards' result;
ROLLBACK;
