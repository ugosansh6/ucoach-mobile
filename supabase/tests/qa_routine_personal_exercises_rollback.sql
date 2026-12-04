-- #52: test the private API and persisted snapshots with two synthetic accounts.
begin;
do $qa$
declare
  owner_id uuid := gen_random_uuid();
  other_id uuid := gen_random_uuid();
  personal_id uuid := gen_random_uuid();
  own_routine_id uuid;
  payload jsonb;
  recovery jsonb;
  sample record;
begin
  insert into auth.users(id, instance_id, aud, role, email, created_at, updated_at)
  select id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
    'qa-personal-routine-' || id || '@example.invalid', now(), now()
  from unnest(array[owner_id,other_id]) as ids(id);

  if has_table_privilege('anon','public.user_personal_exercises','SELECT')
     or has_column_privilege('anon','public.user_personal_exercises','name','INSERT')
     or has_table_privilege('authenticated','public.user_personal_exercises','DELETE')
     or has_column_privilege('authenticated','public.user_personal_exercises','scope','UPDATE')
     or has_column_privilege('authenticated','public.user_personal_exercises','user_id','UPDATE') then
    raise exception 'Personal exercise privileges exceed the intended API';
  end if;
  begin
    insert into public.user_personal_exercises(user_id,name,scope) values (owner_id,'Wrong scope','WORKOUT');
    raise exception 'Unexpected WORKOUT scope';
  exception when check_violation then null;
  end;
  perform set_config('role','anon',true);
  begin
    perform 1 from public.user_personal_exercises;
    raise exception 'Anonymous read accepted';
  exception when insufficient_privilege then null;
  end;

  perform set_config('role','authenticated',true);
  perform set_config('request.jwt.claim.sub',owner_id::text,true);
  insert into public.user_personal_exercises(id, name) values (personal_id, 'Exercice incomplet');
  insert into public.user_personal_exercises(id, name) values (personal_id, 'Essai après perte de réponse') on conflict (id) do nothing;
  if not exists (
    select 1 from public.user_personal_exercises
    where id=personal_id and user_id=owner_id and scope='ROUTINE' and name='Exercice incomplet'
      and categories='{}' and tracking_mode is null and movement_side is null
  ) then raise exception 'Name-only creation failed'; end if;
  perform set_config('request.jwt.claim.sub',other_id::text,true);
  if exists (select 1 from public.user_personal_exercises where id=personal_id) then
    raise exception 'Active personal exercise visible to a second account';
  end if;
  update public.user_personal_exercises set name='Cross account, active' where id=personal_id;
  if found then raise exception 'Cross-account active update'; end if;
  perform set_config('request.jwt.claim.sub',owner_id::text,true);

  begin
    insert into public.user_personal_exercises(name,scope) values ('Wrong scope','WORKOUT');
    raise exception 'Unexpected scope write';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.user_personal_exercises(name,user_id) values ('Wrong owner',other_id);
    raise exception 'Unexpected owner write';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.user_personal_exercises(name,categories) values ('Wrong category',array['CORE','PHYSIO']);
    raise exception 'Unexpected mixed PHYSIO category';
  exception when check_violation then null;
  end;
  begin
    insert into public.user_personal_exercises(name,equipment_id) values ('Unknown equipment','_qa_missing_');
    raise exception 'Unexpected unknown equipment';
  exception when foreign_key_violation then null;
  end;

  for sample in
    select * from (values
      ('SETS_REPS','{}'::jsonb,10,'time','unilateral',
        '{"sets":2,"duration_seconds":19,"execution_side_mode":"successive","duration_semantics":"per_side","rest_between_sides_seconds":5}'::jsonb,
        '{"sets":1,"reps":4}'::jsonb),
      ('CIRCUIT','{"rounds":3,"rest_seconds":20}'::jsonb,10,'distance','bilateral',
        '{"sets":1,"distance_meters":20}'::jsonb,'{"sets":1,"reps":4}'::jsonb),
      ('HIIT','{"rounds":3,"work_seconds":21,"rest_seconds":10}'::jsonb,4,'reps','unilateral',
        '{"execution_side_mode":"split_interval","duration_semantics":"total"}'::jsonb,'{}'::jsonb),
      ('TABATA','{"blocks":1,"work_seconds":20,"rest_seconds":10}'::jsonb,4,'time','alternating',
        '{"tabata_block":1,"execution_side_mode":"alternating","duration_semantics":"total"}'::jsonb,'{"tabata_block":1}'::jsonb)
    ) forms(mechanic,parameters,minutes,tracking_mode,side,prescription,other_prescription)
  loop
    update public.user_personal_exercises set name='Copie personnelle', categories=array['CORE'],
      tracking_mode=sample.tracking_mode, movement_side=sample.side, instructions='Notes de la routine'
    where id=personal_id;
    payload := jsonb_build_array(
      jsonb_build_object('name','Copie personnelle','exercise_id',null,'personal_exercise',
        jsonb_build_object('id',personal_id,'categories',jsonb_build_array('CORE'),
          'tracking_mode',sample.tracking_mode,'movement_side',sample.side,'instructions','Notes de la routine'))
        || sample.prescription,
      jsonb_build_object('name','Officiel','exercise_id','EX095') || sample.other_prescription,
      jsonb_build_object('name','Texte libre historique','exercise_id',null) || sample.other_prescription
    );
    recovery := case when sample.mechanic='SETS_REPS' then jsonb_build_object('exercises',payload,'seconds',jsonb_build_array(13,0,0)) end;
    insert into public.user_routines(name,category,mechanic,parameters,planned_minutes,exercises,set_recovery)
    values ('Recette personnelle','CORE',sample.mechanic,sample.parameters,sample.minutes,payload,recovery)
    returning id into own_routine_id;
    if not exists (select 1 from public.user_routines where id=own_routine_id and exercises=payload
        and set_recovery is not distinct from recovery) then raise exception 'Snapshot mismatch in %',sample.mechanic; end if;
  end loop;

  if public.routine_configuration_valid_v10('CORE','SETS_REPS','{}',jsonb_build_array(jsonb_build_object(
      'name','Personal','exercise_id',null,'sets',1,'reps',6,'personal_exercise',
      jsonb_build_object('id',personal_id,'categories',jsonb_build_array('CORE'),'movement_side','unilateral'))),8,null) then
    raise exception 'Missing unilateral prescription accepted';
  end if;
  if public.routine_configuration_valid_v10('CORE','SETS_REPS','{}',jsonb_build_array(jsonb_build_object(
      'name','Personal','exercise_id',null,'sets',1,'reps',6,'personal_exercise',
      jsonb_build_object('id',personal_id,'categories',jsonb_build_array('PHYSIO')))),8,null) then
    raise exception 'Kiné snapshot accepted outside Kiné';
  end if;
  if public.routine_configuration_valid_v10('CORE','TABATA','{"blocks":1,"work_seconds":20,"rest_seconds":10}',
      jsonb_set(payload,'{0,personal_exercise,tracking_mode}','"distance"'),4,null) then
    raise exception 'Distance snapshot accepted in Tabata';
  end if;

  update public.user_personal_exercises set name='Nouveau nom', instructions='Consignes modifiées' where id=personal_id;
  update public.user_personal_exercises set archived_at=clock_timestamp() where id=personal_id;
  if not exists (select 1 from public.user_personal_exercises where id=personal_id and archived_at is not null) then
    raise exception 'Archive did not persist';
  end if;
  update public.user_personal_exercises set name='Modification après archivage' where id=personal_id;
  if found then raise exception 'Archived entry remained editable'; end if;
  update public.user_routines set exercises=payload where id=own_routine_id;
  if not exists (select 1 from public.user_routines where id=own_routine_id and exercises=payload) then
    raise exception 'Archiving changed a routine snapshot';
  end if;
  insert into public.user_routines(name,category,mechanic,parameters,planned_minutes,exercises)
  select 'Copie historique',category,mechanic,parameters,planned_minutes,exercises
  from public.user_routines where id=own_routine_id;
  begin
    insert into public.user_routines(name,category,mechanic,parameters,planned_minutes,exercises)
    values ('Archived new snapshot','CORE','TABATA','{"blocks":1,"work_seconds":20,"rest_seconds":10}',4,
      jsonb_set(payload,'{0,name}','"Fake new name"'));
    raise exception 'Archived entry authorized a fresh snapshot';
  exception when check_violation then null;
  end;
  insert into public.user_routine_realizations(routine_id,local_date) values (own_routine_id,current_date);

  perform set_config('request.jwt.claim.sub',other_id::text,true);
  if exists (select 1 from public.user_personal_exercises where id=personal_id)
     or exists (select 1 from public.user_routines where id=own_routine_id)
     or exists (select 1 from public.user_routine_realizations where routine_id=own_routine_id) then
    raise exception 'Personal exercise, routine or completion visible to a second account';
  end if;
  update public.user_personal_exercises set name='Cross account' where id=personal_id;
  if found then raise exception 'Cross-account update'; end if;
  begin
    insert into public.user_routines(name,category,mechanic,parameters,planned_minutes,exercises)
    values ('Cross account','CORE','TABATA','{"blocks":1,"work_seconds":20,"rest_seconds":10}',4,payload);
    raise exception 'Cross-account reference accepted';
  exception when check_violation then null;
  end;
  begin
    insert into public.user_routines(name,category,mechanic,parameters,planned_minutes,exercises)
    values ('Missing reference','CORE','TABATA','{"blocks":1,"work_seconds":20,"rest_seconds":10}',4,
      jsonb_set(payload,'{0,personal_exercise,id}',to_jsonb(gen_random_uuid())));
    raise exception 'Nonexistent reference accepted';
  exception when check_violation then null;
  end;
  reset role;
end;
$qa$;
select 'PASS private exercise contract, 4 formats, historical snapshots, and RLS' as result;
rollback;
