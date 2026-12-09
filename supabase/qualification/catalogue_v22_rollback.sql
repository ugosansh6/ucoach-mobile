-- Run as one transaction, after reviewing the deployment state. Keep catalogue
-- rows, user history and references in place. The compatibility readers return
-- the legacy associations once the policy is disabled.
do $v22_restore$
declare
  backup record;
  current_hash text;
begin
  for backup in select * from ugerod_private.catalogue_v22_function_backups order by signature loop
    current_hash := md5(pg_get_functiondef(backup.signature::regprocedure));
    if current_hash is distinct from backup.installed_hash
       and current_hash is distinct from md5(backup.original_sql) then
      raise exception 'La définition de % a changé. Arrêt sans restauration.',backup.signature;
    end if;
  end loop;

  update public.session_engine_policy set config=config-'catalogue_muscles_v22'
    where policy_key='c4-final-default' and config ? 'catalogue_muscles_v22';

  for backup in select * from ugerod_private.catalogue_v22_function_backups order by signature loop
    if md5(pg_get_functiondef(backup.signature::regprocedure)) <> md5(backup.original_sql) then
      execute backup.original_sql;
    end if;
  end loop;
end $v22_restore$;
