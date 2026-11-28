-- #48 approved specialized count units in manual routines; no historical rewrites.
create function public.routine_configuration_valid_v6(p_mechanic text,p_parameters jsonb,p_exercises jsonb,p_minutes integer)
returns boolean language plpgsql immutable security invoker set search_path=pg_catalog,public as $routine$
declare e jsonb; clean jsonb:='[]'; x jsonb;
begin
 if jsonb_typeof(p_exercises) is distinct from 'array' then return false;end if;
 for e in select value from jsonb_array_elements(p_exercises) loop
   if jsonb_typeof(e) is distinct from 'object' then return false;end if;
   x:=e;
   if e?'execution_target_count' or e?'count_unit' then
     if p_mechanic not in ('SETS_REPS','CIRCUIT') or (e-array['name','exercise_id','sets','execution_target_count','count_unit'])<>'{}'::jsonb
       or jsonb_typeof(e->'execution_target_count') is distinct from 'number'
       or coalesce(e->>'execution_target_count','') !~ '^[1-9][0-9]{0,3}$'
       or not coalesce(case e->>'exercise_id'
         when 'EX583' then e->>'count_unit' in ('barreaux','traversées')
         when 'EXW011' then e->>'count_unit'='cycles'
         when 'EX432' then e->>'count_unit'='pas'
         when 'EXW026' then e->>'count_unit'='pas'
         else false end,false) then return false;end if;
     -- Projection for legacy validation only, not a stored dose or performance.
     x:=(e-array['execution_target_count','count_unit'])||'{"reps":1}'::jsonb;
   end if;
   clean:=clean||jsonb_build_array(x);
 end loop;
 return coalesce(public.routine_configuration_valid_v5(p_mechanic,p_parameters,clean,p_minutes),false);
end $routine$;
revoke all on function public.routine_configuration_valid_v6(text,jsonb,jsonb,integer) from public,anon;
grant execute on function public.routine_configuration_valid_v6(text,jsonb,jsonb,integer) to authenticated,service_role;
alter table public.user_routines add constraint user_routines_configuration_v6_check check(public.routine_configuration_valid_v6(mechanic,parameters,exercises,planned_minutes));
alter table public.user_routines drop constraint user_routines_configuration_v5_check;
