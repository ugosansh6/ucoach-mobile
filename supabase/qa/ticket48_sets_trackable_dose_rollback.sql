-- #48: series are a structure, not an exclusive repetition unit.
BEGIN;
DO $qa$
DECLARE def text; patched text; u uuid; eq text[]; x record; r jsonb; ctx jsonb; dose jsonb; rep jsonb:='[]'; t int; n int:=0; row record; pr jsonb; d jsonb; item uuid; co jsonb; sid uuid; stored jsonb; generated jsonb; k text; ready int:=0;
BEGIN
 def:=pg_get_functiondef('public.c4_exercise_mechanic_profile_pre_deck_adaptive_v1(uuid,text,text,text,text,text)'::regprocedure);
 IF md5(def)<>'ac5c89bef820ec91c4b5f82bbd571ad3' THEN RAISE EXCEPTION 'Unexpected profile';END IF;
 CREATE TEMP TABLE t48_profiles ON COMMIT DROP AS SELECT e.id,c.mechanic_key,c.variant_key,e.tracking_modes,public.c4_exercise_mechanic_profile(NULL,e.id,c.mechanic_key,c.variant_key,'normal','MAINTAIN') profile FROM public.exercises e CROSS JOIN public.workout_mechanic_composition_contracts c WHERE c.active;
 patched:=replace(def,$old$  if v_mechanic='SETS_REPS' and not ('reps'=any(coalesce(e.tracking_modes,'{}'::text[]))) then
    v_compatible:=false;
    v_reasons:=v_reasons||jsonb_build_array('SETS_REPS_REQUIRES_REP_BASED_EXERCISE');
  end if;$old$,$new$  -- A series can prescribe repetitions, time or distance. Keep all other eligibility gates.
  if v_mechanic='SETS_REPS' and not (coalesce(e.tracking_modes,'{}'::text[]) && ARRAY['reps','time','distance']::text[]) then
    v_compatible:=false;
    v_reasons:=v_reasons||jsonb_build_array('SETS_REPS_REQUIRES_TRACKABLE_DOSE');
  end if;$new$);
 IF patched=def THEN RAISE EXCEPTION 'anchor';END IF; EXECUTE patched;
 FOR row IN SELECT * FROM t48_profiles LOOP
  r:=public.c4_exercise_mechanic_profile(NULL,row.id,row.mechanic_key,row.variant_key,'normal','MAINTAIN');
  IF row.mechanic_key='SETS_REPS' AND NOT ('reps'=any(row.tracking_modes)) AND row.tracking_modes && ARRAY['time','distance']::text[] THEN
   IF r->>'compatible'<>'true' OR r->'reason_codes'<>'[]'::jsonb THEN RAISE EXCEPTION 'Unit rejected %',row.id;END IF;
   n:=n+1;
  ELSIF r IS DISTINCT FROM row.profile THEN RAISE EXCEPTION 'Unexpected profile delta % %',row.id,row.mechanic_key; END IF;
 END LOOP;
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
  rep:=rep||jsonb_build_array(jsonb_build_object('id',x.id,'unit',x.metric,'target',dose->x.metric,'sets',r#>'{parameters,sets}','budget',x.budget,'seconds',r#>'{time,prescribed_seconds}','status','PASS'));ready:=ready+1;
 END LOOP;
 PERFORM set_config('qa.report',jsonb_build_object('profiles',(SELECT count(*) FROM t48_profiles),'opened',n,'unchanged',(SELECT count(*) FROM t48_profiles)-n,'paths',ready,'prep_gate','PASS','examples',rep)::text,true);
END $qa$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;
