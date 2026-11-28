-- #48: exercise the exact live C2 and maturity logic against temporary synthetic rows.
-- No insertion into public capabilities or user tables, no public function replacement.
DO $qa$
DECLARE
  uid uuid:='00000000-0000-4000-8000-000000000048';
  e record; intent text; freshness text; k text; out jsonb; real_out jsonb; fraction numeric; upper_fraction numeric; lo int; hi int; cnt int:=0;
  context_def text:=pg_get_functiondef('public.c2_capability_read_context_v1(uuid,text,text,text,timestamptz)'::regprocedure);
  solver_def text:=pg_get_functiondef('public.c2_solver_prescription_pre_band_resistance_v1(uuid,text,jsonb,text,text,jsonb)'::regprocedure);
  context_copy text; solver_copy text;
BEGIN
  CREATE TEMP TABLE ticket48_capabilities ON COMMIT DROP AS SELECT * FROM public.user_exercise_capabilities WHERE false;
  context_copy:=replace(replace(context_def,'FUNCTION public.c2_capability_read_context_v1(','FUNCTION pg_temp.ticket48_context('),'from public.user_exercise_capabilities','from pg_temp.ticket48_capabilities');
  solver_copy:=replace(replace(replace(solver_def,'FUNCTION public.c2_solver_prescription_pre_band_resistance_v1(','FUNCTION pg_temp.ticket48_solver('),'from public.user_exercise_capabilities','from pg_temp.ticket48_capabilities'),'public.c2_capability_read_context_v1(','pg_temp.ticket48_context(');
  IF context_copy=context_def OR solver_copy=solver_def OR position('from public.user_exercise_capabilities' in context_copy)>0 OR position('from public.user_exercise_capabilities' in solver_copy)>0 OR position('pg_temp.ticket48_capabilities' in context_copy)=0 OR position('pg_temp.ticket48_capabilities' in solver_copy)=0 THEN RAISE EXCEPTION 'Source definition changed: review test copy';END IF;
  EXECUTE context_copy;
  EXECUTE solver_copy;
  FOR e IN SELECT * FROM (VALUES ('EX474','time'),('EX511','time'),('EX521','time'),('EX422','reps')) t(id,family) LOOP
    k:=e.family||'|repeatable';
    FOR freshness IN SELECT unnest(ARRAY['fresh','stale']) LOOP
      DELETE FROM pg_temp.ticket48_capabilities;
      INSERT INTO pg_temp.ticket48_capabilities(user_id,exercise_id,confidence_json,evidence_json,freshness_json,time_envelope,reps_envelope)
      VALUES(uid,e.id,jsonb_build_object(k,jsonb_build_object('score',1)),jsonb_build_object(k,jsonb_build_object('valid_count',100,'effective_evidence',100)),
        jsonb_build_object(k,jsonb_build_object('last_valid_observed_at',case when freshness='fresh' then now() else now()-interval '365 days' end,'half_life_days',45)),
        '{"repeatable":{"repeatable_seconds":40}}','{"repeatable":{"repeatable_reps":20}}');
      FOR intent IN SELECT unnest(ARRAY['MAINTAIN','PROGRESS','RECALIBRATE']) LOOP
        out:=pg_temp.ticket48_solver(uid,e.id,'{}','SETS_REPS',intent,'[]');
        IF freshness='fresh' THEN
          IF (out->>'capability_mature')::boolean IS DISTINCT FROM true THEN RAISE EXCEPTION 'Fresh fixture not mature % %',e.id,intent;END IF;
          fraction:=public.c2_intent_repeatable_fraction_v1(intent);
          upper_fraction:=least(0.90,fraction+0.08);
          IF e.family='time' THEN
            lo:=greatest(5,floor(40*fraction/5)*5)::int;
            hi:=greatest(lo,ceil(40*upper_fraction/5)*5)::int;
            IF out ? 'reps_min' OR out ? 'reps_max' OR out->>'capability_source' IS DISTINCT FROM 'mature_time_envelope_repeatable' OR (out->>'duration_seconds_min')::int IS DISTINCT FROM lo OR (out->>'duration_seconds_max')::int IS DISTINCT FROM hi THEN RAISE EXCEPTION 'Mature time dose mismatch % % %',e.id,intent,out;END IF;
          ELSE
            lo:=greatest(1,floor(20*fraction)::int);hi:=greatest(lo,ceil(20*upper_fraction)::int);
            IF out->>'reps_semantics' IS DISTINCT FROM 'per_side' OR (out->>'reps_min')::int IS DISTINCT FROM lo OR (out->>'reps_max')::int IS DISTINCT FROM hi THEN RAISE EXCEPTION 'Mature side rep mismatch %',out;END IF;
          END IF;
        ELSE
          IF (out->>'capability_mature')::boolean IS DISTINCT FROM false THEN RAISE EXCEPTION 'Stale fixture wrongly mature';END IF;
          real_out:=public.c2_solver_prescription_pre_band_resistance_v1(uid,e.id,'{}','SETS_REPS',intent,'[]');
          IF (out-ARRAY['capability_confidence','capability_freshness','valid_evidence_count','capability_read_context']) IS DISTINCT FROM (real_out-ARRAY['capability_confidence','capability_freshness','valid_evidence_count','capability_read_context']) THEN RAISE EXCEPTION 'Stale fixture does not preserve fallback % %',e.id,intent;END IF;
        END IF;
        cnt:=cnt+1;
      END LOOP;
    END LOOP;
  END LOOP;
  IF cnt<>24 THEN RAISE EXCEPTION 'Fixture count mismatch';END IF;
  DROP FUNCTION pg_temp.ticket48_solver(uuid,text,jsonb,text,text,jsonb);
  DROP FUNCTION pg_temp.ticket48_context(uuid,text,text,text,timestamptz);
  DROP TABLE pg_temp.ticket48_capabilities;
END $qa$;
SELECT 'PASS 24 mature/stale C2 synthetic cases using temporary copies of actual solver and maturity context; no user records changed' AS result;
