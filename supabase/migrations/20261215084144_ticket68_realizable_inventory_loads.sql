-- #68 · Keep one definition of a realizable load for prescriptions and progression.
-- The inventory rows are existing declarations, not a reconstruction of a plate stock.
alter table public.exercise_load_semantics
  add column if not exists load_basis text check (load_basis in ('implement_mass','bar_total_mass'));

comment on column public.exercise_load_semantics.load_basis is
'Basis of a newly qualified load. NULL retains the existing numeric contract. A non-NULL basis requires repeatable evidence in that exact basis and load scope.';

create or replace function public.inventory_realizable_load_kg_v1(
  p_inventory jsonb,
  p_equipment_id text,
  p_implement_count integer,
  p_ceiling_kg numeric,
  p_above_kg numeric default null
) returns numeric
language sql immutable set search_path = ''
as $function$
  with entries as (
    select item->>'inventory_mode' as mode,
      greatest(coalesce(nullif(item->>'quantity','')::integer,0),0) as quantity,
      nullif(item->>'load_kg','')::numeric as fixed_kg,
      nullif(item->>'min_load_kg','')::numeric as min_kg,
      nullif(item->>'max_load_kg','')::numeric as max_kg,
      nullif(item->>'increment_kg','')::numeric as increment_kg
    from pg_catalog.jsonb_array_elements(
      case when pg_catalog.jsonb_typeof(p_inventory)='array' then p_inventory else '[]'::jsonb end
    ) as inventory(item)
    where item->>'equipment_id'=p_equipment_id
      and item->>'load_confidence'='confirmed'
      and item->>'inventory_mode' in ('fixed_load','adjustable_load')
  ), grids as (
    select fixed_kg as first_kg,fixed_kg as last_kg,null::numeric as step_kg,quantity
    from entries
    where mode='fixed_load' and fixed_kg>0 and fixed_kg<'Infinity'::numeric
    union all
    select min_kg,max_kg,increment_kg,quantity
    from entries
    where mode='adjustable_load' and min_kg>0 and max_kg>=min_kg and max_kg<'Infinity'::numeric
      and increment_kg>0 and increment_kg<'Infinity'::numeric
  ), complete_grids as (
    select first_kg,last_kg,step_kg
    from grids
    group by first_kg,last_kg,step_kg
    having sum(quantity)>=greatest(p_implement_count,1)
  ), possible as (
    select case
      when step_kg is null then first_kg
      when p_above_kg is null then
        first_kg+pg_catalog.div(least(p_ceiling_kg,last_kg)-first_kg,step_kg)*step_kg
      when p_above_kg < first_kg then first_kg
      else
        first_kg+(pg_catalog.div(p_above_kg-first_kg,step_kg)+1)*step_kg
    end as load_kg,first_kg,last_kg
    from complete_grids
    where p_ceiling_kg>=first_kg and p_ceiling_kg<'Infinity'::numeric
  )
  select case when p_above_kg is null then max(load_kg) else min(load_kg) end
  from possible
  where load_kg between first_kg and least(last_kg,p_ceiling_kg)
    and (p_above_kg is null or load_kg>p_above_kg);
$function$;

comment on function public.inventory_realizable_load_kg_v1(jsonb,text,integer,numeric,numeric) is
'Selects the largest reachable load up to the ceiling, or the smallest reachable load strictly above p_above_kg. Identical confirmed configurations combine quantities. Uses only the supplied inventory.';

create or replace function public.c4_resolve_numeric_load(
  p_exercise_id text,p_inventory jsonb,p_load_envelope jsonb
) returns jsonb
language plpgsql stable set search_path = public
as $function$
declare
  v_cap_max numeric;
  v_repeatable_max numeric;
  v_match record;
begin
  -- Preserve the repeatable threshold and the existing pre-B2.7 frontier fallback.
  v_repeatable_max:=nullif(p_load_envelope#>>'{repeatable,numeric_load_confirmed_max_kg}','')::numeric;
  v_cap_max:=v_repeatable_max;
  if v_cap_max is null and jsonb_typeof(p_load_envelope->'frontier')='array' then
    select max(nullif(value->>'load_kg','')::numeric) into v_cap_max
    from jsonb_array_elements(p_load_envelope->'frontier');
  end if;
  if v_cap_max is null or v_cap_max<=0 or v_cap_max>='Infinity'::numeric then
    return jsonb_build_object('confirmed',false,'reason','no_repeat_confirmed_numeric_load_capability');
  end if;

  select s.equipment_id,s.load_scope,s.expected_implement_count,available.load_kg into v_match
  from public.exercise_load_semantics s
  cross join lateral (select public.inventory_realizable_load_kg_v1(
    p_inventory,s.equipment_id,s.expected_implement_count,v_cap_max
  ) as load_kg) available
  where s.exercise_id=p_exercise_id and available.load_kg is not null
    and (s.load_basis is null or (
      v_repeatable_max is not null
      and p_load_envelope#>>'{repeatable,numeric_load_basis}'=s.load_basis
      and p_load_envelope#>>'{repeatable,numeric_load_scope}'=s.load_scope
    ))
  order by available.load_kg desc,s.equipment_id
  limit 1;
  if not found then
    return jsonb_build_object(
      'confirmed',false,'reason','no_inventory_load_within_repeat_confirmed_capability',
      'capability_max_load_kg',v_cap_max,'capability_mode','repeatable_confirmed'
    );
  end if;

  return jsonb_build_object(
    'confirmed',true,'load_kg',v_match.load_kg,'load_scope',v_match.load_scope,
    'implement_count',v_match.expected_implement_count,
    'total_external_load_kg',case when v_match.load_scope='per_implement'
      then v_match.load_kg*v_match.expected_implement_count else v_match.load_kg end,
    'equipment_id',v_match.equipment_id,'capability_max_load_kg',v_cap_max,
    'capability_mode','repeatable_confirmed','source','repeat_confirmed_capability_intersect_real_inventory'
  );
end;
$function$;

create or replace function public.program_coach_next_inventory_load_step_v1(
  p_exercise_id text,p_inventory jsonb,p_current_load_kg numeric,p_ceiling_kg numeric
) returns jsonb
language plpgsql stable set search_path = public, pg_temp
as $function$
declare
  v_match record;
begin
  if p_exercise_id is null or p_current_load_kg is null or p_current_load_kg<=0
    or p_ceiling_kg is null or p_ceiling_kg<=p_current_load_kg then
    return jsonb_build_object('available',false,'reason','CURRENT_LOAD_OR_REFERENCE_CEILING_NOT_AVAILABLE');
  end if;

  select s.equipment_id,s.load_scope,s.expected_implement_count,available.load_kg into v_match
  from public.exercise_load_semantics s
  cross join lateral (select public.inventory_realizable_load_kg_v1(
    p_inventory,s.equipment_id,s.expected_implement_count,p_ceiling_kg,p_current_load_kg
  ) as load_kg) available
  where s.exercise_id=p_exercise_id and available.load_kg is not null
    -- This pre-existing caller supplies only a scalar reference ceiling. It
    -- cannot establish that the ceiling of a newly typed contract shares its unit.
    and s.load_basis is null
  order by available.load_kg,s.equipment_id
  limit 1;
  if not found then
    return jsonb_build_object(
      'available',false,'reason','NO_NEXT_CONFIRMED_INVENTORY_STEP_WITHIN_REFERENCE_CEILING',
      'current_load_kg',p_current_load_kg,'reference_ceiling_kg',p_ceiling_kg
    );
  end if;

  return jsonb_build_object(
    'available',true,'load_kg',v_match.load_kg,'equipment_id',v_match.equipment_id,
    'load_scope',v_match.load_scope,'implement_count',v_match.expected_implement_count,
    'current_load_kg',p_current_load_kg,'reference_ceiling_kg',p_ceiling_kg,
    'source','NEXT_REAL_INVENTORY_STEP_WITHIN_PERSONAL_REFERENCE_CEILING'
  );
end;
$function$;

-- Normalize numeric spellings in the existing symmetric feasibility check.
-- Keep unknown loads, optional items and per-option AND/OR rules unchanged.
create or replace function public.exercise_equipment_compatible(p_exercise_id varchar,p_inventory jsonb)
returns boolean
language sql stable set search_path = public
as $function$
  with inventory_rows as (
    select item->>'equipment_id' as equipment_id,
      greatest(coalesce(nullif(item->>'quantity','')::integer,0),0) as quantity,
      case coalesce(nullif(item->>'inventory_mode',''),'non_load')
        when 'fixed_load' then 'fixed:'||coalesce(trim_scale(nullif(item->>'load_kg','')::numeric)::text,'unknown')
        when 'adjustable_load' then 'adjustable:'
          ||coalesce(trim_scale(nullif(item->>'min_load_kg','')::numeric)::text,'unknown')||':'
          ||coalesce(trim_scale(nullif(item->>'max_load_kg','')::numeric)::text,'unknown')||':'
          ||coalesce(trim_scale(nullif(item->>'increment_kg','')::numeric)::text,'unknown')
        when 'load_unknown' then 'load_unknown'
        else 'non_load'
      end as load_signature
    from jsonb_array_elements(
      case when jsonb_typeof(p_inventory)='array' then p_inventory else '[]'::jsonb end
    ) item
  ),
  inventory_totals as (
    select equipment_id,sum(quantity)::integer as quantity
    from inventory_rows where equipment_id is not null
    group by equipment_id
  ),
  inventory_load_groups as (
    select equipment_id,load_signature,sum(quantity)::integer as quantity
    from inventory_rows where equipment_id is not null
    group by equipment_id,load_signature
  ),
  requirements as (
    select r.option_group,r.equipment_id,r.min_quantity,
      greatest(r.min_quantity,coalesce(max(s.expected_implement_count),1)) as required_implement_count,
      coalesce(bool_or(s.symmetric_load),false) as symmetric_load
    from public.exercise_equipment_requirements_v2 r
    left join public.exercise_load_semantics s on s.exercise_id=r.exercise_id and s.equipment_id=r.equipment_id
    where r.exercise_id=p_exercise_id and not r.is_optional
    group by r.option_group,r.equipment_id,r.min_quantity
  ),
  required_groups as (
    select r.option_group,bool_and(
      case when r.symmetric_load and r.required_implement_count>1 then exists (
        select from inventory_load_groups g
        where g.equipment_id=r.equipment_id and g.quantity>=r.required_implement_count
      ) else coalesce((select i.quantity from inventory_totals i where i.equipment_id=r.equipment_id),0)>=r.min_quantity end
    ) as group_ok
    from requirements r group by r.option_group
  )
  select not exists(select from requirements) or coalesce((select bool_or(group_ok) from required_groups),false);
$function$;
