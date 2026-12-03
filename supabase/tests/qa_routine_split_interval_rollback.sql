-- Transactional, synthetic fixtures only. No user rows modified.
begin;
do $$
declare e jsonb:='[{"name":"QA","exercise_id":null,"execution_side_mode":"split_interval","duration_semantics":"total"}]';
begin
 if not public.routine_configuration_valid_v7('HIIT','{"rounds":2,"work_seconds":61,"rest_seconds":15}',e,10) then raise exception 'split interval rejected'; end if;
 if public.routine_configuration_valid_v7('HIIT','{"rounds":2,"work_seconds":1,"rest_seconds":15}',e,10) then raise exception 'one second split accepted'; end if;
 if public.routine_configuration_valid_v7('TABATA','{"rounds":2,"work_seconds":20,"rest_seconds":10}',e,10) then raise exception 'Tabata split accepted'; end if;
 if public.routine_configuration_valid_v7('HIIT','{"rounds":2,"work_seconds":61,"rest_seconds":15}',jsonb_build_array(e->0||'{"execution_side":"left"}'::jsonb),10) then raise exception 'extra side accepted'; end if;
 if not public.routine_configuration_valid_v7('HIIT','{"rounds":2,"work_seconds":20,"rest_seconds":10}','[{"name":"QA","exercise_id":null,"execution_side_mode":"single_side","execution_side":"right","duration_semantics":"total"}]',10) then raise exception 'legacy side rejected'; end if;
end $$;
rollback;
