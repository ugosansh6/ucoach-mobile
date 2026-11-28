-- #48: run in DEV after ticket48_rep_target_physical_totals.
-- Synthetic candidates only, no user sessions or data writes.
DO $qa$
DECLARE
  c jsonb;
  f jsonb;
  p jsonb;
  x jsonb;
  plan jsonb;
  legacy jsonb;
  edited jsonb;
  physical numeric;
  projected numeric;
  scope text;
  minutes int;
  checks int:=0;
BEGIN
  FOR scope IN SELECT unnest(ARRAY['total','per_side','missing']) LOOP
    FOR minutes IN SELECT unnest(ARRAY[8,20,30]) LOOP
      p:='{"reps_min":6,"reps_max":6,"reps":6,"execution_target_reps":6}'::jsonb;
      IF scope<>'missing' THEN p:=p||jsonb_build_object('reps_semantics',scope);END IF;
      c:=jsonb_build_object('mechanic','REP_TARGET','exercises',jsonb_build_array(
        jsonb_build_object('exercise_id','EX043','name','Pistol','prescription',p),
        jsonb_build_object('exercise_id','EX009','name','Push-up','prescription','{"reps_min":10,"reps_max":10,"reps_semantics":"total"}'::jsonb)));
      f:=public.c4_finalize_candidate(c,'{}',60,minutes);
      SELECT sum((z#>>'{prescription,execution_target_reps}')::numeric*CASE WHEN z#>>'{prescription,reps_semantics}'='per_side' THEN 2 ELSE 1 END) INTO physical FROM jsonb_array_elements(f->'exercises') z;
      projected:=(public.c4_candidate_workload_projection_v1(f,'c3-sim-default')->>'total_reps')::numeric;
      IF physical IS DISTINCT FROM (f#>>'{c4_final,mechanic_json,parameters,total_rep_target}')::numeric OR physical IS DISTINCT FROM projected THEN RAISE EXCEPTION 'Physical target mismatch % %',scope,minutes;END IF;
      FOR x IN SELECT value FROM jsonb_array_elements(f->'exercises') LOOP
        IF x#>>'{prescription,reps_semantics}' IS DISTINCT FROM 'total' OR x#>>'{prescription,execution_target_reps}' IS DISTINCT FROM x#>>'{prescription,mechanic_overlay,target_reps}' THEN RAISE EXCEPTION 'Target semantics mismatch';END IF;
      END LOOP;
      IF f#>>'{exercises,0,prescription,reps}' IS DISTINCT FROM f#>>'{exercises,0,prescription,execution_target_reps}' THEN RAISE EXCEPTION 'Stale target survived';END IF;
      checks:=checks+1;
    END LOOP;
  END LOOP;
  plan:=jsonb_build_object('status','READY','mechanic','REP_TARGET','parameters',f#>'{c4_final,mechanic_json,parameters}','candidate',f,'time','{}'::jsonb);
  edited:=public.week_composer_manual_wod_v1(plan,'{"minutes":20,"exercises":[{"id":"EX043","manual_dose":{"reps":6}},{"id":"EX009","manual_dose":{"reps":10}}]}'::jsonb);
  IF (edited#>>'{parameters,total_rep_target}')::numeric IS DISTINCT FROM 16 OR edited#>>'{candidate,exercises,0,prescription,reps_semantics}' IS DISTINCT FROM 'total' THEN RAISE EXCEPTION 'New manual total mismatch';END IF;
  legacy:=jsonb_set(plan,'{candidate,exercises,0,prescription,reps_semantics}','"per_side"');
  IF public.week_composer_manual_wod_v1(legacy,'{"minutes":20,"exercises":[{"id":"EX043"},{"id":"EX009"}]}'::jsonb) IS DISTINCT FROM legacy THEN RAISE EXCEPTION 'Legacy no-edit plan modified';END IF;
  edited:=public.week_composer_manual_wod_v1(legacy,'{"minutes":20,"exercises":[{"id":"EX043","manual_dose":{"reps":6}},{"id":"EX009","manual_dose":{"reps":10}}]}'::jsonb);
  IF (edited#>>'{parameters,total_rep_target}')::numeric IS DISTINCT FROM 22 OR edited#>>'{candidate,exercises,0,prescription,reps_semantics}' IS DISTINCT FROM 'per_side' OR (edited#>>'{candidate,exercises,0,prescription,execution_target_reps}')::numeric IS DISTINCT FROM 6 THEN RAISE EXCEPTION 'Legacy manual per-side mismatch';END IF;
  IF checks<>9 THEN RAISE EXCEPTION 'Fixture count mismatch';END IF;
END $qa$;
SELECT 'PASS 9 Rep Target full-finalizer cases, canonical targets, manual total and legacy no-edit/per-side' AS result;
