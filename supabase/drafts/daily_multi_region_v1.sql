-- WORK IN PROGRESS: NOT AN ACTIVE MIGRATION. Do not deploy directly.
-- Requires staging integration/rollback QA and explicit release wiring.
-- Catalogue-backed daily multi-zone candidate and coverage primitives.
-- Existing scalar generation, Composer and current full-body logic remain unchanged.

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

  -- Evaluate the expensive candidate pool once, then bound the compile search.
  select coalesce(jsonb_agg(to_jsonb(cp)),'[]'::jsonb) into v_pool
  from public.daily_multi_region_candidate_pool_v1(p_user_id,p_focus,p_duration_minutes,p_readiness,v_regions,
    p_progression_intent,p_zone_terms,p_inventory,catalogue_v23.work_block_role(),p_max_complexity,p_max_difficulty,80) cp;

  v_consider_families:=catalogue_v22.active_at();
  if v_consider_families then
    v_initial_repeats:=catalogue_v22.wod_family_repeat_count(v_candidate->'exercises');
    v_current_repeats:=v_initial_repeats;
  end if;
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
$function$

revoke execute on function public.daily_multi_region_normalize_v1(text[]) from public, anon, authenticated;
revoke execute on function public.daily_exercise_regions_v1(text) from public, anon, authenticated;
revoke execute on function public.daily_multi_region_candidate_pool_v1(uuid,text,integer,text,text[],text,text[],jsonb,text,integer,text,integer) from public, anon, authenticated;
revoke execute on function public.daily_multi_region_exposure_v1(jsonb,text[]) from public, anon, authenticated;
revoke execute on function public.daily_validate_multi_region_plan_v1(jsonb,text[]) from public, anon, authenticated;
revoke execute on function public.c4_apply_daily_multi_region_balance_v1(uuid,jsonb,text,integer,text,text,text,text[],jsonb,integer,text,integer,text,text[]) from public, anon, authenticated;
