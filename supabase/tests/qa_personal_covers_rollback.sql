BEGIN;

DO $qa$
DECLARE
 a uuid := gen_random_uuid();
 b uuid := gen_random_uuid();
 a_routine uuid := gen_random_uuid();
 b_routine uuid := gen_random_uuid();
 model uuid := gen_random_uuid();
 obj text := a::text || '/' || gen_random_uuid()::text || '.jpg';
 pending text := a::text || '/' || gen_random_uuid()::text || '.jpg';
 cover jsonb;
 rejected boolean;
 secret text;
 claims text[];
BEGIN
 INSERT INTO auth.users(id, aud, role, email, created_at, updated_at)
 VALUES (a,'authenticated','authenticated','rollback-cover-a-'||a::text||'@example.invalid',now(),now()),
        (b,'authenticated','authenticated','rollback-cover-b-'||b::text||'@example.invalid',now(),now());
 INSERT INTO public.profiles(id) VALUES (a),(b) ON CONFLICT DO NOTHING;
 INSERT INTO public.user_routines(id,user_id,name,category,planned_minutes,exercises)
 VALUES (a_routine,a,'QA cover A','CORE',10,'[{"name":"Libre","exercise_id":null,"sets":1,"reps":5}]'),
        (b_routine,b,'QA cover B','CORE',10,'[{"name":"Libre","exercise_id":null,"sets":1,"reps":5}]');
 INSERT INTO public.personal_workout_models(id,user_id,name,origin,draft)
 VALUES (model,a,'QA model','COMPOSER','{}');

 rejected := false;
 BEGIN
  PERFORM public.personal_cover_commit_v1(b,'routine',a_routine::text,NULL,'default',NULL,NULL);
 EXCEPTION WHEN insufficient_privilege THEN rejected := true;
 END;
 IF NOT rejected THEN RAISE EXCEPTION 'cross-owner attachment accepted'; END IF;

 INSERT INTO public.personal_cover_assets(object_path,user_id,changed_at)
 VALUES(obj,a,now()-interval '25 hours'),(pending,a,now()-interval '25 hours');
 -- Metadata fixture only. No bytes are uploaded and all state is rolled back.
 INSERT INTO storage.objects(bucket_id,name) VALUES ('personal-covers',obj);
 cover := public.personal_cover_commit_v1(a,'model',model::text,NULL,'photo',NULL,obj);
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
 SELECT array_agg(c.object_path) INTO claims FROM public.personal_cover_claim_cleanup_v1(secret)c;
 IF NOT (pending=ANY(coalesce(claims,'{}'))) OR obj=ANY(coalesce(claims,'{}')) THEN
  RAISE EXCEPTION 'orphan selection omitted pending or selected attached photo';
 END IF;
 DELETE FROM public.personal_workout_models WHERE id=model AND user_id=a;
 IF EXISTS (SELECT 1 FROM public.personal_cover_records WHERE content_key=model::text)
   OR NOT EXISTS (SELECT 1 FROM public.personal_cover_assets WHERE object_path=obj AND status='retired')
 THEN RAISE EXCEPTION 'model deletion did not retire its image'; END IF;
END $qa$;

SELECT 'PASS covers CAS, private Storage, owner RLS, retirement and orphan claim with no file deletion' AS result;
ROLLBACK;
