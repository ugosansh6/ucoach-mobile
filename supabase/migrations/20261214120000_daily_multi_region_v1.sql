-- Daily multizone generation. Changes functions and grants only.
-- Existing generators remain the authority for safety, protocols and persistence.
-- Managed PostgreSQL permits set_config in the body but rejects an unknown
-- custom parameter in CREATE FUNCTION SET for a non-superuser migration role.
-- Each entrypoint restores its transaction-local context before returning.

create or replace function public.daily_multi_region_normalize_v1(p_regions text[])
returns text[] language plpgsql immutable security invoker
set search_path to public, pg_temp as $fn$
declare r text[];
begin
  if exists(select 1 from unnest(coalesce(p_regions,'{}'::text[])) x(region)
    where region is null or region not in ('Upper','Back','Lower','Core','Full Body')) then
    raise exception 'INVALID_DAILY_REGION' using errcode='22023';
  end if;
  select coalesce(array_agg(region order by ord),'{}'::text[]) into r
    from unnest(array['Upper','Back','Lower','Core','Full Body']) with ordinality m(region,ord)
    where region=any(coalesce(p_regions,'{}'::text[]));
  if 'Full Body'=any(r) and cardinality(r)>1 then
    raise exception 'FULL_BODY_IS_EXCLUSIVE' using errcode='22023';
  end if;
  return r;
end;
$fn$;

create or replace function public.daily_exercise_regions_v1(p_exercise_id text)
returns text[] language sql stable security invoker
set search_path to public, pg_temp as $fn$
  select coalesce(array_agg(distinct map.region order by map.region),'{}'::text[])
  from catalogue_v22.anatomical_links a
  join (values ('Upper','M01'),('Upper','M03'),('Upper','M04'),('Upper','M05'),('Upper','M17'),('Back','M02'),('Back','M12'),('Back','M13'),('Lower','M06'),('Lower','M07'),('Lower','M08'),('Lower','M09'),('Lower','M14'),('Lower','M18'),('Lower','M19'),('Core','M10'),('Core','M11'),('Core','M12')) map(region,muscle_id) on map.muscle_id=a.muscle_id
  where a.exercise_id=p_exercise_id and a.priority='primary';
$fn$;

create or replace function public.daily_multi_region_candidate_pool_v1(
  p_user_id uuid,p_focus text,p_duration_minutes integer,p_readiness text,
  p_preferred_regions text[],p_progression_intent text,p_zone_terms text[],
  p_inventory jsonb,p_usable_for text,p_max_complexity integer,p_max_difficulty text,p_limit integer
)
returns table(exercise_id text, exercise_name text, movement_pattern text, exercise_family text,
  body_region text,candidate_score numeric,score_components jsonb,stimulus_proxy jsonb,prescription_simulation jsonb)
language sql stable security invoker set search_path to public, pg_temp as $fn$
  with requested as (
    select region from unnest(public.daily_multi_region_normalize_v1(p_preferred_regions)) r(region)
    where region<>'Full Body'
  ), eligible as materialized (
    -- Each requested zone keeps the existing scoring, pain/equipment/level/environment gates.
    -- No new dose or artificial score; only diversify the shortlist.
    select r.region,c.*,row_number() over(partition by r.region order by c.candidate_score desc,c.exercise_id) region_rank
    from requested r cross join lateral public.c2_candidate_pool(
      p_user_id,p_focus,p_duration_minutes,p_readiness,r.region,p_progression_intent,
      p_zone_terms,p_inventory,p_usable_for,p_max_complexity,p_max_difficulty,greatest(20,least(80,p_limit))
    ) c
    where r.region=any(public.daily_exercise_regions_v1(c.exercise_id))
  ), summary as (
    select e.exercise_id,min(e.region_rank) best_rank,array_agg(distinct e.region order by e.region) matched
    from eligible e group by e.exercise_id
  ), best as (
    select distinct on(e.exercise_id) e.* from eligible e
    order by e.exercise_id,e.candidate_score desc,e.region_rank,e.region
  )
  select b.exercise_id,b.exercise_name,b.movement_pattern,b.exercise_family,b.body_region,b.candidate_score,
    coalesce(b.score_components,'{}'::jsonb)||jsonb_build_object('daily_multi_region',jsonb_build_object(
      'matched_regions',to_jsonb(s.matched),'best_region_rank',s.best_rank,'original_score_preserved',true)),
    b.stimulus_proxy,b.prescription_simulation
  from best b join summary s on s.exercise_id=b.exercise_id
  order by s.best_rank,b.candidate_score desc,b.exercise_id
  limit greatest(1,least(80,p_limit));
$fn$;

create or replace function public.daily_multi_region_exposure_v1(p_blocks jsonb,p_preferred_regions text[])
returns jsonb language sql stable security invoker set search_path to public, pg_temp as $fn$
with recursive requested as (
  select region,ord::int from unnest(public.daily_multi_region_normalize_v1(p_preferred_regions)) with ordinality r(region,ord)
), work_items as materialized (
  select coalesce(ex->>'exercise_id',ex->>'id') exercise_id,
    greatest(0,coalesce(nullif(b->>'duration_minutes','')::numeric,0))
      / greatest(1,jsonb_array_length(coalesce(b->'exercises','[]'::jsonb))) minutes
  from jsonb_array_elements(coalesce(p_blocks,'[]'::jsonb)) b
  cross join lateral jsonb_array_elements(coalesce(b->'exercises','[]'::jsonb)) ex
  where lower(b->>'block_key') in ('skill','wod','strength','gym','street_gym')
), exercise_regions as materialized (
  select distinct w.exercise_id,region from work_items w
  cross join lateral unnest(public.daily_exercise_regions_v1(w.exercise_id)) r(region)
), links as materialized (
  select distinct w.exercise_id,r.region,r.ord
  from work_items w join exercise_regions e on e.exercise_id=w.exercise_id
  join requested r on r.region=e.region
  where w.exercise_id is not null
), assignments(step,used,covered) as (
  select 0,'{}'::text[],'{}'::text[]
  union all
  select a.step+1,case when option.exercise_id is null then a.used else array_append(a.used,option.exercise_id) end,
    case when option.exercise_id is null then a.covered else array_append(a.covered,r.region) end
  from assignments a join requested r on r.ord=a.step+1
  cross join lateral (
    select null::text exercise_id
    union all
    select l.exercise_id from links l where l.ord=r.ord and not(l.exercise_id=any(a.used))
  ) option
), best as (
  select covered from assignments where step=(select count(*) from requested)
  order by cardinality(covered) desc,covered,used limit 1
), minutes_by_region as (
  select r.region,coalesce(sum(w.minutes/nullif(n.region_count,0)),0) minutes
  from requested r left join links l on l.region=r.region
  left join work_items w on w.exercise_id=l.exercise_id
  left join (select exercise_id,count(*) region_count from links group by exercise_id) n on n.exercise_id=l.exercise_id
  group by r.region
), totals as (
  select coalesce(sum(minutes),0) total_minutes,
    coalesce(sum(minutes) filter(where not exists(select 1 from links l where l.exercise_id=work_items.exercise_id)),0) unmatched_minutes
  from work_items
)
select jsonb_build_object(
  'version','daily-multi-region-exposure-v1',
  'requested_regions',to_jsonb(public.daily_multi_region_normalize_v1(p_preferred_regions)),
  'covered_regions',to_jsonb(coalesce((select covered from best),'{}'::text[])),
  'missing_regions',coalesce((select jsonb_agg(region order by ord) from requested where not(region=any(coalesce((select covered from best),'{}'::text[])))),'[]'::jsonb),
  'missing_count',(select count(*) from requested)-cardinality(coalesce((select covered from best),'{}'::text[])),
  'regional_minutes',coalesce((select jsonb_object_agg(region,round(minutes,4)) from minutes_by_region),'{}'::jsonb),
  'unmatched_work_minutes',(select round(unmatched_minutes,4) from totals),
  'imbalance',coalesce((select (sum(power(m.minutes-(t.total_minutes-t.unmatched_minutes)/greatest(1,cardinality(public.daily_multi_region_normalize_v1(p_preferred_regions))),2))+power(t.unmatched_minutes,2))/nullif(power(t.total_minutes,2),0)
    from minutes_by_region m cross join totals t group by t.total_minutes,t.unmatched_minutes),0),
  'distinct_exercise_per_zone',true,'preparation_and_signature_tabata_counted',false,
  'semantics','time_exposure_proxy_not_physiological_load'
)
$fn$;

create or replace function public.daily_validate_multi_region_plan_v1(p_plan jsonb,p_preferred_regions text[])
returns jsonb language plpgsql stable security invoker set search_path to public, pg_temp as $fn$
declare r jsonb:=p_plan; regions text[]:=public.daily_multi_region_normalize_v1(p_preferred_regions); coverage jsonb;
begin
  if cardinality(regions)<2 or coalesce(r->>'status','')<>'READY' then return r; end if;
  coverage:=public.daily_multi_region_exposure_v1(r->'blocks',regions);
  r:=r||jsonb_build_object('architecture',coalesce(r->'architecture','{}'::jsonb)||
    jsonb_build_object('daily_multi_region_coverage',coverage));
  if (coverage->>'missing_count')::int>0 then
    return r||jsonb_build_object('status','NOT_READY','reason','DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE');
  end if;
  return r;
end;
$fn$;

-- WOD complement prototype based on live c4_apply_full_body_balance_v1 hash 58e786491583560f9fd7aebe87c5293f.
-- Call with neutral scalar for combinations; array is authoritative. Never substitute Full Body.
CREATE OR REPLACE FUNCTION public.c4_apply_daily_multi_region_balance_v1(p_user_id uuid, p_plan jsonb, p_focus text, p_duration_minutes integer, p_readiness text, p_target_region text, p_progression_intent text, p_zone_terms text[], p_inventory jsonb, p_max_complexity integer, p_max_difficulty text, p_candidate_count integer, p_policy_key text, p_preferred_regions text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  r jsonb:=p_plan;
  v_regions text[]:=public.daily_multi_region_normalize_v1(p_preferred_regions);
  v_intent text:=upper(coalesce(r#>>'{resolved_session_authority,resolved_session_intent}',r#>>'{authority_context,resolved_session_intent}',r#>>'{architecture,session_intent_v2,proposed_session_intent}','CLASSIC'));
  v_before jsonb;
  v_current_exposure jsonb;
  v_after jsonb;
  v_candidate jsonb:=r->'selected_candidate';
  v_original_fit numeric:=coalesce((v_candidate#>>'{c4_final,whole_wod_metrics,whole_wod_fit}')::numeric,0);
  v_floor numeric:=-2;
  v_wod jsonb;
  v_wod_minutes integer;
  v_mechanic text;
  v_pool jsonb;
  v_proposals jsonb;
  v_alt_exercises jsonb;
  v_alt_candidate jsonb;
  v_alt_blocks jsonb;
  v_gate jsonb;
  v_changed_block_guard jsonb;
  v_profile jsonb;
  v_other_ids text[];
  v_fit numeric;
  v_best jsonb;
  v_best_exposure jsonb;
  v_best_fit numeric;
  v_best_slot integer;
  v_best_old text;
  v_best_new text;
  v_moves jsonb:='[]'::jsonb;
  v_examined integer:=0;
  v_pass integer;
  v_regional_passes integer;
  v_consider_families boolean:=false;
  v_initial_repeats integer:=0;
  v_current_repeats integer:=0;
  v_after_repeats integer:=0;
  v_best_repeats integer:=0;
  rec record;
begin
  if p_user_id is null then raise exception 'User required'; end if;
  if auth.uid() is not null and auth.uid()<>p_user_id then raise exception 'Forbidden user'; end if;
  -- Explicit regional sessions keep their contract; skill priorities remain
  -- fixed while the WOD complements them, including on skill-development days.
  if coalesce(r->>'status','')<>'READY' or cardinality(v_regions)<2
     or v_intent not in ('CLASSIC','STRENGTH_QUALITY','CONSOLIDATE','SKILL_DEVELOPMENT','CONDITIONING') then return r; end if;

  select b into v_wod from jsonb_array_elements(coalesce(r->'blocks','[]'::jsonb)) b where b->>'block_key'='wod' limit 1;
  if v_wod is null or v_candidate is null then return r; end if;
  v_mechanic:=upper(coalesce(v_candidate->>'mechanic',''));
  v_wod_minutes:=coalesce(nullif(v_wod->>'duration_minutes','')::integer,10);
  -- Named/retest protocols must retain their exact identity.
  if coalesce((v_candidate#>>'{protocol_intelligence,selection_retest_candidate}')::boolean,false)
     or coalesce((v_candidate#>>'{protocol_intelligence,retest_required}')::boolean,false)
     or coalesce((r#>>'{architecture,protocol_retest,applied}')::boolean,false) then return r; end if;

  select coalesce(nullif(config#>>'{pattern_complement,quality_delta_floor}','')::numeric,-2)
    into v_floor from public.session_engine_policy where policy_key=p_policy_key;
  v_floor:=coalesce(v_floor,-2);
  v_before:=public.daily_multi_region_exposure_v1(r->'blocks',v_regions);
  v_current_exposure:=v_before;

  v_consider_families:=catalogue_v22.active_at();
  if v_consider_families then
    v_initial_repeats:=catalogue_v22.wod_family_repeat_count(v_candidate->'exercises');
    v_current_repeats:=v_initial_repeats;
  end if;
  -- Keep an already coherent compilation and its existing prescription.
  if (v_before->>'missing_count')::int=0
    and (v_before->>'unmatched_work_minutes')::numeric=0
    and v_initial_repeats=0 then
    return r;
  end if;

  -- Evaluate the expensive candidate pool once, then bound the compile search.
  select coalesce(jsonb_agg(to_jsonb(cp)),'[]'::jsonb) into v_pool
  from public.daily_multi_region_candidate_pool_v1(p_user_id,p_focus,p_duration_minutes,p_readiness,v_regions,
    p_progression_intent,p_zone_terms,p_inventory,catalogue_v23.work_block_role(),p_max_complexity,p_max_difficulty,80) cp;

  v_regional_passes:=least(4,greatest(cardinality(v_regions),jsonb_array_length(coalesce(v_candidate->'exercises','[]'::jsonb))));
  for v_pass in 1..(v_regional_passes + case when v_consider_families then 1 else 0 end) loop
    exit when v_pass>v_regional_passes and (
      v_current_repeats=0 or (v_current_exposure->>'missing_count')::int>0
    );
    v_best:=null; v_best_fit:=null;
    -- Rank by regional coverage first, then time distribution. Only the best
    -- twelve diverse changes are compiled; fit uses the existing quality floor.
    with slots as (
      select ex,ord::integer slot from jsonb_array_elements(v_candidate->'exercises') with ordinality x(ex,ord)
      union all select null::jsonb,jsonb_array_length(v_candidate->'exercises')+1
      where (v_current_exposure->>'missing_count')::int>0 and jsonb_array_length(v_candidate->'exercises')<3
    ), allowed_slots as materialized (
      select s.*, public.exercise_expand_functional_exclusions_v1(
        (select coalesce(array_agg(coalesce(ex->>'exercise_id',ex->>'id')),'{}'::text[])
         from jsonb_array_elements(v_candidate->'exercises') with ordinality z(ex,ord) where ord<>s.slot)
      ) as excluded_ids
      from slots s
    ), alternatives as (
      select s.slot,coalesce(s.ex->>'exercise_id',s.ex->>'id') old_id,cp,
        (select jsonb_agg(case when ord=s.slot then jsonb_build_object('exercise_id',cp->>'exercise_id') else ex end order by ord)
         from jsonb_array_elements(v_candidate->'exercises') with ordinality z(ex,ord))
        ||case when s.slot>jsonb_array_length(v_candidate->'exercises') then jsonb_build_array(jsonb_build_object('exercise_id',cp->>'exercise_id')) else '[]'::jsonb end alt_exercises
      from allowed_slots s cross join jsonb_array_elements(v_pool) cp
      where cp->>'exercise_id'<>coalesce(s.ex->>'exercise_id',s.ex->>'id','')
        and not (cp->>'exercise_id'=any(s.excluded_ids))
        and not exists (
          select 1 from jsonb_array_elements(r->'blocks') b cross join lateral jsonb_array_elements(b->'exercises') ex
          where b->>'block_key' in ('tabata','tabata_abs','skill','wod','strength','gym','street_gym') and coalesce(ex->>'exercise_id',ex->>'id')=cp->>'exercise_id'
        )
    ), scored as materialized (
      select a.*,
        case when v_consider_families then catalogue_v22.wod_family_repeat_count(a.alt_exercises) else 0 end as family_repeats,
        public.daily_multi_region_exposure_v1(
        (select jsonb_agg(case when b->>'block_key'='wod' then b||jsonb_build_object('exercises',a.alt_exercises) else b end order by ord)
         from jsonb_array_elements(r->'blocks') with ordinality x(b,ord)),v_regions
      ) exposure from alternatives a
    ), diversified as (
      select scored.*,row_number() over (
        partition by slot,cp->>'movement_pattern'
        order by (exposure->>'missing_count')::int,(exposure->>'imbalance')::numeric,(cp->>'candidate_score')::numeric desc,cp->>'exercise_id'
      ) pattern_rank from scored
    )
    select coalesce(jsonb_agg(to_jsonb(q)),'[]'::jsonb) into v_proposals from (
      select * from diversified
      where pattern_rank<=2 and (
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
        family_repeats,(cp->>'candidate_score')::numeric desc,cp->>'exercise_id',slot
      limit 12
    ) q;

    for rec in select * from jsonb_to_recordset(v_proposals) as x(slot integer,old_id text,cp jsonb,exposure jsonb) loop
      v_examined:=v_examined+1;
      select coalesce(array_agg(coalesce(ex->>'exercise_id',ex->>'id')),'{}'::text[]) into v_other_ids
      from jsonb_array_elements(v_candidate->'exercises') with ordinality x(ex,ord) where ord<>rec.slot;
      if rec.cp->>'exercise_id'=any(public.exercise_expand_functional_exclusions_v1(v_other_ids)) then continue; end if;
      v_profile:=public.c4_exercise_mechanic_profile(p_user_id,rec.cp->>'exercise_id',v_mechanic,null,p_readiness,p_progression_intent);
      if not coalesce((v_profile->>'compatible')::boolean,false)
         or coalesce(v_profile->>'classification','') not in ('NATURAL','ADAPTABLE') then continue; end if;

      select jsonb_agg(case when ord=rec.slot then jsonb_build_object(
        'exercise_id',rec.cp->>'exercise_id','name',rec.cp->>'exercise_name',
        'pattern',rec.cp->>'movement_pattern','family',rec.cp->>'exercise_family',
        'candidate_score',rec.cp->'candidate_score','components',rec.cp->'score_components',
        'prescription',public.c2_solver_prescription(p_user_id,rec.cp->>'exercise_id',r->'stimulus',v_mechanic,p_progression_intent,p_inventory),
        'mechanic_suitability',v_profile
      ) else ex end order by ord) into v_alt_exercises
      from jsonb_array_elements(v_candidate->'exercises') with ordinality x(ex,ord);
      if rec.slot>jsonb_array_length(v_candidate->'exercises') then v_alt_exercises:=v_alt_exercises||jsonb_build_array(jsonb_build_object(
        'exercise_id',rec.cp->>'exercise_id','name',rec.cp->>'exercise_name',
        'pattern',rec.cp->>'movement_pattern','family',rec.cp->>'exercise_family',
        'candidate_score',rec.cp->'candidate_score','components',rec.cp->'score_components',
        'prescription',public.c2_solver_prescription(p_user_id,rec.cp->>'exercise_id',r->'stimulus',v_mechanic,p_progression_intent,p_inventory),
        'mechanic_suitability',v_profile
      ));end if;
      v_alt_candidate:=public.c4_finalize_candidate(
        (v_candidate-'c4_final')||jsonb_build_object('exercises',v_alt_exercises),r->'stimulus',
        p_duration_minutes,v_wod_minutes,p_policy_key,'c3-sim-default'
      );
      if not coalesce((v_alt_candidate#>>'{c4_final,feasible}')::boolean,false) then continue; end if;
      v_gate:=public.c4_candidate_quality_gate_v2(v_alt_candidate,p_readiness,p_focus,p_target_region,p_zone_terms,p_inventory,p_max_complexity,p_policy_key);
      if not coalesce((v_gate->>'pass')::boolean,false) then continue; end if;
      v_fit:=coalesce((v_alt_candidate#>>'{c4_final,whole_wod_metrics,whole_wod_fit}')::numeric,0);
      if v_fit-v_original_fit<v_floor and (rec.exposure->>'missing_count')::integer >= (v_current_exposure->>'missing_count')::integer then continue; end if;
      -- Compare the compiled result: a compiler may alter volume/exercises.
      select jsonb_agg(case when b->>'block_key'='wod' then b||jsonb_build_object('exercises',v_alt_candidate->'exercises') else b end order by ord)
        into v_alt_blocks from jsonb_array_elements(r->'blocks') with ordinality x(b,ord);
      v_after:=public.daily_multi_region_exposure_v1(v_alt_blocks,v_regions);
      v_after_repeats:=case when v_consider_families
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
      ) then continue; end if;
      if v_best is null
         or (v_after->>'missing_count')::integer<(v_best_exposure->>'missing_count')::integer
         or ((v_after->>'missing_count')::integer=(v_best_exposure->>'missing_count')::integer
             and (v_after->>'imbalance')::numeric<(v_best_exposure->>'imbalance')::numeric-0.0001)
         or ((v_after->>'missing_count')::integer=(v_best_exposure->>'missing_count')::integer
             and (not v_consider_families or v_after->>'missing_count'=v_best_exposure->>'missing_count')
             and abs((v_after->>'imbalance')::numeric-(v_best_exposure->>'imbalance')::numeric)<0.0001
             and (v_after_repeats<v_best_repeats or (v_after_repeats=v_best_repeats and v_fit>v_best_fit))) then
        v_best:=v_alt_candidate||jsonb_build_object('c4_quality_gate',v_gate);
        v_best_exposure:=v_after; v_best_fit:=v_fit; v_best_repeats:=v_after_repeats;
        v_best_slot:=rec.slot; v_best_old:=rec.old_id; v_best_new:=rec.cp->>'exercise_id';
      end if;
    end loop;
    exit when v_best is null;
    v_candidate:=v_best; v_current_exposure:=v_best_exposure; v_current_repeats:=v_best_repeats;
    select jsonb_agg(case when b->>'block_key'='wod' then b||jsonb_build_object(
      'exercises',v_candidate->'exercises','mechanic_json',v_candidate#>'{c4_final,mechanic_json}',
      'expected_outcome',coalesce(b->'expected_outcome','{}'::jsonb)||jsonb_build_object(
        'predicted_volume',v_candidate#>'{c4_final,predicted_volume}','whole_wod_metrics',v_candidate#>'{c4_final,whole_wod_metrics}')
      ) else b end order by ord) into v_alt_blocks
      from jsonb_array_elements(r->'blocks') with ordinality x(b,ord);
    r:=r||jsonb_build_object('blocks',v_alt_blocks,'selected_candidate',v_candidate);
    v_moves:=v_moves||jsonb_build_array(jsonb_build_object('position',v_best_slot,'from',v_best_old,'to',v_best_new));
    exit when (v_current_exposure->>'missing_count')::int=0
      and (v_current_exposure->>'unmatched_work_minutes')::numeric=0
      and v_current_repeats=0;
  end loop;

  if jsonb_array_length(v_moves)>0 then
    r:=jsonb_set(r,'{wod_solver}',coalesce(r->'wod_solver','{}'::jsonb)||jsonb_build_object(
      'quality_gate',v_candidate->'c4_quality_gate','daily_multi_region_balance_recompiled',true
    ),true);
    -- Preparation must be derived again from the final Skill/WOD targets.
    -- A curriculum may intentionally contain a target + optional exploration
    -- in one functional group (Hollow Hold / Rocks). Rebuilding preparation must
    -- not reinterpret that unchanged lesson as a new WOD redundancy conflict.
    r:=public.c4_apply_preparation_quality_v3_pre_exercise_coherence_v1(p_user_id,r,p_zone_terms,p_inventory,p_target_region,p_max_complexity,p_progression_intent);
    select public.c4_plan_functional_conflicts_v1(jsonb_build_object('blocks',jsonb_agg(b order by ord)))
      into v_changed_block_guard
      from jsonb_array_elements(r->'blocks') with ordinality x(b,ord) where b->>'block_key'<>'skill';
    if not coalesce((v_changed_block_guard->>'pass')::boolean,false) then
      return jsonb_set(p_plan,'{architecture,daily_multi_region_balance}',jsonb_build_object(
        'version','daily-multi-region-balance-v1','mode','ACTIVE','scope','SKILL_WOD','tabata_independent',true,'applied',false,
        'reason','NO_SAFE_PREPARATION_FOR_COMPLEMENT','before',v_before,'after',v_before
      ),true);
    end if;
    r:=public.c4_finalize_skill_path_preparation_metadata_v1(r);
  end if;
  r:=jsonb_set(r,'{architecture,daily_multi_region_balance}',jsonb_build_object(
    'version','daily-multi-region-balance-v1','mode','ACTIVE','scope','SKILL_WOD','tabata_independent',true,'applied',jsonb_array_length(v_moves)>0,
    'reason',case when jsonb_array_length(v_moves)>0 then 'WHOLE_SESSION_COMPLEMENTED'
      when v_examined=0 then 'ALREADY_COMPLEMENTARY'
      else 'NO_SAFE_QUALITY_PRESERVING_IMPROVEMENT' end,
    'before',v_before,'after',public.daily_multi_region_exposure_v1(r->'blocks',v_regions),
    'changes',v_moves,'examined_candidates',v_examined,'quality_delta_floor',v_floor,
    'changed_block_coherence',v_changed_block_guard,
    'skill_preserved',true,'signature_tabata_preserved',true,'hard_gates_preserved',true
  )||case when v_consider_families then jsonb_build_object(
    'wod_family_repeats_before',v_initial_repeats,'wod_family_repeats_after',v_current_repeats
  ) else '{}'::jsonb end,true);
  return r;
end;
$function$;

revoke execute on function public.daily_multi_region_normalize_v1(text[]) from public, anon, authenticated;
revoke execute on function public.daily_exercise_regions_v1(text) from public, anon, authenticated;
revoke execute on function public.daily_multi_region_candidate_pool_v1(uuid,text,integer,text,text[],text,text[],jsonb,text,integer,text,integer) from public, anon, authenticated;
revoke execute on function public.daily_multi_region_exposure_v1(jsonb,text[]) from public, anon, authenticated;
revoke execute on function public.daily_validate_multi_region_plan_v1(jsonb,text[]) from public, anon, authenticated;
revoke execute on function public.c4_apply_daily_multi_region_balance_v1(uuid,jsonb,text,integer,text,text,text,text[],jsonb,integer,text,integer,text,text[]) from public, anon, authenticated;

-- Transaction-scoped preference for the existing nested engines. Null means a
-- caller on the scalar contract. An empty array means an explicit automatic choice.
create function public.daily_generation_regions_v1()
returns text[] language sql stable set search_path to pg_catalog as $fn$
  select nullif(current_setting('ugerod.daily_preferred_regions',true),'')::text[];
$fn$;

create function ugerod_private.daily_store_coverage_v1(
  p_user_id uuid, p_session_id uuid, p_regions text[], p_coverage jsonb
)
returns jsonb language sql set search_path to public, pg_temp as $fn$
  update public.workout_sessions
  set target_region=null,
      planning_context_json=coalesce(planning_context_json,'{}'::jsonb)||
        jsonb_build_object('daily_preferred_regions',p_regions,'daily_multi_region_coverage',p_coverage),
      generated_workout=jsonb_set(generated_workout,'{meta}',
        coalesce(generated_workout->'meta','{}'::jsonb)||
        jsonb_build_object('target_region',null,'daily_preferred_regions',p_regions,'daily_multi_region_coverage',p_coverage),true)
  where id=p_session_id and user_id=p_user_id
  returning generated_workout;
$fn$;
revoke execute on function ugerod_private.daily_store_coverage_v1(uuid,uuid,text[],jsonb)
  from public, anon, authenticated;

create function ugerod_private.daily_preserve_coverage_v1(
  p_user_id uuid,p_session_id uuid,p_planning jsonb,p_before jsonb
)
returns void language plpgsql set search_path to public, pg_temp as $fn$
declare
  v_regions text[];
  v_before jsonb;
  v_after jsonb;
begin
  if jsonb_typeof(p_planning->'daily_preferred_regions') is distinct from 'array' then return; end if;
  v_regions:=array(select jsonb_array_elements_text(p_planning->'daily_preferred_regions'));
  if cardinality(v_regions)<2 then return; end if;

  v_before:=public.daily_multi_region_exposure_v1(p_before->'blocks',v_regions);
  select public.daily_multi_region_exposure_v1(s.generated_workout->'blocks',v_regions) into strict v_after
  from public.workout_sessions s where s.id=p_session_id and s.user_id=p_user_id;

  if not ((v_after->'missing_regions') <@ (v_before->'missing_regions')) then
    raise exception using errcode='UG003',message='DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE',
      detail=(v_after->'missing_regions')::text;
  end if;
  perform ugerod_private.daily_store_coverage_v1(p_user_id,p_session_id,v_regions,v_after);
end;
$fn$;
revoke execute on function ugerod_private.daily_preserve_coverage_v1(uuid,uuid,jsonb,jsonb)
  from public, anon, authenticated;

create function ugerod_private.daily_generation_result_v1(
  p_user_id uuid, p_result jsonb, p_regions text[]
)
returns jsonb language plpgsql set search_path to public, pg_temp as $fn$
declare
  v_session public.workout_sessions%rowtype;
  v_coverage jsonb;
  v_status text:=lower(p_result->>'status');
  v_session_id uuid:=nullif(p_result->>'session_id','')::uuid;
  v_safety_conflicts text[];
  v_duration numeric;
begin
  if cardinality(p_regions)<2 then return p_result; end if;
  if v_status in ('started_session_confirm_required','recalc_limit_reached',
    'active_session_confirm_required','existing_generated_session_conflict') then return p_result; end if;

  if v_session_id is not null then
    select * into strict v_session from public.workout_sessions
    where id=v_session_id and user_id=p_user_id for update;
    if v_status='resume_existing' then
      if v_session.planning_context_json->'daily_preferred_regions'=to_jsonb(p_regions) then
        return p_result;
      end if;
      raise exception using errcode='UG002', message='DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE',
        detail=jsonb_build_object('missing_regions',p_regions,'reason','EXISTING_SESSION_PREFERENCE_MISMATCH')::text;
    end if;
    v_coverage:=public.daily_multi_region_exposure_v1(v_session.generated_workout->'blocks',p_regions);
    if v_status in ('generated','started') then
      select coalesce(sum((block->>'duration_minutes')::numeric),0) into v_duration
      from jsonb_array_elements(v_session.generated_workout->'blocks') as block;
      if v_duration>v_session.duration_minutes then
        raise exception using errcode='UG002',message='DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE',
          detail=jsonb_build_object('reason','DAILY_MULTI_REGION_TIME_BUDGET_EXCEEDED')::text;
      end if;

      -- Some Skill and preparation paths are assembled outside the WOD hard
      -- gates. Recheck the real persisted exercise IDs against the same rule.
      if coalesce(cardinality(v_session.injured_zones),0)>0 then
        select array_agg(distinct ex.exercise_id order by ex.exercise_id) into v_safety_conflicts
        from public.workout_session_exercises ex
        where ex.session_id=v_session.id
          and not public.exercise_safe_for_zones(ex.exercise_id,v_session.injured_zones);
        if v_safety_conflicts is not null then
          raise exception using errcode='UG002',message='DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE',
            detail=jsonb_build_object('reason','DAILY_MULTI_REGION_SAFETY_CONFLICT',
              'excluded_exercise_ids',v_safety_conflicts,
              'missing_regions',v_coverage->'missing_regions')::text;
        end if;
      end if;
    end if;
    if v_status in ('generated','started','safety_adapted_existing','safety_adapt_partial_recalc_required')
      and ((v_coverage->>'missing_count')::int=0 or v_status like 'safety_adapt%') then
      return p_result||jsonb_build_object('generated_workout',
        ugerod_private.daily_store_coverage_v1(p_user_id,v_session.id,p_regions,v_coverage),
        'daily_preferred_regions',p_regions,'daily_multi_region_coverage',v_coverage)
        ||case when v_status like 'safety_adapt%' then
          jsonb_build_object('safety_adaptation',coalesce(p_result->'safety_adaptation','{}'::jsonb)||
            jsonb_build_object('missing_preferred_regions',v_coverage->'missing_regions'))
          else '{}'::jsonb end;
    end if;
  end if;

  -- The exception rolls back every write made by the underlying generator,
  -- including releasing a previous session or its weekly plan claim.
  v_coverage:=coalesce(v_coverage,p_result#>'{architecture,daily_multi_region_coverage}');
  raise exception using errcode='UG002', message='DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE',
    detail=jsonb_build_object(
      'missing_regions',coalesce(v_coverage->'missing_regions',to_jsonb(p_regions)),
      'reason',case when (v_coverage->>'missing_count')::int>0 then 'DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE'
        else coalesce(p_result->>'reason_code',p_result->>'reason',p_result->>'status','NO_PLAN') end,
      'coverage',v_coverage
    )::text;
end;
$fn$;
revoke execute on function ugerod_private.daily_generation_result_v1(uuid,jsonb,text[])
  from public, anon, authenticated;

create function ugerod_private.daily_replace_session_v1(
  p_user_id uuid,p_session_id uuid,p_anchor_date date,p_allow_started boolean
)
returns jsonb language plpgsql set search_path to public, pg_temp as $fn$
declare
  v_session public.workout_sessions%rowtype;
begin
  select * into v_session from public.workout_sessions
  where id=p_session_id and user_id=p_user_id for update;
  if not found or coalesce(v_session.started_local_date,v_session.generation_local_date)
       is distinct from coalesce(p_anchor_date,current_date) then
    raise exception 'Session to replace is unavailable' using errcode='22023';
  end if;
  if v_session.planning_context_json ? 'composer_draft' then
    return jsonb_build_object('status','EXISTING_AUTHORED_SESSION','session_id',p_session_id);
  end if;
  if p_allow_started then
    return public.replace_workout_session_by_user_v1(p_session_id,true);
  end if;
  return public.discard_unstarted_workout_session_v1(p_session_id);
end;
$fn$;
revoke execute on function ugerod_private.daily_replace_session_v1(uuid,uuid,date,boolean)
  from public, anon, authenticated;

create function public.d_generate_daily_multi_region_v1(
  p_user_id uuid,p_focus_override text,p_duration_minutes integer,p_readiness text,p_preferred_regions text[],
  p_progression_intent_override text default null,p_zone_terms text[] default '{}',
  p_inventory jsonb default '[]',p_available_equipment text[] default '{}',p_max_complexity integer default 3,
  p_max_difficulty text default 'Intermédiaire',p_candidate_count integer default 12,
  p_policy_key text default 'c4-final-default',p_anchor_date date default current_date,
  p_force_recalculate_started boolean default false,p_protected_session_exercise_ids uuid[] default '{}',
  p_environment_code text default 'HOME',p_surface_code text default null,
  p_environment_source text default 'USER_PREPARATION',
  p_replace_session_id uuid default null,p_replace_started boolean default false
)
returns jsonb language plpgsql security definer
set search_path to public, pg_temp
as $fn$
declare
  v_regions text[]:=public.daily_multi_region_normalize_v1(p_preferred_regions);
  v_result jsonb;
  v_detail text;
  v_previous_regions text:=current_setting('ugerod.daily_preferred_regions',true);
begin
  if auth.uid() is null or auth.uid() is distinct from p_user_id then
    raise exception 'Forbidden user' using errcode='42501';
  end if;
  if p_preferred_regions is null or coalesce(p_environment_code,'') not in ('HOME','BOX') then
    raise exception 'Invalid daily preference context' using errcode='22023';
  end if;
  <<daily_scope>>
  begin
    if cardinality(v_regions)>1 and not public.body_zone_terms_all_known(coalesce(p_zone_terms,'{}'::text[])) then
      raise exception using errcode='UG002',message='DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE',
        detail='{"reason":"UNKNOWN_PHYSICAL_RESTRICTION"}';
    end if;

    perform set_config('ugerod.daily_preferred_regions',v_regions::text,true);
    if cardinality(v_regions)>1 then
      if exists(select 1 from public.workout_sessions s
        where s.user_id=p_user_id and s.status in ('generated','in_progress')
          and coalesce(s.started_local_date,s.generation_local_date)=coalesce(p_anchor_date,current_date)
          and s.planning_context_json ? 'composer_draft') then
        v_result:=jsonb_build_object('status','NOT_READY','code','DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE',
          'reason','EXISTING_AUTHORED_SESSION','session_persisted',false);
        exit daily_scope;
      end if;
      if p_replace_session_id is not null then
        v_result:=ugerod_private.daily_replace_session_v1(
          p_user_id,p_replace_session_id,p_anchor_date,p_replace_started);
        if coalesce(v_result->>'status','') not in ('DISCARDED','REPLACED_BEFORE_START','REPLACED_AFTER_START') then
          exit daily_scope;
        end if;
      end if;
    end if;
    v_result:=public.d_generate_adaptive_session_v3(
      p_user_id,p_focus_override,p_duration_minutes,p_readiness,
      case when cardinality(v_regions)=1 then v_regions[1] end,
      p_progression_intent_override,p_zone_terms,p_inventory,p_available_equipment,
      p_max_complexity,p_max_difficulty,p_candidate_count,p_policy_key,p_anchor_date,
      p_force_recalculate_started,p_protected_session_exercise_ids,
      p_environment_code,p_surface_code,p_environment_source
    );
    if cardinality(v_regions)>1 and p_replace_session_id is not null
      and lower(coalesce(v_result->>'status',''))<>'generated' then
      raise exception using errcode='UG002',message='DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE',
        detail=jsonb_build_object('reason',coalesce(v_result->>'reason_code',v_result->>'reason',v_result->>'status'),
          'missing_regions',coalesce(v_result#>'{architecture,daily_multi_region_coverage,missing_regions}',to_jsonb(v_regions)))::text;
    end if;
    v_result:=ugerod_private.daily_generation_result_v1(p_user_id,v_result,v_regions);
  exception when sqlstate 'UG002' then
    get stacked diagnostics v_detail=pg_exception_detail;
    v_result:=v_detail::jsonb||jsonb_build_object(
      'status','NOT_READY','code','DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE','session_persisted',false);
  end daily_scope;
  perform set_config('ugerod.daily_preferred_regions',coalesce(v_previous_regions,''),true);
  return v_result;
end;
$fn$;

create function public.generate_environment_daily_multi_region_v1(
  p_user_id uuid,p_environment_code text,p_preferred_regions text[],
  p_surface_code text default null,p_requested_format_code text default null,p_execution_style text default null,
  p_user_focus text default 'General Fitness',p_duration_minutes integer default 45,p_readiness text default 'normal',
  p_progression_intent text default null,p_zone_terms text[] default '{}',p_inventory jsonb default '[]',
  p_available_equipment text[] default '{}',p_outdoor_place_code text default null,
  p_reliable_distance boolean default false,p_running_allowed boolean default true,
  p_calibration_opportunity boolean default false,p_max_complexity integer default 3,
  p_max_difficulty text default 'Intermédiaire',p_candidate_count integer default 20,
  p_policy_key text default 'c4-final-default',p_start_now boolean default false,
  p_anchor_date date default current_date,p_replace_session_id uuid default null
)
returns jsonb language plpgsql security definer
set search_path to public, pg_temp
as $fn$
declare
  v_regions text[]:=public.daily_multi_region_normalize_v1(p_preferred_regions);
  v_result jsonb;
  v_detail text;
  v_previous_regions text:=current_setting('ugerod.daily_preferred_regions',true);
begin
  if auth.uid() is null or auth.uid() is distinct from p_user_id then
    raise exception 'Forbidden user' using errcode='42501';
  end if;
  if p_preferred_regions is null or coalesce(p_environment_code,'') not in ('GYM','OUTDOOR') then
    raise exception 'Invalid daily preference context' using errcode='22023';
  end if;
  <<daily_scope>>
  begin
    if cardinality(v_regions)>1 and not public.body_zone_terms_all_known(coalesce(p_zone_terms,'{}'::text[])) then
      raise exception using errcode='UG002',message='DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE',
        detail='{"reason":"UNKNOWN_PHYSICAL_RESTRICTION"}';
    end if;

    perform set_config('ugerod.daily_preferred_regions',v_regions::text,true);
    if cardinality(v_regions)>1 and p_replace_session_id is not null then
      perform pg_advisory_xact_lock(hashtextextended(
        'ugerod:environment-generation:'||p_user_id::text||':'||coalesce(p_anchor_date,current_date)::text,0));
      v_result:=ugerod_private.daily_replace_session_v1(p_user_id,p_replace_session_id,p_anchor_date,false);
      if v_result->>'status' is distinct from 'DISCARDED' then exit daily_scope; end if;
    end if;
    v_result:=public.generate_environment_session_v4(
      p_user_id,p_environment_code,p_surface_code,
      case
        when p_requested_format_code is not null or cardinality(v_regions)<2 then p_requested_format_code
        when p_environment_code='OUTDOOR' then 'OUTDOOR_CONDITIONING_WOD'
        when p_environment_code='GYM' then 'GYM_STRENGTH'
      end,
      p_execution_style,p_user_focus,p_duration_minutes,p_readiness,
      case when cardinality(v_regions)=1 then v_regions[1] end,
      case when p_environment_code='OUTDOOR' then coalesce(p_progression_intent,'MAINTAIN')
        else p_progression_intent end,
      p_zone_terms,p_inventory,p_available_equipment,p_outdoor_place_code,
      p_reliable_distance,p_running_allowed,p_calibration_opportunity,p_max_complexity,p_max_difficulty,
      p_candidate_count,p_policy_key,p_start_now,p_anchor_date
    );
    if cardinality(v_regions)>1 and p_replace_session_id is not null
      and lower(coalesce(v_result->>'status','')) not in ('generated','started') then
      raise exception using errcode='UG002',message='DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE',
        detail=jsonb_build_object('reason',coalesce(v_result->>'reason_code',v_result->>'reason',v_result->>'status'),
          'missing_regions',coalesce(v_result#>'{architecture,daily_multi_region_coverage,missing_regions}',to_jsonb(v_regions)))::text;
    end if;
    if cardinality(v_regions)>1 and p_environment_code='OUTDOOR'
      and lower(v_result->>'status') in ('generated','started') then
      update public.workout_sessions
      set planning_context_json=coalesce(planning_context_json,'{}'::jsonb)||jsonb_build_object(
        'running_allowed',p_running_allowed,'reliable_distance',p_reliable_distance)
      where id=(v_result->>'session_id')::uuid and user_id=p_user_id;
    end if;
    v_result:=ugerod_private.daily_generation_result_v1(p_user_id,v_result,v_regions);
  exception when sqlstate 'UG002' then
    get stacked diagnostics v_detail=pg_exception_detail;
    v_result:=v_detail::jsonb||jsonb_build_object(
      'status','NOT_READY','code','DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE','session_persisted',false);
  end daily_scope;
  perform set_config('ugerod.daily_preferred_regions',coalesce(v_previous_regions,''),true);
  return v_result;
end;
$fn$;

revoke execute on function public.d_generate_daily_multi_region_v1(
  uuid,text,integer,text,text[],text,text[],jsonb,text[],integer,text,integer,text,date,boolean,uuid[],text,text,text,uuid,boolean)
  from public, anon, authenticated;
grant execute on function public.d_generate_daily_multi_region_v1(
  uuid,text,integer,text,text[],text,text[],jsonb,text[],integer,text,integer,text,date,boolean,uuid[],text,text,text,uuid,boolean)
  to authenticated;
revoke execute on function public.generate_environment_daily_multi_region_v1(
  uuid,text,text[],text,text,text,text,integer,text,text,text[],jsonb,text[],text,boolean,boolean,boolean,integer,text,integer,text,boolean,date,uuid)
  from public, anon, authenticated;
grant execute on function public.generate_environment_daily_multi_region_v1(
  uuid,text,text[],text,text,text,text,integer,text,text,text[],jsonb,text[],text,boolean,boolean,boolean,integer,text,integer,text,boolean,date,uuid)
  to authenticated;

-- Active engine integration. Require the exact reviewed definitions before changing them.

create function pg_temp.daily_region_replace_once(p_definition text,p_existing text,p_replacement text)
returns text language plpgsql as $fn$
begin
  if (length(p_definition)-length(replace(p_definition,p_existing,'')))<>length(p_existing) then
    raise exception 'Unexpected daily multizone patch site: %',left(p_existing,100);
  end if;
  return replace(p_definition,p_existing,p_replacement);
end;
$fn$;

do $integration$
declare
  fn regprocedure;
  definition text;
begin
  fn:='public.c2_candidate_pool(uuid,text,integer,text,text,text,text[],jsonb,text,integer,text,integer)'::regprocedure;
  definition:=pg_get_functiondef(fn);
  if md5(definition)<>'97ff9529acd812919fbf620fff6b647d' then
    raise exception 'Rebase daily multizone integration on %',fn;
  end if;
  definition:=pg_temp.daily_region_replace_once(definition,$old$select *
from public.c2_candidate_pool_v2($old$,$new$select *
from public.daily_multi_region_candidate_pool_v1(
  p_user_id,p_focus,p_duration_minutes,p_readiness,public.daily_generation_regions_v1(),
  p_progression_intent,p_zone_terms,p_inventory,p_usable_for,p_max_complexity,p_max_difficulty,p_limit
)
where p_target_region is null and upper(p_usable_for) in ('WOD','STRENGTH')
  and coalesce(cardinality(public.daily_generation_regions_v1()),0)>1
union all
select *
from public.c2_candidate_pool_v2($new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$  null,null,null
);$old$,$new$  null,null,null
)
where not (p_target_region is null and coalesce(upper(p_usable_for),'') in ('WOD','STRENGTH')
  and coalesce(cardinality(public.daily_generation_regions_v1()),0)>1);$new$);
  execute definition;

  fn:='public.d_resolve_session_context_v6_base(uuid,date,integer,text,text,text,text,text[],text[],boolean)'::regprocedure;
  definition:=pg_get_functiondef(fn);
  if md5(definition)<>'1cbe6c5e12c05bed9703cb1c7159010d' then
    raise exception 'Rebase daily multizone integration on %',fn;
  end if;
  definition:=pg_temp.daily_region_replace_once(definition,$old$  if v_target_region is distinct from v_session.target_region then
    v_changed:=array_append(v_changed,'target_region');
    v_non_safety_change:=true;
  end if;$old$,$new$  if public.daily_generation_regions_v1() is not null
     and (coalesce(cardinality(public.daily_generation_regions_v1()),0)>1
      or v_session.planning_context_json ? 'daily_preferred_regions') then
    if coalesce(v_session.planning_context_json->'daily_preferred_regions','[]'::jsonb)
        is distinct from to_jsonb(public.daily_generation_regions_v1()) then
      v_changed:=array_append(v_changed,'preferred_regions');
      v_non_safety_change:=true;
    end if;
  elsif v_target_region is distinct from v_session.target_region then
    v_changed:=array_append(v_changed,'target_region');
    v_non_safety_change:=true;
  end if;$new$);
  execute definition;

  fn:='public.d_generate_adaptive_session_v2_pre_transactional_replacement_v1(uuid,text,integer,text,text,text,text[],jsonb,text[],integer,text,integer,text,date,boolean,uuid[])'::regprocedure;
  definition:=pg_get_functiondef(fn);
  if md5(definition)<>'e17d62b0415d77f335ea811ab3dcc088' then
    raise exception 'Rebase daily multizone integration on %',fn;
  end if;
  definition:=pg_temp.daily_region_replace_once(definition,$old$        and v_target_region is not distinct from v_session.target_region$old$,$new$        and v_target_region is not distinct from v_session.target_region
        and (public.daily_generation_regions_v1() is null or (
          coalesce(v_session.planning_context_json->'daily_preferred_regions','[]'::jsonb)=
          case when cardinality(public.daily_generation_regions_v1())>1
            then to_jsonb(public.daily_generation_regions_v1()) else '[]'::jsonb end
        ))$new$);
  execute definition;

  fn:='public.d_generate_adaptive_session_v2_pre_fatigue_in_place_v1(uuid,text,integer,text,text,text,text[],jsonb,text[],integer,text,integer,text,date,boolean,uuid[])'::regprocedure;
  definition:=pg_get_functiondef(fn);
  if md5(definition)<>'6398282620c88aeb517983ff332424a0' then
    raise exception 'Rebase daily multizone integration on %',fn;
  end if;
  definition:=pg_temp.daily_region_replace_once(definition,$old$  v_initial_region:=nullif(v_context->>'target_region','');$old$,$new$  v_initial_region:=case when coalesce(cardinality(public.daily_generation_regions_v1()),0)<2
    then nullif(v_context->>'target_region','') end;$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$  v_attempted_regions:=array_append(v_attempted_regions,coalesce(v_actual_region,'Full Body'));$old$,$new$  if coalesce(cardinality(public.daily_generation_regions_v1()),0)<2 then
    v_attempted_regions:=array_append(v_attempted_regions,coalesce(v_actual_region,'Full Body'));
  else
    v_context:=(v_context-'target_region')||jsonb_build_object(
      'target_region',null,'daily_preferred_regions',public.daily_generation_regions_v1());
  end if;$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$     and v_plan_region in ('Upper','Lower','Core','Full Body')$old$,$new$     and coalesce(cardinality(public.daily_generation_regions_v1()),0)<2
     and v_plan_region in ('Upper','Lower','Core','Full Body')$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$     and v_actual_region is distinct from 'Full Body' then$old$,$new$     and coalesce(cardinality(public.daily_generation_regions_v1()),0)<2
     and v_actual_region is distinct from 'Full Body' then$new$);
  execute definition;

  fn:='public.c4_plan_full_session_v2(uuid,text,integer,text,text,text,text[],jsonb,integer,text,integer,text)'::regprocedure;
  definition:=pg_get_functiondef(fn);
  if md5(definition)<>'a3a641673916b3b63f5e29022696f6fd' then
    raise exception 'Rebase daily multizone integration on %',fn;
  end if;
  definition:=pg_temp.daily_region_replace_once(definition,$old$  r:=public.c4_plan_full_session_v2_pre_force_prove($old$,$new$  if coalesce(cardinality(public.daily_generation_regions_v1()),0)>1 then p_target_region:=null; end if;
  r:=public.c4_plan_full_session_v2_pre_force_prove($new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$  r:=public.c4_apply_full_body_balance_v1($old$,$new$  if v_env in ('HOME','BOX') and coalesce(cardinality(public.daily_generation_regions_v1()),0)>1 then
    r:=public.c4_apply_daily_multi_region_balance_v1(
      p_user_id,r,p_focus,p_duration_minutes,p_readiness,null,p_progression_intent,
      p_zone_terms,p_inventory,p_max_complexity,p_max_difficulty,p_candidate_count,p_policy_key,
      public.daily_generation_regions_v1());
  else
  r:=public.c4_apply_full_body_balance_v1($new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$    p_zone_terms,p_inventory,p_max_complexity,p_max_difficulty,p_candidate_count,p_policy_key
  );
  if coalesce(r->>'status','')<>'READY' then return r; end if;$old$,$new$    p_zone_terms,p_inventory,p_max_complexity,p_max_difficulty,p_candidate_count,p_policy_key
  );
  end if;
  if coalesce(r->>'status','')<>'READY' then return r; end if;$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$  if p_target_region='Full Body' and r#>>'{architecture,full_body_balance,mode}'='ACTIVE' then$old$,$new$  if v_env in ('HOME','BOX') and coalesce(cardinality(public.daily_generation_regions_v1()),0)>1 then
    r:=public.daily_validate_multi_region_plan_v1(r,public.daily_generation_regions_v1());
  end if;
  if p_target_region='Full Body' and r#>>'{architecture,full_body_balance,mode}'='ACTIVE' then$new$);
  execute definition;

  fn:='public.generate_environment_session_v4(uuid,text,text,text,text,text,integer,text,text,text,text[],jsonb,text[],text,boolean,boolean,boolean,integer,text,integer,text,boolean,date)'::regprocedure;
  definition:=pg_get_functiondef(fn);
  if md5(definition)<>'ad231a44ae4ff6b6eb458bbd48b5ea13' then
    raise exception 'Rebase daily multizone integration on %',fn;
  end if;
  definition:=pg_temp.daily_region_replace_once(definition,$old$  if v_environment='GYM' then$old$,$new$  if v_environment='GYM' and coalesce(cardinality(public.daily_generation_regions_v1()),0)<2 then$new$);
  execute definition;

  fn:='public.generate_environment_session_v3(uuid,text,text,text,text,text,integer,text,text,text,text[],jsonb,text[],text,boolean,boolean,boolean,integer,text,integer,text,boolean,date)'::regprocedure;
  definition:=pg_get_functiondef(fn);
  if md5(definition)<>'b21c8be99847d4783896b9216a12e118' then
    raise exception 'Rebase daily multizone integration on %',fn;
  end if;
  definition:=pg_temp.daily_region_replace_once(definition,$old$      and v_existing.target_region is not distinct from p_target_region$old$,$new$      and v_existing.target_region is not distinct from p_target_region
      and (public.daily_generation_regions_v1() is null or
        coalesce(v_existing.planning_context_json->'daily_preferred_regions','[]'::jsonb)=
        case when cardinality(public.daily_generation_regions_v1())>1
          then to_jsonb(public.daily_generation_regions_v1()) else '[]'::jsonb end)
      and (v_environment<>'OUTDOOR' or coalesce(cardinality(public.daily_generation_regions_v1()),0)<2
        or (coalesce((v_existing.planning_context_json->>'running_allowed')::boolean,true)=p_running_allowed
        and coalesce((v_existing.planning_context_json->>'reliable_distance')::boolean,false)=p_reliable_distance))$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$coalesce(p_target_region,'Full Body'),coalesce(p_progression_intent,'MAINTAIN')$old$,$new$case when coalesce(cardinality(public.daily_generation_regions_v1()),0)<2 then coalesce(p_target_region,'Full Body') end,coalesce(p_progression_intent,'MAINTAIN')$new$);
  execute definition;

  fn:='public.gym_compile_strength_candidate_v1(uuid,text,integer,integer,text,text,text,text[],jsonb,integer,text,integer,text,text)'::regprocedure;
  definition:=pg_get_functiondef(fn);
  if md5(definition)<>'5030f9c00bb6b365a41b74e8ff676f7f' then
    raise exception 'Rebase daily multizone integration on %',fn;
  end if;
  definition:=pg_temp.daily_region_replace_once(definition,$old$  v_balance_adopted boolean:=false;$old$,$new$  v_balance_adopted boolean:=false;
  v_regions text[]:=public.daily_generation_regions_v1();$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$      coalesce(nullif(x->>'base_quality','')::numeric,0) as base_quality,$old$,$new$      case when cardinality(v_regions)>1 then
        public.daily_multi_region_exposure_v1(jsonb_build_array(jsonb_build_object(
          'block_key','strength','duration_minutes',p_strength_budget_minutes,'exercises',x#>'{candidate,exercises}'
        )),v_regions)
      end as multi_region_exposure,
      coalesce(nullif(x->>'base_quality','')::numeric,0) as base_quality,$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$    case when v_target='Full Body' then (e.full_body_exposure->>'missing_count')::int else 0 end,$old$,$new$    coalesce((e.multi_region_exposure->>'missing_count')::int,0),
    coalesce((e.multi_region_exposure->>'imbalance')::numeric,0),
    case when v_target='Full Body' then (e.full_body_exposure->>'missing_count')::int else 0 end,$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$  if v_target='Full Body' then
    v_balance_before:=$old$,$new$  if cardinality(v_regions)>1 or v_target='Full Body' then
    v_balance_before:=$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$    v_balance_plan:=public.c4_apply_full_body_balance_v1($old$,$new$    if cardinality(v_regions)>1 then
      v_balance_before:=public.daily_multi_region_exposure_v1(jsonb_build_array(jsonb_build_object(
        'block_key','strength','duration_minutes',p_strength_budget_minutes,'exercises',v_selected#>'{candidate,exercises}'
      )),v_regions);
      v_balance_plan:=public.c4_apply_daily_multi_region_balance_v1(
        p_user_id,jsonb_build_object('status','READY','stimulus',v_stimulus,'architecture','{}'::jsonb,
          'selected_candidate',v_selected->'candidate',
          'blocks',jsonb_build_array(jsonb_build_object('block_key','wod','duration_minutes',p_strength_budget_minutes,
            'mechanic',v_selected#>>'{candidate,mechanic}','exercises',v_selected#>'{candidate,exercises}'))),
        v_solver_focus,p_duration_minutes,p_readiness,null,p_progression_intent,
        p_zone_terms,p_inventory,p_max_complexity,p_max_difficulty,p_candidate_count,p_policy_key,v_regions);
    else
    v_balance_plan:=public.c4_apply_full_body_balance_v1($new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$    if v_balance_plan->>'status'='READY'
       and coalesce((v_balance_plan#>>'{architecture,full_body_balance,applied}')::boolean,false) then$old$,$new$    end if;
    if v_balance_plan->>'status'='READY'
       and coalesce((v_balance_plan#>>'{architecture,daily_multi_region_balance,applied}')::boolean,
                    (v_balance_plan#>>'{architecture,full_body_balance,applied}')::boolean,false) then$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$      if v_recompiled->>'status'='READY'$old$,$new$      if cardinality(v_regions)>1 then
        v_balance_after:=public.daily_multi_region_exposure_v1(jsonb_build_array(jsonb_build_object(
          'block_key','strength','duration_minutes',p_strength_budget_minutes,'exercises',v_recompiled#>'{candidate,exercises}'
        )),v_regions);
      end if;
      if v_recompiled->>'status'='READY'$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$      'gym_style_recompiled',v_balance_adopted,'existing_quality_and_duration_gates_preserved',true);
  end if;$old$,$new$      'gym_style_recompiled',v_balance_adopted,'existing_quality_and_duration_gates_preserved',true);
    if cardinality(v_regions)>1 then v_balance_diag:=null; end if;
  end if;$new$);
  execute definition;

  fn:='public.outdoor_plan_session_v4(uuid,integer,text,text,text,text,text[],jsonb,text,text,text,boolean,boolean,boolean,integer,text,integer)'::regprocedure;
  definition:=pg_get_functiondef(fn);
  if md5(definition)<>'ebf8c81eb32d19a3705d05af609b103e' then
    raise exception 'Rebase daily multizone integration on %',fn;
  end if;
  definition:=pg_temp.daily_region_replace_once(definition,$old$  r:=public.ugerod_finalize_environment_plan_v1($old$,$new$  if coalesce(cardinality(public.daily_generation_regions_v1()),0)>1 then
    select b into v_balance_wod from jsonb_array_elements(r->'blocks') b where b->>'block_key'='wod' limit 1;
    if v_balance_wod is not null then
      v_balance_stimulus:=public.build_session_stimulus_target(
        p_focus,p_duration_minutes,p_readiness,null,p_progression_intent,'c1-default');
      v_balance_candidate:=public.c4_finalize_candidate(jsonb_build_object(
        'mechanic',v_balance_wod->>'mechanic','variant_key',v_balance_wod->>'variant_key',
        'exercises',v_balance_wod->'exercises',
        'c4_runtime_context',jsonb_build_object('user_id',p_user_id,'focus',p_focus,'readiness',p_readiness,
          'duration_minutes',p_duration_minutes,'progression_intent',p_progression_intent)
      ),v_balance_stimulus,p_duration_minutes,(v_balance_wod->>'duration_minutes')::int,'c4-final-default','c3-sim-default');
      r:=public.c4_apply_daily_multi_region_balance_v1(
        p_user_id,r||jsonb_build_object('stimulus',v_balance_stimulus,'selected_candidate',v_balance_candidate),
        p_focus,p_duration_minutes,p_readiness,null,p_progression_intent,p_zone_terms,p_inventory,
        p_max_complexity,p_max_difficulty,p_candidate_count,'c4-final-default',public.daily_generation_regions_v1());
    end if;
  end if;

  r:=public.ugerod_finalize_environment_plan_v1($new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$  return r||jsonb_build_object(
    'version','outdoor-planner-v5.1-program-coach-authority',$old$,$new$  if coalesce(cardinality(public.daily_generation_regions_v1()),0)>1 then
    r:=public.daily_validate_multi_region_plan_v1(r,public.daily_generation_regions_v1());
  end if;
  return r||jsonb_build_object(
    'version','outdoor-planner-v5.1-program-coach-authority',$new$);
  execute definition;

  fn:='public.c4_swap_session_exercise_v3(uuid,uuid,text,text[],boolean)'::regprocedure;
  definition:=pg_get_functiondef(fn);
  if md5(definition)<>'a7c5fe4e8932660ff941eee644e80e94' then
    raise exception 'Rebase daily multizone integration on %',fn;
  end if;
  definition:=pg_temp.daily_region_replace_once(definition,$old$  v_history_id bigint;$old$,$new$  v_history_id bigint;
  v_daily_session public.workout_sessions%rowtype;
  v_daily_detail text;$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$  if v_before.block_key in ('skill','strength') and$old$,$new$  if exists(select 1 from public.workout_sessions s where s.id=v_before.session_id
    and s.user_id=p_user_id and s.planning_context_json ? 'daily_preferred_regions') then
    -- Match the station -> session lock order of the normal swap.
    perform 1 from public.workout_session_exercises where id=p_session_exercise_id for update;
    select * into v_daily_session from public.workout_sessions
    where id=v_before.session_id and user_id=p_user_id for update;
  end if;

  if v_before.block_key in ('skill','strength') and$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$  v_new_exercise_id:=nullif(v_result->>'new_exercise_id','');$old$,$new$  if v_daily_session.id is not null then
    perform ugerod_private.daily_preserve_coverage_v1(p_user_id,v_daily_session.id,
      v_daily_session.planning_context_json,v_daily_session.generated_workout);
  end if;
  v_new_exercise_id:=nullif(v_result->>'new_exercise_id','');$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$end $function$$old$,$new$exception when sqlstate 'UG003' then
  get stacked diagnostics v_daily_detail=pg_exception_detail;
  return jsonb_build_object('status','NO_SAFE_SWAP','code','DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE',
    'missing_regions',v_daily_detail::jsonb,'mutated',false);
end $function$$new$);
  execute definition;

  fn:='public.gym_swap_session_exercise_v1(uuid,uuid,text,text[],boolean)'::regprocedure;
  definition:=pg_get_functiondef(fn);
  if md5(definition)<>'4872be448c884027130cdf7452799e6f' then
    raise exception 'Rebase daily multizone integration on %',fn;
  end if;
  definition:=pg_temp.daily_region_replace_once(definition,$old$  if (v_free or v_preview->>'structured_composer'='true') and ws.planning_context_json?'composer_player_progress_v1' then$old$,$new$  perform ugerod_private.daily_preserve_coverage_v1(p_user_id,target.session_id,
    ws.planning_context_json,ws.generated_workout);

  if (v_free or v_preview->>'structured_composer'='true') and ws.planning_context_json?'composer_player_progress_v1' then$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$end;
$function$$old$,$new$exception when sqlstate 'UG003' then
  return jsonb_build_object('status','NO_SAFE_SWAP','code','DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE','mutated',false);
end;
$function$$new$);
  execute definition;

  fn:='public.confirm_workout_swap_candidate_v1(uuid,uuid,text,text,text,text[],boolean)'::regprocedure;
  definition:=pg_get_functiondef(fn);
  if md5(definition)<>'6f5acb2d81c46500ad821836ed5c672f' then
    raise exception 'Rebase daily multizone integration on %',fn;
  end if;
  definition:=pg_temp.daily_region_replace_once(definition,$old$    IF v_result->>'status' IS DISTINCT FROM 'APPLIED'$old$,$new$    IF v_result->>'code' = 'DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE' THEN RETURN v_result; END IF;
    IF v_result->>'status' IS DISTINCT FROM 'APPLIED'$new$);
  execute definition;

  fn:='public.c4_recompile_session_format(uuid,uuid,text,text,jsonb)'::regprocedure;
  definition:=pg_get_functiondef(fn);
  if md5(definition)<>'1fbcc7e33af266ced93027cfb73177ce' then
    raise exception 'Rebase daily multizone integration on %',fn;
  end if;
  definition:=pg_temp.daily_region_replace_once(definition,$old$  v_variant_allowed boolean:=true;$old$,$new$  v_variant_allowed boolean:=true;
  v_daily_session public.workout_sessions%rowtype;
  v_result jsonb;$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$  return public.c4_recompile_session_format_core($old$,$new$  select * into v_daily_session from public.workout_sessions
  where id=p_session_id and user_id=p_user_id and planning_context_json ? 'daily_preferred_regions'
  for update;

  v_result:=public.c4_recompile_session_format_core($new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$    coalesce(p_overlays,'[]'::jsonb)
  );
end;$old$,$new$    coalesce(p_overlays,'[]'::jsonb)
  );
  if v_daily_session.id is not null and v_result->>'status'='APPLIED' then
    perform ugerod_private.daily_preserve_coverage_v1(p_user_id,p_session_id,
      v_daily_session.planning_context_json,v_daily_session.generated_workout);
  end if;
  return v_result;
exception when sqlstate 'UG003' then
  return jsonb_build_object('status','NOT_READY','reason','DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE','mutated',false);
end;$new$);
  execute definition;

  fn:='public.change_workout_session_plan_fast_v3(uuid,uuid)'::regprocedure;
  definition:=pg_get_functiondef(fn);
  if md5(definition)<>'ffb7c8a0fcf54a9968cdd9f2f35f3610' then
    raise exception 'Rebase daily multizone integration on %',fn;
  end if;
  definition:=pg_temp.daily_region_replace_once(definition,$old$begin
  if auth.uid() is not null$old$,$new$begin
  <<daily_scope>>
  begin
  if auth.uid() is not null$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$  v_error text := null;$old$,$new$  v_error text := null;
  v_regions text[];
  v_previous_regions text:=current_setting('ugerod.daily_preferred_regions',true);
  v_scoped_result jsonb;
  v_daily_detail text;$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$  v_environment := upper(coalesce(v_session.planned_environment_code,'UNKNOWN'));$old$,$new$  v_environment := upper(coalesce(v_session.planned_environment_code,'UNKNOWN'));
  if jsonb_typeof(v_session.planning_context_json->'daily_preferred_regions')='array' then
    v_regions:=array(select jsonb_array_elements_text(v_session.planning_context_json->'daily_preferred_regions'));
  end if;
  perform set_config('ugerod.daily_preferred_regions',coalesce(v_regions::text,''),true);$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$    return public.change_gym_session_plan_fast_v2(p_user_id,p_session_id)
      || jsonb_build_object('whole_session_router_version','whole-session-environment-router-v4');$old$,$new$    v_result:=public.change_gym_session_plan_fast_v2(p_user_id,p_session_id);
    if cardinality(v_regions)>1 and v_result->>'status'='APPLIED' then
      perform ugerod_private.daily_generation_result_v1(p_user_id,jsonb_build_object(
        'status','generated','session_id',v_result->>'new_session_id'),v_regions);
    end if;
    return v_result||jsonb_build_object('whole_session_router_version','whole-session-environment-router-v4');$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$      return v_result || jsonb_build_object(
        'whole_session_router_version'$old$,$new$      if cardinality(v_regions)>1 then
        perform ugerod_private.daily_generation_result_v1(p_user_id,jsonb_build_object(
          'status','generated','session_id',v_new_session_id),v_regions);
      end if;
      return v_result || jsonb_build_object(
        'whole_session_router_version'$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$    return v_result || jsonb_build_object(
      'whole_session_router_version'$old$,$new$    if cardinality(v_regions)>1 then
      perform ugerod_private.daily_generation_result_v1(p_user_id,jsonb_build_object(
        'status','generated','session_id',v_new_session_id),v_regions);
    end if;
    return v_result || jsonb_build_object(
      'whole_session_router_version'$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$    exception when others then
      v_error:=sqlerrm;$old$,$new$    exception when sqlstate 'UG002' then raise;
    when others then
      v_error:=sqlerrm;$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$  exception when others then
    v_error:=sqlerrm;$old$,$new$  exception when sqlstate 'UG002' then raise;
  when others then
    v_error:=sqlerrm;$new$);
  definition:=pg_temp.daily_region_replace_once(definition,$old$end;
$function$$old$,$new$exception when sqlstate 'UG002' then
  get stacked diagnostics v_daily_detail=pg_exception_detail;
  return v_daily_detail::jsonb||jsonb_build_object('status','NOT_AVAILABLE',
    'reason','DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE','session_id',p_session_id,'mutated',false);
end;
$function$$new$);
  -- All return paths in the reviewed router pass the result out through one
  -- exit, where the previous setting is restored even on structured refusal.
  if regexp_count(definition,E'^[ \\t]*return[ \\t]+[^;]+;',1,'iw')<>7 then
    raise exception 'Unexpected return sites in Plan B multizone';
  end if;
  definition:=regexp_replace(definition,E'^([ \\t]*)return[ \\t]+([^;]+);',
    E'\\1v_scoped_result:=(\\2); exit daily_scope;', 'giw');
  definition:=pg_temp.daily_region_replace_once(definition,$old$end;
$function$$old$,$new$  end daily_scope;
  perform set_config('ugerod.daily_preferred_regions',coalesce(v_previous_regions,''),true);
  return v_scoped_result;
end;
$function$$new$);
  execute definition;

  fn:='public.change_outdoor_session_plan_fast_v1(uuid,uuid)'::regprocedure;
  definition:=pg_get_functiondef(fn);
  if md5(definition)<>'93600467e440bcb0c456cb9588b6efa6' then
    raise exception 'Rebase daily multizone integration on %',fn;
  end if;
  definition:=pg_temp.daily_region_replace_once(definition,$old$        coalesce(v_session.target_region,'Full Body'),$old$,$new$        case when coalesce(cardinality(public.daily_generation_regions_v1()),0)<2
          then coalesce(v_session.target_region,'Full Body') end,$new$);
  execute definition;

  fn:='public.change_workout_skill_plan_v1(uuid,uuid,text)'::regprocedure;
  definition:=pg_get_functiondef(fn);
  if md5(definition)<>'5f14e6c4045debeb56b0f846b3f7ba60' then
    raise exception 'Rebase daily multizone integration on %',fn;
  end if;
  definition:=pg_temp.daily_region_replace_once(definition,$old$begin
  return public.change_workout_skill_plan_fast_v1(p_user_id,p_session_id,p_action);
end;$old$,$new$declare
  v_session public.workout_sessions%rowtype;
  v_result jsonb;
begin
  if auth.uid() is not null and auth.uid() is distinct from p_user_id then
    raise exception 'Forbidden user' using errcode='42501';
  end if;
  select * into v_session from public.workout_sessions
  where id=p_session_id and user_id=p_user_id and planning_context_json ? 'daily_preferred_regions'
  for update;
  v_result:=public.change_workout_skill_plan_fast_v1(p_user_id,p_session_id,p_action);
  if v_session.id is not null and v_result->>'status'='APPLIED' then
    perform ugerod_private.daily_preserve_coverage_v1(p_user_id,p_session_id,
      v_session.planning_context_json,v_session.generated_workout);
  end if;
  return v_result;
exception when sqlstate 'UG003' then
  return jsonb_build_object('status','NOT_AVAILABLE','reason','DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE','mutated',false);
end;$new$);
  execute definition;

end;
$integration$;
