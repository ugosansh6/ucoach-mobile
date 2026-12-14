-- #68 · Uses the existing observation writer and learner on the synthetic fixture.
begin;

do $checks$
declare
  contract record;
  athlete uuid:=gen_random_uuid();
  session_id uuid;
  log_id bigint;
  scope text;
  actual jsonb;
  expected jsonb;
  stored jsonb;
  envelope jsonb;
  old_envelope jsonb:='{"repeatable":{
    "numeric_load_confirmed_max_kg":50,"load_confirmation_candidate":{"load_kg":12},
    "frontier":[{"load_kg":50,"reps":6,"distance_meters":30}]
  }}';
  inventory jsonb;
  result jsonb;
  attempt integer;
begin
  insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
  values(athlete,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
    'qa-load68-'||athlete::text||'@example.invalid',now(),now());
  insert into public.profiles(id,weight) values(athlete,75) on conflict(id) do nothing;
  perform set_config('request.jwt.claim.sub',athlete::text,true);
  perform set_config('request.jwt.claim.role','authenticated',true);

  for contract in select * from (values
    ('EX541','E03',2,'per_implement','load_reps','load_envelope'),
    ('EX531','E14',1,'total_external','load_reps','load_envelope'),
    ('EX576','E04',2,'per_implement','loaded_distance','distance_envelope')
  ) as cases(id,equipment_id,implement_count,scope,family,envelope_key)
  loop
    insert into public.user_exercise_capabilities(user_id,exercise_id,load_envelope,distance_envelope)
    values(athlete,contract.id,
      case when contract.family='load_reps' then old_envelope else '{}'::jsonb end,
      case when contract.family='loaded_distance' then old_envelope else '{}'::jsonb end);
    inventory:=jsonb_build_array(jsonb_build_object(
      'equipment_id',contract.equipment_id,'quantity',contract.implement_count,'inventory_mode','fixed_load',
      'load_confidence','confirmed','load_kg',12
    ));
    expected:=jsonb_build_object('reps_min',6,'distance_meters_min',20,'load_scope',contract.scope);

    for attempt in 1..3 loop
      insert into public.workout_sessions(user_id,status,planned_environment_code)
      values(athlete,'completed','HOME') returning id into session_id;
      scope:=case when attempt=3
        then case when contract.scope='per_implement' then 'total_external' else 'per_implement' end
        else contract.scope end;
      actual:=jsonb_build_object('load_kg',case when attempt=3 then 30 else 12 end,'reps',6,
        'distance_meters',30,'duration_seconds',21,'rpe',7,'load_scope',scope);
      insert into public.exercise_logs(user_id,exercise_id,session_id,actual_json,created_at)
      values(athlete,contract.id,session_id,actual,current_timestamp+make_interval(days=>attempt))
      returning id into log_id;

      result:=public.apply_capability_observation(
        athlete,contract.id,log_id,contract.family,expected,actual,0.9,true,false,
        'MEASURABLE_REFERENCE','{"capability_mode":"repeatable"}','b2.7-live-default',
        current_timestamp+make_interval(days=>attempt)
      );
      select case when contract.family='load_reps' then load_envelope else distance_envelope end into stored
      from public.user_exercise_capabilities where user_id=athlete and exercise_id=contract.id;
      if result->>'applied' is distinct from 'true'
        or stored#>>'{repeatable,numeric_load_scope}' is distinct from contract.scope then
        raise exception 'Lost scoped capability after % for %: %',attempt,contract.id,stored;
      end if;
      if attempt=1 then
        if stored#>'{repeatable,numeric_load_confirmed_max_kg}' is not null
          or stored#>>'{repeatable,load_confirmation_candidate,load_kg}' is distinct from '12'
          or exists(select from public.capability_update_events a
              where a.exercise_log_id=log_id and a.before_json->contract.envelope_key is distinct from old_envelope) then
          raise exception 'First scoped observation borrowed or erased the historic reference for %: %',contract.id,stored;
        end if;
      elsif (stored#>>'{repeatable,numeric_load_confirmed_max_kg}')::numeric is distinct from 12::numeric
        or not (public.c4_resolve_numeric_load(contract.id,inventory,stored) @> '{"confirmed":true,"load_kg":12}') then
        raise exception 'Two comparable observations or mismatch protection failed for %: %',contract.id,stored;
      end if;
    end loop;
    envelope:=public.c2_solver_prescription(athlete,contract.id,'{}','STRENGTH','MAINTAIN',inventory);
    if not (envelope @> jsonb_build_object('load_kg',12,'load_scope',contract.scope))
      or (select count(*) from public.exercise_logs where user_id=athlete and exercise_id=contract.id)<>3 then
      raise exception 'C2 or historical logs did not preserve the qualified observation for %: %',contract.id,envelope;
    end if;
  end loop;
  raise notice '#68 scoped learning · pair, total bar mass and loaded distance verified';
end;
$checks$;

rollback;
