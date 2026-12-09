-- C2 enumerates a bounded pool of fourteen exercises. On this path the cost
-- estimate triggers LLVM compilation on each invocation, well above SQL time.
-- Limit the override to the two C2 enumerators. The calling transaction keeps its JIT setting.
do $v22_c2_planning$
declare
  consumer record;
  current_hash text;
begin
  for consumer in select * from (values
    ('public.simulate_session_engine_c2_raw(uuid,text,integer,text,text,text,text[],jsonb,integer,text,integer)','fa3a9c36708471bc71f2203a168ac45f'),
    ('public.simulate_session_engine_c2_raw_mechanic_policy_shadow_v1(uuid,text,integer,text,text,text,text[],jsonb,integer,text,integer)','4312d1ebc625898bbc2e3cdf6d14aad7')
  ) as patches(signature,expected_hash) loop
    current_hash:=md5(pg_get_functiondef(consumer.signature::regprocedure));
    if current_hash<>consumer.expected_hash
       or not exists(select 1 from ugerod_private.catalogue_v22_function_backups b
                     where b.signature=consumer.signature and b.installed_hash=current_hash) then
      raise exception 'La référence du solveur C2 % a changé',consumer.signature;
    end if;
    execute 'alter function ' || consumer.signature || ' set jit to off';
    update ugerod_private.catalogue_v22_function_backups b
    set installed_hash=md5(pg_get_functiondef(consumer.signature::regprocedure))
    where b.signature=consumer.signature;
  end loop;
end $v22_c2_planning$;
