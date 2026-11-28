-- #48 P2: anatomical metadata independent of preserved authored-program dose.
-- EX474 one leg per set; EX521 time-only tracking and capability family.
-- No stored sessions, exercise identifiers or user data rewritten.
DO $guard$
BEGIN
 IF md5(pg_get_functiondef('public.week_personal_program_prescription_v1(text,jsonb,text)'::regprocedure)) IS DISTINCT FROM 'fb27d33f13e72b139b076eef0fac6e85' THEN RAISE EXCEPTION 'Ticket48: unexpected source definition'; END IF;
 IF (SELECT count(*) FROM public.exercises WHERE id='EX_L02' AND movement_side IS NULL AND NOT tabata_eligible)<>1
 OR (SELECT count(*) FROM public.exercises WHERE id IN ('EX122','EX125','EX127','EX128','EX131','EX160','EX162') AND movement_side='Bilateral' AND NOT tabata_eligible)<>7
 OR (SELECT count(*) FROM public.exercises WHERE id='EXW036' AND movement_side='Unilateral' AND NOT tabata_eligible)<>1
 OR (SELECT count(*) FROM public.exercises WHERE id='EX521' AND prescription_type='reps_standard' AND tracking_modes=ARRAY['time']::text[])<>1 THEN RAISE EXCEPTION 'Ticket48: catalogue precondition changed'; END IF;
 IF EXISTS(SELECT 1 FROM public.workout_session_exercises WHERE exercise_id IN ('EX474','EX521'))
 OR EXISTS(SELECT 1 FROM public.user_exercise_capabilities WHERE exercise_id IN ('EX474','EX521'))
 OR EXISTS(SELECT 1 FROM public.exercise_logs WHERE exercise_id IN ('EX474','EX521'))
 OR EXISTS(SELECT 1 FROM public.personal_workout_models WHERE draft::text ~ '"(EX474|EX521)"' OR source_payload::text ~ '"(EX474|EX521)"') THEN RAISE EXCEPTION 'Ticket48: exception has saved history; reassess compatibility';END IF;
END $guard$;
CREATE OR REPLACE FUNCTION public.week_personal_program_prescription_v1(p_id text, p_dose jsonb, p_block text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE e public.exercises%rowtype; r jsonb; sets int; rest int; n int; mode text; unit text; lo int; hi int; tempo_down int; tempo_pause int; instruction text; sides boolean; v_default_side text; u jsonb; work numeric; trans numeric; label text;
BEGIN
 SELECT * INTO e FROM public.exercises WHERE id=p_id;
 IF NOT FOUND OR jsonb_typeof(p_dose) IS DISTINCT FROM 'object' OR p_block NOT IN ('WARMUP','STRENGTH') THEN RAISE EXCEPTION 'PERSONAL_PROGRAM_INVALID_EXERCISE_%',p_id; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_object_keys(p_dose) k WHERE k NOT IN ('sets','rest_seconds','target','mode','count_unit','range_min','range_max','tempo_eccentric_seconds','tempo_pause_seconds','instruction','per_side')) THEN RAISE EXCEPTION 'PERSONAL_PROGRAM_INVALID_FIELD'; END IF;
 sets:=public.week_composer_manual_integer_v1(p_dose->'sets',1,50);
 rest:=public.week_composer_manual_integer_v1(p_dose->'rest_seconds',0,1800);
 n:=public.week_composer_manual_integer_v1(p_dose->'target',1,1800);
 mode:=p_dose->>'mode'; unit:=p_dose->>'count_unit';
 -- Preserve the authored-program V1 dose defaults across anatomical reclassification.
 -- EX474 explicitly alternates legs between sets, never doubles a timed set.
 v_default_side:=case when p_id in ('EX_L02','EX122','EX125','EX127','EX128','EX131','EX160','EX162','EX474') then 'total'
  when p_id='EXW036' then 'per_side'
  when lower(e.movement_side)='unilateral' then 'per_side' else 'total' end;
 IF p_block='WARMUP' AND (NOT e.warmup_eligible OR sets>3 OR rest>60 OR n>60 OR mode='count') THEN RAISE EXCEPTION 'PERSONAL_PROGRAM_INVALID_WARMUP_%',p_id; END IF;
 IF mode='reps' AND 'reps'=ANY(e.tracking_modes) AND p_id<>'EX583' AND n<=500 THEN
  r:=jsonb_build_object('reps_min',n,'reps_max',n,'execution_target_reps',n,'reps',n,'reps_semantics',v_default_side); label:=n||' reps';
 ELSIF mode='time' AND 'time'=ANY(e.tracking_modes) THEN
  r:=jsonb_build_object('duration_seconds_min',n,'duration_seconds_max',n,'duration_seconds',n,'execution_target_duration_seconds',n,'duration_semantics',v_default_side); label:=n||' s';
 ELSIF mode='count' AND p_id='EX583' AND unit IN ('barreaux','traversées') AND n<=100 THEN
  r:=jsonb_build_object('execution_target_count',n,'count_unit',unit); label:=n||' '||unit;
 ELSE RAISE EXCEPTION 'PERSONAL_PROGRAM_INVALID_TRACKING_%',p_id; END IF;
 IF p_dose ? 'per_side' AND jsonb_typeof(p_dose->'per_side') IS DISTINCT FROM 'boolean' THEN RAISE EXCEPTION 'PERSONAL_PROGRAM_INVALID_SIDE'; END IF;
 sides:=r->>'duration_semantics'='per_side' OR r->>'reps_semantics'='per_side';
 IF coalesce((p_dose->>'per_side')::boolean,false) AND NOT coalesce(sides,false) THEN RAISE EXCEPTION 'PERSONAL_PROGRAM_INVALID_SIDE'; END IF;
 IF coalesce(sides,false) THEN label:=label||' / côté'; END IF;
 IF p_id='EX474' AND mode='time' THEN
  r:=r||jsonb_build_object('execution_side_mode','alternate_sets');
  label:=label||' · alterner la jambe entre les séries';
 END IF;
 IF p_dose ? 'range_min' OR p_dose ? 'range_max' THEN
  lo:=public.week_composer_manual_integer_v1(p_dose->'range_min',1,500); hi:=public.week_composer_manual_integer_v1(p_dose->'range_max',lo,500);
  r:=r||jsonb_build_object('target_range_min',lo,'target_range_max',hi);
 END IF;
 tempo_down:=CASE WHEN p_dose?'tempo_eccentric_seconds' THEN public.week_composer_manual_integer_v1(p_dose->'tempo_eccentric_seconds',0,15) ELSE 0 END;
 tempo_pause:=CASE WHEN p_dose?'tempo_pause_seconds' THEN public.week_composer_manual_integer_v1(p_dose->'tempo_pause_seconds',0,15) ELSE 0 END;
 IF (tempo_down>0 OR tempo_pause>0) AND mode<>'reps' THEN RAISE EXCEPTION 'PERSONAL_PROGRAM_INVALID_TEMPO'; END IF;
 instruction:=nullif(trim(p_dose->>'instruction'),'');
 IF length(instruction)>500 THEN RAISE EXCEPTION 'PERSONAL_PROGRAM_INVALID_INSTRUCTION'; END IF;
 IF mode='count' THEN work:=n*CASE WHEN unit='barreaux' THEN 4 ELSE 30 END; trans:=10;
 ELSE
  u:=public.c3_unit_estimate(p_id,r,'c3-sim-default');
  work:=coalesce((u->>'estimated_active_work_seconds')::numeric,0);trans:=coalesce((u->>'estimated_transition_seconds')::numeric,0);
  IF mode='reps' THEN work:=greatest(work,n*(tempo_down+tempo_pause+1)*CASE WHEN coalesce(sides,false) THEN 2 ELSE 1 END); END IF;
  IF mode='time' AND coalesce(sides,false) THEN work:=greatest(work,n*2); END IF;
 END IF;
 RETURN r||jsonb_strip_nulls(jsonb_build_object('source','PERSONAL_PROGRAM_V1','finalized',true,'tracking_modes',to_jsonb(e.tracking_modes),'sets',sets,'rest_seconds',rest,'rest_between_sets_seconds',rest,'tempo_eccentric_seconds',tempo_down,'tempo_pause_seconds',tempo_pause,'program_instruction',instruction,'text',sets||' × '||label,'authored_dose',p_dose,'estimated_set_seconds',ceil(work+trans),'estimated_total_seconds',ceil(sets*(work+trans)+greatest(0,sets-1)*rest)));
END $function$;
UPDATE public.exercises SET movement_side='Unilateral' WHERE id IN ('EX_L02','EX122','EX125','EX127','EX128','EX131','EX160','EX162');
UPDATE public.exercises SET movement_side='Alternating' WHERE id='EXW036';
UPDATE public.exercises SET prescription_type='time' WHERE id='EX521';
