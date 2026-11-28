-- #48 P4 / #52: explicit routine-only side modes. No shared exercise or workout changes.
create function public.routine_configuration_valid_v4(p_mechanic text,p_parameters jsonb,p_exercises jsonb,p_minutes integer)
returns boolean language plpgsql immutable security invoker set search_path=pg_catalog,public as $routine$
declare e jsonb; clean jsonb:='[]'; extras jsonb; mode text; unit text; scope text; sets integer; known_seconds bigint:=0; paired boolean; side_rest integer;
begin
 if jsonb_typeof(p_exercises) is distinct from 'array' then return false; end if;
 if p_mechanic not in ('SETS_REPS','CIRCUIT') then return public.routine_configuration_valid_v3(p_mechanic,p_parameters,p_exercises,p_minutes); end if;
 for e in select value from jsonb_array_elements(p_exercises) loop
   if jsonb_typeof(e) is distinct from 'object' then return false; end if;
   clean:=clean||jsonb_build_array(e-array['execution_side_mode','execution_side','reps_semantics','duration_semantics','rest_between_sides_seconds']);
 end loop;
 if not coalesce(public.routine_configuration_valid_v3(p_mechanic,p_parameters,clean,p_minutes),false) then return false; end if;
 for e in select value from jsonb_array_elements(p_exercises) loop
   extras:=e-array['name','exercise_id','sets','reps','duration_seconds'];
   mode:=e->>'execution_side_mode'; unit:=case when e?'duration_seconds' then 'duration' else 'reps' end; scope:=e->>(unit||'_semantics');
   sets:=(e->>'sets')::int; paired:=false; side_rest:=0;
   if extras<>'{}'::jsonb then
     if jsonb_typeof(e->'execution_side_mode') is distinct from 'string' or jsonb_typeof(e->(unit||'_semantics')) is distinct from 'string' then return false; end if;
     if mode='successive' then
       if scope is distinct from 'per_side' or (extras-array['execution_side_mode',unit||'_semantics','rest_between_sides_seconds'])<>'{}'::jsonb or jsonb_typeof(e->'rest_between_sides_seconds') is distinct from 'number' or (e->>'rest_between_sides_seconds') !~ '^(0|[1-9][0-9]{0,3})$' then return false;end if;
       paired:=true;side_rest:=(e->>'rest_between_sides_seconds')::int;
     elsif mode='single_side' then
       if scope is distinct from 'total' or coalesce(e->>'execution_side','') not in ('left','right') or (extras-array['execution_side_mode',unit||'_semantics','execution_side'])<>'{}'::jsonb then return false;end if;
     elsif mode='alternating' then
       if not (scope='total' or (scope='per_side' and unit='reps')) or (extras-array['execution_side_mode',unit||'_semantics'])<>'{}'::jsonb then return false;end if;
     else return false;end if;
   end if;
   known_seconds:=known_seconds+sets::bigint*(coalesce((e->>'duration_seconds')::int,0)*(case when paired then 2 else 1 end)+side_rest);
 end loop;
 if p_mechanic='CIRCUIT' then known_seconds:=known_seconds*(p_parameters->>'rounds')::int+((p_parameters->>'rounds')::bigint-1)*(p_parameters->>'rest_seconds')::int;end if;
 return known_seconds<=least(30,p_minutes+2)*60;
end $routine$;
revoke all on function public.routine_configuration_valid_v4(text,jsonb,jsonb,integer) from public,anon;
grant execute on function public.routine_configuration_valid_v4(text,jsonb,jsonb,integer) to authenticated,service_role;
alter table public.user_routines add constraint user_routines_configuration_v4_check check(public.routine_configuration_valid_v4(mechanic,parameters,exercises,planned_minutes));
alter table public.user_routines drop constraint user_routines_configuration_v3_check;
