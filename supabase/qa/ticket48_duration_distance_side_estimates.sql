-- #48: DEV checks after ticket48_duration_distance_side_estimates.
-- Synthetic fixtures only, no session creation or user data mutation.
DO $qa$
DECLARE
  f record; u jsonb; c jsonb; result jsonb; pres jsonb; block jsonb; preview jsonb;
  expected numeric; quantity numeric; actual numeric; m text; scope text; mins int; unit text; matrix int:=0;
BEGIN
  FOR f IN SELECT * FROM (VALUES
    ('EX098','{"duration_seconds_min":30,"duration_seconds_max":30,"duration_semantics":"per_side"}'::jsonb,'duration_seconds',30,60,60),
    ('EX302','{"distance_meters_min":20,"distance_meters_max":20,"distance_semantics":"per_side"}','distance_meters',20,40,20),
    ('EX043','{"reps_min":6,"reps_max":6,"reps_semantics":"per_side"}','reps_each',6,12,30)
  ) t(id,pres,key,each,total,seconds) LOOP
    u:=public.c3_unit_estimate(f.id,f.pres,'c3-sim-default');
    IF (u->>f.key)::numeric IS DISTINCT FROM f.each OR (u->>'estimated_active_work_seconds')::numeric IS DISTINCT FROM f.seconds OR (u->>case when f.key='reps_each' then 'reps_total' else f.key||'_total' end)::numeric IS DISTINCT FROM f.total OR public.week_composer_manual_unit_v1(f.id,f.pres) IS DISTINCT FROM u THEN RAISE EXCEPTION 'Explicit dose mismatch % %',f.id,u;END IF;
  END LOOP;
  FOR m IN SELECT unnest(ARRAY['AMRAP','CIRCUIT','FOR_TIME','EMOM','SETS_REPS']) LOOP
    FOR scope IN SELECT unnest(ARRAY['total','per_side']) LOOP
      FOR unit IN SELECT unnest(ARRAY['time','distance']) LOOP
        FOR mins IN SELECT unnest(ARRAY[8,20,30]) LOOP
          pres:=case when unit='time' then jsonb_build_object('duration_seconds_min',30,'duration_seconds_max',30,'duration_semantics',scope) else jsonb_build_object('distance_meters_min',20,'distance_meters_max',20,'distance_semantics',scope) end;
          c:=jsonb_build_object('mechanic',m,'exercises',jsonb_build_array(jsonb_build_object('exercise_id',case when unit='time' then 'EX098' else 'EX302' end,'prescription',pres)));
          result:=public.c3_simulate_candidate_wod(c,'{}',60,mins);
          expected:=case when unit='time' then 30 else 10 end * case when scope='per_side' then 2 else 1 end;
          IF (result#>>'{round_model,active_work_seconds}')::numeric IS DISTINCT FROM expected THEN RAISE EXCEPTION 'C3 round estimate mismatch % % % %',m,scope,unit,mins;END IF;
          result:=public.c4_finalize_candidate(c,'{}',60,mins);
          IF m IN ('CIRCUIT','FOR_TIME','EMOM','AMRAP') AND result#>>'{c4_final,status}'='OK' THEN
            quantity:=case when unit='time' then 30 else 20 end * case when scope='per_side' then 2 else 1 end;
            actual:=case when unit='time' then (result#>>'{c4_final,predicted_volume,total_hold_seconds}')::numeric else (result#>>'{c4_final,predicted_volume,total_distance_meters}')::numeric end;
            IF actual IS NULL OR actual<0 OR mod(actual,quantity)<>0 THEN RAISE EXCEPTION 'C4 physical volume mismatch % % % % %',m,scope,unit,mins,actual;END IF;
          END IF;
          matrix:=matrix+1;
        END LOOP;
      END LOOP;
    END LOOP;
  END LOOP;
  block:='{"type":"SKILL","minutes":10,"exercises":[{"id":"EX098","prescription_json":{"sets":3,"duration_seconds":30,"duration_semantics":"per_side","rest_seconds":30,"rest_between_sides_seconds":5}}],"time":{"prescribed_seconds":99}}'::jsonb;
  preview:=public.week_composer_manual_series_preview_v1(block,'{"exercises":[{"id":"EX098"}]}'::jsonb);
  IF (preview#>>'{time,prescribed_seconds}')::numeric IS DISTINCT FROM 264 OR preview#>>'{exercises,0,prescription_json,duration_semantics}' IS DISTINCT FROM 'per_side' THEN RAISE EXCEPTION 'Side hold preview mismatch %',preview;END IF;
  block:='{"type":"SKILL","minutes":10,"exercises":[{"id":"EX302","prescription_json":{"sets":3,"distance_meters":20,"distance_semantics":"per_side","rest_seconds":30,"rest_between_sides_seconds":5}}],"time":{"prescribed_seconds":99}}'::jsonb;
  preview:=public.week_composer_manual_series_preview_v1(block,'{"exercises":[{"id":"EX302"}]}'::jsonb);
  IF (preview#>>'{time,prescribed_seconds}')::numeric IS DISTINCT FROM 153 OR preview#>>'{exercises,0,distance_semantics}' IS DISTINCT FROM 'per_side' THEN RAISE EXCEPTION 'Side distance preview mismatch %',preview;END IF;
  IF matrix<>60 THEN RAISE EXCEPTION 'Fixture count mismatch %',matrix;END IF;
END $qa$;
SELECT 'PASS 60 C3/C4 matrix fixtures, 3 explicit dose cases, 2 series previews' AS result;
