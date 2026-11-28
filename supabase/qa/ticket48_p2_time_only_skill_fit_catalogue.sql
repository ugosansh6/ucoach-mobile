-- Updated after EX521 time classification: 19 time-only legacy types, 114 fixtures.
-- #48 P2: postmigration checks, synthetic fixtures only.
DO $qa$
DECLARE
 e record; m text; density int; scope text; budget int; sets int; p jsonb; out jsonb; n int; changed int:=0; fitcount int:=0; metacount int:=0;
 uid uuid:='00000000-0000-4000-8000-000000000048';
BEGIN
 IF (SELECT count(*) FROM public.exercises)<>356 THEN RAISE EXCEPTION 'Catalogue count changed';END IF;
 FOR e IN SELECT id,prescription_type,tracking_modes,movement_side FROM public.exercises WHERE prescription_type IN ('time','time_hold') AND 'time'=any(tracking_modes) AND NOT ('reps'=any(tracking_modes)) AND NOT ('distance'=any(tracking_modes)) LOOP
  FOR m IN SELECT unnest(ARRAY['AMRAP','EMOM','SETS_REPS']) LOOP
   FOR density IN SELECT unnest(ARRAY[50,75]) LOOP
    out:=public.c2_solver_prescription(uid,e.id,jsonb_build_object('density',jsonb_build_object('score',density)),m,'MAINTAIN','[]');
    n:=case when m='SETS_REPS' then 14 when density>=70 then 20 else 16 end;
    IF out ? 'reps_min' OR out ? 'reps_max' OR (out->>'duration_seconds_min')::int IS DISTINCT FROM n OR (out->>'duration_seconds_max')::int IS DISTINCT FROM n THEN RAISE EXCEPTION 'Time-only dose mismatch % % % %',e.id,m,density,out;END IF;
    changed:=changed+1;
   END LOOP;
  END LOOP;
 END LOOP;
 FOR e IN SELECT id,movement_side FROM public.exercises WHERE id IN ('EX_C03','EX045','EX081','EX101','EX134','EX149','EX150','EX460','EX461','EX462','EX465','EX511','EXW040') LOOP
  IF e.movement_side IS DISTINCT FROM (case when e.id='EX_C03' then 'Bilateral' else 'Alternating' end) THEN RAISE EXCEPTION 'Metadata mismatch %',e.id;END IF;
  metacount:=metacount+1;
 END LOOP;
 FOR budget IN SELECT unnest(ARRAY[60,90,120,180,300]) LOOP
  FOR sets IN SELECT unnest(ARRAY[1,2,3]) LOOP
   FOR scope IN SELECT unnest(ARRAY['missing','total','per_side']) LOOP
    p:=jsonb_build_object('sets',sets,'tracking_modes','["time"]'::jsonb,'execution_target_duration_seconds',30,'rest_between_sets_seconds',60,'rest_between_sides_seconds',5);
    IF scope<>'missing' THEN p:=p||jsonb_build_object('duration_semantics',scope);END IF;
    out:=public.skill_curriculum_duration_fit_v1('EX098','TARGET',p,budget,1);
    n:=20+(out->>'sets')::int*((out->>'execution_target_duration_seconds')::int*case when scope='per_side' then 2 else 1 end+case when scope='per_side' then 5 else 0 end)+greatest(0,(out->>'sets')::int-1)*60;
    IF (out->>'predicted_elapsed_seconds')::int IS DISTINCT FROM n OR (out->>'sets')::int>sets OR (out->>'execution_target_duration_seconds')::int>30 OR ((out->>'duration_fit_status'='FIT') IS DISTINCT FROM (n<=(out->>'duration_fit_limit_seconds')::int)) THEN RAISE EXCEPTION 'Skill estimate mismatch % % %',budget,sets,scope;END IF;
    fitcount:=fitcount+1;
   END LOOP;
  END LOOP;
 END LOOP;
 IF changed<>114 OR metacount<>13 OR fitcount<>45 THEN RAISE EXCEPTION 'Fixture count mismatch % % %',changed,metacount,fitcount;END IF;
END $qa$;
SELECT 'PASS 114 time-only C2, 13 metadata, 45 skill fit' AS result;
