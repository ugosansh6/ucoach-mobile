-- #48 approved activation, explicit warmup scope and authored floor L-Sit.
DO $guard$ BEGIN IF md5(pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '5c01ff692391d80816e23db4438371cd' OR md5(pg_get_functiondef('public.week_personal_program_prescription_v1(text,jsonb,text)'::regprocedure)) IS DISTINCT FROM 'ff1a9b10b7f0bda207bd61f277a8dee9' THEN RAISE EXCEPTION 'Unexpected source definition'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.c2_solver_prescription(p_user_id uuid, p_exercise_id text, p_stimulus jsonb, p_mechanic_key text, p_progression_intent text DEFAULT NULL::text, p_inventory jsonb DEFAULT '[]'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  r jsonb;
  v_band jsonb;
  v_readiness text:=coalesce(p_stimulus#>>'{readiness,band}',p_stimulus#>>'{readiness,raw}','normal');
begin
  r:=public.c2_solver_prescription_pre_band_resistance_v1(p_user_id,p_exercise_id,p_stimulus,p_mechanic_key,p_progression_intent,p_inventory);
  v_band:=public.c2_band_resistance_prescription_v1(p_exercise_id,p_inventory,v_readiness,p_progression_intent,p_mechanic_key);
  if v_band<>'{}'::jsonb then r:=r||v_band; end if;
  -- Approved continuous alternating preparation; retain the exact total dose.
  -- No new modes in fixed intervals or WOD mechanics.
  if upper(p_mechanic_key)='WARMUP' and p_exercise_id in ('EX166','EX518','EXW008')
    and r->>'reps_semantics'='total' and r?'reps_min' and r?'reps_max'
    and not (r?'duration_seconds_min' or r?'distance_meters_min') then
    r:=r||'{"execution_side_mode":"alternating"}'::jsonb;
  end if;
  -- Straddle dynamic: convert the old per-side range to physical total, not a reduction.
  if upper(p_mechanic_key)='WARMUP' and p_exercise_id='EXW032'
    and r->>'reps_semantics'='per_side' and r?'reps_min' and r?'reps_max'
    and not (r?'duration_seconds_min' or r?'distance_meters_min') then
    r:=r||jsonb_build_object('reps_min',(r->>'reps_min')::numeric*2,'reps_max',(r->>'reps_max')::numeric*2,'reps_semantics','total');
  end if;
  return r;
end;
$function$;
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
 IF p_id in ('EX474','EX481') AND mode='time' THEN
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
