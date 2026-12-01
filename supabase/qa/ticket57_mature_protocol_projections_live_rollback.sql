-- #57.1 synthetic mature protocol projection: no durable user or history changes.
BEGIN;
DO $qa$
DECLARE u uuid:=gen_random_uuid(); eq text[]; ctx jsonb; r jsonb; c jsonb; d jsonb; a jsonb; final jsonb; m text; metric numeric; row record; report jsonb:='[]'; active numeric; elapsed numeric; expected numeric; dose_before jsonb; dose_after jsonb;
BEGIN
 INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at)
 VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-ticket57-protocol-'||u||'@example.invalid',now(),now());
 INSERT INTO profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 FOR m IN SELECT unnest(array['AMRAP','PROGRESSIVE_INTERVAL']) LOOP
   ctx:=jsonb_build_object('mechanic_key',m,'variant_key',CASE WHEN m='PROGRESSIVE_INTERVAL' THEN 'DEATH_BY' ELSE NULL END,
     'session_minutes',45,'block_minutes',12,'exercises',CASE WHEN m='AMRAP' THEN '[{"id":"EX153"},{"id":"EX006"},{"id":"EX033"}]'::jsonb ELSE '[{"id":"EX153"}]'::jsonb END,
     'equipment_names',to_jsonb(eq),'environment_code','BOX','focus','Conditioning','progression_intent','MAINTAIN','readiness','normal','pain_zones','["Aucune"]'::jsonb);
   r:=public.week_composer_wod_authority_v2(u,ctx);
   IF r->>'status'<>'READY' THEN RAISE EXCEPTION 'fixture not ready %',r->'reasons';END IF;
   c:=r->'candidate';d:=public.c4_candidate_protocol_descriptor_v1(c);
   FOR row IN SELECT * FROM (VALUES
      (0.25::numeric,5::numeric,3,5,225::numeric,125::numeric,720,300,false),
      (0.5::numeric,8::numeric,6,8,450::numeric,230::numeric,720,480,false),
      (2::numeric,30::numeric,7,10,525::numeric,312.5::numeric,720,600,true)
   ) v(amrap,progressive,amrap_expected,progressive_expected,amrap_active,progressive_active,amrap_elapsed,progressive_elapsed,conflict) LOOP
    metric:=CASE WHEN m='AMRAP' THEN row.amrap ELSE row.progressive END;
    expected:=CASE WHEN m='AMRAP' THEN row.amrap_expected ELSE row.progressive_expected END;
    active:=CASE WHEN m='AMRAP' THEN row.amrap_active ELSE row.progressive_active END;
    elapsed:=CASE WHEN m='AMRAP' THEN row.amrap_elapsed ELSE row.progressive_elapsed END;
    INSERT INTO public.user_protocol_family_capabilities(user_id,family_signature,mechanic_key,variant_key,metric_key,repeatable_metric,confidence,valid_evidence_count,evidence_count,last_valid_observed_at)
    VALUES(u,d->>'family_signature',m,d->>'variant_key',CASE WHEN m='AMRAP' THEN 'rounds_per_minute' ELSE 'stage_equivalent' END,metric,0.9,5,5,now())
    ON CONFLICT(user_id,family_signature) DO UPDATE SET repeatable_metric=excluded.repeatable_metric;
    a:=public.c4_apply_protocol_intelligence_v1(u,c,'MAINTAIN');
    IF a#>>'{protocol_intelligence,family,state}' IS DISTINCT FROM 'MATURE'
       OR coalesce((a#>>'{c4_final,mechanic_json,parameters,expected_rounds}')::numeric,(a#>>'{c4_final,mechanic_json,parameters,expected_stage}')::numeric) IS DISTINCT FROM expected
       OR (a#>>'{c4_final,predicted_volume,active_work_seconds}')::numeric IS DISTINCT FROM active
       OR (a#>>'{c4_final,mechanic_json,predicted_elapsed_seconds}')::numeric IS DISTINCT FROM elapsed
       OR ((a->'protocol_intelligence')?'projection_conflict') IS DISTINCT FROM row.conflict
    THEN RAISE EXCEPTION 'Projection mismatch % metric % actual %',m,metric,a#>'{c4_final}';END IF;
    SELECT jsonb_agg((x->'prescription')-'block_parameters' order by ord) INTO dose_before FROM jsonb_array_elements(c->'exercises') with ordinality t(x,ord);
    SELECT jsonb_agg((x->'prescription')-'block_parameters' order by ord) INTO dose_after FROM jsonb_array_elements(a->'exercises') with ordinality t(x,ord);
    IF dose_before IS DISTINCT FROM dose_after THEN RAISE EXCEPTION 'Prescription changed'; END IF;
    IF m='AMRAP' AND (a#>>'{c4_final,predicted_volume,total_reps}')::numeric IS DISTINCT FROM expected*30 THEN RAISE EXCEPTION 'AMRAP volume mismatch'; END IF;
    IF row.conflict AND a->'c4_final' IS DISTINCT FROM c->'c4_final' THEN RAISE EXCEPTION 'Conflict overwrote compiled projection'; END IF;
    final:=public.week_composer_wod_authority_v2(u,ctx);
    IF final#>'{candidate,c4_final,predicted_volume}' IS DISTINCT FROM a#>'{c4_final,predicted_volume}'
       OR final#>'{candidate,c4_final,mechanic_json}' IS DISTINCT FROM a#>'{c4_final,mechanic_json}'
       OR (final->'candidate')?'_ticket57_projection_policy'
    THEN RAISE EXCEPTION 'Actual authority projection mismatch % %, %',m,metric,final->'reasons';END IF;
    report:=report||jsonb_build_array(jsonb_build_object('mechanic',m,'metric',metric,'expected',expected,'active_seconds',active,'elapsed_seconds',elapsed,'conflict',row.conflict,'status','PASS','authority_status',final->>'status'));
   END LOOP;
   UPDATE public.user_protocol_family_capabilities SET confidence=0.2 WHERE user_id=u AND family_signature=d->>'family_signature';
   a:=public.c4_apply_protocol_intelligence_v1(u,c,'MAINTAIN');
   IF a#>>'{protocol_intelligence,family,state}' IS DISTINCT FROM 'LEARNING' OR a->'c4_final' IS DISTINCT FROM c->'c4_final' THEN RAISE EXCEPTION 'Learning projection altered';END IF;
 END LOOP;
 PERFORM set_config('qa.ticket57_protocol',report::text,true);
END $qa$;
SELECT current_setting('qa.ticket57_protocol')::jsonb AS report;
ROLLBACK;