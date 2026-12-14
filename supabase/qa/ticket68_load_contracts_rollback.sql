-- #68 · Run after both candidate migrations on the synthetic full-catalogue fixture.
begin;

do $checks$
declare
  contract record;
  inventory jsonb;
  result jsonb;
  repeatable jsonb;
  known_count integer:=0;
  typed_count integer:=0;
  bands_count integer:=0;
  pair jsonb:='[
    {"equipment_id":"E03","quantity":1,"inventory_mode":"fixed_load","load_confidence":"confirmed","load_kg":10},
    {"equipment_id":"E03","quantity":1,"inventory_mode":"fixed_load","load_confidence":"confirmed","load_kg":10.00},
    {"equipment_id":"E08","quantity":1}
  ]';
  adjustable jsonb:='[{"equipment_id":"E03","quantity":2,"inventory_mode":"adjustable_load","load_confidence":"confirmed","min_load_kg":5,"max_load_kg":25,"increment_kg":2.5}]';
  resistance jsonb:='[
    {"equipment_id":"E05","resistance_label":"Légère"},
    {"equipment_id":"E05","resistance_label":"Moyenne"},
    {"equipment_id":"E05","resistance_label":"Forte"}
  ]';
begin
  if not public.exercise_equipment_compatible('EX308',pair)
    or not (public.c4_resolve_numeric_load('EX308',pair,'{"repeatable":{"numeric_load_confirmed_max_kg":12}}')
      @> '{"confirmed":true,"load_scope":"per_implement","load_kg":10,"total_external_load_kg":20}')
    or public.exercise_equipment_compatible('EX308',jsonb_set(pair,'{1,load_kg}','15'))
    or public.exercise_equipment_compatible('EX308',pair-2) then
    raise exception 'EX308 pair quantity, equal masses or required bench regressed';
  end if;

  if not (public.c4_resolve_numeric_load('EX118',adjustable,'{"repeatable":{"numeric_load_confirmed_max_kg":18}}')
        @> '{"confirmed":true,"load_kg":17.5,"load_scope":"per_implement"}')
    or not (public.program_coach_next_inventory_load_step_v1('EX118',adjustable,18,25)
        @> '{"available":true,"load_kg":20}')
    or not (public.program_coach_next_inventory_load_step_v1('EX118',adjustable,20,25)
        @> '{"available":true,"load_kg":22.5}')
    or not (public.program_coach_next_inventory_load_step_v1('EX118',adjustable,18,19.99)
        @> '{"available":false}')
    or not (public.program_coach_next_inventory_load_step_v1('EX118',adjustable,2,9)
        @> '{"available":true,"load_kg":5}')
    or not (public.program_coach_next_inventory_load_step_v1('EX118',adjustable,24,30)
        @> '{"available":true,"load_kg":25}')
    or not (public.program_coach_next_inventory_load_step_v1('EX118',adjustable,25,30)
        @> '{"available":false}')
    or not (public.c4_resolve_numeric_load('EX118',jsonb_build_array((adjustable->0)-'increment_kg'),
        '{"repeatable":{"numeric_load_confirmed_max_kg":18}}') @> '{"confirmed":false}') then
    raise exception 'EX118 exact step, capability bound or invalid adjustable grid regressed';
  end if;
  if public.inventory_realizable_load_kg_v1(adjustable,'E03',2,17.49999999999999999999) is distinct from 15::numeric
    or public.inventory_realizable_load_kg_v1(adjustable,'E03',2,25,17.49999999999999999999) is distinct from 17.5::numeric
    or public.inventory_realizable_load_kg_v1(adjustable,'E03',2,25,17.5) is distinct from 20::numeric then
    raise exception 'Decimal grid returned a load beyond the ceiling or skipped an available step';
  end if;

  select jsonb_agg(jsonb_build_object(
    'equipment_id','E14','quantity',1,'inventory_mode','fixed_load','load_confidence','confirmed','load_kg',kg
  )) into inventory from unnest(array[15,20,35,40,55,60,75,80]) plates(kg);
  if not (public.c4_resolve_numeric_load('EX487',inventory,'{"repeatable":{"numeric_load_confirmed_max_kg":65}}')
        @> '{"confirmed":true,"load_kg":60,"load_scope":"total_external"}')
    or not (public.program_coach_next_inventory_load_step_v1('EX487',inventory,60,80)
        @> '{"available":true,"load_kg":75}')
    or public.inventory_realizable_load_kg_v1(
      '[{"equipment_id":"E14","quantity":1,"inventory_mode":"adjustable_load","load_confidence":"confirmed","min_load_kg":20,"max_load_kg":200,"increment_kg":2.5}]',
      'E14',1,150) is distinct from 150::numeric then
    raise exception 'Declared discrete loads, total bar mass or high load capability regressed';
  end if;

  for contract in select s.*,e.catalogue_v23_managed,e.tracking_modes
    from public.exercise_load_semantics s join public.exercises e on e.id=s.exercise_id order by s.exercise_id
  loop
    inventory:=jsonb_build_array(jsonb_build_object(
      'equipment_id',contract.equipment_id,'quantity',contract.expected_implement_count,
      'inventory_mode','fixed_load','load_confidence','confirmed','load_kg',8
    ));
    repeatable:='{"numeric_load_confirmed_max_kg":12}';
    if contract.load_basis is not null then
      if (public.c4_resolve_numeric_load(contract.exercise_id,inventory,jsonb_build_object('repeatable',repeatable))->>'confirmed')::boolean
        or (public.c4_resolve_numeric_load(contract.exercise_id,inventory,'{"frontier":[{"load_kg":20}]}')->>'confirmed')::boolean
        or (public.program_coach_next_inventory_load_step_v1(contract.exercise_id,inventory,5,12)->>'available')::boolean then
        raise exception 'Untyped historic capacity must not prescribe for %',contract.exercise_id;
      end if;
      repeatable:=repeatable||jsonb_build_object(
        'numeric_load_scope',contract.load_scope,'numeric_load_basis',contract.load_basis
      );
      if (public.c4_resolve_numeric_load(contract.exercise_id,inventory,
          jsonb_build_object('repeatable',repeatable||'{"numeric_load_basis":"displayed_stack"}'))->>'confirmed')::boolean then
        raise exception 'Mismatched load basis accepted for %',contract.exercise_id;
      end if;
      result:=public.c2_solver_prescription(null,contract.exercise_id,'{}','STRENGTH','MAINTAIN',inventory);
      if result ? 'load_kg' or result->>'load_scope' is distinct from contract.load_scope then
        raise exception 'C2 should expose the scope and keep unknown kg for %',contract.exercise_id;
      end if;
      typed_count:=typed_count+1;
    else
      known_count:=known_count+1;
    end if;
    result:=public.c4_resolve_numeric_load(contract.exercise_id,inventory,jsonb_build_object('repeatable',repeatable));
    if not (result @> jsonb_build_object(
        'confirmed',true,'load_kg',8,'load_scope',contract.load_scope,
        'implement_count',contract.expected_implement_count,'equipment_id',contract.equipment_id,
        'total_external_load_kg',case when contract.load_scope='per_implement' then 8*contract.expected_implement_count else 8 end
      ))
      or (public.c4_resolve_numeric_load(contract.exercise_id,inventory,'{}')->>'confirmed')::boolean
      or (public.c4_resolve_numeric_load(contract.exercise_id,'[]',jsonb_build_object('repeatable',repeatable))->>'confirmed')::boolean then
      raise exception 'Numeric resolver changed contract for %: %',contract.exercise_id,result;
    end if;
  end loop;
  if known_count<>84 or typed_count<>26 or (select count(*) from public.exercise_load_semantics s
      join public.exercises e on e.id=s.exercise_id where not e.catalogue_v23_managed and s.load_basis is null)<>51 then
    raise exception 'Unexpected legacy/V23/new numeric counts % %',known_count,typed_count;
  end if;

  for contract in select b.* from public.exercise_band_resistance_profiles b
    join public.exercises e on e.id=b.exercise_id where e.coach_selectable
  loop
    result:=public.c2_band_resistance_prescription_v1(contract.exercise_id,resistance,'normal','PROGRESS','SETS_REPS');
    if result ?| array['load_kg','assistance_kg']
      or result->>'band_resistance_level' is distinct from (case when contract.semantics='assistance' then 'light' else 'strong' end)
      or public.c2_band_resistance_prescription_v1(contract.exercise_id,resistance,'normal','DELOAD','SETS_REPS')->>'band_resistance_level'
         is distinct from (case when contract.semantics='assistance' then 'strong' else 'light' end)
      or public.c2_band_resistance_prescription_v1(contract.exercise_id,'[]','normal','MAINTAIN','SETS_REPS')<>'{}'::jsonb then
      raise exception 'Band resistance/assistance contract changed for %',contract.exercise_id;
    end if;
    bands_count:=bands_count+1;
  end loop;
  if bands_count<>12
    or (select count(*) from public.exercises where catalogue_v23_managed)<>83
    or exists(select from public.exercises where catalogue_v23_managed and (
       coach_selectable or manual_selectable or cardinality(usable_for)<>0
    )) then
    raise exception 'V23 gates/roles or the existing profiles changed';
  end if;
  raise notice '#68 loads · 51 historic + 33 closed V23 + 26 typed numeric, 12 bands and 83 closed V23';
end;
$checks$;

rollback;
