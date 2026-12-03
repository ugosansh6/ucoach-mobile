-- Ticket #52: allow a single HIIT interval to contain two consecutive side phases.
-- The old validator remains the authoritative check for every other field and format.
create function public.routine_configuration_valid_v7(p_mechanic text,p_parameters jsonb,p_exercises jsonb,p_minutes integer)
returns boolean language plpgsql immutable security invoker set search_path=pg_catalog,public as $routine$
declare e jsonb; clean jsonb:='[]'::jsonb; x jsonb;
begin
 if jsonb_typeof(p_exercises) is distinct from 'array' then return false; end if;
 for e in select value from jsonb_array_elements(p_exercises) loop
   if jsonb_typeof(e) is distinct from 'object' then return false; end if;
   x:=e;
   if e->>'execution_side_mode'='split_interval' then
     if p_mechanic is distinct from 'HIIT'
       or e->'duration_semantics' is distinct from '"total"'::jsonb
       or (e-array['name','exercise_id','execution_side_mode','duration_semantics'])<>'{}'::jsonb
       or jsonb_typeof(p_parameters->'work_seconds') is distinct from 'number'
       or coalesce(p_parameters->>'work_seconds','') !~ '^[1-9][0-9]{0,3}$'
       then return false; end if;
     if (p_parameters->>'work_seconds')::integer<2 then return false; end if;
     -- Validation projection only. The persisted prescription remains split_interval.
     x:=e||'{"execution_side_mode":"single_side","execution_side":"left"}'::jsonb;
   end if;
   clean:=clean||jsonb_build_array(x);
 end loop;
 return coalesce(public.routine_configuration_valid_v6(p_mechanic,p_parameters,clean,p_minutes),false);
end $routine$;
revoke all on function public.routine_configuration_valid_v7(text,jsonb,jsonb,integer) from public,anon;
grant execute on function public.routine_configuration_valid_v7(text,jsonb,jsonb,integer) to authenticated,service_role;
alter table public.user_routines add constraint user_routines_configuration_v7_check check(public.routine_configuration_valid_v7(mechanic,parameters,exercises,planned_minutes)) not valid;
alter table public.user_routines validate constraint user_routines_configuration_v7_check;
alter table public.user_routines drop constraint user_routines_configuration_v6_check;
