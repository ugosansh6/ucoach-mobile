ALTER TABLE public.personal_cover_assets ADD COLUMN cleanup_run uuid;

CREATE TABLE public.personal_cover_cleanup_log (
 run_id uuid NOT NULL,
 object_path text NOT NULL,
 status_at_claim text NOT NULL,
 existed_at_claim boolean NOT NULL,
 claimed_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 finished_at timestamptz,
 result text NOT NULL DEFAULT 'claimed'
   CHECK (result IN ('claimed','deleted','already_missing','retry','interrupted')),
 PRIMARY KEY (run_id,object_path)
);
ALTER TABLE public.personal_cover_cleanup_log ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.personal_cover_cleanup_log FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.personal_cover_cleanup_log TO service_role;

-- The previous claim endpoint has no audit trail. Keep it fail-closed during the worker rollout.
REVOKE EXECUTE ON FUNCTION public.personal_cover_claim_cleanup_v1(text) FROM service_role;

CREATE FUNCTION public.personal_cover_prepare_cleanup_v2(p_secret text, p_simulate boolean, p_paths text[], p_run uuid)
RETURNS TABLE (object_path text) LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
 IF p_secret IS NULL OR NOT EXISTS (
   SELECT 1 FROM vault.decrypted_secrets WHERE name='personal_cover_cleanup_v1' AND decrypted_secret=p_secret
 ) THEN
   RAISE EXCEPTION 'COVER_CLEANUP_AUTH' USING ERRCODE='42501';
 END IF;
 IF p_simulate IS NULL OR (NOT p_simulate AND p_run IS NULL)
   OR (p_paths IS NOT NULL AND (cardinality(p_paths) NOT BETWEEN 1 AND 100
     OR EXISTS (SELECT 1 FROM unnest(p_paths) p WHERE p IS NULL OR p !~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.jpg$')))
 THEN RAISE EXCEPTION 'COVER_CLEANUP_INPUT' USING ERRCODE='22023'; END IF;

 IF NOT p_simulate THEN
   IF p_paths IS NULL AND NOT EXISTS (
     SELECT 1 FROM cron.job WHERE jobname='personal-cover-cleanup-v1' AND active
   ) THEN RAISE EXCEPTION 'COVER_CLEANUP_DISABLED' USING ERRCODE='42501'; END IF;
   -- Scoped executions are reserved for explicitly marked synthetic accounts.
   IF p_paths IS NOT NULL AND EXISTS (
     SELECT 1 FROM unnest(p_paths) p WHERE NOT EXISTS (
       SELECT 1 FROM public.personal_cover_assets a JOIN auth.users u ON u.id=a.user_id
       WHERE a.object_path=p AND u.raw_app_meta_data->>'cover_cleanup_qa'='true'
     )
   ) THEN RAISE EXCEPTION 'COVER_CLEANUP_SCOPE' USING ERRCODE='42501'; END IF;
 END IF;

 IF p_simulate THEN
   RETURN QUERY SELECT a.object_path FROM public.personal_cover_assets a
   WHERE (p_paths IS NULL OR a.object_path=ANY(p_paths))
     AND ((a.status='pending' AND a.changed_at<=now()-interval '24 hours')
       OR (a.status='retired' AND a.changed_at<=now()-interval '7 days')
       OR (a.status='deleting' AND a.cleanup_run IS NOT NULL AND a.changed_at<=now()-interval '10 minutes'))
     AND NOT EXISTS (SELECT 1 FROM public.personal_cover_records c WHERE c.object_path=a.object_path)
   ORDER BY a.changed_at,a.object_path LIMIT 100;
   RETURN;
 END IF;

 RETURN QUERY
 WITH eligible AS MATERIALIZED (
   SELECT a.object_path,a.status,a.cleanup_run FROM public.personal_cover_assets a
   WHERE (p_paths IS NULL OR a.object_path=ANY(p_paths))
     AND ((a.status='pending' AND a.changed_at<=now()-interval '24 hours')
       OR (a.status='retired' AND a.changed_at<=now()-interval '7 days')
       OR (a.status='deleting' AND a.cleanup_run IS NOT NULL AND a.changed_at<=now()-interval '10 minutes'))
     AND NOT EXISTS (SELECT 1 FROM public.personal_cover_records c WHERE c.object_path=a.object_path)
   ORDER BY a.changed_at,a.object_path LIMIT 100 FOR UPDATE SKIP LOCKED
 ), interrupted AS (
   UPDATE public.personal_cover_cleanup_log l SET result='interrupted',finished_at=clock_timestamp()
   FROM eligible e WHERE e.cleanup_run=l.run_id AND e.object_path=l.object_path AND l.result='claimed'
 ), claimed AS (
   UPDATE public.personal_cover_assets a SET status='deleting',changed_at=clock_timestamp(),cleanup_run=p_run
   FROM eligible e WHERE a.object_path=e.object_path RETURNING a.object_path,e.status
 )
 INSERT INTO public.personal_cover_cleanup_log AS l(run_id,object_path,status_at_claim,existed_at_claim)
 SELECT p_run,c.object_path,c.status,EXISTS (
   SELECT 1 FROM storage.objects s WHERE s.bucket_id='personal-covers' AND s.name=c.object_path
 ) FROM claimed c RETURNING l.object_path;
END $$;
REVOKE ALL ON FUNCTION public.personal_cover_prepare_cleanup_v2(text,boolean,text[],uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.personal_cover_prepare_cleanup_v2(text,boolean,text[],uuid) TO service_role;

CREATE FUNCTION public.personal_cover_finish_cleanup_v2(p_run uuid, p_storage_ok boolean)
RETURNS TABLE (result text, total bigint) LANGUAGE sql SECURITY DEFINER SET search_path = '' AS $$
 WITH current_batch AS MATERIALIZED (
   SELECT a.object_path FROM public.personal_cover_assets a
   WHERE a.cleanup_run=p_run AND a.status='deleting' FOR UPDATE
 ), finished AS (
   UPDATE public.personal_cover_cleanup_log l SET finished_at=clock_timestamp(),result=CASE
     WHEN p_storage_ok IS NOT TRUE OR EXISTS (
       SELECT 1 FROM storage.objects o WHERE o.bucket_id='personal-covers' AND o.name=a.object_path
     ) OR EXISTS (SELECT 1 FROM public.personal_cover_records c WHERE c.object_path=a.object_path)
     THEN 'retry' WHEN l.existed_at_claim THEN 'deleted' ELSE 'already_missing' END
   FROM current_batch a
   WHERE l.run_id=p_run AND l.result='claimed' AND a.object_path=l.object_path
   RETURNING l.object_path,l.result
 ), removed AS (
   DELETE FROM public.personal_cover_assets a USING finished f
   WHERE a.cleanup_run=p_run AND a.object_path=f.object_path AND f.result IN ('deleted','already_missing')
 )
 SELECT f.result,count(*) FROM finished f GROUP BY f.result;
$$;
REVOKE ALL ON FUNCTION public.personal_cover_finish_cleanup_v2(uuid,boolean) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.personal_cover_finish_cleanup_v2(uuid,boolean) TO service_role;

CREATE OR REPLACE FUNCTION public.personal_cover_schedule_cleanup_v1(p_endpoint text)
RETURNS bigint LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
BEGIN
 IF p_endpoint IS NULL OR p_endpoint !~ '^https://[a-z0-9]+\.supabase\.co/functions/v1/personal-cover$' THEN
   RAISE EXCEPTION 'Invalid cleanup endpoint' USING ERRCODE='22023';
 END IF;
 RETURN cron.schedule('personal-cover-cleanup-v1','17 3 * * *',format(
  'SELECT net.http_post(url := %L, headers := jsonb_build_object(''Content-Type'',''application/json'',''x-cover-cleanup'', (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = ''personal_cover_cleanup_v1'')), body := ''{"mode":"execute"}''::jsonb, timeout_milliseconds := 20000)',
  p_endpoint
 ));
END $$;
-- This migration defines the schedule, without registering or enabling any cron job.

CREATE OR REPLACE FUNCTION public.personal_cover_retire_deleted_model_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
 group_key text;
 previous_path text;
BEGIN
 DELETE FROM public.personal_cover_records WHERE user_id=OLD.user_id AND content_kind='model'
   AND content_key=OLD.id::text;
 IF OLD.origin='PROGRAM' AND OLD.source_key ~ '^(calisthenie|street)-[0-9]+-[0-9]+$' THEN
   group_key := split_part(OLD.source_key,'-',1);
   PERFORM pg_advisory_xact_lock(hashtextextended(OLD.user_id::text || '/program_group/' || group_key, 0));
   IF NOT EXISTS (SELECT 1 FROM public.personal_workout_models
     WHERE user_id=OLD.user_id AND origin='PROGRAM' AND source_key ~ ('^'||group_key||'-[0-9]+-[0-9]+$')
   ) THEN
     SELECT object_path INTO previous_path FROM public.personal_cover_records
       WHERE user_id=OLD.user_id AND content_kind='program_group' AND content_key=group_key FOR UPDATE;
     UPDATE public.personal_cover_records
       SET mode='default',preset=NULL,object_path=NULL,revision=gen_random_uuid(),updated_at=clock_timestamp()
       WHERE user_id=OLD.user_id AND content_kind='program_group' AND content_key=group_key AND mode<>'default';
     IF previous_path IS NOT NULL THEN
       UPDATE public.personal_cover_assets SET status='retired',changed_at=clock_timestamp() WHERE object_path=previous_path;
     END IF;
   END IF;
 END IF;
 RETURN OLD;
END $$;
