-- #48: series are a structure, not an exclusive repetition unit.
-- #57: qa.ticket57_expected_ex511='15' replays the baseline. Default expects the fix.
BEGIN;
DO $qa$
DECLARE def text; patched text; u uuid; eq text[]; x record; r jsonb; ctx jsonb; dose jsonb; rep jsonb:='[]'; t int; n int:=0; row record; pr jsonb; d jsonb; item uuid; co jsonb; sid uuid; stored jsonb; generated jsonb; k text; ready int:=0;
  expected_ex511 int:=coalesce(nullif(current_setting('qa.ticket57_expected_ex511',true),''),'14')::int;
  c2_dose jsonb; c3_estimate jsonb; probe record; unit_total numeric; exercise_count int; sets_count int; expected_seconds numeric;
BEGIN
 FOR probe IN SELECT * FROM (VALUES
   ('{"duration_seconds_min":14,"duration_seconds_max":14,"duration_semantics":"per_side"}'::jsonb,
      'execution_target_duration_seconds',expected_ex511),
   ('{"distance_meters_min":237,"distance_meters_max":237,"distance_semantics":"per_side","load_kg":8}'::jsonb,
      'execution_target_distance_meters',CASE WHEN expected_ex511=15 THEN 235 ELSE 237 END),
   ('{"duration_seconds_min":22,"duration_seconds_max":28}'::jsonb,'execution_target_duration_seconds',25),
   ('{"duration_seconds_min":3,"duration_seconds_max":3}'::jsonb,'execution_target_duration_seconds',5),
   ('{"duration_seconds_min":14,"duration_seconds_max":14,"execution_target_duration_seconds":23}'::jsonb,'execution_target_duration_seconds',23),
   ('{"reps_min":7,"reps_max":7,"reps_semantics":"per_side"}'::jsonb,'execution_target_reps',7)
 ) q(prescription,target,expected) LOOP
   dose:=public.m72_execution_target_prescription(probe.prescription);
   IF dose->probe.target IS DISTINCT FROM to_jsonb(probe.expected) OR NOT (dose @> probe.prescription)
   THEN RAISE EXCEPTION 'Execution target or source prescription changed unexpectedly: %',dose; END IF;
 END LOOP;
 def:=pg_get_functiondef('public.c4_exercise_mechanic_profile_pre_deck_adaptive_v1(uuid,text,text,text,text,text)'::regprocedure);
 IF md5(def)<>'70f747603686674f898c331dfded5ce3' THEN RAISE EXCEPTION 'Unexpected profile';END IF;
 CREATE TEMP TABLE t48_profiles ON COMMIT DROP AS SELECT e.id,c.mechanic_key,c.variant_key,e.tracking_modes,public.c4_exercise_mechanic_profile(NULL,e.id,c.mechanic_key,c.variant_key,'normal','MAINTAIN') profile FROM public.exercises e CROSS JOIN public.workout_mechanic_composition_contracts c WHERE c.active;
 -- Four published catalogue variants added 20 compatible profiles across five series contracts.
 IF (SELECT count(*) FROM t48_profiles WHERE mechanic_key='SETS_REPS' AND profile->>'compatible'='true')<>1800 THEN RAISE EXCEPTION 'Unexpected series compatibility';END IF;
 IF (SELECT count(*) FROM t48_profiles WHERE mechanic_key<>'SETS_REPS' AND profile->>'compatible'='false')<>464 THEN RAISE EXCEPTION 'Unexpected other mechanic restrictions';END IF;
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 FOR x IN SELECT * FROM (VALUES(1,'EX095','hold',8,'execution_target_duration_seconds'),(2,'EX098','side_hold',8,'execution_target_duration_seconds'),(3,'EX301','loaded_distance',8,'execution_target_distance_meters'),(4,'EX311','distance',8,'execution_target_distance_meters'),(5,'EX501','erg',12,'execution_target_distance_meters'),(6,'EX511','time',8,'execution_target_duration_seconds'),(7,'EX006','reps',8,'execution_target_reps'),(8,'EX164','prep_only',12,NULL)) s(i,id,kind,budget,metric) LOOP
  u:=('00000000-0000-4000-8000-0000000487'||lpad(x.i::text,2,'0'))::uuid;
  PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-sets48-'||x.i||'@example.invalid',now(),now());
  INSERT INTO profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  ctx:=jsonb_build_object('mechanic_key','SETS_REPS','session_minutes',45,'block_minutes',x.budget,'exercises',jsonb_build_array(jsonb_build_object('id',x.id),jsonb_build_object('id',CASE WHEN x.id='EX006' THEN 'EX153' ELSE 'EX006' END)),'equipment_names',to_jsonb(eq),'environment_code','BOX','focus','Strength','progression_intent','MAINTAIN','readiness','normal','pain_zones','["Aucune"]'::jsonb);
  r:=public.week_composer_wod_authority_v2(u,ctx);
  IF x.metric IS NULL THEN
   IF r->>'status'='READY' OR NOT (r->'reasons' @> '["WOD_ROLE_COMPOSITION_NOT_TRAINING_ENOUGH"]'::jsonb) THEN RAISE EXCEPTION 'Preparation gate lost %',r->'reasons';END IF;
   CONTINUE;
  END IF;
  IF r->>'status'<>'READY' THEN RAISE EXCEPTION 'Rejected % %',x.id,r->'reasons';END IF;
  dose:=r#>'{candidate,exercises,0,prescription}';
  IF coalesce((dose->>x.metric)::numeric,0)<=0 OR (r#>>'{parameters,sets}')::int<2 OR (r#>>'{time,prescribed_seconds}')::numeric>x.budget*60 THEN RAISE EXCEPTION 'Invalid protocol %',x.id; END IF;
  -- #57.1: independently rebuild elapsed from exact execution quantities and existing series rest contract.
  -- The historical baseline option intentionally retains its original timing assertion.
  IF expected_ex511=14 THEN
    SELECT sum((q.unit->>'estimated_active_work_seconds')::numeric+(q.unit->>'estimated_transition_seconds')::numeric),count(*)
    INTO unit_total,exercise_count
    FROM jsonb_array_elements(r#>'{candidate,exercises}') e
    CROSS JOIN LATERAL (
      SELECT e->'prescription' p
    ) src
    CROSS JOIN LATERAL (
      SELECT public.c3_unit_estimate(e->>'exercise_id',
        CASE
          WHEN jsonb_typeof(src.p->'execution_target_duration_seconds')='number' THEN
            src.p||jsonb_build_object('duration_seconds_min',src.p->'execution_target_duration_seconds','duration_seconds_max',src.p->'execution_target_duration_seconds')
          WHEN jsonb_typeof(src.p->'execution_target_distance_meters')='number' THEN
            src.p||jsonb_build_object('distance_meters_min',src.p->'execution_target_distance_meters','distance_meters_max',src.p->'execution_target_distance_meters')
          WHEN jsonb_typeof(src.p->'execution_target_reps')='number' THEN
            src.p||jsonb_build_object('reps_min',src.p->'execution_target_reps','reps_max',src.p->'execution_target_reps')
          ELSE src.p END,'c3-sim-default') unit
    ) q;
    sets_count:=(r#>>'{parameters,sets}')::int;
    expected_seconds:=round(sets_count*unit_total+greatest(0,sets_count*exercise_count-1)*(r#>>'{parameters,rest_between_exercises_seconds}')::numeric,2);
    IF (r#>>'{time,prescribed_seconds}')::numeric IS DISTINCT FROM expected_seconds THEN
      RAISE EXCEPTION 'Exact series timing mismatch %: expected %, got %',x.id,expected_seconds,r->'time';
    END IF;
  END IF;
  d:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'wod_engine_version','C4_COMPOSER_V2','mechanic',jsonb_build_object('key','SETS_REPS'),'duration_minutes',45,'environment_code','BOX','progression_intent','MAINTAIN','intent',jsonb_build_object('key','STRENGTH','focus','Strength'),'architecture',jsonb_build_object('key','sets-qa','blocks',jsonb_build_array(jsonb_build_object('type','WOD','minutes',x.budget,'exercises',ctx->'exercises'))));
  pr:=public.week_composer_prescription_preview_v1(u,d,eq);
  IF pr->>'status'<>'PREVIEW' OR pr#>'{blocks,0,exercises,0,prescription_json}'->x.metric IS DISTINCT FROM dose->x.metric THEN RAISE EXCEPTION 'Preview mismatch % %',x.id,pr;END IF;
  INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(u,0,current_date,'available',45,'Strength','MAINTAIN','{"w11":{}}') RETURNING id INTO item;
  PERFORM public.week_save_composer_draft_v1(u,item,d);
  co:=public.week_compile_composer_day_j_v1(u,item,current_date,6,ARRAY['Aucune'],eq,'BOX');
  IF co->>'status'<>'READY' THEN RAISE EXCEPTION 'Compile failed % %',x.id,co;END IF;
  sid:=(co->>'session_id')::uuid;
  SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=x.id;
  SELECT coalesce(generated_workout#>'{blocks,0,exercises,0,prescription_json}',generated_workout#>'{blocks,0,exercises,0,prescription}') INTO generated FROM public.workout_sessions WHERE id=sid;
  IF stored->x.metric IS DISTINCT FROM dose->x.metric OR generated->x.metric IS DISTINCT FROM dose->x.metric THEN RAISE EXCEPTION 'Stored target mismatch %',x.id;END IF;
  IF x.id='EX511' THEN
    c2_dose:=public.c2_solver_prescription(u,x.id,
      public.build_session_stimulus_target('Strength',45,public.normalize_session_readiness('normal'),NULL,'MAINTAIN','c1-default'),
      'SETS_REPS','MAINTAIN',public.resolve_user_equipment_inventory(u,eq,'c4-final-default'));
    c3_estimate:=public.c3_unit_estimate(x.id,c2_dose,'c3-sim-default');
    IF c2_dose->'duration_seconds_min' IS DISTINCT FROM '14'::jsonb OR c2_dose->'duration_seconds_max' IS DISTINCT FROM '14'::jsonb
      OR c3_estimate->'duration_seconds' IS DISTINCT FROM '14'::jsonb
      OR dose->x.metric IS DISTINCT FROM to_jsonb(expected_ex511)
      OR (expected_ex511=15 AND r#>'{time,prescribed_seconds}' IS DISTINCT FROM '303.5'::jsonb)
    THEN RAISE EXCEPTION 'Unexpected C2/C3/C4 dose for EX511: %, %, %, %',c2_dose,c3_estimate,dose,r->'time'; END IF;
  END IF;
  rep:=rep||jsonb_build_array(jsonb_build_object('id',x.id,'unit',x.metric,'target',dose->x.metric,'sets',r#>'{parameters,sets}','budget',x.budget,'seconds',r#>'{time,prescribed_seconds}','expected_exact_seconds',CASE WHEN expected_ex511=14 THEN expected_seconds END,'status','PASS'));ready:=ready+1;
 END LOOP;
 PERFORM set_config('qa.report',jsonb_build_object('profiles',(SELECT count(*) FROM t48_profiles),'series_compatible',1800,'other_refused',464,
   'paths',ready,'prep_gate','PASS','examples',rep,'ex511_c2_bounds',jsonb_build_array(c2_dose->'duration_seconds_min',c2_dose->'duration_seconds_max'),
   'ex511_c3_duration',c3_estimate->'duration_seconds')::text,true);
END $qa$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;

