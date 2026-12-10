-- Synthetic DEV fixture, rollback only. Never replay as migration. Temporary eligibility is not approval. No production scores are adopted.
BEGIN;
-- Candidate only: restrict unqualified directional pairs, never Undo.
-- No new sports rule, no history rewrite, no opening.



DO $qa$
DECLARE x record; u uuid; sid uuid; se uuid; it uuid; draft jsonb; co jsonb; selected jsonb; eq text[]; preview jsonb; applied jsonb; undo_result jsonb; before_row jsonb; before_session jsonb; pr jsonb; stored jsonb; gen jsonb; report jsonb:='[]'; t int; strength jsonb; budget int; stage text; baseline text; others jsonb; auto_progress jsonb; refused jsonb; target_gear boolean; exclusion text[]; automatic jsonb; source_pres jsonb; negative_count integer:=0; inv jsonb; w5 jsonb; pi_before jsonb; pi_after jsonb; pi_batch jsonb; w5_after jsonb; no_gear jsonb; w5_before jsonb; feedback_id bigint; sid2 uuid; se2 uuid; it2 uuid; co2 jsonb; pr2 jsonb; log2 bigint; dose1 jsonb; dose2 jsonb; ref1 jsonb; sets1 int; sets2 int; actual1 jsonb; actual2 jsonb; m1 jsonb; m2 jsonb; target_logs int; rpc_feedback jsonb; rpc_refused boolean; rpc_error text; log_id bigint; obs jsonb; rules int; path_count int;
BEGIN
 SELECT md5(string_agg(to_jsonb(v)::text,E'\n' order by exercise_id,target_exercise_id,variant_type)) INTO baseline FROM public.exercise_variants v;
 IF baseline IS DISTINCT FROM 'd7947461a650389db2daf6898b942254' THEN RAISE EXCEPTION 'relation baseline changed'; END IF;
 SELECT array_agg(name ORDER BY id) INTO eq FROM public.equipment_catalog_v2;
 FOR x IN SELECT * FROM (VALUES
 ('EX624','EX071','progression','harder'),('EX625','EX472','progression','harder'),('EX683','EX033','progression','harder')
 ) v(source_id,target_id,kind,direction) LOOP
 BEGIN
  stage:='fixture';u:=gen_random_uuid();PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-cat48-rel-'||u::text||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  INSERT INTO public.user_environment_equipment_presets(user_id,environment_code,equipment_id,quantity) SELECT u,'GYM',id,2 FROM public.equipment WHERE name=any(eq) ON CONFLICT(user_id,environment_code,equipment_id) DO UPDATE SET quantity=excluded.quantity;
  UPDATE public.exercises SET manual_selectable=true,coach_selectable=true,usable_for=CASE WHEN id='EX604' THEN ARRAY['STRENGTH','Skill'] ELSE ARRAY['STRENGTH'] END::text[] WHERE id=x.source_id AND catalogue_v23_managed;
  IF x.source_id NOT IN ('EX602','EX606','EX614','EX628','EX641','EX659','EX673','EX675','EX680','EX682') THEN
  -- relation inserted later to compare readers with and without graph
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
  stage:='second_session';
  INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(u,1,current_date+1,'available',45,'Strength','MAINTAIN','{"w11":{}}') RETURNING id INTO it2;
  PERFORM public.week_save_composer_draft_v1(u,it2,draft);
  co2:=public.week_compile_composer_day_j_v1(u,it2,current_date+1,6,ARRAY['Aucune'],eq,'GYM');
  IF co2->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Second compile %',co2->>'status'; END IF;
  sid2:=(co2->>'session_id')::uuid;
  SELECT id,prescription_json INTO STRICT se2,pr2 FROM public.workout_session_exercises WHERE session_id=sid2 AND exercise_id=x.source_id;
  IF sid=sid2 THEN RAISE EXCEPTION 'not distinct sessions';END IF;
  inv:=public.resolve_user_equipment_inventory(u,eq,'c4-final-default','GYM');
  INSERT INTO public.exercise_variants(exercise_id,target_exercise_id,variant_type) VALUES(x.source_id,x.target_id,'progression');
  stage:='start';
  IF public.e_mark_session_started(sid,current_date)->>'status' IS DISTINCT FROM 'IN_PROGRESS' THEN RAISE EXCEPTION 'Start 1 failed';END IF;
  IF public.e_mark_session_started(sid2,current_date+1)->>'status' IS DISTINCT FROM 'IN_PROGRESS' THEN RAISE EXCEPTION 'Start 2 failed';END IF;
  stage:='synthetic_observation';
  sets1:=(source_pres->>'sets')::int; sets2:=(pr2->>'sets')::int;
  SELECT jsonb_build_object('protocol_completed',true,'gym_sets',jsonb_agg(jsonb_strip_nulls(jsonb_build_object('set_index',i,'reps',8,'status','completed','assistance_kg',case when x.source_id IN ('EX624','EX625') then 60 else null end)) ORDER BY i)) INTO actual1 FROM generate_series(1,sets1) i;
  SELECT jsonb_build_object('protocol_completed',true,'gym_sets',jsonb_agg(jsonb_strip_nulls(jsonb_build_object('set_index',i,'reps',8,'status','completed','assistance_kg',case when x.source_id IN ('EX624','EX625') then 50 else null end)) ORDER BY i)) INTO actual2 FROM generate_series(1,sets2) i;
  INSERT INTO public.exercise_logs(user_id,exercise_id,session_id,session_exercise_id,reps_completed,rpe,weight_kg,status,user_execution_status,pain_affected,capability_eligible,prescription_json,actual_json,created_at)
  VALUES(u,x.source_id,sid,se,8*sets1,7,NULL,'completed','completed',false,true,source_pres,actual1,now()) RETURNING id INTO log_id;
  m1:=public.w5_mastery_next_variant_v1(u,x.source_id,NULL,'{}'::text[],inv,5,current_date);
  INSERT INTO public.exercise_logs(user_id,exercise_id,session_id,session_exercise_id,reps_completed,rpe,weight_kg,status,user_execution_status,pain_affected,capability_eligible,prescription_json,actual_json,created_at)
  VALUES(u,x.source_id,sid2,se2,8*sets2,7,NULL,'completed','completed',false,true,pr2,actual2,now()+interval '1 day') RETURNING id INTO log2;
  m2:=public.w5_mastery_next_variant_v1(u,x.source_id,NULL,'{}'::text[],inv,5,current_date+1);
  SELECT count(*) INTO target_logs FROM public.exercise_logs WHERE user_id=u AND exercise_id=x.target_id;
  IF target_logs<>0 THEN RAISE EXCEPTION 'unexpected target evidence';END IF;
  dose1:=catalogue_v23.assistance_observation(log_id);dose2:=catalogue_v23.assistance_observation(log2);ref1:=catalogue_v23.assistance_reference(log2,log_id);
  report:=report||jsonb_build_array(jsonb_build_object('from',x.source_id,'to',x.target_id,'status','PROBED','first_mastery',m1#>>'{mastery,mastery_state}','second_mastery',m2#>>'{mastery,mastery_state}','first_priority',m1->'should_prioritize_progression','second_priority',m2->'should_prioritize_progression','validating_count',m2#>'{mastery,validating_evidence_count}','comparable',m2#>'{mastery,comparable_pair_found}','target_logs',target_logs,'assisted_first',dose1,'assisted_second',dose2,'assistance_trend',ref1->>'trend','fixture_only',true));
 EXCEPTION WHEN OTHERS THEN report:=report||jsonb_build_array(jsonb_build_object('from',x.source_id,'to',x.target_id,'status','ERROR','stage',stage,'reason',SQLERRM));
 END;
 END LOOP;
 PERFORM set_config('qa.cat48_relation_report',jsonb_build_object('cases',report,'negative_count',negative_count)::text,true);
END $qa$;
SELECT current_setting('qa.cat48_relation_report')::jsonb AS report;
ROLLBACK;
