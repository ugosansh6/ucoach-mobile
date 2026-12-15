-- P0 mitigation: scoped PostgREST RPC runtime budget, not an engine change.
-- Rollback: ALTER FUNCTION public.d_generate_daily_multi_region_v1(uuid,text,integer,text,text[],text,text[],jsonb,text[],integer,text,integer,text,date,boolean,uuid[],text,text,text,uuid,boolean) RESET statement_timeout; NOTIFY pgrst, 'reload schema'; NOTIFY pgrst, 'reload config';
DO $guard$
BEGIN
 IF NOT EXISTS (SELECT 1 FROM pg_proc WHERE oid='public.d_generate_daily_multi_region_v1(uuid,text,integer,text,text[],text,text[],jsonb,text[],integer,text,integer,text,date,boolean,uuid[],text,text,text,uuid,boolean)'::regprocedure AND prosecdef AND proconfig=ARRAY['search_path=public, pg_temp'] AND has_function_privilege('authenticated',oid,'EXECUTE') AND NOT has_function_privilege('anon',oid,'EXECUTE')) THEN
  RAISE EXCEPTION 'Unexpected generation RPC definition or grants; abort';
 END IF;
END
$guard$;
ALTER FUNCTION public.d_generate_daily_multi_region_v1(uuid,text,integer,text,text[],text,text[],jsonb,text[],integer,text,integer,text,date,boolean,uuid[],text,text,text,uuid,boolean) SET statement_timeout TO '50s';
NOTIFY pgrst, 'reload schema';
NOTIFY pgrst, 'reload config';
