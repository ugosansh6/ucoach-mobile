-- Synthetic DEV fixture, rollback only. Never replay as migration. Temporary eligibility is not approval. No production scores are adopted.
BEGIN;
-- Candidate only: restrict unqualified directional pairs, never Undo.
-- No new sports rule, no history rewrite, no opening.
DO $time$
DECLARE original text; revised text; anchor text; md text; oid_ oid:='public.gym_estimate_real_elapsed_time_v1(jsonb,integer)'::regprocedure;
BEGIN
 original:=pg_get_functiondef(oid_);
 IF md5(original) IS DISTINCT FROM 'e9407df1981da5cc02ee1054c89d6781' THEN RAISE EXCEPTION 'Unexpected Gym time adapter'; END IF;
 SELECT md5((to_jsonb(p)-'prosrc')::text) INTO md FROM pg_proc p WHERE oid=oid_;
 anchor:='  v_common jsonb;';
 IF (length(original)-length(replace(original,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'declaration anchor';END IF;
 revised:=replace(original,anchor,anchor||E'\n  v_ex jsonb; v_pres jsonb; v_scalar jsonb; v_unit jsonb; v_single jsonb; v_rows jsonb:=\'[]\'::jsonb; v_id text; v_sets int; v_active numeric;');
 anchor:='  v_common:=public.ugerod_estimate_block_elapsed_v1(';
 IF (length(revised)-length(replace(revised,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'body anchor';END IF;
 revised:=replace(revised,anchor,$body$
  FOR v_ex IN SELECT value FROM jsonb_array_elements(coalesce(p_candidate->'exercises','[]'::jsonb)) LOOP
    v_id:=coalesce(v_ex->>'exercise_id',v_ex->>'id');
    v_pres:=coalesce(v_ex->'prescription',v_ex->'prescription_json','{}'::jsonb);
    IF (v_pres->>'reps_semantics'='per_side' OR v_pres->>'duration_semantics'='per_side')
      AND EXISTS(SELECT 1 FROM public.exercises WHERE id=v_id AND catalogue_v23_managed) THEN
      v_sets:=greatest(1,coalesce(nullif(v_pres#>>'{block_parameters,sets}','')::int,nullif(v_pres->>'sets','')::int,nullif(p_candidate#>>'{c4_final,mechanic_json,parameters,sets}','')::int,1));
      v_scalar:=v_pres;
      IF jsonb_typeof(v_scalar->'execution_target_reps')='number' THEN
        v_scalar:=v_scalar||jsonb_build_object('reps_min',v_scalar->'execution_target_reps','reps_max',v_scalar->'execution_target_reps');
      END IF;
      IF jsonb_typeof(v_scalar->'duration_seconds')='number' THEN
        v_scalar:=v_scalar||jsonb_build_object('duration_seconds_min',v_scalar->'duration_seconds','duration_seconds_max',v_scalar->'duration_seconds');
      END IF;
      v_unit:=public.c3_unit_estimate(v_id,v_scalar,'c3-sim-default');
      v_single:=public.ugerod_estimate_block_elapsed_v1(jsonb_build_object('block_key','strength','mechanic',coalesce(p_candidate->>'mechanic','SETS_REPS'),'mechanic_json',coalesce(p_candidate#>'{c4_final,mechanic_json}','{}'::jsonb),'exercises',jsonb_build_array(v_ex)));
      v_active:=greatest((v_unit->>'estimated_active_work_seconds')::numeric,(v_single->>'active_seconds')::numeric/v_sets);
      v_ex:=v_ex||jsonb_build_object('prescription',v_pres||jsonb_build_object('execution_target_seconds',v_active));
    END IF;
    v_rows:=v_rows||jsonb_build_array(v_ex);
  END LOOP;
  p_candidate:=jsonb_set(p_candidate,'{exercises}',v_rows);
$body$||anchor);
 EXECUTE revised;
 IF (SELECT md5((to_jsonb(p)-'prosrc')::text) FROM pg_proc p WHERE oid=oid_) IS DISTINCT FROM md THEN RAISE EXCEPTION 'metadata drift';END IF;
END $time$;


DO $qa$
DECLARE x record; u uuid; sid uuid; se uuid; it uuid; draft jsonb; co jsonb; selected jsonb; eq text[]; preview jsonb; applied jsonb; undo_result jsonb; before_row jsonb; before_session jsonb; pr jsonb; stored jsonb; gen jsonb; report jsonb:='[]'; t int; strength jsonb; budget int; stage text; baseline text; others jsonb; auto_progress jsonb; refused jsonb; target_gear boolean; exclusion text[]; automatic jsonb; source_pres jsonb; negative_count integer:=0;
BEGIN
 SELECT md5(string_agg(to_jsonb(v)::text,E'\n' order by exercise_id,target_exercise_id,variant_type)) INTO baseline FROM public.exercise_variants v;
 IF baseline IS DISTINCT FROM 'd7947461a650389db2daf6898b942254' THEN RAISE EXCEPTION 'relation baseline changed'; END IF;
 SELECT array_agg(name ORDER BY id) INTO eq FROM public.equipment_catalog_v2;
 FOR x IN SELECT * FROM (VALUES
 ('EX601','EX062','equivalent','equivalent'),('EX603','EX009','regression','easier'),('EX604','EX071','equivalent','equivalent'),('EX615','EX515','equivalent','equivalent'),('EX624','EX071','progression','harder'),('EX625','EX472','progression','harder'),('EX628','EX131','equivalent','equivalent'),('EX633','GYM014','equivalent','equivalent'),('EX659','EX131','equivalent','equivalent'),('EX670','EX009','regression','easier'),('EX673','EX153','regression','easier'),('EX679','EX141','equivalent','equivalent'),('EX683','EX033','progression','harder'),
 ('EX602','EX062','regression','easier'),('EX606','EX420','regression','easier'),('EX614','EX087','preparation','easier'),('EX641','EX009','regression','easier'),('EX675','EX420','regression','easier'),('EX680','EX513','equivalent','equivalent'),('EX682','GYM012','equivalent','equivalent')
 ) v(source_id,target_id,kind,direction) LOOP
 BEGIN
  stage:='fixture';u:=gen_random_uuid();PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-cat48-rel-'||u::text||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  INSERT INTO public.user_environment_equipment_presets(user_id,environment_code,equipment_id,quantity) SELECT u,'GYM',id,2 FROM public.equipment WHERE name=any(eq) ON CONFLICT(user_id,environment_code,equipment_id) DO UPDATE SET quantity=excluded.quantity;
  UPDATE public.exercises SET manual_selectable=true,coach_selectable=true,usable_for=CASE WHEN id='EX604' THEN ARRAY['STRENGTH','Skill'] ELSE ARRAY['STRENGTH'] END::text[] WHERE id=x.source_id AND catalogue_v23_managed;
  IF x.source_id NOT IN ('EX602','EX606','EX614','EX628','EX641','EX659','EX673','EX675','EX680','EX682') THEN
  INSERT INTO public.exercise_variants(exercise_id,target_exercise_id,variant_type) VALUES(x.source_id,x.target_id,x.kind);
  END IF;
  selected:=jsonb_build_array(jsonb_build_object('id',x.source_id),jsonb_build_object('id','GYM009'),jsonb_build_object('id','GYM010'));budget:=NULL;stage:='budget';
  FOR t IN REVERSE 35..8 LOOP
   strength:=public.week_composer_strength_authority_v2(u,selected,45,t,'MAINTAIN',eq,'Strength','Upper','normal','GYM');
   IF strength->>'status'='READY' THEN budget:=t;EXIT;END IF;
  END LOOP;
  IF budget IS NULL THEN RAISE EXCEPTION 'no feasible budget, status %, reason %',strength->>'status',strength->>'reason'; END IF;
  draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'duration_minutes',45,'environment_code','GYM','progression_intent','MAINTAIN','intent',jsonb_build_object('key','STRENGTH','focus','Strength'),'architecture',jsonb_build_object('key','gym-relation-qa','blocks',jsonb_build_array(jsonb_build_object('type','STRENGTH','minutes',budget,'exercises',selected))));
  INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(u,0,current_date,'available',45,'Strength','MAINTAIN','{"w11":{}}') RETURNING id INTO it;
  stage:='save';PERFORM public.week_save_composer_draft_v1(u,it,draft);
  stage:='compile';co:=public.week_compile_composer_day_j_v1(u,it,current_date,6,ARRAY['Aucune'],eq,'GYM');
  IF co->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'compile status % reason %',co->>'status',co->>'reason';END IF;
  sid:=(co->>'session_id')::uuid;
  SELECT id,to_jsonb(w) INTO STRICT se,before_row FROM public.workout_session_exercises w WHERE session_id=sid AND exercise_id=x.source_id;
  source_pres:=before_row->'prescription_json';
  SELECT to_jsonb(s) INTO before_session FROM public.workout_sessions s WHERE id=sid;
  SELECT jsonb_agg(to_jsonb(w) ORDER BY id) INTO others FROM public.workout_session_exercises w WHERE session_id=sid AND id<>se;
  IF x.source_id IN ('EX602','EX606','EX614','EX628','EX641','EX659','EX673','EX675','EX680','EX682') THEN
   stage:='hold_explicit';
   preview:=public.gym_strength_swap_candidate_v1(u,se,x.direction,ARRAY[]::text[],x.target_id);
   IF preview->>'status' IS DISTINCT FROM 'NO_SAFE_SWAP' OR preview->>'reason' IS DISTINCT FROM 'CAT48_RELATION_NOT_QUALIFIED' THEN RAISE EXCEPTION 'explicit hold failed %',preview->>'reason'; END IF;
   stage:='hold_generic';
   SELECT array_agg(id) INTO exclusion FROM public.exercises WHERE id<>x.target_id;
   automatic:=public.gym_strength_swap_candidate_v1(u,se,x.direction,coalesce(exclusion,'{}'),NULL);
   IF automatic->>'status' IS DISTINCT FROM 'NO_SAFE_SWAP' THEN RAISE EXCEPTION 'generic hold failed'; END IF;
   stage:='hold_confirmation';
   applied:=public.confirm_workout_swap_candidate_v1(sid,se,x.source_id,x.target_id,x.direction,coalesce(exclusion,'{}'),false);
   IF applied->>'status'='APPLIED' THEN RAISE EXCEPTION 'held confirmation applied';END IF;
   IF (SELECT to_jsonb(w) FROM public.workout_session_exercises w WHERE id=se) IS DISTINCT FROM before_row OR (SELECT to_jsonb(s) FROM public.workout_sessions s WHERE id=sid) IS DISTINCT FROM before_session OR EXISTS(SELECT 1 FROM public.workout_session_swap_history WHERE session_exercise_id=se) THEN RAISE EXCEPTION 'held swap mutated session'; END IF;
   report:=report||jsonb_build_array(jsonb_build_object('from',x.source_id,'to',x.target_id,'status','HOLD_PASS','explicit',preview->>'status','generic',automatic->>'status','confirmation',applied->>'status'));
   CONTINUE;
  END IF;
  IF x.kind='progression' THEN
   stage:='mastery_no_evidence';
   auto_progress:=public.w5_mastery_next_variant_v1(u,x.source_id,NULL,'{}'::text[],public.resolve_user_equipment_inventory(u,eq,'c4-final-default','GYM'),5,current_date);
   IF coalesce((auto_progress->>'should_prioritize_progression')::boolean,false) THEN RAISE EXCEPTION 'progression prioritized without evidence'; END IF;
   stage:='deload_refusal';
   UPDATE public.workout_sessions SET progression_intent='DELOAD' WHERE id=sid;
   refused:=public.gym_strength_swap_candidate_v1(u,se,'harder',ARRAY[]::text[],x.target_id);
   IF refused->>'status' IS DISTINCT FROM 'NO_SAFE_SWAP' OR refused->>'reason' IS DISTINCT FROM 'HARDER_SWAP_BLOCKED_BY_READINESS_OR_DELOAD' THEN RAISE EXCEPTION 'harder deload not blocked %',refused->>'reason';END IF;
   UPDATE public.workout_sessions SET progression_intent=before_session->>'progression_intent' WHERE id=sid;
   negative_count:=negative_count+1;
  ELSE auto_progress:=NULL; END IF;
  stage:='equipment_refusal';
  target_gear:=NOT public.exercise_equipment_compatible(x.target_id,'[]'::jsonb);
  IF target_gear THEN
   UPDATE public.workout_sessions SET available_equipment=ARRAY[]::text[] WHERE id=sid;
   refused:=public.gym_strength_swap_candidate_v1(u,se,x.direction,ARRAY[]::text[],x.target_id);
   IF refused->>'status' IS DISTINCT FROM 'NO_SAFE_SWAP' THEN RAISE EXCEPTION 'missing equipment not refused'; END IF;
   UPDATE public.workout_sessions SET available_equipment=eq WHERE id=sid;
   negative_count:=negative_count+1;
  END IF;
  -- Refresh snapshot after the deliberate test-only setting/restoration, which may update timestamps.
  SELECT to_jsonb(s) INTO before_session FROM public.workout_sessions s WHERE id=sid;
  stage:='preview';preview:=public.gym_strength_swap_candidate_v1(u,se,x.direction,ARRAY[]::text[],x.target_id);
  IF (SELECT to_jsonb(w) FROM public.workout_session_exercises w WHERE id=se) IS DISTINCT FROM before_row OR (SELECT to_jsonb(s) FROM public.workout_sessions s WHERE id=sid) IS DISTINCT FROM before_session THEN RAISE EXCEPTION 'preview mutated fixture'; END IF;
  IF preview->>'status' IS DISTINCT FROM 'AVAILABLE' THEN RAISE EXCEPTION 'preview status % reason %',preview->>'status',preview->>'reason'; END IF;
  pr:=preview#>'{substitute,prescription_json}';
  IF pr?'load_kg' THEN RAISE EXCEPTION 'unexpected numeric load for new account';END IF;
  IF pr->'sets' IS DISTINCT FROM source_pres->'sets' OR pr->'rest_seconds' IS DISTINCT FROM source_pres->'rest_seconds' THEN RAISE EXCEPTION 'dose structure drift';END IF;
  stage:='confirm';applied:=public.confirm_workout_swap_candidate_v1(sid,se,x.source_id,x.target_id,x.direction,ARRAY[]::text[],false);
  IF applied->>'status' IS DISTINCT FROM 'APPLIED' THEN RAISE EXCEPTION 'confirmation status % reason %',applied->>'status',applied->>'reason';END IF;
  SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE id=se AND exercise_id=x.target_id;
  SELECT coalesce(e->'prescription_json',e->'prescription') INTO gen FROM public.workout_sessions ws CROSS JOIN LATERAL jsonb_array_elements(ws.generated_workout->'blocks') b CROSS JOIN LATERAL jsonb_array_elements(b->'exercises') e WHERE ws.id=sid AND e->>'session_exercise_id'=se::text;
  IF stored IS DISTINCT FROM pr OR gen IS DISTINCT FROM pr THEN RAISE EXCEPTION 'stored dose drift'; END IF;
  IF (SELECT jsonb_agg(to_jsonb(w) ORDER BY id) FROM public.workout_session_exercises w WHERE session_id=sid AND id<>se) IS DISTINCT FROM others THEN RAISE EXCEPTION 'other exercises modified';END IF;
  IF EXISTS(SELECT 1 FROM public.exercise_logs WHERE user_id=u) THEN RAISE EXCEPTION 'swap created evidence';END IF;
  stage:='undo';undo_result:=public.c4_swap_session_exercise_v3(u,se,'equivalent',ARRAY[]::text[],true);
  IF undo_result->>'status' IS DISTINCT FROM 'APPLIED' OR (SELECT exercise_id FROM public.workout_session_exercises WHERE id=se) IS DISTINCT FROM x.source_id THEN RAISE EXCEPTION 'undo status % reason %',undo_result->>'status',undo_result->>'reason';END IF;
  report:=report||jsonb_build_array(jsonb_build_object('from',x.source_id,'to',x.target_id,'status','PASS','budget',budget,'sets',pr->'sets','reps',pr->'reps_min','source_side',source_pres->'reps_semantics','side',pr->'reps_semantics','rest',pr->'rest_seconds','scope',pr->'load_scope','seconds',preview#>'{block_time,prescribed_seconds}','mastery_priority',auto_progress->'should_prioritize_progression','missing_gear_refused',target_gear,'deload_refused',x.kind='progression'));
 EXCEPTION WHEN OTHERS THEN report:=report||jsonb_build_array(jsonb_build_object('from',x.source_id,'to',x.target_id,'status','ERROR','stage',stage,'reason',SQLERRM));
 END;
 END LOOP;
 PERFORM set_config('qa.cat48_relation_report',jsonb_build_object('cases',report,'negative_count',negative_count)::text,true);
END $qa$;
SELECT current_setting('qa.cat48_relation_report')::jsonb AS report;
ROLLBACK;
