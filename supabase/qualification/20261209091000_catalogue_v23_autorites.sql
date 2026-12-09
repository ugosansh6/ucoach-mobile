-- Qualification V2.3. Apply in the same transaction as the release projection.
-- Lists have independent authorities. Base tables still resolve stored IDs.

alter table public.exercises
  add column library_visible boolean not null default true,
  add column manual_selectable boolean not null default true,
  add column coach_selectable boolean not null default true,
  add column catalogue_v23_managed boolean not null default false,
  add column continuous_cardio boolean not null default false;

alter table public.routine_catalogue_exercises
  add column library_visible boolean not null default true,
  add column manual_selectable boolean not null default true;

alter table public.equipment
  add column catalogue_v23_managed boolean not null default false;

create view public.exercise_library_v23 with (security_invoker=true) as
select * from public.exercises where library_visible;
create view public.exercise_manual_v23 with (security_invoker=true) as
select * from public.exercises where manual_selectable;
create view public.exercise_coach_v23 with (security_invoker=true) as
select * from public.exercises where coach_selectable;

create view public.routine_library_v23 with (security_invoker=true) as
select * from public.routine_catalogue_exercises where library_visible;
create view public.routine_manual_v23 with (security_invoker=true) as
select * from public.routine_catalogue_exercises where manual_selectable;

create view public.equipment_catalog_v23 with (security_invoker=true) as
select catalog.*
from public.equipment_catalog_v2 catalog join public.equipment e using(id)
where not e.catalogue_v23_managed
  or exists (
    select 1 from public.exercise_equipment_requirements_v2 requirement
    join public.exercises ex on ex.id=requirement.exercise_id
    where requirement.equipment_id=e.id
      and (ex.manual_selectable or ex.coach_selectable)
  );

revoke all on public.exercise_library_v23,public.exercise_manual_v23,public.exercise_coach_v23,
  public.routine_library_v23,public.routine_manual_v23,public.equipment_catalog_v23 from public,anon;
grant select on public.exercise_library_v23,public.exercise_manual_v23,public.exercise_coach_v23,
  public.routine_library_v23,public.routine_manual_v23,public.equipment_catalog_v23 to authenticated,service_role;

-- Reuse the V2.2 approach of patching only reviewed live definitions. Expanding
-- a migration against a different function body must fail before it can apply.
create function pg_temp.v23_definition(p_signature text,p_expected_hash text)
returns text language plpgsql set search_path = '' as $$
declare def text:=pg_catalog.pg_get_functiondef(p_signature::regprocedure);
begin
  if md5(def) is distinct from p_expected_hash then
    raise exception 'La définition de référence a changé pour %', p_signature;
  end if;
  return def;
end $$;

create function pg_temp.v23_replace(p_definition text,p_before text,p_after text)
returns text language plpgsql immutable set search_path = '' as $$
begin
  if cardinality(string_to_array(p_definition,p_before))<>2 then
    raise exception 'L’ancre V2.3 doit figurer une fois : %',p_before;
  end if;
  return replace(p_definition,p_before,p_after);
end $$;

do $v23_catalogue_gates$
declare def text;
begin
  def:=pg_temp.v23_definition(
    'public.session_hard_gate_candidates_for_exercises(text[],jsonb,text,integer,text,text[])',
    'a659ac3af56978733c78f744c592d290');
  execute pg_temp.v23_replace(def,'    AND p_usable_for = ANY(e.usable_for)',
    $gate$    AND e.coach_selectable AND p_usable_for = ANY(e.usable_for)
    AND (NOT e.catalogue_v23_managed
      OR public.normalize_session_environment_v1(current_setting('ugerod.session_environment',true))='UNKNOWN'
      OR EXISTS (SELECT 1 FROM public.exercise_environment_compatibility compat
          WHERE compat.exercise_id=e.id
            AND compat.environment_code=public.normalize_session_environment_v1(current_setting('ugerod.session_environment',true))
            AND compat.compatibility IN ('SUPPORTED','CONDITIONAL')))$gate$);
end $v23_catalogue_gates$;
