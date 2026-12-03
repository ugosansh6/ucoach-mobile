BEGIN;

DO $qa$
DECLARE
 a uuid := gen_random_uuid();
 b uuid := gen_random_uuid();
 a_routine uuid := gen_random_uuid();
 b_routine uuid := gen_random_uuid();
 model uuid := gen_random_uuid();
 group_one uuid := gen_random_uuid();
 group_two uuid := gen_random_uuid();
 obj text := a::text || '/' || gen_random_uuid()::text || '.jpg';
 pending text := a::text || '/' || gen_random_uuid()::text || '.jpg';
 recent_pending text := a::text || '/' || gen_random_uuid()::text || '.jpg';
 retired text := a::text || '/' || gen_random_uuid()::text || '.jpg';
 recent_retired text := a::text || '/' || gen_random_uuid()::text || '.jpg';
 group_photo text := a::text || '/' || gen_random_uuid()::text || '.jpg';
 unmarked text := b::text || '/' || gen_random_uuid()::text || '.jpg';
 batch uuid := gen_random_uuid();
 retry_batch uuid := gen_random_uuid();
 cover jsonb;
 rejected boolean;
 secret text;
 claims text[];
BEGIN
 INSERT INTO auth.users(id, aud, role, email, raw_app_meta_data, created_at, updated_at)
 VALUES (a,'authenticated','authenticated','rollback-cover-a-'||a::text||'@example.invalid','{"cover_cleanup_qa":true}',now(),now()),
        (b,'authenticated','authenticated','rollback-cover-b-'||b::text||'@example.invalid','{}',now(),now());
 INSERT INTO public.profiles(id) VALUES (a),(b) ON CONFLICT DO NOTHING;
 INSERT INTO public.user_routines(id,user_id,name,category,planned_minutes,exercises)
 VALUES (a_routine,a,'QA cover A','CORE',10,'[{"name":"Libre","exercise_id":null,"sets":1,"reps":5}]'),
        (b_routine,b,'QA cover B','CORE',10,'[{"name":"Libre","exercise_id":null,"sets":1,"reps":5}]');
 INSERT INTO public.personal_workout_models(id,user_id,name,origin,draft)
 VALUES (model,a,'QA model','COMPOSER','{}');
 INSERT INTO public.personal_workout_models(id,user_id,name,origin,source_key,source_payload)
 VALUES (group_one,a,'QA phase 1','PROGRAM','street-1-2','{}'),
        (group_two,a,'QA phase 2','PROGRAM','street-3-4','{}');

 rejected := false;
 BEGIN
  PERFORM public.personal_cover_commit_v1(b,'routine',a_routine::text,NULL,'default',NULL,NULL);
 EXCEPTION WHEN insufficient_privilege THEN rejected := true;
 END;
 IF NOT rejected THEN RAISE EXCEPTION 'cross-owner attachment accepted'; END IF;

 INSERT INTO public.personal_cover_assets(object_path,user_id,changed_at)
 VALUES(obj,a,now()-interval '25 hours'),(pending,a,now()-interval '25 hours'),
       (recent_pending,a,now()-interval '23 hours'),(group_photo,a,now()),
       (unmarked,b,now()-interval '25 hours');
 INSERT INTO public.personal_cover_assets(object_path,user_id,status,changed_at)
 VALUES(retired,a,'retired',now()-interval '7 days 1 second'),(recent_retired,a,'retired',now()-interval '6 days');
 -- Metadata fixture only. No bytes are uploaded and all state is rolled back.
 INSERT INTO storage.objects(bucket_id,name) VALUES ('personal-covers',obj),('personal-covers',group_photo);
 cover := public.personal_cover_commit_v1(a,'model',model::text,NULL,'photo',NULL,obj);
 PERFORM public.personal_cover_commit_v1(a,'program_group','street',NULL,'photo',NULL,group_photo);
 IF cover->>'object_path' IS DISTINCT FROM obj THEN RAISE EXCEPTION 'photo not attached'; END IF;

 rejected := false;
 BEGIN
  PERFORM public.personal_cover_commit_v1(a,'model',model::text,NULL,'default',NULL,NULL);
 EXCEPTION WHEN serialization_failure THEN rejected := true;
 END;
 IF NOT rejected THEN RAISE EXCEPTION 'stale revision accepted'; END IF;

 PERFORM set_config('request.jwt.claim.sub', b::text, true);
 PERFORM set_config('role','authenticated',true);
 IF EXISTS (SELECT 1 FROM public.personal_cover_records WHERE user_id=a)
   OR EXISTS (SELECT 1 FROM storage.objects WHERE name=obj)
 THEN RAISE EXCEPTION 'cross-account read leak'; END IF;
 PERFORM set_config('request.jwt.claim.sub',a::text,true);
 IF NOT EXISTS (SELECT 1 FROM public.personal_cover_records WHERE user_id=a AND object_path=obj)
   OR NOT EXISTS (SELECT 1 FROM storage.objects WHERE name=obj)
 THEN RAISE EXCEPTION 'owner cannot read private cover'; END IF;
 rejected := false;
 BEGIN
  UPDATE public.personal_cover_records SET mode='default' WHERE user_id=a;
 EXCEPTION WHEN insufficient_privilege THEN rejected := true;
 END;
 IF NOT rejected THEN RAISE EXCEPTION 'client can bypass cover service'; END IF;
 PERFORM set_config('role','postgres',true);

 SELECT decrypted_secret INTO secret FROM vault.decrypted_secrets WHERE name='personal_cover_cleanup_v1';
 SELECT array_agg(c.object_path ORDER BY c.object_path) INTO claims
 FROM public.personal_cover_prepare_cleanup_v2(secret,true,ARRAY[obj,pending,recent_pending,retired,recent_retired,group_photo],NULL)c;
 IF cardinality(claims) IS DISTINCT FROM 2 OR NOT pending=ANY(claims) OR NOT retired=ANY(claims)
   OR EXISTS (SELECT 1 FROM public.personal_cover_cleanup_log WHERE object_path=ANY(claims))
   OR EXISTS (SELECT 1 FROM public.personal_cover_assets WHERE object_path=ANY(claims) AND status='deleting') THEN
  RAISE EXCEPTION 'simulation changed state or retention candidates differ';
 END IF;
 rejected := false;
 BEGIN
  PERFORM public.personal_cover_prepare_cleanup_v2(secret,false,NULL,batch);
 EXCEPTION WHEN insufficient_privilege THEN rejected := true;
 END;
 IF NOT rejected THEN RAISE EXCEPTION 'global execution allowed with cron inactive'; END IF;

 rejected := false;
 BEGIN
  PERFORM public.personal_cover_prepare_cleanup_v2(secret,false,ARRAY[pending,unmarked],batch);
 EXCEPTION WHEN insufficient_privilege THEN rejected := true;
 END;
 IF NOT rejected OR EXISTS (SELECT 1 FROM public.personal_cover_cleanup_log WHERE run_id=batch)
 THEN RAISE EXCEPTION 'mixed scope should reject the complete batch'; END IF;

 SELECT array_agg(c.object_path) INTO claims FROM public.personal_cover_prepare_cleanup_v2(secret,false,ARRAY[pending],batch)c;
 IF claims IS DISTINCT FROM ARRAY[pending] OR NOT EXISTS (
  SELECT 1 FROM public.personal_cover_cleanup_log WHERE run_id=batch AND object_path=pending AND result='claimed'
 ) THEN RAISE EXCEPTION 'claim not journaled'; END IF;
 PERFORM public.personal_cover_finish_cleanup_v2(batch,false);
 IF NOT EXISTS (SELECT 1 FROM public.personal_cover_assets WHERE object_path=pending AND status='deleting')
   OR NOT EXISTS (SELECT 1 FROM public.personal_cover_cleanup_log WHERE run_id=batch AND result='retry')
 THEN RAISE EXCEPTION 'failed storage request was not retained for retry'; END IF;
 UPDATE public.personal_cover_assets SET changed_at=now()-interval '11 minutes' WHERE object_path=pending;
 SELECT array_agg(c.object_path) INTO claims FROM public.personal_cover_prepare_cleanup_v2(secret,false,ARRAY[pending],retry_batch)c;
 IF claims IS DISTINCT FROM ARRAY[pending] THEN RAISE EXCEPTION 'failed batch could not be reclaimed'; END IF;
 PERFORM public.personal_cover_finish_cleanup_v2(retry_batch,true);
 IF EXISTS (SELECT 1 FROM public.personal_cover_assets WHERE object_path=pending)
   OR NOT EXISTS (SELECT 1 FROM public.personal_cover_cleanup_log WHERE run_id=retry_batch AND result='already_missing')
 THEN RAISE EXCEPTION 'missing object not finalized'; END IF;

 DELETE FROM public.personal_workout_models WHERE id=group_one AND user_id=a;
 IF NOT EXISTS (SELECT 1 FROM public.personal_cover_records WHERE user_id=a AND content_kind='program_group'
   AND content_key='street' AND object_path=group_photo) THEN RAISE EXCEPTION 'group lost its photo before the last model'; END IF;
 DELETE FROM public.personal_workout_models WHERE id=group_two AND user_id=a;
 IF NOT EXISTS (SELECT 1 FROM public.personal_cover_records WHERE user_id=a AND content_kind='program_group'
   AND content_key='street' AND mode='default' AND object_path IS NULL)
   OR NOT EXISTS (SELECT 1 FROM public.personal_cover_assets WHERE object_path=group_photo AND status='retired')
 THEN RAISE EXCEPTION 'last model did not retire the group photo'; END IF;
 DELETE FROM public.personal_workout_models WHERE id=model AND user_id=a;
 IF EXISTS (SELECT 1 FROM public.personal_cover_records WHERE content_key=model::text)
   OR NOT EXISTS (SELECT 1 FROM public.personal_cover_assets WHERE object_path=obj AND status='retired')
 THEN RAISE EXCEPTION 'model deletion did not retire its image'; END IF;
END $qa$;

SELECT 'PASS covers CAS, RLS, 7d/24h retention, read-only simulation, audit and last group model' AS result;
ROLLBACK;
