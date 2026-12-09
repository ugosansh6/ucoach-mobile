-- Keep selection, anatomical presentation and dose exposure separate. The
-- current catalogue and historical outputs remain available before the gate.
create view catalogue_v22.anatomical_links with (security_invoker=true) as
with qualified as materialized (
  select p.id,p.exercise_id from catalogue_v22.profiles p
  where (select catalogue_v22.active_at()) and p.exercise_id is not null and p.review_status<>'BLOCKED_EXPLICIT'
)
select em.exercise_id,em.muscle_id,em.priority
from public.exercise_muscles em where not exists(select 1 from qualified q where q.exercise_id=em.exercise_id)
union all
select q.exercise_id,a.muscle_id,a.visual_role::varchar(20) from qualified q
join catalogue_v22.associations a on a.profile_id=q.id;

create function catalogue_v22.exposure_links(
  p_exercise_id text,p_at timestamptz,p_conditional_dose boolean default false
) returns table(exercise_id text,muscle_id text,priority text)
language sql stable set search_path = '' as $$
  with profile as materialized (
    select p.effective_primary_ids,p.effective_secondary_ids,p.conditional_primary_ids,p.conditional_secondary_ids
    from catalogue_v22.profiles p where p.exercise_id=p_exercise_id
    and p.review_status<>'BLOCKED_EXPLICIT' and catalogue_v22.active_at(p_at)
  )
  select p_exercise_id,id,'primary' from profile p
  cross join lateral unnest(p.effective_primary_ids || case when p_conditional_dose then p.conditional_primary_ids else '{}'::text[] end) u(id)
  union all
  select p_exercise_id,id,'secondary' from profile p
  cross join lateral unnest(p.effective_secondary_ids || case when p_conditional_dose then p.conditional_secondary_ids else '{}'::text[] end) u(id)
  union all
  select em.exercise_id::text,em.muscle_id::text,em.priority::text from public.exercise_muscles em
  where em.exercise_id=p_exercise_id and not exists(select 1 from profile)
    and (not catalogue_v22.active_at(p_at) or em.muscle_id not in ('M15','M16'));
$$;

create function catalogue_v22.anatomical_links_at(p_exercise_id text,p_at timestamptz)
returns table(exercise_id text,muscle_id text,priority text)
language sql stable set search_path = '' as $$
  with profile as materialized (
    select p.id from catalogue_v22.profiles p where p.exercise_id=p_exercise_id
    and p.review_status<>'BLOCKED_EXPLICIT' and catalogue_v22.active_at(p_at)
  )
  select p_exercise_id,a.muscle_id::text,a.visual_role from profile p
  join catalogue_v22.associations a on a.profile_id=p.id
  union all
  select em.exercise_id::text,em.muscle_id::text,em.priority::text from public.exercise_muscles em
  where em.exercise_id=p_exercise_id and not exists(select 1 from profile);
$$;

create function catalogue_v22.report_target(p_exercise_id text,p_at timestamptz)
returns table(muscle_id text,muscle_name text,target_ids text[])
language sql stable set search_path = '' as $$
  with profile as materialized (
    select p.selection_target_ids ids from catalogue_v22.profiles p where p.exercise_id=p_exercise_id
      and p.review_status<>'BLOCKED_EXPLICIT' and catalogue_v22.active_at(p_at)
  )
  select m.id::text,m.name::text,p.ids from profile p
  left join public.muscles m on cardinality(p.ids)=1 and m.id=p.ids[1]
  union all
  select l.id,l.name,null::text[] from (
    select em.muscle_id::text id,m.name::text
    from public.exercise_muscles em join public.muscles m on m.id=em.muscle_id
    where em.exercise_id=p_exercise_id and lower(coalesce(em.priority,''))='primary'
      and not exists(select 1 from profile) and not catalogue_v22.active_at(p_at)
    order by em.muscle_id limit 1
  ) l
  union all
  select case when count(*)=1 then min(em.muscle_id)::text end,
         case when count(*)=1 then min(m.name)::text end,
         array_agg(em.muscle_id::text order by em.muscle_id)
  from public.exercise_muscles em join public.muscles m on m.id=em.muscle_id
  where em.exercise_id=p_exercise_id and lower(coalesce(em.priority,''))='primary'
    and not exists(select 1 from profile) and catalogue_v22.active_at(p_at)
  having count(*)>0;
$$;

do $legacy$
declare definition text;
begin
  definition := pg_get_functiondef('public.c4_wod_primary_muscle_concentration_v1(jsonb)'::regprocedure);
  if md5(definition)<>'221f5dd577e47512ea3253a68fbeb5b1' then
    raise exception 'La référence du diagnostic musculaire C4 a changé';
  end if;
  execute replace(definition,'FUNCTION public.c4_wod_primary_muscle_concentration_v1(',
                             'FUNCTION catalogue_v22.legacy_concentration(');
end $legacy$;

create function catalogue_v22.concentration(p_exercises jsonb,p_at timestamptz)
returns jsonb language plpgsql stable set search_path = '' as $$
declare result jsonb;
begin
  if not catalogue_v22.active_at(p_at) then
    return catalogue_v22.legacy_concentration(p_exercises);
  end if;
  with items as materialized (
    select ord::int position,coalesce(x->>'exercise_id',x->>'id') exercise_id,
      case when x ? 'has_realized_dose' then x->'has_realized_dose'='true'::jsonb
        else exists (
          select 1 from jsonb_each(case when jsonb_typeof(x->'prescription')='object' then x->'prescription' else '{}'::jsonb end) d(key,value)
          where d.key in ('execution_target_reps','execution_target_duration_seconds','execution_target_distance_meters',
            'reps_min','reps_max','duration_seconds_min','duration_seconds_max','distance_meters_min','distance_meters_max')
            and case when jsonb_typeof(d.value)='number' then (d.value#>>'{}')::numeric>0 else false end
        ) end has_dose
    from jsonb_array_elements(case when jsonb_typeof(p_exercises)='array' then p_exercises else '[]'::jsonb end)
      with ordinality z(x,ord)
  ), exposures as materialized (
    select i.position,e.muscle_id,m.name muscle_name
    from items i cross join lateral catalogue_v22.exposure_links(i.exercise_id,p_at,i.has_dose) e
    join public.muscles m on m.id=e.muscle_id and m.local_fatigue_eligible
    where e.priority='primary' and e.muscle_id not in ('M15','M16')
  ), counts as (
    select muscle_id,max(muscle_name) muscle_name,count(*)::int occurrences from exposures group by muscle_id
  ), ranked as (
    select *,dense_rank() over(order by occurrences desc) rank from counts
  ), dominant as (
    select coalesce(max(occurrences),0) occurrences,
           coalesce(array_agg(muscle_id order by muscle_id),'{}'::text[]) ids,
           case when count(*)=1 then max(muscle_name) end muscle_name
    from ranked where rank=1
  ), runs as (
    select muscle_id,position-row_number() over(partition by muscle_id order by position) consecutive_group from exposures
  ), summary as (
    select (select count(*)::int from items) total, d.*,
      coalesce((select max(n) from (select count(*)::int n from runs group by muscle_id,consecutive_group) q),0) max_run,
      coalesce((p.config#>>'{local_fatigue_complement,primary_muscle_repeat_trigger}')::int,3) trigger_count,
      coalesce((p.config#>>'{local_fatigue_complement,max_primary_muscle_share}')::numeric,0.60) max_share,
      coalesce((p.config#>>'{local_fatigue_complement,max_consecutive_same_primary}')::int,2) max_allowed_consecutive
    from dominant d left join public.session_engine_policy p on p.policy_key='c4-final-default'
  )
  select jsonb_build_object(
    'version','local-fatigue-multi-primary-v22',
    'status',case when total>=3 and ((occurrences>=trigger_count and occurrences::numeric/nullif(total,0)>=max_share)
      or max_run>max_allowed_consecutive) then 'SOFT_OVERCONCENTRATION' else 'WITHIN_BUDGET' end,
    'total_exercises',total,'dominant_count',occurrences,
    'dominant_share',coalesce(round(occurrences::numeric/nullif(total,0),4),0),
    'dominant_primary_muscle_ids',ids,
    'dominant_primary_muscle_id',case when cardinality(ids)=1 then ids[1] end,
    'dominant_primary_muscle',muscle_name,'max_consecutive_same_primary',max_run,'soft_guard_only',true,
    'sequence',coalesce((select jsonb_agg(jsonb_build_object(
        'position',i.position,'exercise_id',i.exercise_id,
        'primary_muscle_id',t.muscle_id,'primary_muscle',t.muscle_name,
        'selection_target_ids',coalesce(t.target_ids,'{}'::text[]),
        'local_primary_exposure_ids',coalesce((select array_agg(e.muscle_id order by e.muscle_id) from exposures e where e.position=i.position),'{}'::text[])
      ) order by i.position) from items i left join lateral catalogue_v22.report_target(i.exercise_id,p_at) t on true),'[]'::jsonb)
  ) into result from summary;
  return result;
end $$;

revoke all on catalogue_v22.anatomical_links from public, anon;
grant select on catalogue_v22.anatomical_links to authenticated, service_role;
create function public.catalogue_exercise_back_links_v22(p_exercise_ids text[])
returns table(exercise_id text,muscle_id text)
language sql stable set search_path = '' as $$
  select em.exercise_id::text,em.muscle_id::text
  from catalogue_v22.anatomical_links em
  where em.exercise_id=any(p_exercise_ids) and em.priority='primary' and em.muscle_id in ('M02','M12','M13');
$$;
revoke all on function public.catalogue_exercise_back_links_v22(text[]) from public, anon;
grant execute on function public.catalogue_exercise_back_links_v22(text[]) to authenticated, service_role;
revoke all on function catalogue_v22.exposure_links(text,timestamptz,boolean),catalogue_v22.anatomical_links_at(text,timestamptz),
  catalogue_v22.report_target(text,timestamptz),catalogue_v22.legacy_concentration(jsonb),
  catalogue_v22.concentration(jsonb,timestamptz) from public, anon;
grant execute on function catalogue_v22.exposure_links(text,timestamptz,boolean),catalogue_v22.anatomical_links_at(text,timestamptz),
  catalogue_v22.report_target(text,timestamptz),catalogue_v22.legacy_concentration(jsonb),
  catalogue_v22.concentration(jsonb,timestamptz) to authenticated, service_role;

-- Compare actual installed signatures at each revision. The reverse script
-- only restores definitions with the hash installed by this qualification.
create function pg_temp.install_catalogue_v22_consumer(p_signature text,p_new text,p_expected_hash text)
returns void language plpgsql as $$
declare old_sql text:=pg_get_functiondef(p_signature::regprocedure);
begin
  if md5(old_sql)<>p_expected_hash then raise exception 'La définition de référence de % a changé',p_signature; end if;
  if p_new=old_sql or p_new is null then raise exception 'Contrat V2.2 introuvable pour %',p_signature; end if;
  execute p_new;
  insert into ugerod_private.catalogue_v22_function_backups(signature,phase,original_sql,installed_hash)
    values(p_signature,'profils',old_sql,md5(pg_get_functiondef(p_signature::regprocedure)));
end $$;

do $engine$
declare
  signature text;
  original text;
  updated text;
  consumer record;
begin
  for consumer in select * from (values
    ('public.c2_candidate_pool_v2(uuid,text,integer,text,text,text,text[],jsonb,text,integer,text,integer,text,text,text)','9110162afa0b2958b6c51b8d80e94de9'),
    ('public.c4_candidate_quality_gate_v2(jsonb,text,text,text,text[],jsonb,integer,text)','315b977b4f64440672796baa64ac6c30'),
    ('public.c4_apply_skill_path_v2(uuid,jsonb,text[],jsonb,text,integer,text,text)','f95440e9729da7264e8af920d923fdf1'),
    ('public.c4_warmup_candidate_for_target_v1(uuid,text,text,text[],text[],text[],jsonb,integer)','1b75d6a331c164a4d09048c883a02e98'),
    ('public.simulate_session_engine_c2_raw(uuid,text,integer,text,text,text,text[],jsonb,integer,text,integer)','a298160a7a3f856e8dcbd5b37ad959e0'),
    ('public.simulate_session_engine_c2_raw_mechanic_policy_shadow_v1(uuid,text,integer,text,text,text,text[],jsonb,integer,text,integer)','f698c12bdfa88316fbf97aacc7113268')
  ) as patches(signature,original_hash) loop
    signature:=consumer.signature;
    original:=pg_get_functiondef(signature::regprocedure);
    updated:=replace(original,'public.exercise_muscles','catalogue_v22.anatomical_links');
    if signature like 'public.c2_candidate_pool_v2(%' then
      updated:=replace(updated,$old$order by
  s.adjusted_score desc,
  s.legacy_position,$old$, $new$order by
  s.adjusted_score desc,
  case when p_target_region='Back' and (select catalogue_v22.active_at()) then coalesce((
    select case when p.selection_target_ids && array['M02','M12','M13'] then 0 else 1 end
    from catalogue_v22.profiles p where p.exercise_id=s.exercise_id and p.review_status<>'BLOCKED_EXPLICIT'
  ),1) end,
  s.legacy_position,$new$);
    end if;
    perform pg_temp.install_catalogue_v22_consumer(signature,updated,consumer.original_hash);
  end loop;

  signature:='public.c4_wod_primary_muscle_concentration_v1(jsonb)';
  original:=pg_get_functiondef(signature::regprocedure);
  updated:=split_part(original,'AS $function$',1)
    || $body$AS $function$ select catalogue_v22.concentration(p_exercises,statement_timestamp()); $function$;$body$;
  perform pg_temp.install_catalogue_v22_consumer(signature,updated,'221f5dd577e47512ea3253a68fbeb5b1');

  signature:='public.c3_unit_estimate(text,jsonb,text)';
  original:=pg_get_functiondef(signature::regprocedure);
  updated:=replace(original, $old$  select id,prescription_type,tracking_modes,movement_side,fatigue_score,transition_cost,technical_complexity,movement_pattern,exercise_family,body_region
  into e from public.exercises where id=p_exercise_id;$old$, $new$
  select ex.id,ex.prescription_type,ex.tracking_modes,ex.movement_side,ex.fatigue_score,ex.transition_cost,
    ex.technical_complexity,ex.movement_pattern,ex.exercise_family,ex.body_region,
    p.effective_primary_ids,p.conditional_primary_ids,(select catalogue_v22.active_at()) as using_v22
  into e from public.exercises ex
  left join catalogue_v22.profiles p on p.exercise_id=ex.id
    and p.review_status<>'BLOCKED_EXPLICIT' and (select catalogue_v22.active_at())
  where ex.id=p_exercise_id;$new$);
  updated:=replace(updated,$old$  select coalesce(array_agg(em.muscle_id order by em.muscle_id),'{}'::text[])
  into v_primary_muscles
  from public.exercise_muscles em
  where em.exercise_id=p_exercise_id and em.priority='primary';$old$,$new$  if e.effective_primary_ids is not null then
    v_primary_muscles := e.effective_primary_ids;
    if cardinality(e.conditional_primary_ids)>0
      and (coalesce(v_reps_total,0)>0 or coalesce(v_duration,0)>0 or coalesce(v_distance,0)>0) then
      select array_agg(id order by id) into v_primary_muscles
      from unnest(e.effective_primary_ids || e.conditional_primary_ids) ids(id);
    end if;
  else
    select coalesce(array_agg(em.muscle_id order by em.muscle_id),'{}'::text[])
    into v_primary_muscles
    from public.exercise_muscles em
    where em.exercise_id=p_exercise_id and em.priority='primary'
      and (not e.using_v22 or em.muscle_id not in ('M15','M16'));
  end if;$new$);
  perform pg_temp.install_catalogue_v22_consumer(signature,updated,'97077aa06a9f6da236bfee6911ca7e5e');

  signature:='public.progression_session_learning_snapshot_v1(uuid)';
  original:=pg_get_functiondef(signature::regprocedure);
  updated:=replace(original,'  v_user_id uuid;', $new$  v_user_id uuid;
  v_catalogue_at timestamptz;$new$);
  updated:=replace(updated,$old$    ws.actual_protocol_outcome_json
  into$old$,$new$    ws.actual_protocol_outcome_json,
    coalesce(ws.started_at,ws.created_at)
  into$new$);
  updated:=replace(updated,$old$    v_protocol
  from$old$,$new$    v_protocol,
    v_catalogue_at
  from$new$);
  updated:=replace(updated,$old$    and lower(coalesce(wse.block_key, '')) = 'wod';$old$,
    $new$    and lower(coalesce(wse.block_key, '')) = 'wod'
    and (not catalogue_v22.active_at(v_catalogue_at) or wse.user_execution_status='completed');$new$);
  updated:=replace(updated,'public.c4_wod_primary_muscle_concentration_v1(v_wod_exercises)',
    'catalogue_v22.concentration(v_wod_exercises,v_catalogue_at)');
  updated:=replace(updated,$old$jsonb_build_object('exercise_id', wse.exercise_id)$old$,$new$jsonb_build_object('exercise_id', wse.exercise_id,
      'has_realized_dose', wse.user_execution_status='completed'
        and (coalesce(wse.reps_completed,0)>0 or coalesce(wse.duration_seconds,0)>0 or coalesce(wse.distance_meters,0)>0))$new$);
  updated:=replace(updated,'''primary_muscle'', q.primary_muscle,','''primary_muscle'', q.primary_muscle, ''priority_muscle_ids'',q.priority_muscle_ids,');
  updated:=replace(updated,'pm.muscle_name as primary_muscle,','pm.muscle_name as primary_muscle, pm.target_ids as priority_muscle_ids,');
  updated:=replace(updated,$old$    left join lateral (
      select em.muscle_id, m.name as muscle_name
      from public.exercise_muscles em
      join public.muscles m on m.id = em.muscle_id
      where em.exercise_id = el.exercise_id
        and lower(coalesce(em.priority, '')) = 'primary'
      order by em.muscle_id
      limit 1
    ) pm on true$old$,$new$    left join lateral catalogue_v22.report_target(el.exercise_id,v_catalogue_at) pm on true$new$);
  updated:=replace(updated,$old$          'exercise_matches_dominant_muscle', q.primary_muscle_id = (v_concentration->>'dominant_primary_muscle_id')$old$,
    $new$          'dominant_primary_muscle_ids',v_concentration->'dominant_primary_muscle_ids',
          'exercise_matches_dominant_muscle', case when v_concentration ? 'dominant_primary_muscle_ids'
            then exists(select 1 from jsonb_array_elements(v_concentration->'sequence') local_item
              where local_item->>'exercise_id'=q.exercise_id and
                exists(select 1 from jsonb_array_elements_text(local_item->'local_primary_exposure_ids') as m(id)
                  where (v_concentration->'dominant_primary_muscle_ids') ? m.id))
            else q.primary_muscle_id = (v_concentration->>'dominant_primary_muscle_id') end$new$);
  perform pg_temp.install_catalogue_v22_consumer(signature,updated,'3d3c19a12cfcc4a333ec995b63b3fd51');

  signature:='public.w3_longitudinal_exposure_shadow_v1(uuid,date,integer)';
  original:=pg_get_functiondef(signature::regprocedure);
  updated:=replace(original,$old$    select ws.id session_id,wse.id session_exercise_id,wse.exercise_id
    from public.workout_sessions ws$old$,$new$    select ws.id session_id,wse.id session_exercise_id,wse.exercise_id,
           coalesce(ws.started_at,ws.created_at) catalogue_at,
           (coalesce(wse.reps_completed,0)>0 or coalesce(wse.duration_seconds,0)>0 or coalesce(wse.distance_meters,0)>0) has_dose
    from public.workout_sessions ws$new$);
  updated:=replace(updated,'join public.exercise_muscles em on em.exercise_id=r.exercise_id',
    'cross join lateral catalogue_v22.exposure_links(r.exercise_id,r.catalogue_at,r.has_dose) em');
  updated:=replace(updated,$old$    select ws.id,coalesce(ws.started_local_date,ws.generation_local_date,ws.completed_at::date,ws.created_at::date) session_date
    from public.workout_sessions ws$old$,$new$    select ws.id,coalesce(ws.started_local_date,ws.generation_local_date,ws.completed_at::date,ws.created_at::date) session_date,
      coalesce(ws.started_at,ws.created_at) catalogue_at
    from public.workout_sessions ws$new$);
  updated:=replace(updated,$old$      public.c4_wod_primary_muscle_concentration_v1(coalesce((
        select jsonb_agg(jsonb_build_object('exercise_id',wse.exercise_id) order by wse.position)$old$,
    $new$      catalogue_v22.concentration(coalesce((
        select jsonb_agg(jsonb_build_object('exercise_id',wse.exercise_id,'has_realized_dose',
          coalesce(wse.reps_completed,0)>0 or coalesce(wse.duration_seconds,0)>0 or coalesce(wse.distance_meters,0)>0) order by wse.position)$new$);
  updated:=replace(updated,$old$      ),'[]'::jsonb)) diagnostic$old$,$new$      ),'[]'::jsonb),rs.catalogue_at) diagnostic$new$);
  perform pg_temp.install_catalogue_v22_consumer(signature,updated,'226c663834f17e37649590831d264dd3');

  signature:='public.w4_performance_context_v1(bigint)';
  original:=pg_get_functiondef(signature::regprocedure);
  updated:=replace(original,'  v_dominant_muscle jsonb := null;', $new$  v_dominant_muscle jsonb := null;
  v_dominant_muscles jsonb;$new$);
  updated:=replace(updated,'from public.exercise_muscles em',
    'from catalogue_v22.anatomical_links_at(v_log.exercise_id,coalesce(v_session.started_at,v_session.created_at,v_log.created_at)) em');
  updated:=replace(updated,$old$'local_fatigue_eligible', coalesce(m.local_fatigue_eligible, false)$old$,
    $new$'local_fatigue_eligible', coalesce(m.local_fatigue_eligible, false) and (
          not catalogue_v22.active_at(coalesce(v_session.started_at,v_session.created_at,v_log.created_at))
          or exists(select 1 from catalogue_v22.exposure_links(v_log.exercise_id,
            coalesce(v_session.started_at,v_session.created_at,v_log.created_at),
            coalesce(v_log.reps_completed,0)>0 or coalesce(v_log.duration_seconds,0)>0 or coalesce(v_log.distance_meters,0)>0
          ) a where a.muscle_id=m.id)
        )$new$);
  updated:=replace(updated,'from public.exercise_muscles cur', $new$from catalogue_v22.exposure_links(
        v_log.exercise_id,coalesce(v_session.started_at,v_session.created_at,v_log.created_at),
        coalesce(v_log.reps_completed,0)>0 or coalesce(v_log.duration_seconds,0)>0 or coalesce(v_log.distance_meters,0)>0
      ) cur$new$);
  updated:=replace(updated,$old$join public.exercise_muscles prev
        on prev.muscle_id = cur.muscle_id
       and prev.exercise_id = v_prev_exercise_id$old$,$new$join catalogue_v22.exposure_links(v_prev_exercise_id,
        coalesce(v_session.started_at,v_session.created_at,v_log.created_at),exists(
          select 1 from public.workout_session_exercises se
          where se.session_id=v_wse.session_id and se.block_key=v_wse.block_key and se.position=v_prev_position
            and se.user_execution_status='completed'
            and (coalesce(se.reps_completed,0)>0 or coalesce(se.duration_seconds,0)>0 or coalesce(se.distance_meters,0)>0)
        )) prev on prev.muscle_id = cur.muscle_id$new$);
  updated:=replace(updated,$old$join public.exercise_muscles prev
        on prev.muscle_id = cur.muscle_id
       and prev.exercise_id = v_wrap_exercise_id$old$,$new$join catalogue_v22.exposure_links(v_wrap_exercise_id,
        coalesce(v_session.started_at,v_session.created_at,v_log.created_at),exists(
          select 1 from public.workout_session_exercises se
          where se.session_id=v_wse.session_id and se.block_key=v_wse.block_key and se.position=v_wrap_position
            and se.user_execution_status='completed'
            and (coalesce(se.reps_completed,0)>0 or coalesce(se.duration_seconds,0)>0 or coalesce(se.distance_meters,0)>0)
        )) prev on prev.muscle_id = cur.muscle_id$new$);
  updated:=replace(updated,$old$    select elem
      into v_dominant_muscle
    from jsonb_array_elements(v_wod_muscle_ledger) elem
    order by coalesce((elem ->> 'share')::numeric, -1) desc
    limit 1;$old$,$new$    if catalogue_v22.active_at(coalesce(v_session.started_at,v_session.created_at,v_log.created_at)) then
      select coalesce(jsonb_agg(elem order by elem->>'muscle_id'),'[]'::jsonb) into v_dominant_muscles
      from (
        select elem,dense_rank() over(order by coalesce((elem->>'share')::numeric,-1) desc) share_rank
        from jsonb_array_elements(v_wod_muscle_ledger) elem
      ) ranked where share_rank=1;
      if jsonb_array_length(v_dominant_muscles)=1 then v_dominant_muscle:=v_dominant_muscles->0; end if;
    else
      select elem into v_dominant_muscle
      from jsonb_array_elements(v_wod_muscle_ledger) elem
      order by coalesce((elem->>'share')::numeric,-1) desc
      limit 1;
    end if;$new$);
  updated:=replace(updated,'v_dominant_muscle is not null',
    '(v_dominant_muscle is not null or coalesce(jsonb_array_length(v_dominant_muscles),0)>0)');
  updated:=replace(updated,$old$      'catalog_primary_muscles', v_primary_muscles
    ),$old$,$new$      'catalog_primary_muscles', v_primary_muscles
    ) || case when v_dominant_muscles is null then '{}'::jsonb
       else jsonb_build_object('dominant_primary_muscle_exposures',v_dominant_muscles) end,$new$);
  perform pg_temp.install_catalogue_v22_consumer(signature,updated,'c60ee9f00dce11638c9bea805bea3667');
end $engine$;
