-- Historical corrections for review. Keep out of the automatic migration path.
do $catalogue_extension$
declare
  grip constant jsonb := '[
    {"exercise_id":"EX301","priority":"secondary"},
    {"exercise_id":"EX583","priority":"secondary"},
    {"exercise_id":"EX584","priority":"primary"},
    {"exercise_id":"EX585","priority":"primary"}
  ]';
begin
  if (select count(*) from public.exercises where id in ('EX301','EX583','EX584','EX585','GYM025')) <> 5
    or (select count(*) from public.muscles where id in ('M17','M18')) <> 2 then
    raise exception 'Références attendues pour la correction anatomique';
  end if;

  if exists (
    select 1 from jsonb_to_recordset(grip) as p(exercise_id text, priority text)
    join public.exercise_muscles em on em.exercise_id = p.exercise_id and em.muscle_id = 'M17'
    where em.priority is distinct from p.priority
  ) then
    raise exception 'Association de préhension différente déjà présente';
  end if;
  insert into public.exercise_muscles (exercise_id,muscle_id,priority)
  select exercise_id,'M17',priority from jsonb_to_recordset(grip) as p(exercise_id text, priority text)
  on conflict (exercise_id,muscle_id) do nothing;

  -- The seated hip adduction machine targets the adductors as its main group.
  if exists (select 1 from public.exercise_muscles where exercise_id='GYM025' and muscle_id='M06' and priority='primary')
    and not exists (select 1 from public.exercise_muscles where exercise_id='GYM025' and muscle_id='M18') then
    update public.exercise_muscles set muscle_id='M18' where exercise_id='GYM025' and muscle_id='M06' and priority='primary';
  elsif not exists (select 1 from public.exercise_muscles where exercise_id='GYM025' and muscle_id='M18' and priority='primary')
    or exists (select 1 from public.exercise_muscles where exercise_id='GYM025' and muscle_id='M06' and priority='primary') then
    raise exception 'Association historique GYM025 différente du relevé DEV';
  end if;
end $catalogue_extension$;
