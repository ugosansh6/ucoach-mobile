-- #52: validate all integer duration/block combinations and full capacity.
begin;
do $$
declare p jsonb; e jsonb; n integer; m integer;
begin
 for m in 1..30 loop
  for n in 1..8 loop
   p:=jsonb_build_object('blocks',n,'work_seconds',20,'rest_seconds',10);
   select jsonb_agg(jsonb_build_object('name','QA '||i,'exercise_id',null,'tabata_block',i)) into e from generate_series(1,n) i;
   if public.routine_configuration_valid_v7('TABATA',p,e,m) is distinct from (n*4<=m) then raise exception 'Unexpected Tabata validation % min / % blocks',m,n; end if;
  end loop;
 end loop;
 p:='{"blocks":7,"work_seconds":20,"rest_seconds":10}';
 select jsonb_agg(jsonb_build_object('name','QA '||i,'exercise_id',null,'tabata_block',(i-1)/8+1) order by i) into e from generate_series(1,56) i;
 if not public.routine_configuration_valid_v7('TABATA',p,e,30) then raise exception '56 positions rejected'; end if;
 if public.routine_configuration_valid_v7('TABATA',p,e||jsonb_build_array(jsonb_build_object('name','Overflow','exercise_id',null,'tabata_block',7)),30) then raise exception '57 positions accepted'; end if;
 if public.routine_configuration_valid_v7('TABATA',p,e-55-54-53-52-51-50-49-48,30) then raise exception 'empty block accepted'; end if;
 if public.routine_configuration_valid_v7('TABATA',p,jsonb_set(e,'{55,tabata_block}','8'),30) then raise exception 'invalid block accepted'; end if;
 if not public.routine_configuration_valid_v7('TABATA',p,jsonb_set(e,'{55}',e->55||'{"execution_side_mode":"single_side","execution_side":"right","duration_semantics":"total"}'::jsonb),30) then raise exception 'side rejected'; end if;
 if exists(select 1 from public.user_routines where not public.routine_configuration_valid_v7(mechanic,parameters,exercises,planned_minutes)) then raise exception 'existing routines invalid';end if;
end $$;
select 'PASS' as result;
rollback;
