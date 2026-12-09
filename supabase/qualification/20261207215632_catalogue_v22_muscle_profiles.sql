-- Qualification V2.2. The current relationships are the historical reference.
-- Proposed relationships are available to the engine only once an activation
-- date is approved in the existing session_engine_policy.
create schema if not exists catalogue_v22;
revoke all on schema catalogue_v22 from public, anon;
grant usage on schema catalogue_v22 to authenticated, service_role;

create function catalogue_v22.active_at(p_at timestamptz default statement_timestamp())
returns boolean language sql stable set search_path = '' as $$
  select coalesce((
    select p_at >= (sp.config #>> '{catalogue_muscles_v22,enabled_from}')::timestamptz
    from public.session_engine_policy sp where sp.policy_key = 'c4-final-default'
  ),false);
$$;
revoke all on function catalogue_v22.active_at(timestamptz) from public, anon;
grant execute on function catalogue_v22.active_at(timestamptz) to authenticated, service_role;

create table catalogue_v22.profiles (
  id text primary key,
  exercise_id varchar(10) unique references public.exercises(id),
  routine_exercise_id text unique references public.routine_catalogue_exercises(id),
  nature text not null check (nature in (
    'isometric_loaded','strength_active','technique_loaded','mixed_active','power',
    'cardio_mixed','activation_resisted','mobility_control','stretch','preparation',
    'regional_only','self_massage','blocked_execution'
  )),
  review_status text not null check (review_status in ('PROPOSED_QUALIFIED','TAXONOMY_LIMIT_DOCUMENTED','BLOCKED_EXPLICIT')),
  anatomical_primary_ids text[] not null,
  selection_target_ids text[] not null,
  effective_primary_ids text[] not null,
  effective_secondary_ids text[] not null,
  conditional_primary_ids text[] not null,
  conditional_secondary_ids text[] not null,
  check (num_nonnulls(exercise_id,routine_exercise_id) = 1 and id = coalesce(exercise_id,routine_exercise_id)),
  check (effective_primary_ids <@ anatomical_primary_ids and conditional_primary_ids <@ anatomical_primary_ids),
  check (not (array['M15','M16'] && (effective_primary_ids || effective_secondary_ids || conditional_primary_ids || conditional_secondary_ids)))
);

create table catalogue_v22.associations (
  profile_id text not null references catalogue_v22.profiles(id),
  muscle_id varchar(10) not null references public.muscles(id),
  visual_role text not null check (visual_role in ('primary','secondary')),
  target_priority boolean not null,
  relative_importance text not null check (relative_importance in ('dominant','strong','moderate','low','not_applicable')),
  exposure_policy text not null check (exposure_policy in (
    'effective_dose','conditional_dose','preparation_dose','target_only',
    'functional_only','regional_only','unqualified'
  )),
  primary key (profile_id,muscle_id),
  check (not target_priority or visual_role='primary'),
  check (muscle_id not in ('M15','M16') or exposure_policy='functional_only')
);

alter table catalogue_v22.profiles enable row level security;
alter table catalogue_v22.associations enable row level security;
revoke all on catalogue_v22.profiles,catalogue_v22.associations from public, anon, authenticated;
grant select on catalogue_v22.profiles,catalogue_v22.associations to authenticated, service_role;
create policy qualified_profiles on catalogue_v22.profiles for select to authenticated
  using ((select catalogue_v22.active_at()) and review_status <> 'BLOCKED_EXPLICIT');
create policy qualified_associations on catalogue_v22.associations for select to authenticated
  using (exists(select 1 from catalogue_v22.profiles p where p.id=profile_id));

-- Fiches use the anatomical role. No profile or date supplied by the caller
-- can activate the dataset. Existing exercise links remain the fallback.
create function public.catalogue_exercise_muscles_v22(p_exercise_id text,p_routine boolean default false)
returns table(muscle_id text,priority text)
language sql stable set search_path = '' as $$
  with selected_profile as materialized (
    select p.id from catalogue_v22.profiles p
    where p.id=p_exercise_id and (p.routine_exercise_id is not null)=p_routine
      and p.review_status<>'BLOCKED_EXPLICIT' and catalogue_v22.active_at()
  )
  select a.muscle_id::text,a.visual_role from selected_profile p
  join catalogue_v22.associations a on a.profile_id=p.id
  union all
  select em.muscle_id::text,em.priority::text from public.exercise_muscles em
  where not p_routine and em.exercise_id=p_exercise_id and not exists(select 1 from selected_profile);
$$;
revoke all on function public.catalogue_exercise_muscles_v22(text,boolean) from public, anon;
grant execute on function public.catalogue_exercise_muscles_v22(text,boolean) to authenticated, service_role;
