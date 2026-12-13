-- Lot 1 DEV release: change only the private server gate, preserve its ACL and metadata.
set local lock_timeout = '2s';
do $release$
declare
  target regprocedure := 'ugerod_private.composer_free_release_enabled_v1()'::regprocedure;
  before_def text;
  after_def text;
  before_meta jsonb;
begin
  if ugerod_private.composer_free_release_enabled_v1() is distinct from false
     or has_function_privilege('authenticated',target,'execute')
     or has_function_privilege('anon',target,'execute')
     or has_function_privilege('service_role',target,'execute') then
    raise exception 'Unexpected Lot 1 gate state or ACL';
  end if;
  select to_jsonb(p)-'prosrc' into strict before_meta from pg_proc p where p.oid=target;
  before_def := pg_get_functiondef(target);
  after_def := replace(before_def,'AS $function$ select false $function$','AS $function$ select true $function$');
  if after_def=before_def then raise exception 'Unexpected gate definition'; end if;
  execute after_def;
  if ugerod_private.composer_free_release_enabled_v1() is distinct from true
    or pg_get_functiondef(target) is distinct from after_def
    or (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=target) is distinct from before_meta then
    raise exception 'Lot 1 release verification failed';
  end if;
end $release$;
