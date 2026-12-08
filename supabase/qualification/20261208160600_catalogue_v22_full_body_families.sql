-- C2 compares muscles that contribute to local loading. C4 can prefer a
-- different movement family at the same regional balance and existing quality floor.
create function catalogue_v22.wod_family_repeat_count(p_exercises jsonb)
returns integer language sql stable set search_path = '' as $$
  select (count(*)-count(distinct e.exercise_family))::integer
  from jsonb_array_elements(coalesce(p_exercises,'[]'::jsonb)) x
  join public.exercises e on e.id=coalesce(x->>'exercise_id',x->>'id')
  where nullif(e.exercise_family,'') is not null;
$$;
revoke all on function catalogue_v22.wod_family_repeat_count(jsonb) from public, anon;
grant execute on function catalogue_v22.wod_family_repeat_count(jsonb) to authenticated, service_role;

do $v22_families$
declare
  consumer record;
  original text;
  updated text;
begin
  for consumer in select * from (values
    ('public.simulate_session_engine_c2_raw(uuid,text,integer,text,text,text,text[],jsonb,integer,text,integer)','bb44bbd9454b5ae40d0dac66d4030bd5'),
    ('public.simulate_session_engine_c2_raw_mechanic_policy_shadow_v1(uuid,text,integer,text,text,text,text[],jsonb,integer,text,integer)','7309294d2c074fa3801b43727df5bb12'),
    ('public.c4_apply_full_body_balance_v1(uuid,jsonb,text,integer,text,text,text,text[],jsonb,integer,text,integer,text)','0a3e8c257869d0f76817a45c4630e0a5')
  ) as patches(signature,expected_hash) loop
    original:=pg_get_functiondef(consumer.signature::regprocedure);
    if md5(original)<>consumer.expected_hash
       or not exists(select 1 from ugerod_private.catalogue_v22_function_backups b
                     where b.signature=consumer.signature and b.installed_hash=consumer.expected_hash) then
      raise exception 'La référence de % a changé',consumer.signature;
    end if;

    if consumer.signature like 'public.simulate_session_engine_c2_raw%' then
      updated:=replace(original,$old$                   from catalogue_v22.anatomical_links em
                   where em.exercise_id=cp.exercise_id and em.priority='primary'$old$,
        $new$                   from catalogue_v22.exposure_links(cp.exercise_id,statement_timestamp()) em
                   where em.priority='primary'$new$);
    else
      updated:=replace(original,$old$  v_pass integer;$old$,$new$  v_pass integer;
  v_regional_passes integer;
  v_consider_families boolean:=false;
  v_initial_repeats integer:=0;
  v_current_repeats integer:=0;
  v_after_repeats integer:=0;
  v_best_repeats integer:=0;$new$);
      updated:=replace(updated,$old$  for v_pass in 1..least(3,jsonb_array_length(coalesce(v_candidate->'exercises','[]'::jsonb))) loop
    v_best:=null; v_best_fit:=null;$old$,$new$  v_consider_families:=catalogue_v22.active_at();
  if v_consider_families then
    v_initial_repeats:=catalogue_v22.wod_family_repeat_count(v_candidate->'exercises');
    v_current_repeats:=v_initial_repeats;
  end if;
  v_regional_passes:=least(3,jsonb_array_length(coalesce(v_candidate->'exercises','[]'::jsonb)));
  for v_pass in 1..(v_regional_passes + case when v_consider_families then 1 else 0 end) loop
    exit when v_pass>v_regional_passes and (
      v_current_repeats=0 or (v_current_exposure->>'missing_count')::int>0
    );
    v_best:=null; v_best_fit:=null;$new$);
      updated:=replace(updated,$old$    ), scored as (
      select a.*,public.c4_full_body_exposure_v1($old$,$new$    ), scored as materialized (
      select a.*,
        case when v_consider_families then catalogue_v22.wod_family_repeat_count(a.alt_exercises) else 0 end as family_repeats,
        public.c4_full_body_exposure_v1($new$);
      updated:=replace(updated,$old$      where pattern_rank<=2 and ((exposure->>'missing_count')::integer<(v_current_exposure->>'missing_count')::integer
         or ((exposure->>'missing_count')::integer=(v_current_exposure->>'missing_count')::integer
             and (exposure->>'imbalance')::numeric<(v_current_exposure->>'imbalance')::numeric-0.0001))
      order by (exposure->>'missing_count')::integer,(exposure->>'imbalance')::numeric,
        (cp->>'candidate_score')::numeric desc,cp->>'exercise_id',slot$old$,$new$      where pattern_rank<=2 and (
        (v_pass<=v_regional_passes and (
          (exposure->>'missing_count')::integer<(v_current_exposure->>'missing_count')::integer
          or ((exposure->>'missing_count')::integer=(v_current_exposure->>'missing_count')::integer
              and (exposure->>'imbalance')::numeric<(v_current_exposure->>'imbalance')::numeric-0.0001)
        ))
        or (v_consider_families and family_repeats<v_current_repeats
            and (exposure->>'missing_count')::integer=(v_current_exposure->>'missing_count')::integer
            and abs((exposure->>'imbalance')::numeric-(v_current_exposure->>'imbalance')::numeric)<0.0001)
      )
      order by (exposure->>'missing_count')::integer,(exposure->>'imbalance')::numeric,
        family_repeats,(cp->>'candidate_score')::numeric desc,cp->>'exercise_id',slot$new$);
      updated:=replace(updated,$old$      if (v_after->>'missing_count')::integer>(v_current_exposure->>'missing_count')::integer
         or ((v_after->>'missing_count')::integer=(v_current_exposure->>'missing_count')::integer
             and (v_after->>'imbalance')::numeric>=(v_current_exposure->>'imbalance')::numeric-0.0001) then continue; end if;$old$,
        $new$      v_after_repeats:=case when v_consider_families
        then catalogue_v22.wod_family_repeat_count(v_alt_candidate->'exercises') else 0 end;
      if not (
        (v_pass<=v_regional_passes and (
          (v_after->>'missing_count')::integer<(v_current_exposure->>'missing_count')::integer
          or ((v_after->>'missing_count')::integer=(v_current_exposure->>'missing_count')::integer
              and (v_after->>'imbalance')::numeric<(v_current_exposure->>'imbalance')::numeric-0.0001)
        ))
        or (v_consider_families and v_after_repeats<v_current_repeats
            and (v_after->>'missing_count')::integer=(v_current_exposure->>'missing_count')::integer
            and abs((v_after->>'imbalance')::numeric-(v_current_exposure->>'imbalance')::numeric)<0.0001
            and v_fit-coalesce((v_candidate#>>'{c4_final,whole_wod_metrics,whole_wod_fit}')::numeric,0)>=v_floor)
      ) then continue; end if;$new$);
      updated:=replace(updated,$old$             and abs((v_after->>'imbalance')::numeric-(v_best_exposure->>'imbalance')::numeric)<0.0001 and v_fit>v_best_fit) then$old$,
        $new$             and (not v_consider_families or v_after->>'missing_count'=v_best_exposure->>'missing_count')
             and abs((v_after->>'imbalance')::numeric-(v_best_exposure->>'imbalance')::numeric)<0.0001
             and (v_after_repeats<v_best_repeats or (v_after_repeats=v_best_repeats and v_fit>v_best_fit))) then$new$);
      updated:=replace(updated,$old$        v_best_exposure:=v_after; v_best_fit:=v_fit;$old$,
        $new$        v_best_exposure:=v_after; v_best_fit:=v_fit; v_best_repeats:=v_after_repeats;$new$);
      updated:=replace(updated,$old$    v_candidate:=v_best; v_current_exposure:=v_best_exposure;$old$,
        $new$    v_candidate:=v_best; v_current_exposure:=v_best_exposure; v_current_repeats:=v_best_repeats;$new$);
      updated:=replace(updated,$old$    'skill_preserved',true,'signature_tabata_preserved',true,'hard_gates_preserved',true
  ),true);$old$,$new$    'skill_preserved',true,'signature_tabata_preserved',true,'hard_gates_preserved',true
  )||case when v_consider_families then jsonb_build_object(
    'wod_family_repeats_before',v_initial_repeats,'wod_family_repeats_after',v_current_repeats
  ) else '{}'::jsonb end,true);$new$);
    end if;

    if updated=original then raise exception 'Point de remplacement absent dans %',consumer.signature; end if;
    execute updated;
    update ugerod_private.catalogue_v22_function_backups b
    set installed_hash=md5(pg_get_functiondef(consumer.signature::regprocedure))
    where b.signature=consumer.signature;
  end loop;
end $v22_families$;
