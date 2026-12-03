-- Synthetic cases; no user records changed.
begin;
do $$
declare p jsonb:='{"default_sets":3,"default_reps":12,"default_duration_seconds":30,"default_set_rest_seconds":45}'; e jsonb:='[{"name":"QA","exercise_id":null,"sets":3,"reps":12,"set_inherited":["sets","reps","set_recovery_seconds"]},{"name":"QA2","exercise_id":null,"sets":3,"duration_seconds":20,"set_inherited":["sets","set_recovery_seconds"]}]'; rec jsonb; x jsonb;
begin
 rec:=jsonb_build_object('exercises',e,'seconds','[45,45]'::jsonb);
 if not public.routine_configuration_valid_v9('SETS_REPS',p,e,20,rec) then raise exception 'valid series rejected';end if;
 if public.routine_configuration_valid_v9('SETS_REPS',p,e,20,null) then raise exception 'missing inherited rest accepted';end if;
 if public.routine_configuration_valid_v9('SETS_REPS',p,e,20,jsonb_set(rec,'{seconds,0}','44')) then raise exception 'wrong rest accepted';end if;
 x:=jsonb_set(e,'{0,reps}','13');
 if public.routine_configuration_valid_v9('SETS_REPS',p,x,20,jsonb_build_object('exercises',x,'seconds','[45,45]'::jsonb)) then raise exception 'wrong inherited reps accepted';end if;
 x:='[{"name":"Single","exercise_id":null,"sets":1,"reps":12,"set_inherited":["reps","set_recovery_seconds"]}]';
 if not public.routine_configuration_valid_v9('SETS_REPS',p,x,20,null) then raise exception 'single set rejected';end if;
 x:=jsonb_set(x,'{0,set_inherited}','["reps","reps"]');
 if public.routine_configuration_valid_v9('SETS_REPS',p,x,20,null) then raise exception 'duplicate flags accepted';end if;
 if not public.routine_configuration_valid_v9('SETS_REPS','{}','[{"name":"Legacy","exercise_id":null,"sets":2,"reps":8}]',10,null) then raise exception 'legacy rejected';end if;
 if not public.routine_configuration_valid_v9('CIRCUIT','{"rounds":3,"rest_seconds":30,"default_reps":12}','[{"name":"QA","exercise_id":null,"sets":1,"reps":12,"dose_inherited":true}]',20,null) then raise exception 'circuit rejected';end if;
 if exists(select 1 from public.user_routines where not public.routine_configuration_valid_v9(mechanic,parameters,exercises,planned_minutes,set_recovery)) then raise exception 'existing invalid';end if;
end $$;
rollback;
