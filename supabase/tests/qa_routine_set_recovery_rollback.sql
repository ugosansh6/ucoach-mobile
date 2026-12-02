-- #52. All writes are synthetic and rolled back.
begin;
do $qa$
declare
  athlete uuid := gen_random_uuid();
  routine_id uuid;
  movements jsonb := '[
    {"name":"Planche latérale","exercise_id":"EX098","sets":3,"duration_seconds":30,
     "execution_side_mode":"successive","duration_semantics":"per_side","rest_between_sides_seconds":0},
    {"name":"Relevés alternés","exercise_id":"EX588","sets":2,"reps":12,
     "execution_side_mode":"alternating","reps_semantics":"total"}
  ]';
  rests jsonb;
  invalid jsonb;
begin
  insert into auth.users(id, instance_id, aud, role, email, created_at, updated_at)
  values(athlete, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
    'qa-routine-recovery-' || athlete || '@example.invalid', now(), now());
  perform set_config('role','authenticated',true);
  perform set_config('request.jwt.claim.sub',athlete::text,true);
  rests := jsonb_build_object('exercises',movements,'seconds','[17,20]'::jsonb);
  insert into public.user_routines(name,category,mechanic,parameters,planned_minutes,exercises,set_recovery)
    values('QA repos','CORE','SETS_REPS','{}',10,movements,rests) returning id into routine_id;
  if (select set_recovery from public.user_routines where id=routine_id) is distinct from rests then
    raise exception 'Lost authored recovery';
  end if;
  insert into public.user_routines(name,category,mechanic,parameters,planned_minutes,exercises)
    values('QA historique','CORE','SETS_REPS','{}',10,movements);
  for invalid in select value from jsonb_array_elements(jsonb_build_array(
    jsonb_set(rests,'{seconds}','[17]'),
    jsonb_set(rests,'{seconds}','[17,-1]'),
    jsonb_set(rests,'{seconds}','["17",20]'),
    jsonb_set(rests,'{seconds}','[600,20]'),
    jsonb_set(rests,'{exercises}',jsonb_build_array(movements->1,movements->0))
  )) loop
    begin
      insert into public.user_routines(name,category,mechanic,parameters,planned_minutes,exercises,set_recovery)
        values('QA invalide','CORE','SETS_REPS','{}',10,movements,invalid);
      raise exception 'Accepted inconsistent recovery';
    exception when check_violation then null;
    end;
  end loop;
  begin
    update public.user_routines set exercises=jsonb_build_array(movements->1,movements->0) where id=routine_id;
    raise exception 'Accepted stale recovery after legacy reorder';
  exception when check_violation then null;
  end;
  perform set_config('role','postgres',true);
end;
$qa$;
select 'PASS persisted exact recovery, old draft, bounds, budget, snapshot alignment and stale reorder' as result;
rollback;
