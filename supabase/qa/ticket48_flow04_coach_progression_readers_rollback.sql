-- Synthetic DEV fixture, rollback only. Never replay as migration. Temporary eligibility is not approval. No production scores are adopted.
BEGIN;
-- Candidate only: restrict unqualified directional pairs, never Undo.
-- No new sports rule, no history rewrite, no opening.



DO $qa$
DECLARE x record; u uuid; sid uuid; se uuid; it uuid; draft jsonb; co jsonb; selected jsonb; eq text[]; preview jsonb; applied jsonb; undo_result jsonb; before_row jsonb; before_session jsonb; pr jsonb; stored jsonb; gen jsonb; report jsonb:='[]'; t int; strength jsonb; budget int; stage text; baseline text; others jsonb; auto_progress jsonb; refused jsonb; target_gear boolean; exclusion text[]; automatic jsonb; source_pres jsonb; negative_count integer:=0; inv jsonb; w5 jsonb; pi_before jsonb; pi_after jsonb; pi_batch jsonb; w5_after jsonb; no_gear jsonb; w5_before jsonb; feedback_id bigint; rpc_feedback jsonb; rpc_refused boolean; rpc_error text; log_id bigint; obs jsonb; rules int; path_count int;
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
  stage:='readers';
  inv:=public.resolve_user_equipment_inventory(u,eq,'c4-final-default','GYM');
  w5_before:=public.w5_mastery_next_variant_v1(u,x.source_id,NULL,'{}'::text[],inv,5,current_date);
  pi_before:=public.pi_candidate_fit(u,x.target_id,'PROGRESS');
  INSERT INTO public.exercise_variants(exercise_id,target_exercise_id,variant_type) VALUES(x.source_id,x.target_id,x.kind);
  w5:=public.w5_mastery_next_variant_v1(u,x.source_id,NULL,'{}'::text[],inv,5,current_date);
  IF w5#>>'{preferred_progression,exercise_id}' IS DISTINCT FROM x.target_id OR coalesce((w5->>'should_prioritize_progression')::boolean,false) THEN RAISE EXCEPTION 'Unexpected progression selection %',w5;END IF;
  no_gear:=public.w5_mastery_next_variant_v1(u,x.source_id,NULL,'{}'::text[],'[]'::jsonb,5,current_date);
  IF NOT public.exercise_equipment_compatible(x.target_id,'[]'::jsonb) AND no_gear#>>'{preferred_progression,exercise_id}'=x.target_id THEN RAISE EXCEPTION 'missing equipment progression'; END IF;
  pi_after:=public.pi_candidate_fit(u,x.target_id,'PROGRESS');
  IF pi_after IS DISTINCT FROM pi_before THEN RAISE EXCEPTION 'mere link changed PI without evidence'; END IF;
  SELECT fit INTO pi_batch FROM public.pi_candidate_fit_batch_v1(u,ARRAY[x.target_id],'PROGRESS') WHERE exercise_id=x.target_id;
  IF pi_batch IS DISTINCT FROM pi_after THEN RAISE EXCEPTION 'PI batch drift';END IF;
  SELECT count(*) INTO rules FROM public.exercise_level_adaptation_rules_v1 WHERE exercise_id=x.source_id AND active;
  SELECT count(*) INTO path_count FROM public.skill_path_members WHERE exercise_id=x.source_id AND active;
  -- Synthetic non-validating observation: pain-affected, not a genuine performance.
  stage:='start';
  PERFORM public.e_mark_session_started(sid,current_date);
  stage:='invalid_evidence';
  INSERT INTO public.exercise_logs(user_id,exercise_id,session_id,session_exercise_id,reps_completed,rpe,status,user_execution_status,pain_affected,capability_eligible,prescription_json)
  VALUES(u,x.source_id,sid,se,8,7,'completed','completed',true,false,source_pres) RETURNING id INTO log_id;
  obs:=public.w5_mastery_observation_v1(u,log_id);
  w5_after:=public.w5_mastery_next_variant_v1(u,x.source_id,NULL,'{}'::text[],inv,5,current_date);
  IF coalesce((obs->>'validating_evidence')::boolean,false) OR coalesce((w5_after->>'should_prioritize_progression')::boolean,false) THEN RAISE EXCEPTION 'invalid observation promoted';END IF;
  -- Defense-in-depth probe: feedback row directly injected. The three sources
  -- have no registered Skill path; this is NOT proof UI accepts such feedback.
  stage:='real_feedback_authority';
  rpc_refused:=false;rpc_error:=NULL;
  BEGIN
   rpc_feedback:=public.w2_submit_skill_technical_feedback_v1(se,'TROP_FACILE');
  EXCEPTION WHEN OTHERS THEN
   rpc_refused:=true;rpc_error:=SQLERRM;
  END;
  IF NOT rpc_refused AND EXISTS(SELECT 1 FROM public.user_skill_technical_feedback WHERE session_exercise_id=se) THEN RAISE EXCEPTION 'Skill feedback accepted for strength station';END IF;
  IF EXISTS(SELECT 1 FROM public.user_skill_technical_feedback WHERE session_exercise_id=se) THEN RAISE EXCEPTION 'unexpected feedback mutation';END IF;
  stage:='feedback_probe';
  INSERT INTO public.user_skill_technical_feedback(user_id,session_id,session_exercise_id,exercise_id,feedback) VALUES(u,sid,se,x.source_id,'TROP_FACILE') RETURNING id INTO feedback_id;
  pi_after:=public.pi_candidate_fit(u,x.target_id,'PROGRESS');
  SELECT fit INTO pi_batch FROM public.pi_candidate_fit_batch_v1(u,ARRAY[x.target_id],'PROGRESS') WHERE exercise_id=x.target_id;
  w5_after:=public.w5_mastery_next_variant_v1(u,x.source_id,NULL,'{}'::text[],inv,5,current_date);
  IF pi_batch IS DISTINCT FROM pi_after OR coalesce((w5_after->>'should_prioritize_progression')::boolean,false) THEN RAISE EXCEPTION 'feedback inconsistency';END IF;
  report:=report||jsonb_build_array(jsonb_build_object('from',x.source_id,'to',x.target_id,'status','PASS','before_target',w5_before#>>'{preferred_progression,exercise_id}','target',w5#>>'{preferred_progression,exercise_id}','mastery',w5#>>'{mastery,mastery_state}','priority_without_evidence',w5->'should_prioritize_progression','invalid_observation_valid',obs->'validating_evidence','after_feedback_priority',w5_after->'should_prioritize_progression','target_without_equipment',no_gear#>>'{preferred_progression,exercise_id}','pi_score_before',pi_before->'score','pi_score_after_feedback',pi_after->'score','pi_feedback_delta',pi_after->'skill_user_feedback_delta','pi_feedback_reason',pi_after->'skill_user_feedback_reason','actual_skill_feedback_refused',rpc_refused,'feedback_rpc_error',rpc_error,'feedback_rpc_status',rpc_feedback->>'status','skill_path_membership',path_count,'active_transition_rules',rules));
 EXCEPTION WHEN OTHERS THEN report:=report||jsonb_build_array(jsonb_build_object('from',x.source_id,'to',x.target_id,'status','ERROR','stage',stage,'reason',SQLERRM));
 END;
 END LOOP;
 PERFORM set_config('qa.cat48_relation_report',jsonb_build_object('cases',report,'negative_count',negative_count)::text,true);
END $qa$;
SELECT current_setting('qa.cat48_relation_report')::jsonb AS report;
ROLLBACK;
