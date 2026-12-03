-- Synthetic validation; no user records changed.
begin;
do $$
declare p jsonb:='{"rounds":3,"rest_seconds":30,"default_duration_seconds":40,"default_reps":12}'; e jsonb:='[{"name":"QA","exercise_id":null,"sets":1,"duration_seconds":40,"dose_inherited":true},{"name":"QA2","exercise_id":null,"sets":1,"reps":12,"dose_inherited":true},{"name":"QA3","exercise_id":null,"sets":1,"duration_seconds":50}]';
begin
 if not public.routine_configuration_valid_v8('CIRCUIT',p,e,20) then raise exception 'valid defaults refused'; end if;
 if public.routine_configuration_valid_v8('CIRCUIT',p,jsonb_set(e,'{0,duration_seconds}','39'),20) then raise exception 'mismatched inherited dose accepted'; end if;
 if public.routine_configuration_valid_v8('CIRCUIT',p-'default_reps',e,20) then raise exception 'missing default accepted'; end if;
 if public.routine_configuration_valid_v8('CIRCUIT',jsonb_set(p,'{default_duration_seconds}','0'),e,20) then raise exception 'zero default accepted'; end if;
 if public.routine_configuration_valid_v8('CIRCUIT',p,jsonb_set(e,'{0,dose_inherited}','false'),20) then raise exception 'invalid flag accepted'; end if;
 if public.routine_configuration_valid_v8('HIIT','{"rounds":2,"work_seconds":20,"rest_seconds":10,"default_reps":12}','[{"name":"QA","exercise_id":null}]',10) then raise exception 'metadata leaked to HIIT'; end if;
 if not public.routine_configuration_valid_v8('CIRCUIT','{"rounds":2,"rest_seconds":0}','[{"name":"QA","exercise_id":null,"sets":1,"reps":10}]',10) then raise exception 'legacy refused'; end if;
 if exists(select 1 from public.user_routines where not public.routine_configuration_valid_v8(mechanic,parameters,exercises,planned_minutes)) then raise exception 'existing invalid'; end if;
end $$;
rollback;
