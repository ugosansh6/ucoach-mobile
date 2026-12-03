CREATE EXTENSION IF NOT EXISTS pg_cron;
CREATE EXTENSION IF NOT EXISTS pg_net;

DO $$
BEGIN
 IF NOT EXISTS (SELECT 1 FROM vault.secrets WHERE name='personal_cover_cleanup_v1') THEN
   PERFORM vault.create_secret(gen_random_uuid()::text || gen_random_uuid()::text,'personal_cover_cleanup_v1');
 END IF;
END $$;

CREATE FUNCTION public.personal_cover_claim_cleanup_v1(p_secret text)
RETURNS TABLE (object_path text) LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
BEGIN
 IF p_secret IS NULL OR NOT EXISTS (
   SELECT 1 FROM vault.decrypted_secrets WHERE name='personal_cover_cleanup_v1' AND decrypted_secret=p_secret
 ) THEN
   RAISE EXCEPTION 'COVER_CLEANUP_AUTH' USING ERRCODE='42501';
 END IF;
 RETURN QUERY
 WITH eligible AS (
   SELECT a.object_path FROM public.personal_cover_assets a
   WHERE ((a.status='pending' AND a.changed_at < now()-interval '24 hours')
      OR (a.status='retired' AND a.changed_at < now()-interval '1 hour')
      OR (a.status='deleting' AND a.changed_at < now()-interval '10 minutes'))
     AND NOT EXISTS (SELECT 1 FROM public.personal_cover_records c WHERE c.object_path=a.object_path)
   ORDER BY a.changed_at LIMIT 100 FOR UPDATE SKIP LOCKED
 )
 UPDATE public.personal_cover_assets a SET status='deleting',changed_at=clock_timestamp()
 FROM eligible e WHERE a.object_path=e.object_path RETURNING a.object_path;
END $$;
REVOKE ALL ON FUNCTION public.personal_cover_claim_cleanup_v1(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.personal_cover_claim_cleanup_v1(text) TO service_role;
-- A narrow privileged wrapper reads only the single worker secret and claims the batch.
-- Execution remains restricted to service_role.
ALTER FUNCTION public.personal_cover_claim_cleanup_v1(text) SECURITY DEFINER;

CREATE FUNCTION public.personal_cover_schedule_cleanup_v1(p_endpoint text)
RETURNS bigint LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
BEGIN
 IF p_endpoint !~ '^https://[a-z0-9]+\.supabase\.co/functions/v1/personal-cover$' THEN
   RAISE EXCEPTION 'Invalid cleanup endpoint' USING ERRCODE='22023';
 END IF;
 RETURN cron.schedule('personal-cover-cleanup-v1','17 * * * *',format(
  'SELECT net.http_post(url := %L, headers := jsonb_build_object(''Content-Type'',''application/json'',''x-cover-cleanup'', (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = ''personal_cover_cleanup_v1'')), body := ''{}''::jsonb, timeout_milliseconds := 20000)',
  p_endpoint
 ));
END $$;
REVOKE ALL ON FUNCTION public.personal_cover_schedule_cleanup_v1(text) FROM PUBLIC, anon, authenticated, service_role;
