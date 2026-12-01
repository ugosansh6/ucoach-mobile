-- #57.1: live synthetic catalogue matrix; no user or persisted workout data.
BEGIN;
DO $qa$
DECLARE tested int; outside_bounds int; mismatch int; contexts int; deliberate_preparation int;
BEGIN
 WITH p AS MATERIALIZED (
   SELECT e.id,m,public.c2_solver_prescription('00000000-0000-0000-0000-000000000000'::uuid,e.id,
    '{"focus":"Strength","density":{"score":50}}'::jsonb,m,'MAINTAIN','{}'::jsonb) pres
   FROM public.exercises e CROSS JOIN unnest(ARRAY['SETS_REPS','AMRAP','FOR_TIME','CIRCUIT','EMOM','EVERY_X_MINUTES','ODD_EVEN']) m
 ), q AS MATERIALIZED (
   SELECT id,m,pres,public.m72_execution_target_prescription(pres) target FROM p
 ), u AS MATERIALIZED (
   SELECT *,public.c3_unit_estimate(id,target||jsonb_build_object('block_mechanic',m),'c3-sim-default') est FROM q
 ), metrics AS (
   SELECT pres,(target->>k.metric)::numeric n,(target->>k.lo)::numeric lo_num,(target->>k.hi)::numeric hi_num,(est->>k.unit)::numeric actual
   FROM u CROSS JOIN (VALUES
    ('execution_target_reps','reps_min','reps_max','reps_each'),
    ('execution_target_duration_seconds','duration_seconds_min','duration_seconds_max','duration_seconds'),
    ('execution_target_distance_meters','distance_meters_min','distance_meters_max','distance_meters')
   ) k(metric,lo,hi,unit)
   WHERE jsonb_typeof(target->k.metric)='number' AND jsonb_typeof(target->k.lo)='number' AND jsonb_typeof(target->k.hi)='number'
 )
 SELECT count(*),count(*) FILTER(WHERE n<lo_num OR n>hi_num),count(*) FILTER(WHERE n IS DISTINCT FROM actual),
   (SELECT count(*) FROM p),count(*) FILTER(WHERE pres?'preparation_execution_version' OR pres?'target_range_max')
 INTO tested,outside_bounds,mismatch,contexts,deliberate_preparation FROM metrics;
 IF tested<>contexts OR outside_bounds<>0 OR mismatch<>0 OR deliberate_preparation<>0 THEN
   RAISE EXCEPTION '57.1 matrix: contexts %, doses %, out of bounds %, mismatch %, preparation %',contexts,tested,outside_bounds,mismatch,deliberate_preparation;
 END IF;
 PERFORM set_config('qa.ticket57_matrix',jsonb_build_object('contexts',contexts,'tested',tested,'outside_bounds',outside_bounds,'mismatch',mismatch)::text,true);
END $qa$;
SELECT current_setting('qa.ticket57_matrix')::jsonb AS report;
ROLLBACK;
