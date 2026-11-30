-- #48 P4: compare physical preparation dose, count projection and slots on DEV.
BEGIN;
DO $qa$ 
DECLARE e text; pre jsonb; after jsonb; dose jsonb; normalized jsonb;
BEGIN
 FOREACH e IN ARRAY ARRAY['EXW034','EXW035','EXW039','EX426','EX432','EXW026','EX421'] LOOP
  dose:='{"mechanic":"WARMUP","reps_semantics":"per_side","reps_min":6,"reps_max":10,"allocated_duration_seconds":140,"per_round_target_seconds":46,"warmup_rounds":3}'::jsonb;
  normalized:=public.exercise_finalize_preparation_v1(e,dose);
  pre:=public.c3_unit_estimate(e,dose,'c3-sim-default');
  after:=public.c3_unit_estimate(e,normalized,'c3-sim-default');
  IF (pre-ARRAY['reps_each','reps_total','count_each','count_total','count_unit']) IS DISTINCT FROM
     (after-ARRAY['reps_each','reps_total','count_each','count_total','count_unit']) OR
     coalesce(pre->'reps_total',pre->'count_total') IS DISTINCT FROM coalesce(after->'reps_total',after->'count_total')
  THEN RAISE EXCEPTION 'C3 work or volume differs % % %',e,pre,after; END IF;
  IF NOT normalized @> '{"allocated_duration_seconds":140,"per_round_target_seconds":46,"warmup_rounds":3,"sets":3,"preparation_execution_version":"preparation-execution-v1"}'::jsonb THEN RAISE EXCEPTION 'Slot changed %',normalized; END IF;
  IF e IN ('EX432','EXW026') AND
    (NOT normalized @> '{"count_unit":"pas","count_semantics":"total","execution_target_count":12,"target_range_min":12,"target_range_max":20}'::jsonb
     OR normalized ?| ARRAY['reps_min','reps_max','reps_semantics']) THEN RAISE EXCEPTION 'Wrong true count %',normalized; END IF;
 END LOOP;
 IF NOT public.exercise_finalize_preparation_v1('EX430','{"duration_seconds_min":30,"duration_seconds_max":40,"allocated_duration_seconds":80}') @>
   '{"duration_seconds_min":30,"duration_seconds_max":40,"allocated_duration_seconds":80,"sets":1}'::jsonb THEN
   RAISE EXCEPTION 'Unlock hold changed'; END IF;
END $qa$;
SELECT 'PASS: 7 preparation envelopes and Unlock hold' result;
ROLLBACK;
