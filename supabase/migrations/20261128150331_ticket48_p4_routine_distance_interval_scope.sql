-- #48 P4.4/P4.5 / #52: routine-only distance and explicit interval/series side scope.
create function public.routine_configuration_valid_v5(p_mechanic text,p_parameters jsonb,p_exercises jsonb,p_minutes integer)
returns boolean language plpgsql immutable security invoker set search_path=pg_catalog,public as $routine$
declare e jsonb; clean jsonb:='[]'; x jsonb; mode text; unit text; scope text; fixed_interval boolean:=p_mechanic in ('HIIT','TABATA');
begin
 if jsonb_typeof(p_exercises) is distinct from 'array' then return false;end if;
 for e in select value from jsonb_array_elements(p_exercises) loop
   if jsonb_typeof(e) is distinct from 'object' then return false;end if;
   mode:=e->>'execution_side_mode'; x:=e;
   if fixed_interval then
     if e?'execution_side_mode' then
       if jsonb_typeof(e->'execution_side_mode') is distinct from 'string' or e->'duration_semantics' is distinct from '"total"'::jsonb then return false;end if;
       if mode='single_side' then
         if coalesce(e->>'execution_side','') not in ('left','right') then return false;end if;
       elsif mode in ('alternating','alternate_sets') then
         if e?'execution_side' then return false;end if;
       else return false;end if;
       x:=e-array['execution_side_mode','execution_side','duration_semantics'];
     end if;
   elsif p_mechanic in ('SETS_REPS','CIRCUIT') then
     unit:=case when e?'distance_meters' then 'distance' when e?'duration_seconds' then 'duration' else 'reps' end;
     if mode='alternate_sets' then
       if e->(unit||'_semantics') is distinct from '"total"'::jsonb or e?'execution_side' or e?'rest_between_sides_seconds' then return false;end if;
       x:=x-array['execution_side_mode',unit||'_semantics'];
     end if;
     if unit='distance' then
       if e?'reps' or e?'duration_seconds' or e?'reps_semantics' or e?'duration_semantics'
         or jsonb_typeof(e->'distance_meters') is distinct from 'number' or (e->>'distance_meters') !~ '^[1-9][0-9]{0,3}$'
         or (mode='alternating' and e->>'distance_semantics' is distinct from 'total') then return false;end if;
       -- Validation projection only: distance has no known clock time, like reps.
       -- Keep actual stored JSON intact and preserve all side-rest budget checks.
       x:=(x-array['distance_meters','distance_semantics'])||jsonb_build_object('reps',1);
       if mode is distinct from 'alternate_sets' and e?'distance_semantics' then x:=x||jsonb_build_object('reps_semantics',e->'distance_semantics');end if;
     end if;
   end if;
   clean:=clean||jsonb_build_array(x);
 end loop;
 return coalesce(public.routine_configuration_valid_v4(p_mechanic,p_parameters,clean,p_minutes),false);
end $routine$;
revoke all on function public.routine_configuration_valid_v5(text,jsonb,jsonb,integer) from public,anon;
grant execute on function public.routine_configuration_valid_v5(text,jsonb,jsonb,integer) to authenticated,service_role;
alter table public.user_routines add constraint user_routines_configuration_v5_check check(public.routine_configuration_valid_v5(mechanic,parameters,exercises,planned_minutes));
alter table public.user_routines drop constraint user_routines_configuration_v4_check;
