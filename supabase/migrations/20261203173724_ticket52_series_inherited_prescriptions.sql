-- #52: independent default inheritance for SETS_REPS; other mechanics retain v8.
create function public.routine_configuration_valid_v9(p_mechanic text,p_parameters jsonb,p_exercises jsonb,p_minutes integer,p_recovery jsonb)
returns boolean language plpgsql immutable security invoker set search_path=pg_catalog,public as $routine$
declare e jsonb; k text; f text; key text; actual jsonb; flag jsonb; seen text[]; idx integer:=0; clean jsonb:='[]'::jsonb;
begin
 if p_mechanic is distinct from 'SETS_REPS' then
   return coalesce(public.routine_configuration_valid_v8(p_mechanic,p_parameters,p_exercises,p_minutes),false);
 end if;
 if jsonb_typeof(p_parameters) is distinct from 'object' or jsonb_typeof(p_exercises) is distinct from 'array' then return false; end if;
 foreach k in array array['default_sets','default_reps','default_duration_seconds','default_set_rest_seconds'] loop
  if p_parameters ? k then
   if jsonb_typeof(p_parameters->k) is distinct from 'number' or coalesce(p_parameters->>k,'') !~ (case when k='default_set_rest_seconds' then '^(0|[1-9][0-9]{0,3})$' else '^[1-9][0-9]{0,3}$' end) then return false; end if;
  end if;
 end loop;
 for e in select value from jsonb_array_elements(p_exercises) loop
  if jsonb_typeof(e) is distinct from 'object' then return false; end if;
  if e ? 'set_inherited' then
   if jsonb_typeof(e->'set_inherited') is distinct from 'array' then return false; end if;
   if jsonb_array_length(e->'set_inherited') not between 1 and 3 then return false; end if;
   seen:=array[]::text[];
   for flag in select value from jsonb_array_elements(e->'set_inherited') loop
    if jsonb_typeof(flag) is distinct from 'string' then return false; end if;
    f:=flag#>>'{}';
    if f=any(seen) then return false; end if;
    seen:=array_append(seen,f);
    key:=case f when 'sets' then 'default_sets' when 'reps' then 'default_reps' when 'duration_seconds' then 'default_duration_seconds' when 'set_recovery_seconds' then 'default_set_rest_seconds' else null end;
    if key is null or not(p_parameters ? key) then return false; end if;
    if f='set_recovery_seconds' then
     actual:=coalesce(p_recovery->'seconds'->idx,'0'::jsonb);
     if e->'sets'='1'::jsonb then
      if actual is distinct from '0'::jsonb then return false; end if;
      actual:=p_parameters->key;
     end if;
    else actual:=e->f;
    end if;
    if actual is distinct from p_parameters->key then return false; end if;
   end loop;
  end if;
  clean:=clean||jsonb_build_array(e-'set_inherited');
  idx:=idx+1;
 end loop;
 return coalesce(public.routine_configuration_valid_v8(p_mechanic,p_parameters-array['default_sets','default_reps','default_duration_seconds','default_set_rest_seconds'],clean,p_minutes),false)
 and coalesce(public.routine_set_recovery_valid(p_mechanic,p_minutes,p_exercises,p_recovery),false);
end $routine$;
revoke all on function public.routine_configuration_valid_v9(text,jsonb,jsonb,integer,jsonb) from public,anon;
grant execute on function public.routine_configuration_valid_v9(text,jsonb,jsonb,integer,jsonb) to authenticated,service_role;
alter table public.user_routines add constraint user_routines_configuration_v9_check check(public.routine_configuration_valid_v9(mechanic,parameters,exercises,planned_minutes,set_recovery)) not valid;
alter table public.user_routines validate constraint user_routines_configuration_v9_check;
alter table public.user_routines drop constraint user_routines_configuration_v8_check;
