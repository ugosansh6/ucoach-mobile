-- #48 P2: check live functions after ticket48_p2_side_metadata_and_exceptions.
DO $qa$
DECLARE
 e record; m text; dens int; n int; out jsonb; dose jsonb; c2_count int:=0; side_count int:=0; programme_count int:=0;
 uid uuid:='00000000-0000-4000-8000-000000000048';
BEGIN
 IF (SELECT count(*) FROM public.exercises)<>356 THEN RAISE EXCEPTION 'Catalogue count changed';END IF;
 FOR e IN SELECT id,movement_side,tracking_modes,tabata_eligible FROM public.exercises WHERE id IN ('EX_L02','EX122','EX125','EX127','EX128','EX131','EX160','EX162','EXW036') LOOP
  IF e.movement_side IS DISTINCT FROM (case when e.id='EXW036' then 'Alternating' else 'Unilateral' end) OR e.tabata_eligible IS DISTINCT FROM false THEN RAISE EXCEPTION 'Metadata mismatch %',e.id;END IF;
  out:=public.week_personal_program_prescription_v1(e.id,'{"sets":3,"target":6,"mode":"reps","rest_seconds":30}','STRENGTH');
  IF out->>'reps_semantics' IS DISTINCT FROM (case when e.id='EXW036' then 'per_side' else 'total' end) OR out->>'execution_target_reps' IS DISTINCT FROM '6' THEN RAISE EXCEPTION 'Legacy programme dose changed %',e.id;END IF;
  programme_count:=programme_count+1;
 END LOOP;
 FOR m IN SELECT unnest(ARRAY['AMRAP','EMOM','SETS_REPS']) LOOP
  FOR dens IN SELECT unnest(ARRAY[50,75]) LOOP
   out:=public.c2_solver_prescription(uid,'EX521',jsonb_build_object('density',jsonb_build_object('score',dens)),m,'MAINTAIN','[]');
   n:=case when m='SETS_REPS' then 14 when dens>=70 then 20 else 16 end;
   IF out ? 'reps_min' OR out ? 'reps_max' OR out->>'capability_family' IS DISTINCT FROM 'time' OR (out->>'duration_seconds_min')::int IS DISTINCT FROM n OR (out->>'duration_seconds_max')::int IS DISTINCT FROM n THEN RAISE EXCEPTION 'EX521 time mismatch';END IF;
   c2_count:=c2_count+1;
  END LOOP;
 END LOOP;
 FOR e IN SELECT id FROM public.exercises WHERE id IN ('EX422','EX425','EX428','EX433','EX434','EX442','EX443','EX539','EXW014','EXW016','EXW018','EXW019','EXW020','EXW023','EXW025','EXW031','EXW036') LOOP
  out:=public.c2_solver_prescription(uid,e.id,'{}','SETS_REPS','MAINTAIN','[]');
  IF out->>'reps_semantics' IS DISTINCT FROM 'per_side' THEN RAISE EXCEPTION 'Alternating scope lost %',e.id;END IF;
  side_count:=side_count+1;
 END LOOP;
 FOR n IN 1..4 LOOP
  out:=public.week_personal_program_prescription_v1('EX474',jsonb_build_object('sets',n,'target',20,'mode','time','rest_seconds',30),'STRENGTH');
  IF out->>'duration_semantics' IS DISTINCT FROM 'total' OR out->>'execution_side_mode' IS DISTINCT FROM 'alternate_sets' OR (out->>'sets')::int<>n OR (out->>'execution_target_duration_seconds')::int<>20 THEN RAISE EXCEPTION 'EX474 odd/even mismatch';END IF;
  IF (out->>'estimated_total_seconds')::numeric IS DISTINCT FROM n*(out->>'estimated_set_seconds')::numeric+greatest(0,n-1)*30 THEN RAISE EXCEPTION 'EX474 recovery estimate mismatch';END IF;
 END LOOP;
 BEGIN
  PERFORM public.week_personal_program_prescription_v1('EX474','{"sets":3,"target":20,"mode":"time","rest_seconds":30,"per_side":true}','STRENGTH');
  RAISE EXCEPTION 'EX474 doubled dose accepted';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'PERSONAL_PROGRAM_INVALID_SIDE' THEN RAISE;END IF;
 END;
 FOR e IN SELECT * FROM (VALUES ('EX318','time'),('EX536','reps')) t(id,unit) LOOP
  out:=public.c2_solver_prescription(uid,e.id,'{}','SETS_REPS','MAINTAIN','[]');
  IF e.unit='time' AND (out->>'duration_seconds_min' IS NULL OR out->>'duration_semantics'='per_side') THEN RAISE EXCEPTION 'EX318 total time lost';END IF;
  IF e.unit='reps' AND out->>'reps_semantics' IS DISTINCT FROM 'total' THEN RAISE EXCEPTION 'EX536 total reps lost';END IF;
 END LOOP;
 FOR e IN SELECT * FROM (VALUES ('barreaux',6),('traversées',1)) t(unit,n) LOOP
  out:=public.week_personal_program_prescription_v1('EX583',jsonb_build_object('sets',3,'target',e.n,'mode','count','count_unit',e.unit,'rest_seconds',120),'STRENGTH');
  IF out->>'count_unit' IS DISTINCT FROM e.unit OR (out->>'execution_target_count')::int IS DISTINCT FROM e.n OR out ? 'reps_semantics' OR out ? 'distance_meters' THEN RAISE EXCEPTION 'EX583 distinct count lost';END IF;
 END LOOP;
 IF c2_count<>6 OR side_count<>17 OR programme_count<>9 THEN RAISE EXCEPTION 'Fixture count mismatch';END IF;
END $qa$;
SELECT 'PASS 6 EX521 cases, 9 legacy dose checks, 17 alternate scopes, 5 EX474 checks, 4 preserved exceptions' AS result;
