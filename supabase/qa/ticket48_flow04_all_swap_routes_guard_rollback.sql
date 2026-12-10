BEGIN;
DO $cat48$
DECLARE t record; oid_ oid; original text; revised text; meta jsonb; anchor text; addition text;
BEGIN
 FOR t IN SELECT * FROM (VALUES
 ('public.gym_strength_swap_candidate_v1(uuid,uuid,text,text[],text)','d6861e5f59c7916a182fce9f9c01ac6f','e.id'),
 ('public.c4_non_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)','cc0c2174c3df079c9175e0fabf4ae4c3','e.id'),
 ('public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)','5805ce17933483925097e48c7271cc5a','cp.exercise_id')
 ) v(signature,hash,candidate_id) LOOP
  oid_:=to_regprocedure(t.signature);
  original:=pg_get_functiondef(oid_);
  IF md5(original) IS DISTINCT FROM t.hash THEN RAISE EXCEPTION 'CAT48 unexpected authority %',t.signature; END IF;
  SELECT to_jsonb(p)-'prosrc' INTO meta FROM pg_proc p WHERE oid=oid_;
  anchor:='  v_environment_exclusions text[];';
  IF (length(original)-length(replace(original,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'CAT48 declaration anchor %',t.signature; END IF;
  revised:=replace(original,anchor,anchor||E'\n  v_cat48_hold_targets text[];');
  anchor:='  v_environment_exclusions := ugerod_private.exercise_ids_requiring_unavailable_environment_v1(ws.planning_context_json->''runtime_environment'');';
  addition:=$held$
  -- PO-approved relation reserves, pending dose and context qualification.
  -- This does not forbid independent exercise selection or change historical roles.
  v_cat48_hold_targets := case when v_direction='undo' then '{}'::text[] else
    case target.exercise_id
      when 'EX602' then array['EX062']
      when 'EX606' then array['EX420']
      when 'EX609' then array['EX153']
      when 'EX613' then array['RTN_COPENHAGEN_SHORT']
      when 'EX614' then array['EX087']
      when 'EX628' then array['EX131']
      when 'EX641' then array['EX009']
      when 'EX659' then array['EX131']
      when 'EX673' then array['EX153']
      when 'EX675' then array['EX420']
      when 'EX680' then array['EX513']
      when 'EX682' then array['GYM012']
      else '{}'::text[] end end;
  if p_target_exercise_id = any(v_cat48_hold_targets) then
    return jsonb_build_object('status','NO_SAFE_SWAP','reason','CAT48_RELATION_NOT_QUALIFIED',
      'session_exercise_id',p_session_exercise_id,'mutated',false);
  end if;
$held$;
  IF (length(revised)-length(replace(revised,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'CAT48 runtime anchor %',t.signature; END IF;
  revised:=replace(revised,anchor,addition||anchor);
  anchor:='and not ('||t.candidate_id||'=any(v_environment_exclusions))';
  IF (length(revised)-length(replace(revised,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'CAT48 candidate anchor %',t.signature; END IF;
  revised:=replace(revised,anchor,anchor||E'\n    and not ('||t.candidate_id||'=any(v_cat48_hold_targets))');
  EXECUTE revised;
  IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE oid=oid_) IS DISTINCT FROM meta OR pg_get_functiondef(oid_) IS DISTINCT FROM revised THEN RAISE EXCEPTION 'CAT48 unexpected metadata %',t.signature; END IF;
 END LOOP;
END $cat48$;
-- Defense-in-depth probe only: an existing compiled synthetic station is
-- assigned a reserved source identity in a rolled-back transaction. It is
-- NOT proof that the new exercise can be compiled in this block.
DO $route$
DECLARE u uuid; env text; blk text; seed text; sid uuid; se uuid; it uuid; draft jsonb; co jsonb; eq text[]; selected jsonb; t int; budget int; strength jsonb; x record; a jsonb; g jsonb; snap jsonb; session_before jsonb; row_before jsonb; exclusions text[]; report jsonb:='[]'; other_snapshot jsonb; orig jsonb; e jsonb; b jsonb; rebuilt jsonb; dir text;
BEGIN
 SELECT array_agg(name ORDER BY id) INTO eq FROM public.equipment_catalog_v2;
 FOR blk IN SELECT unnest(ARRAY['strength','skill','wod']) LOOP
  u:=gen_random_uuid(); PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-cat48-rel-route-'||u::text||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  env:=case when blk='strength' then 'GYM' else 'BOX' end;
  INSERT INTO public.user_environment_equipment_presets(user_id,environment_code,equipment_id,quantity) SELECT u,env,id,2 FROM public.equipment WHERE name=any(eq) ON CONFLICT(user_id,environment_code,equipment_id) DO UPDATE SET quantity=excluded.quantity;
  seed:=case blk when 'strength' then 'GYM008' when 'skill' then 'EX473' else 'EX153' end;
  selected:=jsonb_build_array(jsonb_build_object('id',seed));
  budget:=12;
  IF blk='strength' THEN
   selected:=selected||'[{"id":"GYM009"},{"id":"GYM010"}]'::jsonb;
   budget:=NULL;
   FOR t IN REVERSE 35..8 LOOP
    strength:=public.week_composer_strength_authority_v2(u,selected,45,t,'MAINTAIN',eq,'Strength','Upper','normal',env);
    IF strength->>'status'='READY' THEN budget:=t;EXIT;END IF;
   END LOOP;
   IF budget IS NULL THEN RAISE EXCEPTION 'No historical strength fixture';END IF;
  ELSIF blk='wod' THEN selected:=selected||'[{"id":"EX006"},{"id":"EX033"},{"id":"EX104"}]'::jsonb; END IF;
  draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'duration_minutes',45,'environment_code',env,'progression_intent','MAINTAIN','intent',jsonb_build_object('key',case when blk='wod' then 'CONDITIONING' else 'STRENGTH' end,'focus',case when blk='wod' then 'Conditioning' else 'Strength' end),'architecture',jsonb_build_object('key','cat48-route-qa','blocks',jsonb_build_array(jsonb_build_object('type',upper(blk),'minutes',budget,'exercises',selected))));
  IF blk='wod' THEN draft:=draft||'{"wod_engine_version":"C4_COMPOSER_V2","mechanic":{"key":"CIRCUIT"}}'::jsonb; ELSIF blk='skill' THEN draft:=draft||'{"skill_engine_version":"C4_COMPOSER_SKILL_V1"}'::jsonb; END IF;
  INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(u,0,current_date,'available',45,case when blk='wod' then 'Conditioning' else 'Strength' end,'MAINTAIN','{"w11":{}}') RETURNING id INTO it;
  PERFORM public.week_save_composer_draft_v1(u,it,draft);
  co:=public.week_compile_composer_day_j_v1(u,it,current_date,6,ARRAY['Aucune'],eq,env);
  IF co->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Historical fixture % not ready: %',blk,co->>'status';END IF;
  sid:=(co->>'session_id')::uuid;
  SELECT id INTO STRICT se FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=seed;
  SELECT generated_workout INTO orig FROM public.workout_sessions WHERE id=sid;
  FOR x IN SELECT * FROM (VALUES
   ('EX602','EX062','easier'),('EX606','EX420','easier'),('EX609','EX153','equivalent'),('EX613','RTN_COPENHAGEN_SHORT','easier'),('EX614','EX087','easier'),('EX628','EX131','equivalent'),('EX641','EX009','easier'),('EX659','EX131','equivalent'),('EX673','EX153','easier'),('EX675','EX420','easier'),('EX680','EX513','equivalent'),('EX682','GYM012','equivalent')
  ) v(source_id,target_id,direction) LOOP
   -- Keep both representations coherent for the candidate reader.
   UPDATE public.workout_session_exercises SET exercise_id=x.source_id WHERE id=se;
   SELECT jsonb_agg(case when bb->>'block_key'=blk then bb||jsonb_build_object('exercises',(SELECT jsonb_agg(case when ee->>'session_exercise_id'=se::text or coalesce(ee->>'exercise_id',ee->>'id')=seed then ee||jsonb_build_object('exercise_id',x.source_id,'id',x.source_id) else ee end ORDER BY eo) FROM jsonb_array_elements(bb->'exercises') WITH ORDINALITY t(ee,eo))) else bb end ORDER BY bo) INTO rebuilt FROM jsonb_array_elements(orig->'blocks') WITH ORDINALITY t(bb,bo);
   UPDATE public.workout_sessions SET generated_workout=jsonb_set(orig,'{blocks}',rebuilt) WHERE id=sid;
   SELECT to_jsonb(w) INTO row_before FROM public.workout_session_exercises w WHERE id=se;
   SELECT to_jsonb(w) INTO session_before FROM public.workout_sessions w WHERE id=sid;
   SELECT array_agg(id) INTO exclusions FROM public.exercises WHERE id<>x.target_id;
   IF blk='strength' THEN
    a:=public.gym_strength_swap_candidate_v1(u,se,x.direction,ARRAY[]::text[],x.target_id);
    g:=public.gym_strength_swap_candidate_v1(u,se,x.direction,exclusions,NULL);
   ELSIF blk='skill' THEN
    a:=public.c4_non_wod_swap_candidate_v3_base(u,se,x.direction,ARRAY[]::text[],x.target_id);
    g:=public.c4_non_wod_swap_candidate_v3_base(u,se,x.direction,exclusions,NULL);
   ELSE
    a:=public.c4_wod_swap_candidate_v3_base(u,se,x.direction,ARRAY[]::text[],x.target_id);
    g:=public.c4_wod_swap_candidate_v3_base(u,se,x.direction,exclusions,NULL);
   END IF;
   IF a->>'reason' IS DISTINCT FROM 'CAT48_RELATION_NOT_QUALIFIED' OR a->>'status' IS DISTINCT FROM 'NO_SAFE_SWAP' OR g->>'status' IS DISTINCT FROM 'NO_SAFE_SWAP' THEN RAISE EXCEPTION 'Guard failed % % % % %',blk,x.source_id,x.target_id,a->>'reason',g->>'status'; END IF;
   IF (SELECT to_jsonb(w) FROM public.workout_session_exercises w WHERE id=se) IS DISTINCT FROM row_before OR (SELECT to_jsonb(w) FROM public.workout_sessions w WHERE id=sid) IS DISTINCT FROM session_before OR EXISTS(SELECT 1 FROM public.workout_session_swap_history WHERE session_exercise_id=se) THEN RAISE EXCEPTION 'Unexpected mutation';END IF;
   report:=report||jsonb_build_array(jsonb_build_object('route',blk,'from',x.source_id,'to',x.target_id,'explicit',a->>'status','fallback',g->>'status','status','PASS'));
  END LOOP;
 END LOOP;
 PERFORM set_config('qa.cat48_route',report::text,true);
END $route$;
SELECT current_setting('qa.cat48_route')::jsonb report;
ROLLBACK;