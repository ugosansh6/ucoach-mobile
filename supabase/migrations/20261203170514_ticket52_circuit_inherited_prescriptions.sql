-- Ticket #52: retain editable Circuit defaults without altering the execution contract.
create function public.routine_configuration_valid_v8(p_mechanic text,p_parameters jsonb,p_exercises jsonb,p_minutes integer)
returns boolean language plpgsql immutable security invoker set search_path=pg_catalog,public as $routine$
declare e jsonb; k text; field text; pref text; clean jsonb:='[]'::jsonb;
begin
 if jsonb_typeof(p_parameters) is distinct from 'object' or jsonb_typeof(p_exercises) is distinct from 'array' then return false; end if;
 foreach k in array array['default_duration_seconds','default_reps'] loop
  if p_parameters ? k then
   if p_mechanic is distinct from 'CIRCUIT' or jsonb_typeof(p_parameters->k) is distinct from 'number' or coalesce(p_parameters->>k,'') !~ '^[1-9][0-9]{0,3}$' then return false; end if;
  end if;
 end loop;
 for e in select value from jsonb_array_elements(p_exercises) loop
  if jsonb_typeof(e) is distinct from 'object' then return false; end if;
  if e ? 'dose_inherited' then
   if p_mechanic is distinct from 'CIRCUIT' or e->'dose_inherited' is distinct from 'true'::jsonb then return false; end if;
   if e ? 'duration_seconds' then field:='duration_seconds';pref:='default_duration_seconds';
   elsif e ? 'reps' then field:='reps';pref:='default_reps';
   else return false; end if;
   if not (p_parameters ? pref) or e->field is distinct from p_parameters->pref then return false; end if;
  end if;
  clean:=clean||jsonb_build_array(e-'dose_inherited');
 end loop;
 return coalesce(public.routine_configuration_valid_v7(p_mechanic,p_parameters-array['default_duration_seconds','default_reps'],clean,p_minutes),false);
end $routine$;
revoke all on function public.routine_configuration_valid_v8(text,jsonb,jsonb,integer) from public,anon;
grant execute on function public.routine_configuration_valid_v8(text,jsonb,jsonb,integer) to authenticated,service_role;
alter table public.user_routines add constraint user_routines_configuration_v8_check check(public.routine_configuration_valid_v8(mechanic,parameters,exercises,planned_minutes)) not valid;
alter table public.user_routines validate constraint user_routines_configuration_v8_check;
alter table public.user_routines drop constraint user_routines_configuration_v7_check;
