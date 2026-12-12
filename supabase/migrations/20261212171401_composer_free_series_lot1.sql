-- #42 #57. Install versioned free composition on the verified post-#48 contracts.
set local lock_timeout='2s';

create function ugerod_private.composer_free_series_time_v1(
  out_ex jsonb, block_type text, m integer
) returns jsonb language plpgsql stable security invoker set search_path to ''
as $time$
declare
  x jsonb; dose jsonb; unit jsonb; previous_dose jsonb; allowance jsonb;
  actual_sets int; actual_rest numeric; elapsed numeric;
  active_s numeric:=0; recovery_s numeric:=0; transition_s numeric:=0;
  side_s numeric:=0; change_rest_s numeric:=0; setup_s numeric; load_s numeric;
begin
  if jsonb_typeof(out_ex) is distinct from 'array' or jsonb_array_length(out_ex)=0 or m is null or m<=0 then return null; end if;
  for x in select value from jsonb_array_elements(out_ex) loop
    dose:=x->'prescription';
    unit:=x->'unit_estimate';
    if jsonb_typeof(dose->'sets') is distinct from 'number' or (dose->>'sets')::numeric<=0
      or jsonb_typeof(dose->'rest_seconds') is distinct from 'number' or (dose->>'rest_seconds')::numeric<0
      or unit->>'estimated_active_work_seconds' is null or unit->>'estimated_transition_seconds' is null
      or unit->>'estimate_basis'='fallback_20_seconds' then return null; end if;
     actual_sets:=(dose->>'sets')::int;
     actual_rest:=(dose->>'rest_seconds')::numeric;
     active_s:=active_s+actual_sets*(unit->>'estimated_active_work_seconds')::numeric;
     transition_s:=transition_s+actual_sets*(unit->>'estimated_transition_seconds')::numeric;
     recovery_s:=recovery_s+greatest(0,actual_sets-1)*actual_rest;
     if (dose->>'execution_target_reps' is not null and dose->>'reps_semantics'='per_side') or
        (dose->>'execution_target_duration_seconds' is not null and dose->>'duration_semantics'='per_side') or
        (dose->>'execution_target_distance_meters' is not null and dose->>'distance_semantics'='per_side') or
        (dose->>'execution_target_count' is not null and dose->>'count_semantics'='per_side') then
       side_s:=side_s+actual_sets*greatest(0,coalesce((dose->>'rest_between_sides_seconds')::numeric,0));
     end if;
     if previous_dose is not null then
       change_rest_s:=change_rest_s+greatest(0,coalesce((previous_dose->>'rest_between_exercises_seconds')::numeric,0));
     end if;
     previous_dose:=dose;
  end loop;
   allowance:=public.ugerod_estimate_block_elapsed_v1(jsonb_build_object('block_key',lower(block_type),'mechanic','SETS_REPS','duration_minutes',m,'exercises',out_ex));
   setup_s:=coalesce((allowance->>'setup_seconds')::numeric,0);
   load_s:=coalesce((allowance->>'load_adjustment_seconds')::numeric,0);
   elapsed:=ceil(active_s+recovery_s+transition_s+side_s+change_rest_s+setup_s+load_s);
  return jsonb_build_object('budget_seconds',m*60,'prescribed_seconds',elapsed,
      'utilization_percent',round(elapsed*100.0/(m*60),2),'unused_seconds',m*60-elapsed,
      'components',jsonb_build_object('active_seconds',active_s,'rest_between_sets_seconds',recovery_s,
        'rest_between_sides_seconds',side_s,'rest_between_exercises_seconds',change_rest_s,
        'c3_transition_seconds',transition_s,'setup_seconds',setup_s,'load_adjustment_seconds',load_s),
      'estimate_version','COMPOSER_SEQUENTIAL_C3_V1','operational_allowances_are_estimates',true);
end $time$;
revoke all on function ugerod_private.composer_free_series_time_v1(jsonb,text,integer) from public,anon,authenticated;

create function ugerod_private.composer_free_series_workload_v1(out_ex jsonb, active_s numeric)
returns jsonb language plpgsql stable security invoker set search_path to ''
as $workload$
declare
  x jsonb; actual_sets int; projection_one jsonb;
  weighted numeric; max_weighted numeric; reps_total numeric; projection jsonb;
begin
     weighted:=0;max_weighted:=0;reps_total:=0;
     for x in select value from jsonb_array_elements(out_ex) loop
       actual_sets:=(x#>>'{prescription,sets}')::int;
       projection_one:=public.c4_candidate_workload_projection_v1(
         jsonb_build_object('mechanic','SETS_REPS','exercises',jsonb_build_array(x),
           'c4_final',jsonb_build_object('predicted_volume',jsonb_build_object('active_work_seconds',actual_sets*(x#>>'{unit_estimate,estimated_active_work_seconds}')::numeric),
           'mechanic_json',jsonb_build_object('parameters',jsonb_build_object('sets',actual_sets)))),'c3-sim-default');
       weighted:=weighted+(projection_one->>'weighted_work_seconds')::numeric;
       max_weighted:=greatest(max_weighted,(projection_one->>'max_single_exercise_weighted_seconds')::numeric);
       reps_total:=reps_total+(projection_one->>'total_reps')::numeric;
     end loop;
     projection:=jsonb_build_object('weighted_work_seconds',weighted,'max_single_exercise_weighted_seconds',max_weighted,'total_reps',reps_total,'active_work_seconds',active_s);
  return projection;
end $workload$;
revoke all on function ugerod_private.composer_free_series_workload_v1(jsonb,numeric) from public,anon,authenticated;

create function public.week_composer_free_series_v1(p_user_id uuid,p_context jsonb)
returns jsonb language plpgsql stable security invoker set search_path to public,pg_temp
as $candidate$
declare
 prefs jsonb:=public.week_composer_preferences_v1(p_context);
 env text:=upper(coalesce(p_context->>'environment_code',''));
 focus text:=coalesce(p_context->>'focus','');
 m int:=(p_context->>'block_minutes')::int;
 duration int:=(p_context->>'session_minutes')::int;
 readiness text:=public.normalize_session_readiness(coalesce(p_context->>'readiness','normal'));
 intent text:=coalesce(p_context->>'progression_intent','MAINTAIN');
 chosen jsonb:=p_context->'exercises';
 block_type text:=upper(coalesce(p_context->>'block_type','SKILL'));
 manual boolean:=coalesce(p_context->>'selection_mode','MANUAL')='MANUAL';
 advisory jsonb; best_gap numeric; gap numeric;
 edit jsonb;
 equipment text[]; pain text[]; inventory jsonb; max_complexity int; region text; v_street_catalog jsonb;
 x jsonb; row_e record; v_id text; seen text[]:='{}';
 stimulus jsonb; dose jsonb; unit jsonb; base_doses jsonb:='[]'; out_ex jsonb; v_name text;
 max_sets int; sets int; rest_s numeric; unit_count int; lo numeric; hi numeric; target numeric;
 active_s numeric; elapsed numeric; candidate jsonb; gate jsonb; projection jsonb; envelope jsonb; block_time jsonb;
 best jsonb; trials jsonb:='[]'; v_reason text;
begin
 if auth.uid() is null or auth.uid()<>p_user_id then raise exception 'FORBIDDEN_TRAINING_SKILL_CANDIDATE' using errcode='42501'; end if;
 if (block_type='SKILL' and prefs->>'skill_target_path_key' is not null) or block_type not in ('SKILL','STRENGTH')
   or (env not in ('HOME','BOX','GYM') and (env<>'OUTDOOR' or p_context->>'outdoor_engine_version' is distinct from 'COMPOSER_OUTDOOR_V1')) then
   return jsonb_build_object('status','NOT_APPLICABLE','reason','PRESERVE_EXISTING_SKILL_CONTRACT');
 end if;
 if m is null or m not between 2 and 90 or duration is null or duration not between 20 and 90 or m>duration
  or jsonb_typeof(chosen) is distinct from 'array' or jsonb_array_length(chosen)<1 then
   return jsonb_build_object('status','REJECTED','reason','INVALID_STRENGTH_CONTEXT');
 end if;
 if env='OUTDOOR' and public.outdoor_place_context_v1(
    p_context#>>'{outdoor_context,place_code}',p_context#>>'{outdoor_context,surface_code}')->>'effective_surface_code' is null then
   return jsonb_build_object('status','REJECTED','reason','OUTDOOR_SURFACE_REQUIRED');
 end if;
 select coalesce(array_agg(value),'{}') into equipment from jsonb_array_elements_text(coalesce(p_context->'equipment_names','[]'));
 select coalesce(array_agg(value),'{}') into pain from jsonb_array_elements_text(coalesce(p_context->'pain_zones','[]'));
 inventory:=public.resolve_user_equipment_inventory(p_user_id,equipment,'c4-final-default',env);
 max_complexity:=public.c4_user_max_swap_complexity(p_user_id,readiness);
 region:=case when jsonb_array_length(prefs->'preferred_regions')=1 then prefs#>>'{preferred_regions,0}' else null end;
 if env='OUTDOOR' and block_type='SKILL' then v_street_catalog:=public.week_composer_outdoor_gym_catalog_v1(); end if;
 -- Retain the current Skill context predicates; Strength alone is insufficient.
 for x in select value from jsonb_array_elements(chosen) loop
   v_id:=x->>'id';
   select e.id,e.technical_complexity,e.warmup_only,e.manual_selectable,e.coach_selectable into row_e from public.exercises e where e.id=v_id;
   if row_e.id is null or v_id=any(seen) then return jsonb_build_object('status','REJECTED','reason','INVALID_OR_DUPLICATE_EXERCISE','exercise_id',v_id); end if;
   if (manual and row_e.manual_selectable is not true) or (not manual and row_e.coach_selectable is not true) then
     return jsonb_build_object('status','REJECTED','reason','EXERCISE_SELECTION_CLOSED','exercise_id',v_id);
   end if;
   if env='OUTDOOR' and v_id='EX313' then
     return jsonb_build_object('status','REJECTED','reason','OUTDOOR_CARDIO_REQUIRES_PROTOCOL','exercise_id',v_id);
   end if;
   if env='OUTDOOR' and block_type='SKILL' and not (v_street_catalog ? v_id) then
     return jsonb_build_object('status','REJECTED','reason','OUTDOOR_GYM_CATALOG_REQUIRED','exercise_id',v_id);
   end if;
   seen:=array_append(seen,v_id);
   if not public.exercise_environment_eligible_v1(v_id,env)
      or not public.exercise_equipment_compatible(v_id,inventory)
      or not public.exercise_safe_for_zones(v_id,public.normalize_body_zone_ids(pain))
      or coalesce(row_e.technical_complexity,99)>max_complexity
      or coalesce(row_e.warmup_only,false) then
      return jsonb_build_object('status','REJECTED','reason','SKILL_CONTEXT_INCOMPATIBLE','exercise_id',v_id);
   end if;
 end loop;

 -- Existing C4 strength policy: minimum two sets in the existing finalizer;
 -- maximum from C4 policy and recovery from C3 policy, never new constants.
 select (config#>>'{mechanic_defaults,strength_max_sets}')::int into max_sets
 from public.session_engine_policy where policy_key='c4-final-default';
 select (config#>>'{operational_assumptions,strength_rest_seconds}')::numeric into rest_s
 from public.session_engine_policy where policy_key='c3-sim-default';
 if max_sets is null or max_sets<2 or rest_s is null or rest_s<0 then
   return jsonb_build_object('status','REJECTED','reason','MISSING_STRENGTH_POLICY');
 end if;
 stimulus:=public.build_session_stimulus_target(focus,duration,readiness,region,intent,'c1-default');
 -- C2 owns the dose; existing #57 projection selects an exact target without
 -- inventing a quantity or altering the range. Ambiguous units fail closed.
 for x in select value from jsonb_array_elements(chosen) loop
   v_id:=x->>'id';
   select coalesce(e.display_name,e.name) into v_name from public.exercises e where e.id=v_id;
   dose:=public.m72_execution_target_prescription(public.c2_solver_prescription(p_user_id,v_id,stimulus,'STRENGTH',intent,inventory));
   unit_count:=num_nonnulls(dose->>'execution_target_reps',dose->>'execution_target_duration_seconds',dose->>'execution_target_distance_meters',dose->>'execution_target_count');
   if unit_count<>1 then
     return jsonb_build_object('status','REJECTED','reason','UNSUPPORTED_OR_AMBIGUOUS_UNIT','exercise_id',v_id);
   end if;
   if dose->>'execution_target_reps' is not null then
     lo:=(dose->>'reps_min')::numeric; hi:=(dose->>'reps_max')::numeric; target:=(dose->>'execution_target_reps')::numeric;
     dose:=dose||jsonb_build_object('reps',target);
   elsif dose->>'execution_target_duration_seconds' is not null then
     lo:=(dose->>'duration_seconds_min')::numeric; hi:=(dose->>'duration_seconds_max')::numeric; target:=(dose->>'execution_target_duration_seconds')::numeric;
     dose:=dose||jsonb_build_object('duration_seconds',target);
   elsif dose->>'execution_target_distance_meters' is not null then
     lo:=(dose->>'distance_meters_min')::numeric; hi:=(dose->>'distance_meters_max')::numeric; target:=(dose->>'execution_target_distance_meters')::numeric;
     dose:=dose||jsonb_build_object('distance_meters',target);
   else
     target:=(dose->>'execution_target_count')::numeric;
     lo:=target; hi:=target;
   end if;
   if target is null or target<=0 or trunc(target)<>target or lo is null or hi is null or target not between lo and hi then
     return jsonb_build_object('status','REJECTED','reason','TARGET_OUTSIDE_C2_BOUNDS','exercise_id',v_id);
   end if;
   dose:=public.week_composer_manual_exercise_v1(v_id,dose||jsonb_build_object('block_mechanic','SETS_REPS'),'{}'::jsonb,block_type,null);
   unit:=public.c3_unit_estimate(v_id,dose,'c3-sim-default');
   if dose->>'execution_target_count' is not null and (
        unit->>'count_unit' is distinct from dose->>'count_unit'
        or (unit->>'reps_each')::numeric is distinct from target
        or unit->>'count_unit' is null) then
     return jsonb_build_object('status','REJECTED','reason','UNSUPPORTED_OR_AMBIGUOUS_UNIT','exercise_id',v_id);
   end if;
   if unit->>'estimate_basis'='fallback_20_seconds'
    or (dose->>'execution_target_reps' is not null and (unit->>'reps_each')::numeric is distinct from target)
    or (dose->>'execution_target_duration_seconds' is not null and (unit->>'duration_seconds')::numeric is distinct from target)
    or (dose->>'execution_target_distance_meters' is not null and (unit->>'distance_meters')::numeric is distinct from target) then
      return jsonb_build_object('status','REJECTED','reason','C3_EXECUTION_UNIT_DRIFT','exercise_id',v_id);
   end if;
   base_doses:=base_doses||jsonb_build_array(jsonb_build_object('id',v_id,'exercise_id',v_id,'name',v_name,'prescription',dose,'unit_estimate',unit,'manual_dose',coalesce(x->'manual_dose','{}'::jsonb)));
 end loop;
 -- The same C4 set bounds are explored against the actual sequential Player
 -- contract, rather than its historical round-style rest approximation.
 for sets in (case when manual then 1 else 2 end)..max_sets loop
   out_ex:='[]';
   for x in select value from jsonb_array_elements(base_doses) loop
     dose:=x->'prescription'; unit:=x->'unit_estimate';
     dose:=dose||jsonb_build_object('sets',sets,'rest_seconds',rest_s,'rest_between_sets_seconds',rest_s,
       'block_role',lower(block_type),'source','COMPOSER_FREE_SERIES_V1',
       'composer_series_version','COMPOSER_FREE_SERIES_V1',
       'finalized',true,'duration_budget_minutes',m,
       'text',sets||' × '||case when dose->>'execution_target_reps' is not null then (dose->>'execution_target_reps')||' reps'||case when dose->>'reps_semantics'='per_side' then ' / côté' else '' end
         when dose->>'execution_target_duration_seconds' is not null then (dose->>'execution_target_duration_seconds')||' s'||case when dose->>'duration_semantics'='per_side' then ' / côté' else '' end
         when dose->>'execution_target_count' is not null then (dose->>'execution_target_count')||' '||(dose->>'count_unit')
           ||case dose->>'count_semantics' when 'per_side' then ' / côté' else ' au total' end
         else (dose->>'execution_target_distance_meters')||' m'||case when dose->>'distance_semantics'='per_side' then ' / côté' else '' end end||' · repos '||rest_s||' s');
     if manual then
       edit:=coalesce(x->'manual_dose','{}');
       dose:=public.week_composer_manual_exercise_v1(x->>'id',dose,edit,block_type,null);
       if dose->>'execution_target_count' is not null then
         dose:=dose||jsonb_build_object('text',(dose->>'sets')||' × '||(dose->>'execution_target_count')||' '||(dose->>'count_unit')
          ||case dose->>'count_semantics' when 'per_side' then ' / côté' else ' au total' end);
       end if;
       unit:=public.week_composer_manual_unit_v1(x->>'id',dose);
     end if;
     out_ex:=out_ex||jsonb_build_array((x-'manual_dose')||jsonb_build_object('prescription',dose,'unit_estimate',unit));
   end loop;
   block_time:=ugerod_private.composer_free_series_time_v1(out_ex,block_type,m);
   if block_time is null then return jsonb_build_object('status','REJECTED','reason','C3_EXECUTION_UNIT_DRIFT'); end if;
   elapsed:=(block_time->>'prescribed_seconds')::numeric;
   active_s:=(block_time#>>'{components,active_seconds}')::numeric;
   v_reason:=null;
   advisory:='[]';
   if elapsed>m*60 then
     if manual then advisory:=advisory||jsonb_build_array('DURATION_OVER_TARGET'); else v_reason:='EXACT_ELAPSED_OVER_BUDGET'; end if;
   end if;
   candidate:=jsonb_build_object('mechanic','SETS_REPS','exercises',out_ex,
     'c4_final',jsonb_build_object('feasible',true,'predicted_volume',jsonb_build_object('active_work_seconds',active_s),
       'mechanic_json',jsonb_build_object('parameters',jsonb_build_object('sets',sets))));
   if v_reason is null then
     gate:=public.c4_candidate_quality_gate(candidate,readiness,focus,pain,inventory,max_complexity,'c4-final-default');
     if not coalesce((gate->>'pass')::boolean,false) then
       if manual and not exists(select 1 from jsonb_array_elements_text(gate->'hard_gate_reasons') r where r not in ('MAX_JUMP_COUNT','HIGH_JOINT_IMPACT_COUNT','CONDITIONING_ANCHOR_REQUIRED')) then
         advisory:=advisory||gate->'hard_gate_reasons';
       else v_reason:='C4_QUALITY_GATE'; end if;
     end if;
   end if;
   if v_reason is null then
     -- Calculate each actual dose separately, including edited, unequal sets.
     projection:=ugerod_private.composer_free_series_workload_v1(out_ex,active_s);
     envelope:=public.c4_athlete_workload_envelope_v1(p_user_id,m,focus,readiness,intent,jsonb_array_length(out_ex));
     if (projection->>'weighted_work_seconds')::numeric>(envelope->>'max_weighted_work_seconds')::numeric
        or (projection->>'max_single_exercise_weighted_seconds')::numeric>(envelope->>'max_single_exercise_weighted_seconds')::numeric then
       if manual then advisory:=advisory||jsonb_build_array('HIGH_ESTIMATED_WORKLOAD'); else v_reason:='C4_ATHLETE_WORKLOAD_ENVELOPE'; end if;
     end if;
   end if;
   trials:=trials||jsonb_build_array(jsonb_build_object('sets',sets,'seconds',elapsed,'accepted',v_reason is null,'reason',v_reason));
   -- Prefer a feasible duration, otherwise preserve the complete manual list
   -- with its shortest valid estimate. No count-driven truncation or rejection.
   gap:=case when elapsed<=m*60 then m*60-elapsed else elapsed-m*60+m*60 end;
   if v_reason is null and (best is null or gap<best_gap) then
     best_gap:=gap;
     best:=jsonb_build_object('status','CANDIDATE','source','C2+C4_STRENGTH_POLICY+C3_EXACT_UNITS',
       'version','COMPOSER_FREE_SERIES_V1','block_type',block_type,'exercises',out_ex,'quality_gate',gate,'advisories',advisory,'selection_mode',case when manual then 'MANUAL' else 'AUTOMATIC' end,
       'workload_projection',projection,'workload_envelope',envelope,
       'time',block_time,
       'ready_for_player',false,'requires_session_workload_validation',true);
   end if;
 end loop;
 if best is null then return jsonb_build_object('status','REJECTED','reason','NO_FEASIBLE_SET_COUNT','set_trials',trials); end if;
 return best||jsonb_build_object('set_trials',trials);
end
$candidate$;
revoke all on function public.week_composer_free_series_v1(uuid,jsonb) from public,anon,authenticated;


-- Automatic search only: no sporting exercise-count maximum. Each prefix
-- is evaluated against C2/C3/C4. Stop when every set option is over budget.
create function public.week_composer_free_series_autopick_v1(p_user_id uuid,p_context jsonb)
returns jsonb language plpgsql stable security invoker set search_path to public,pg_temp
as $autopick$
declare choices jsonb:=p_context->'candidates'; subset jsonb; plan jsonb; best jsonb;
 trials jsonb:='[]'; n int; gap numeric; best_gap numeric;
begin
 if auth.uid() is null or auth.uid()<>p_user_id then raise exception 'FORBIDDEN_FREE_SERIES_AUTOPICK' using errcode='42501';end if;
 if jsonb_typeof(choices) is distinct from 'array' or jsonb_array_length(choices)<1
   or exists(select 1 from jsonb_array_elements(choices) x where nullif(x->>'id','') is null)
   or (select count(distinct x->>'id') from jsonb_array_elements(choices) x)<>jsonb_array_length(choices)
 then return jsonb_build_object('status','REJECTED','reason','INVALID_RANKED_SHORTLIST');end if;
 for n in 1..jsonb_array_length(choices) loop
   select jsonb_agg(jsonb_build_object('id',value->>'id') order by ord) into subset from jsonb_array_elements(choices) with ordinality t(value,ord) where ord<=n;
   plan:=public.week_composer_free_series_v1(p_user_id,p_context||jsonb_build_object('exercises',subset,'selection_mode','AUTOMATIC'));
   if plan->>'status'='NOT_APPLICABLE' then return plan;end if;
   trials:=trials||jsonb_build_array(jsonb_build_object('count',n,'status',plan->>'status','reason',plan->>'reason','exercise_id',plan->>'exercise_id','time',plan->'time'));
   if plan->>'status'='CANDIDATE' then
     gap:=(plan#>>'{time,unused_seconds}')::numeric;
     if best is null or gap<best_gap then best:=plan;best_gap:=gap;end if;
   elsif plan->>'exercise_id' is not null then
     exit; -- Longer prefixes contain the same rejected exercise; client can replace it.
   elsif jsonb_array_length(coalesce(plan->'set_trials','[]'))>0
     and not exists(select 1 from jsonb_array_elements(plan->'set_trials') t where t->>'reason' is distinct from 'EXACT_ELAPSED_OVER_BUDGET')
   then exit;end if;
 end loop;
 if best is null then return jsonb_build_object('status','NEEDS_RECOMPOSITION','reason','NO_FEASIBLE_RANKED_PREFIX','trials',trials);end if;
 return best||jsonb_build_object('trials',trials,'selected_exercise_count',jsonb_array_length(best->'exercises'),'selection_scope','RANKED_PREFIX_ONLY');
end $autopick$;
revoke all on function public.week_composer_free_series_autopick_v1(uuid,jsonb) from public,anon,authenticated;

-- Warm-up follows the actual round-based prescription, not the declared budget.
create function public.week_composer_free_warmup_time_v1(p_exercises jsonb,p_minutes int)
returns jsonb language plpgsql stable security invoker set search_path to public,pg_temp
as $warmup$
declare x jsonb; p jsonb; u jsonb; id text; sets int; active_s numeric:=0; transitions_s numeric:=0; side_s numeric:=0; elapsed numeric;
begin
 for x in select value from jsonb_array_elements(p_exercises) loop
   id:=coalesce(x->>'id',x->>'exercise_id');
   p:=coalesce(x->'prescription_json',x->'prescription',x);
   sets:=coalesce((p->>'sets')::int,1);
   u:=public.week_composer_manual_unit_v1(id,p);
   -- Preparation has explicit zero rest between rounds. Include explicit
   -- paired-side recovery only when it is actually prescribed.
   active_s:=active_s+sets*(u->>'estimated_active_work_seconds')::numeric;
   transitions_s:=transitions_s+sets*(u->>'estimated_transition_seconds')::numeric;
   if p->>'reps_semantics'='per_side' or p->>'duration_semantics'='per_side' or p->>'distance_semantics'='per_side' or p->>'count_semantics'='per_side' then
      side_s:=side_s+sets*greatest(0,coalesce((p->>'rest_between_sides_seconds')::numeric,0));
   end if;
 end loop;
 elapsed:=ceil(active_s+transitions_s+side_s);
 return jsonb_build_object('budget_seconds',p_minutes*60,'prescribed_seconds',elapsed,
  'estimate_version','COMPOSER_FREE_WARMUP_C3_V1','components',jsonb_build_object('active_seconds',active_s,'transition_seconds',transitions_s,'rest_between_sides_seconds',side_s),
  'advisories',case when elapsed>p_minutes*60 then '["DURATION_OVER_TARGET"]'::jsonb else '[]'::jsonb end);
end $warmup$;
revoke all on function public.week_composer_free_warmup_time_v1(jsonb,int) from public,anon,authenticated;

do $lot1_guard$
declare
  fn regprocedure;
  old_def text;
  new_def text;
  metadata jsonb;
begin
  fn:='public.week_composer_skill_context_v1(jsonb,jsonb,text[],text[],text)'::regprocedure;
  old_def:=pg_get_functiondef(fn);
  if md5(old_def) is distinct from '787d5a3736e6a056d8f8fa0066146055' then
    raise exception 'Lot 1: unexpected source for %',fn;
  end if;
  new_def:=old_def;
  select to_jsonb(p)-'prosrc' into metadata from pg_proc p where p.oid=fn;
  new_def:=replace(new_def,$patch0$ select public.week_composer_outdoor_context_v1(p_draft)||jsonb_build_object('preferences',public.week_composer_preferences_v1(p_draft),
   'session_minutes',p_draft->'duration_minutes','block_minutes',p_block->'minutes',
   'environment_code',p_draft->'environment_code','focus',p_draft#>'{intent,focus}',
   'progression_intent',coalesce(p_draft->>'progression_intent','MAINTAIN'),
$patch0$,$patch0$ select public.week_composer_outdoor_context_v1(p_draft)||jsonb_build_object('preferences',public.week_composer_preferences_v1(p_draft),
   'session_minutes',p_draft->'duration_minutes','block_minutes',p_block->'minutes',
   'free_selection_version',p_draft->'free_selection_version','block_type',p_block->'type','selection_mode',coalesce(p_block->>'selection_mode','MANUAL'),
   'environment_code',p_draft->'environment_code','focus',p_draft#>'{intent,focus}',
   'progression_intent',coalesce(p_draft->>'progression_intent','MAINTAIN'),
$patch0$);
  if md5(new_def) is distinct from '95d52d548d2a3fd57cb25042300d671f' then
    raise exception 'Lot 1: ambiguous patch for %',fn;
  end if;
  execute new_def;
  if (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=fn) is distinct from metadata
    or pg_get_functiondef(fn) is distinct from new_def then
    raise exception 'Lot 1: metadata or definition changed for %',fn;
  end if;

  fn:='public.week_composer_skill_authority_v1(uuid,jsonb)'::regprocedure;
  old_def:=pg_get_functiondef(fn);
  if md5(old_def) is distinct from '65c1a97fab73d404e2092d92fbf86932' then
    raise exception 'Lot 1: unexpected source for %',fn;
  end if;
  new_def:=old_def;
  select to_jsonb(p)-'prosrc' into metadata from pg_proc p where p.oid=fn;
  new_def:=replace(new_def,$patch0$   or minutes>duration or env not in ('HOME','BOX','GYM','OUTDOOR') or jsonb_typeof(chosen)<>'array' then
   raise exception 'INVALID_COMPOSER_SKILL_CONTEXT';
 end if;
 if jsonb_array_length(chosen)>3 then
$patch0$,$patch0$   or minutes>duration or env not in ('HOME','BOX','GYM','OUTDOOR') or jsonb_typeof(chosen)<>'array' then
   raise exception 'INVALID_COMPOSER_SKILL_CONTEXT';
 end if;
 if p_context->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1'
   and (env in ('HOME','BOX','GYM') or (env='OUTDOOR' and p_context->>'outdoor_engine_version'='COMPOSER_OUTDOOR_V1'))
   and (coalesce(p_context->>'block_type','SKILL')='STRENGTH' or target is null) then
   if env='OUTDOOR' and coalesce(p_context->>'block_type','SKILL')='SKILL' and propose
     and coalesce(p_context->>'selection_mode','MANUAL')='AUTOMATIC' then
     select coalesce(array_agg(value),'{}') into equipment from jsonb_array_elements_text(coalesce(p_context->'equipment_names','[]'));
     select coalesce(array_agg(value),'{}') into pain from jsonb_array_elements_text(coalesce(p_context->'pain_zones','[]'));
     inventory:=public.resolve_user_equipment_inventory(p_user_id,equipment,'c4-final-default',env);
     complexity:=public.c4_user_max_swap_complexity(p_user_id,readiness);
     plan:=public.outdoor_build_street_gym_block_v1(p_user_id,pain,inventory,complexity,'Intermédiaire',minutes,intent);
     if plan->>'status' is distinct from 'READY' then
       return jsonb_build_object('status','NEEDS_RECOMPOSITION','reason','OUTDOOR_GYM_UNAVAILABLE','block_type','SKILL');
     end if;
     select coalesce(jsonb_agg(jsonb_build_object('id',coalesce(value->>'id',value->>'exercise_id')) order by ord),'[]')
       into b from jsonb_array_elements(plan->'exercises') with ordinality e(value,ord)
       where jsonb_typeof(p_context->'candidates') is distinct from 'array'
         or p_context->'candidates' @> jsonb_build_array(jsonb_build_object('id',coalesce(value->>'id',value->>'exercise_id')));
     if jsonb_array_length(b)=0 then
       return jsonb_build_object('status','NEEDS_RECOMPOSITION','reason','OUTDOOR_GYM_UNAVAILABLE','block_type','SKILL');
     end if;
     plan:=public.week_composer_free_series_autopick_v1(p_user_id,p_context||jsonb_build_object('candidates',b));
     if plan->>'status'='CANDIDATE' then return plan||jsonb_build_object('status','READY','minutes',minutes); end if;
     return plan||jsonb_build_object('status','NEEDS_RECOMPOSITION');
   end if;
   if propose and jsonb_typeof(p_context->'candidates')='array' then
     plan:=public.week_composer_free_series_autopick_v1(p_user_id,p_context);
   else
     plan:=public.week_composer_free_series_v1(p_user_id,p_context);
   end if;
   if plan->>'status'='CANDIDATE' then return plan||jsonb_build_object('status','READY','minutes',minutes);end if;
   return plan||jsonb_build_object('status','NEEDS_RECOMPOSITION');
 end if;
 if jsonb_array_length(chosen)>3 then
$patch0$);
  if md5(new_def) is distinct from '37fd879a6cef51142aa16ac92292e54c' then
    raise exception 'Lot 1: ambiguous patch for %',fn;
  end if;
  execute new_def;
  if (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=fn) is distinct from metadata
    or pg_get_functiondef(fn) is distinct from new_def then
    raise exception 'Lot 1: metadata or definition changed for %',fn;
  end if;

  fn:='public.week_composer_prescription_preview_v1(uuid,jsonb,text[])'::regprocedure;
  old_def:=pg_get_functiondef(fn);
  if md5(old_def) is distinct from '23b0e18fc0d1db490b80902bbb6ee576' then
    raise exception 'Lot 1: unexpected source for %',fn;
  end if;
  new_def:=old_def;
  select to_jsonb(p)-'prosrc' into metadata from pg_proc p where p.oid=fn;
  new_def:=replace(new_def,$patch0$   IF k NOT IN ('WARMUP','TABATA','STRENGTH','SKILL','WOD','CARDIO') OR n NOT BETWEEN 2 AND 90
     OR k=ANY(seen) OR jsonb_typeof(b->'exercises')<>'array'
     OR jsonb_array_length(b->'exercises') NOT BETWEEN 1 AND 8 THEN
     RAISE EXCEPTION 'INVALID_PREVIEW_BLOCK';
   END IF;
$patch0$,$patch0$   IF k NOT IN ('WARMUP','TABATA','STRENGTH','SKILL','WOD','CARDIO') OR n NOT BETWEEN 2 AND 90
     OR k=ANY(seen) OR jsonb_typeof(b->'exercises')<>'array'
     OR jsonb_array_length(b->'exercises')<1
     OR (jsonb_array_length(b->'exercises')>8 AND NOT coalesce((p_draft->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1' AND (p_draft->>'environment_code' IN ('HOME','BOX','GYM') OR (p_draft->>'environment_code'='OUTDOOR' AND p_draft->>'outdoor_engine_version'='COMPOSER_OUTDOOR_V1'))) AND (k IN ('STRENGTH','WARMUP') OR (k='SKILL' AND public.week_composer_preferences_v1(p_draft)->>'skill_target_path_key' IS NULL)),false)) THEN
     RAISE EXCEPTION 'INVALID_PREVIEW_BLOCK';
   END IF;
$patch0$);
  new_def:=replace(new_def,$patch1$       'variant_key',p_draft#>>'{mechanic,variant_key}','parameters',wod_plan->'parameters',
       'time',wod_plan->'time','exercises',exercises,'source',wod_plan->>'source'));
     continue;
   end if;
$patch1$,$patch1$       'variant_key',p_draft#>>'{mechanic,variant_key}','parameters',wod_plan->'parameters',
       'time',wod_plan->'time','exercises',exercises,'source',wod_plan->>'source'));
     continue;
   end if;
   if (p_draft->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1' AND (p_draft->>'environment_code' IN ('HOME','BOX','GYM') OR (p_draft->>'environment_code'='OUTDOOR' AND p_draft->>'outdoor_engine_version'='COMPOSER_OUTDOOR_V1'))) and (k='STRENGTH' or (k='SKILL' and public.week_composer_preferences_v1(p_draft)->>'skill_target_path_key' is null)) then
     skill_plan:=public.week_composer_skill_authority_v1(p_user_id,public.week_composer_skill_context_v1(p_draft,b,p_equipment_names));
     if skill_plan->>'status'<>'READY' then return skill_plan||jsonb_build_object('block_minutes',n);end if;
     select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id',e->>'exercise_id','name',e->>'name',
       'reps',e#>'{prescription,execution_target_reps}','reps_semantics',e#>'{prescription,reps_semantics}',
       'duration_seconds',e#>'{prescription,execution_target_duration_seconds}','duration_semantics',e#>'{prescription,duration_semantics}',
       'distance_meters',e#>'{prescription,execution_target_distance_meters}','distance_semantics',e#>'{prescription,distance_semantics}',
       'sets',e#>'{prescription,sets}','rest_seconds',e#>'{prescription,rest_seconds}',
       'load_kg',e#>'{prescription,load_kg}','load_scope',e#>'{prescription,load_scope}',
       'prescription_json',e->'prescription')) order by ord) into exercises
       from jsonb_array_elements(skill_plan->'exercises') with ordinality t(e,ord);
     blocks:=blocks||jsonb_build_array(jsonb_build_object('type',k,'minutes',n,'source','COMPOSER_FREE_SERIES_V1',
       'time',skill_plan->'time','advisories',skill_plan->'advisories','selection_mode',skill_plan->'selection_mode','exercises',exercises));
     continue;
   end if;
$patch1$);
  new_def:=replace(new_def,$patch2$     'rounds',rounds_count,'work_seconds',CASE WHEN k='TABATA' THEN 20 WHEN k='WOD' AND mechanic='HIIT' THEN 40 ELSE NULL END,
     'rest_seconds',CASE WHEN k='TABATA' THEN 10 WHEN k='WOD' AND mechanic='HIIT' THEN 20 ELSE NULL END,
     'exercises',exercises,'time',CASE WHEN k='STRENGTH' THEN strength_plan->'time' ELSE NULL END));
 END LOOP;
 IF total>duration THEN RAISE EXCEPTION 'PREVIEW_TIME_BUDGET_EXCEEDED'; END IF;
 SELECT jsonb_agg(CASE WHEN q.value->>'type' IN ('STRENGTH','SKILL') THEN public.week_composer_manual_series_preview_v1(q.value,a.value) ELSE q.value END ORDER BY q.ordinality)
 INTO blocks FROM jsonb_array_elements(blocks) WITH ORDINALITY q(value,ordinality)
 JOIN jsonb_array_elements(p_draft#>'{architecture,blocks}') a(value) ON a.value->>'type'=q.value->>'type';
$patch2$,$patch2$     'rounds',rounds_count,'work_seconds',CASE WHEN k='TABATA' THEN 20 WHEN k='WOD' AND mechanic='HIIT' THEN 40 ELSE NULL END,
     'rest_seconds',CASE WHEN k='TABATA' THEN 10 WHEN k='WOD' AND mechanic='HIIT' THEN 20 ELSE NULL END,
     'exercises',exercises,'time',CASE WHEN k='STRENGTH' THEN strength_plan->'time'
       WHEN k='WARMUP' AND p_draft->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1' AND (p_draft->>'environment_code' IN ('HOME','BOX','GYM') OR (p_draft->>'environment_code'='OUTDOOR' AND p_draft->>'outdoor_engine_version'='COMPOSER_OUTDOOR_V1')) THEN public.week_composer_free_warmup_time_v1(exercises,n)
       ELSE NULL END));
 END LOOP;
 IF total>duration THEN RAISE EXCEPTION 'PREVIEW_TIME_BUDGET_EXCEEDED'; END IF;
 SELECT jsonb_agg(CASE WHEN q.value->>'type' IN ('STRENGTH','SKILL') AND q.value->>'source' IS DISTINCT FROM 'COMPOSER_FREE_SERIES_V1' THEN public.week_composer_manual_series_preview_v1(q.value,a.value) ELSE q.value END ORDER BY q.ordinality)
 INTO blocks FROM jsonb_array_elements(blocks) WITH ORDINALITY q(value,ordinality)
 JOIN jsonb_array_elements(p_draft#>'{architecture,blocks}') a(value) ON a.value->>'type'=q.value->>'type';
$patch2$);
  if md5(new_def) is distinct from 'ec37368b4df9c97989d0cfc2095f3407' then
    raise exception 'Lot 1: ambiguous patch for %',fn;
  end if;
  execute new_def;
  if (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=fn) is distinct from metadata
    or pg_get_functiondef(fn) is distinct from new_def then
    raise exception 'Lot 1: metadata or definition changed for %',fn;
  end if;

  fn:='public.week_compile_composer_day_j_v1(uuid,uuid,date,integer,text[],text[],text)'::regprocedure;
  old_def:=pg_get_functiondef(fn);
  if md5(old_def) is distinct from 'b698afdd74e22b2be5a146115acaa8cd' then
    raise exception 'Lot 1: unexpected source for %',fn;
  end if;
  new_def:=old_def;
  select to_jsonb(p)-'prosrc' into metadata from pg_proc p where p.oid=fn;
  new_def:=replace(new_def,$patch0$    v_total_minutes:=v_total_minutes+v_minutes;
    if jsonb_typeof(v_b->'exercises')<>'array' or jsonb_array_length(v_b->'exercises')=0
       or jsonb_array_length(v_b->'exercises')>8 then
      raise exception 'COMPOSER_BLOCK_EXERCISES_INVALID_%',v_type;
    end if;
$patch0$,$patch0$    v_total_minutes:=v_total_minutes+v_minutes;
    if jsonb_typeof(v_b->'exercises')<>'array' or jsonb_array_length(v_b->'exercises')=0
       or (jsonb_array_length(v_b->'exercises')>8 and not coalesce((v_draft->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1' AND v_env IN ('HOME','BOX','GYM')) and (v_type IN ('STRENGTH','WARMUP') or (v_type='SKILL' and public.week_composer_preferences_v1(v_draft)->>'skill_target_path_key' is null)),false)) then
      raise exception 'COMPOSER_BLOCK_EXERCISES_INVALID_%',v_type;
    end if;
$patch0$);
  new_def:=replace(new_def,$patch1$      v_params:=jsonb_build_object('rounds',8,'work_seconds',20,'rest_seconds',10,
        'duration_minutes',4,'exercise_count',v_count);
    elsif v_type='STRENGTH' then
      v_strength_plan:=public.week_composer_strength_authority_v2(
$patch1$,$patch1$      v_params:=jsonb_build_object('rounds',8,'work_seconds',20,'rest_seconds',10,
        'duration_minutes',4,'exercise_count',v_count);
    elsif (v_draft->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1' AND v_env IN ('HOME','BOX','GYM')) and (v_type='STRENGTH' or (v_type='SKILL' and public.week_composer_preferences_v1(v_draft)->>'skill_target_path_key' is null)) then
      v_skill_plan:=public.week_composer_skill_authority_v1(p_user_id,public.week_composer_skill_context_v1(v_draft,v_b,p_available_equipment,p_pain_zones,p_readiness::text));
      if v_skill_plan->>'status'<>'READY' then raise exception 'COMPOSER_FREE_SERIES_RECOMPOSITION_REQUIRED_%',v_skill_plan->>'reason';end if;
      v_sets:=null;
      v_params:=jsonb_build_object('duration_minutes',v_minutes,'dose_authority','COMPOSER_FREE_SERIES_V1','time',v_skill_plan->'time','manual_per_exercise',true);
    elsif v_type='STRENGTH' then
      v_strength_plan:=public.week_composer_strength_authority_v2(
$patch1$);
  new_def:=replace(new_def,$patch2$        if v_pres?'execution_target_count' and v_pres?'count_semantics' then v_pres:=v_pres-'reps_semantics';end if;
      end if;
      IF v_program_preview IS NULL AND v_type IN ('STRENGTH','SKILL') THEN
        v_pres:=public.week_composer_manual_exercise_v1(v_id,v_pres,v_e->'manual_dose',v_type,null);
      END IF;
$patch2$,$patch2$        if v_pres?'execution_target_count' and v_pres?'count_semantics' then v_pres:=v_pres-'reps_semantics';end if;
      end if;
      IF v_program_preview IS NULL AND v_type IN ('STRENGTH','SKILL') AND v_pres->>'composer_series_version' IS DISTINCT FROM 'COMPOSER_FREE_SERIES_V1' THEN
        v_pres:=public.week_composer_manual_exercise_v1(v_id,v_pres,v_e->'manual_dose',v_type,null);
      END IF;
$patch2$);
  new_def:=replace(new_def,$patch3$      raise exception 'COMPOSER_DENSITY_EXCEEDS_BUDGET';
    end if;
    IF v_program_preview IS NULL AND v_type IN ('SKILL','STRENGTH') THEN
      v_ctx:=public.week_composer_manual_series_preview_v1(jsonb_build_object('type',v_type,'minutes',v_minutes,'time',v_params->'time','exercises',v_out_exercises),jsonb_build_object('exercises','[]'::jsonb));
      IF v_ctx#>>'{time,manual_estimate}'='true' THEN
$patch3$,$patch3$      raise exception 'COMPOSER_DENSITY_EXCEEDS_BUDGET';
    end if;
    IF v_program_preview IS NULL AND v_type IN ('SKILL','STRENGTH') AND (v_skill_plan->>'version') IS DISTINCT FROM 'COMPOSER_FREE_SERIES_V1' THEN
      v_ctx:=public.week_composer_manual_series_preview_v1(jsonb_build_object('type',v_type,'minutes',v_minutes,'time',v_params->'time','exercises',v_out_exercises),jsonb_build_object('exercises','[]'::jsonb));
      IF v_ctx#>>'{time,manual_estimate}'='true' THEN
$patch3$);
  new_def:=replace(new_def,$patch4$      END IF;
    END IF;
    if v_type='WOD' then
      v_wod_mechanic:=v_mechanic;
$patch4$,$patch4$      END IF;
    END IF;
    if v_type='WARMUP' and v_draft->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1' and v_env in ('HOME','BOX','GYM') then
      v_params:=v_params||jsonb_build_object('time',public.week_composer_free_warmup_time_v1(v_out_exercises,v_minutes));
    end if;
    if v_type='WOD' then
      v_wod_mechanic:=v_mechanic;
$patch4$);
  new_def:=replace(new_def,$patch5$      'exercises',v_out_exercises,'user_editable',true,'manual_selection',true,
      'block_order',v_block_idx,'warmup_rounds',case when v_type='WARMUP' then v_sets else null end
    )||case when v_skill_plan is not null then jsonb_build_object(
      'skill_contract',v_skill_plan->'skill_contract','curriculum',v_skill_plan->'curriculum',
      'skill_path',v_skill_plan->'skill_path','time',v_skill_plan->'time') else '{}'::jsonb end);
  end loop;

$patch5$,$patch5$      'exercises',v_out_exercises,'user_editable',true,'manual_selection',true,
      'block_order',v_block_idx,'warmup_rounds',case when v_type='WARMUP' then v_sets else null end
    )||case when v_type='WARMUP' and v_draft->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1' and v_env in ('HOME','BOX','GYM') then jsonb_build_object('time',v_params->'time') else '{}'::jsonb end||case when v_skill_plan is not null then jsonb_build_object(
      'skill_contract',v_skill_plan->'skill_contract','curriculum',v_skill_plan->'curriculum',
      'skill_path',v_skill_plan->'skill_path','time',v_skill_plan->'time') else '{}'::jsonb end
    ||case when v_skill_plan->>'version'='COMPOSER_FREE_SERIES_V1' then jsonb_build_object('advisories',v_skill_plan->'advisories') else '{}'::jsonb end);
  end loop;

$patch5$);
  if md5(new_def) is distinct from '0afacb0ec3ad056a02a634d5b77fd030' then
    raise exception 'Lot 1: ambiguous patch for %',fn;
  end if;
  execute new_def;
  if (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=fn) is distinct from metadata
    or pg_get_functiondef(fn) is distinct from new_def then
    raise exception 'Lot 1: metadata or definition changed for %',fn;
  end if;

  fn:='public.week_compile_composer_outdoor_day_j_v1(uuid,uuid,date,integer,text[],text[],text,jsonb)'::regprocedure;
  old_def:=pg_get_functiondef(fn);
  if md5(old_def) is distinct from 'c0cf386fc85817da4dfe695653f81134' then
    raise exception 'Lot 1: unexpected source for %',fn;
  end if;
  new_def:=old_def;
  select to_jsonb(p)-'prosrc' into metadata from pg_proc p where p.oid=fn;
  new_def:=replace(new_def,$patch0$  v_block_key text;
  v_type text;
  v_pres jsonb;
  v_solver jsonb;
$patch0$,$patch0$  v_block_key text;
  v_type text;
  v_free_selection boolean;
  v_pres jsonb;
  v_solver jsonb;
$patch0$);
  new_def:=replace(new_def,$patch1$    raise exception 'OUTDOOR_SURFACE_REQUIRED'; end if;
  v_draft:=jsonb_set(v_draft,'{outdoor_context}',p_outdoor_context);
  v_blocks:=v_draft #> '{architecture,blocks}';
  if jsonb_typeof(v_blocks)<>'array' or jsonb_array_length(v_blocks) not between 1 and 6 then
$patch1$,$patch1$    raise exception 'OUTDOOR_SURFACE_REQUIRED'; end if;
  v_draft:=jsonb_set(v_draft,'{outdoor_context}',p_outdoor_context);
  v_free_selection:=v_draft->>'free_selection_version' IS NOT DISTINCT FROM 'COMPOSER_FREE_SELECTION_V1';
  v_blocks:=v_draft #> '{architecture,blocks}';
  if jsonb_typeof(v_blocks)<>'array' or jsonb_array_length(v_blocks) not between 1 and 6 then
$patch1$);
  new_def:=replace(new_def,$patch2$    v_total_minutes:=v_total_minutes+v_minutes;
    if jsonb_typeof(v_b->'exercises')<>'array' or jsonb_array_length(v_b->'exercises')=0
       or jsonb_array_length(v_b->'exercises')>8 then
      raise exception 'COMPOSER_BLOCK_EXERCISES_INVALID_%',v_type;
    end if;
$patch2$,$patch2$    v_total_minutes:=v_total_minutes+v_minutes;
    if jsonb_typeof(v_b->'exercises')<>'array' or jsonb_array_length(v_b->'exercises')=0
       or (jsonb_array_length(v_b->'exercises')>8 and not (v_free_selection
         and (v_type in ('WARMUP','STRENGTH') or (v_type='SKILL' and public.week_composer_preferences_v1(v_draft)->>'skill_target_path_key' is null)))) then
      raise exception 'COMPOSER_BLOCK_EXERCISES_INVALID_%',v_type;
    end if;
$patch2$);
  new_def:=replace(new_def,$patch3$      end if;
      v_sets:=null;
    elsif v_type='WARMUP' then
      v_sets:=case when v_draft->>'skill_engine_version'='C4_COMPOSER_SKILL_V1' then 3 when v_minutes>=6 then 2 else 1 end;
$patch3$,$patch3$      end if;
      v_sets:=null;
    elsif v_free_selection and (v_type='STRENGTH' or (v_type='SKILL' and public.week_composer_preferences_v1(v_draft)->>'skill_target_path_key' is null)) then
      v_skill_plan:=public.week_composer_skill_authority_v1(p_user_id,
        public.week_composer_skill_context_v1(v_draft,v_b,p_available_equipment,p_pain_zones,p_readiness::text));
      if v_skill_plan->>'status' is distinct from 'READY' then
        raise exception 'COMPOSER_FREE_RECOMPOSITION_REQUIRED_%',v_skill_plan->>'reason';
      end if;
      v_sets:=null;
      v_params:=jsonb_build_object('duration_minutes',v_minutes,'dose_authority',v_skill_plan->>'source','time',v_skill_plan->'time');
    elsif v_type='WARMUP' then
      v_sets:=case when v_draft->>'skill_engine_version'='C4_COMPOSER_SKILL_V1' then 3 when v_minutes>=6 then 2 else 1 end;
$patch3$);
  new_def:=replace(new_def,$patch4$      raise exception 'COMPOSER_DENSITY_EXCEEDS_BUDGET';
    end if;
    if v_type='WOD' then
      v_wod_mechanic:=v_mechanic;
$patch4$,$patch4$      raise exception 'COMPOSER_DENSITY_EXCEEDS_BUDGET';
    end if;
    if v_type='WARMUP' and v_free_selection then
      v_params:=v_params||jsonb_build_object('time',public.week_composer_free_warmup_time_v1(v_out_exercises,v_minutes));
    end if;
    if v_type='WOD' then
      v_wod_mechanic:=v_mechanic;
$patch4$);
  new_def:=replace(new_def,$patch5$      'exercises',v_out_exercises,'user_editable',true,'manual_selection',true,
      'block_order',v_block_idx,'warmup_rounds',case when v_type='WARMUP' then v_sets else null end
    )||case when v_skill_plan is not null then jsonb_build_object(
      'skill_contract',v_skill_plan->'skill_contract','curriculum',v_skill_plan->'curriculum',
      'skill_path',v_skill_plan->'skill_path','time',v_skill_plan->'time') else '{}'::jsonb end);
  end loop;

$patch5$,$patch5$      'exercises',v_out_exercises,'user_editable',true,'manual_selection',true,
      'block_order',v_block_idx,'warmup_rounds',case when v_type='WARMUP' then v_sets else null end
    )||case when v_type='WARMUP' and v_free_selection then jsonb_build_object('time',v_params->'time') else '{}'::jsonb end
      ||case when v_skill_plan is not null then jsonb_build_object(
      'skill_contract',v_skill_plan->'skill_contract','curriculum',v_skill_plan->'curriculum',
      'skill_path',v_skill_plan->'skill_path','time',v_skill_plan->'time') else '{}'::jsonb end
    ||case when v_skill_plan->>'version'='COMPOSER_FREE_SERIES_V1' then jsonb_build_object('advisories',v_skill_plan->'advisories') else '{}'::jsonb end);
  end loop;

$patch5$);
  if md5(new_def) is distinct from '8ea594430f0744acb447b9d4c0d12539' then
    raise exception 'Lot 1: ambiguous patch for %',fn;
  end if;
  execute new_def;
  if (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=fn) is distinct from metadata
    or pg_get_functiondef(fn) is distinct from new_def then
    raise exception 'Lot 1: metadata or definition changed for %',fn;
  end if;

  fn:='public.composer_player_progress_save_v1(uuid,text,integer,jsonb)'::regprocedure;
  old_def:=pg_get_functiondef(fn);
  if md5(old_def) is distinct from '9b8397b6bc2bd19e151f1e02fd919ebf' then
    raise exception 'Lot 1: unexpected source for %',fn;
  end if;
  new_def:=old_def;
  select to_jsonb(p)-'prosrc' into metadata from pg_proc p where p.oid=fn;
  new_def:=replace(new_def,$patch0$ SET search_path TO 'public', 'pg_temp'
AS $function$
declare s public.workout_sessions%rowtype; stored jsonb; revision int; key text; ex jsonb; expected jsonb; rows jsonb; n int;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
$patch0$,$patch0$ SET search_path TO 'public', 'pg_temp'
AS $function$
declare s public.workout_sessions%rowtype; stored jsonb; revision int; key text; ex jsonb; expected jsonb; rows jsonb; n int; expected_exercise_id text;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
$patch0$);
  new_def:=replace(new_def,$patch1$ if exists(select 1 from jsonb_array_elements(p_progress->'exercises') x group by x->>'sessionExerciseId' having count(*)>1) then raise exception 'DUPLICATE_PROGRESS_INSTANCE'; end if;
 for ex in select value from jsonb_array_elements(p_progress->'exercises') loop
   select e.prescription_json||jsonb_build_object('sets',coalesce(nullif(e.prescription_json->>'sets','')::int,
   (select coalesce(nullif(b#>>'{mechanic_json,parameters,sets}','')::int,nullif(b->>'warmup_rounds','')::int)
      from jsonb_array_elements(s.generated_workout->'blocks') b where b->>'block_key'=e.block_key limit 1))) into expected from public.workout_session_exercises e
     where e.session_id=p_session_id and e.id::text=ex->>'sessionExerciseId';
   if not found then raise exception 'UNKNOWN_PROGRESS_INSTANCE'; end if;
$patch1$,$patch1$ if exists(select 1 from jsonb_array_elements(p_progress->'exercises') x group by x->>'sessionExerciseId' having count(*)>1) then raise exception 'DUPLICATE_PROGRESS_INSTANCE'; end if;
 for ex in select value from jsonb_array_elements(p_progress->'exercises') loop
   select e.exercise_id,e.prescription_json||jsonb_build_object('sets',coalesce(nullif(e.prescription_json->>'sets','')::int,
   (select coalesce(nullif(b#>>'{mechanic_json,parameters,sets}','')::int,nullif(b->>'warmup_rounds','')::int)
      from jsonb_array_elements(s.generated_workout->'blocks') b where b->>'block_key'=e.block_key limit 1))) into expected_exercise_id,expected from public.workout_session_exercises e
     where e.session_id=p_session_id and e.id::text=ex->>'sessionExerciseId';
   if not found then raise exception 'UNKNOWN_PROGRESS_INSTANCE'; end if;
$patch1$);
  new_def:=replace(new_def,$patch2$   rows:=coalesce(ex#>'{performanceActualJson,skill_sets}',ex#>'{performanceActualJson,gym_sets}',ex#>'{performanceActualJson,warmup_sets}');
   if rows is not null and (jsonb_typeof(rows)<>'array' or jsonb_array_length(rows)>
     coalesce(nullif(expected->>'test_attempts','')::int,nullif(expected->>'sets','')::int,0)*case when expected->>'execution_side_mode' IN ('alternating','single_side','alternate_sets') then 1 when expected->>'reps_semantics'='per_side' or expected->>'duration_semantics'='per_side' or (expected->>'distance_semantics'='per_side' and coalesce(nullif(expected->>'execution_target_reps','')::numeric,nullif(expected->>'reps','')::numeric,nullif(expected->>'reps_min','')::numeric,0)<=0 and coalesce(nullif(expected->>'execution_target_duration_seconds','')::numeric,nullif(expected->>'duration_seconds','')::numeric,nullif(expected->>'duration_seconds_min','')::numeric,0)<=0) then 2 else 1 end) then
     raise exception 'PROGRESS_EXCEEDS_PRESCRIBED_SETS';
   end if;
$patch2$,$patch2$   rows:=coalesce(ex#>'{performanceActualJson,skill_sets}',ex#>'{performanceActualJson,gym_sets}',ex#>'{performanceActualJson,warmup_sets}');
   if rows is not null and (jsonb_typeof(rows)<>'array' or jsonb_array_length(rows)>
     coalesce(nullif(expected->>'test_attempts','')::int,nullif(expected->>'sets','')::int,0)*case when expected->>'execution_side_mode' IN ('alternating','single_side','alternate_sets') then 1 when expected->>'reps_semantics'='per_side' or expected->>'duration_semantics'='per_side' or (expected->>'distance_semantics'='per_side' and coalesce(nullif(expected->>'execution_target_reps','')::numeric,nullif(expected->>'reps','')::numeric,nullif(expected->>'reps_min','')::numeric,0)<=0 and coalesce(nullif(expected->>'execution_target_duration_seconds','')::numeric,nullif(expected->>'duration_seconds','')::numeric,nullif(expected->>'duration_seconds_min','')::numeric,0)<=0) or (expected_exercise_id='EXW026' and expected->>'count_unit'='pas'
       and expected->>'count_semantics'='per_side' and expected->>'execution_side_mode'='successive') then 2 else 1 end) then
     raise exception 'PROGRESS_EXCEEDS_PRESCRIBED_SETS';
   end if;
$patch2$);
  if md5(new_def) is distinct from 'd0d22215b83de5f6daaa1077a3fce8cf' then
    raise exception 'Lot 1: ambiguous patch for %',fn;
  end if;
  execute new_def;
  if (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=fn) is distinct from metadata
    or pg_get_functiondef(fn) is distinct from new_def then
    raise exception 'Lot 1: metadata or definition changed for %',fn;
  end if;

end $lot1_guard$;
