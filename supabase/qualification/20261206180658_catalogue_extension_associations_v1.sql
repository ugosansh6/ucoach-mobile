-- Qualification only. Keep the exact preflight for each reviewed movement.
do $catalogue_anatomy$
declare
  changes constant jsonb := '[
    {"exercise_id":"EX301","before":{"M13":"primary","M08":"secondary","M10":"secondary"},"after":{"M17":"primary","M13":"primary","M10":"secondary"}},
    {"exercise_id":"EX507","before":{"M10":"primary","M03":"secondary","M08":"secondary"},"after":{"M06":"primary","M08":"primary","M03":"secondary","M10":"secondary","M09":"secondary"}},
    {"exercise_id":"EX508","before":{"M13":"primary","M08":"secondary","M10":"secondary"},"after":{"M06":"primary","M10":"secondary","M09":"secondary"}},
    {"exercise_id":"EX529","before":{"M10":"primary","M11":"secondary"},"after":{"M12":"primary","M08":"primary","M07":"secondary"}},
    {"exercise_id":"EX576","before":{"M10":"primary","M08":"secondary"},"after":{"M17":"primary","M13":"primary","M10":"secondary"}},
    {"exercise_id":"EX583","before":{"M02":"primary","M04":"secondary","M10":"secondary","M13":"secondary"},"after":{"M17":"primary","M02":"primary","M13":"secondary","M10":"secondary"}},
    {"exercise_id":"EX584","before":{"M02":"secondary","M13":"secondary"},"after":{"M17":"primary","M02":"secondary","M13":"secondary"}},
    {"exercise_id":"EX585","before":{"M02":"secondary","M13":"secondary"},"after":{"M17":"primary","M02":"secondary","M13":"secondary"}},
    {"exercise_id":"GYM021","before":{"M02":"primary","M04":"secondary"},"after":{"M04":"primary","M17":"primary"}},
    {"exercise_id":"GYM023","before":{"M03":"primary","M05":"secondary"},"after":{"M05":"primary"}},
    {"exercise_id":"GYM024","before":{"M06":"primary","M08":"secondary"},"after":{"M08":"primary"}},
    {"exercise_id":"GYM025","before":{"M06":"primary","M08":"secondary"},"after":{"M18":"primary"}}
  ]';
  movement record;
  observed jsonb;
begin
  for movement in select * from jsonb_to_recordset(changes) as r(exercise_id text, before jsonb, after jsonb)
  loop
    if not exists (select 1 from public.exercises where id=movement.exercise_id)
      or exists (select 1 from jsonb_object_keys(movement.after) as target(muscle_id)
                 where not exists (select 1 from public.muscles m where m.id=target.muscle_id)) then
      raise exception 'Référence anatomique introuvable pour %', movement.exercise_id;
    end if;
    select coalesce(jsonb_object_agg(em.muscle_id,em.priority),'{}'::jsonb) into observed
    from public.exercise_muscles em where em.exercise_id=movement.exercise_id;
    if observed=movement.after then
      continue;
    end if;
    if observed is distinct from movement.before then
      raise exception 'Associations DEV différentes du relevé initial pour %', movement.exercise_id;
    end if;

    delete from public.exercise_muscles em
    where em.exercise_id=movement.exercise_id and not (movement.after ? em.muscle_id);

    insert into public.exercise_muscles (exercise_id,muscle_id,priority)
    select movement.exercise_id,target.key,target.value from jsonb_each_text(movement.after) target
    on conflict (exercise_id,muscle_id) do update set priority=excluded.priority
    where exercise_muscles.priority is distinct from excluded.priority;
  end loop;
end $catalogue_anatomy$;
