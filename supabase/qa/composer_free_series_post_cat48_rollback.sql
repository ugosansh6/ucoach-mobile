-- Free selection series contract: qualification under ROLLBACK.
begin;
set local statement_timeout='55s';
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
 actual_sets int; actual_rest numeric; advisory jsonb; best_gap numeric; gap numeric;
 edit jsonb; projection_one jsonb; weighted numeric; max_weighted numeric; reps_total numeric;
 equipment text[]; pain text[]; inventory jsonb; max_complexity int; region text;
 x jsonb; row_e record; v_id text; seen text[]:='{}';
 stimulus jsonb; dose jsonb; unit jsonb; base_doses jsonb:='[]'; out_ex jsonb; v_name text;
 max_sets int; sets int; rest_s numeric; unit_count int; lo numeric; hi numeric; target numeric;
 active_s numeric; recovery_s numeric; transition_s numeric; side_s numeric; change_rest_s numeric;
 setup_s numeric; load_s numeric; elapsed numeric; candidate jsonb; gate jsonb; projection jsonb; envelope jsonb; allowance jsonb;
 previous_dose jsonb; best jsonb; best_elapsed numeric; trials jsonb:='[]'; v_reason text;
begin
 if auth.uid() is null or auth.uid()<>p_user_id then raise exception 'FORBIDDEN_TRAINING_SKILL_CANDIDATE' using errcode='42501'; end if;
 if (block_type='SKILL' and prefs->>'skill_target_path_key' is not null) or env not in ('HOME','BOX','GYM') or block_type not in ('SKILL','STRENGTH') then
   return jsonb_build_object('status','NOT_APPLICABLE','reason','PRESERVE_EXISTING_SKILL_CONTRACT');
 end if;
 if m is null or m not between 2 and 90 or duration is null or duration not between 20 and 90 or m>duration
  or jsonb_typeof(chosen) is distinct from 'array' or jsonb_array_length(chosen)<1 then
   return jsonb_build_object('status','REJECTED','reason','INVALID_STRENGTH_CONTEXT');
 end if;
 select coalesce(array_agg(value),'{}') into equipment from jsonb_array_elements_text(coalesce(p_context->'equipment_names','[]'));
 select coalesce(array_agg(value),'{}') into pain from jsonb_array_elements_text(coalesce(p_context->'pain_zones','[]'));
 inventory:=public.resolve_user_equipment_inventory(p_user_id,equipment,'c4-final-default',env);
 max_complexity:=public.c4_user_max_swap_complexity(p_user_id,readiness);
 region:=case when jsonb_array_length(prefs->'preferred_regions')=1 then prefs#>>'{preferred_regions,0}' else null end;
 -- Retain the current Skill context predicates; Strength alone is insufficient.
 for x in select value from jsonb_array_elements(chosen) loop
   v_id:=x->>'id';
   select e.id,e.technical_complexity,e.warmup_only,e.manual_selectable,e.coach_selectable into row_e from public.exercises e where e.id=v_id;
   if row_e.id is null or v_id=any(seen) then return jsonb_build_object('status','REJECTED','reason','INVALID_OR_DUPLICATE_EXERCISE','exercise_id',v_id); end if;
   if (manual and row_e.manual_selectable is not true) or (not manual and row_e.coach_selectable is not true) then
     return jsonb_build_object('status','REJECTED','reason','EXERCISE_SELECTION_CLOSED','exercise_id',v_id);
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
   if unit_count<>1 or dose->>'execution_target_count' is not null then
     return jsonb_build_object('status','REJECTED','reason','UNSUPPORTED_OR_AMBIGUOUS_UNIT','exercise_id',v_id);
   end if;
   if dose->>'execution_target_reps' is not null then
     lo:=(dose->>'reps_min')::numeric; hi:=(dose->>'reps_max')::numeric; target:=(dose->>'execution_target_reps')::numeric;
     dose:=dose||jsonb_build_object('reps',target);
   elsif dose->>'execution_target_duration_seconds' is not null then
     lo:=(dose->>'duration_seconds_min')::numeric; hi:=(dose->>'duration_seconds_max')::numeric; target:=(dose->>'execution_target_duration_seconds')::numeric;
     dose:=dose||jsonb_build_object('duration_seconds',target);
   else
     lo:=(dose->>'distance_meters_min')::numeric; hi:=(dose->>'distance_meters_max')::numeric; target:=(dose->>'execution_target_distance_meters')::numeric;
     dose:=dose||jsonb_build_object('distance_meters',target);
   end if;
   if target is null or target<=0 or trunc(target)<>target or lo is null or hi is null or target not between lo and hi then
     return jsonb_build_object('status','REJECTED','reason','TARGET_OUTSIDE_C2_BOUNDS','exercise_id',v_id);
   end if;
   dose:=public.week_composer_manual_exercise_v1(v_id,dose||jsonb_build_object('block_mechanic','SETS_REPS'),'{}'::jsonb,block_type,null);
   unit:=public.c3_unit_estimate(v_id,dose,'c3-sim-default');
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
   active_s:=0; recovery_s:=0; transition_s:=0; side_s:=0; change_rest_s:=0;
   previous_dose:=null; out_ex:='[]';
   for x in select value from jsonb_array_elements(base_doses) loop
     dose:=x->'prescription'; unit:=x->'unit_estimate';
     dose:=dose||jsonb_build_object('sets',sets,'rest_seconds',rest_s,'rest_between_sets_seconds',rest_s,
       'block_role',lower(block_type),'source','COMPOSER_FREE_SERIES_V1',
       'composer_series_version','COMPOSER_FREE_SERIES_V1',
       'finalized',true,'duration_budget_minutes',m,
       'text',sets||' × '||case when dose->>'execution_target_reps' is not null then (dose->>'execution_target_reps')||' reps'||case when dose->>'reps_semantics'='per_side' then ' / côté' else '' end
         when dose->>'execution_target_duration_seconds' is not null then (dose->>'execution_target_duration_seconds')||' s'||case when dose->>'duration_semantics'='per_side' then ' / côté' else '' end
         else (dose->>'execution_target_distance_meters')||' m'||case when dose->>'distance_semantics'='per_side' then ' / côté' else '' end end||' · repos '||rest_s||' s');
     if manual then
       edit:=coalesce(x->'manual_dose','{}');
       dose:=public.week_composer_manual_exercise_v1(x->>'id',dose,edit,block_type,null);
       unit:=public.week_composer_manual_unit_v1(x->>'id',dose);
     end if;
     actual_sets:=(dose->>'sets')::int;
     actual_rest:=(dose->>'rest_seconds')::numeric;
     active_s:=active_s+actual_sets*(unit->>'estimated_active_work_seconds')::numeric;
     transition_s:=transition_s+actual_sets*(unit->>'estimated_transition_seconds')::numeric;
     recovery_s:=recovery_s+greatest(0,actual_sets-1)*actual_rest;
     if (dose->>'execution_target_reps' is not null and dose->>'reps_semantics'='per_side') or
        (dose->>'execution_target_duration_seconds' is not null and dose->>'duration_semantics'='per_side') or
        (dose->>'execution_target_distance_meters' is not null and dose->>'distance_semantics'='per_side') then
       side_s:=side_s+actual_sets*greatest(0,coalesce((dose->>'rest_between_sides_seconds')::numeric,0));
     end if;
     if previous_dose is not null then
       change_rest_s:=change_rest_s+greatest(0,coalesce((previous_dose->>'rest_between_exercises_seconds')::numeric,0));
     end if;
     previous_dose:=dose;
     out_ex:=out_ex||jsonb_build_array((x-'manual_dose')||jsonb_build_object('prescription',dose,'unit_estimate',unit));
   end loop;
   allowance:=public.ugerod_estimate_block_elapsed_v1(jsonb_build_object('block_key',lower(block_type),'mechanic','SETS_REPS','duration_minutes',m,'exercises',out_ex));
   setup_s:=coalesce((allowance->>'setup_seconds')::numeric,0);
   load_s:=coalesce((allowance->>'load_adjustment_seconds')::numeric,0);
   elapsed:=ceil(active_s+recovery_s+transition_s+side_s+change_rest_s+setup_s+load_s);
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
     best_elapsed:=elapsed;best_gap:=gap;
     best:=jsonb_build_object('status','CANDIDATE','source','C2+C4_STRENGTH_POLICY+C3_EXACT_UNITS',
       'version','COMPOSER_FREE_SERIES_V1','block_type',block_type,'exercises',out_ex,'quality_gate',gate,'advisories',advisory,'selection_mode',case when manual then 'MANUAL' else 'AUTOMATIC' end,
       'workload_projection',projection,'workload_envelope',envelope,
       'time',jsonb_build_object('budget_seconds',m*60,'prescribed_seconds',elapsed,
         'utilization_percent',round(elapsed*100.0/(m*60),2),'unused_seconds',m*60-elapsed,
         'components',jsonb_build_object('active_seconds',active_s,'rest_between_sets_seconds',recovery_s,
           'rest_between_sides_seconds',side_s,'rest_between_exercises_seconds',change_rest_s,
           'c3_transition_seconds',transition_s,'setup_seconds',setup_s,'load_adjustment_seconds',load_s),
         'estimate_version','COMPOSER_SEQUENTIAL_C3_V1','operational_allowances_are_estimates',true),
       'ready_for_player',false,'requires_session_workload_validation',true);
   end if;
 end loop;
 if best is null then return jsonb_build_object('status','REJECTED','reason','NO_FEASIBLE_SET_COUNT','set_trials',trials); end if;
 return best||jsonb_build_object('set_trials',trials);
end
$candidate$;
revoke all on function public.week_composer_free_series_v1(uuid,jsonb) from public,anon,authenticated;

do $qa$
declare u uuid:=gen_random_uuid(); eq text[]; ctx jsonb; p jsonb; ids jsonb:='[{"id":"EX009"},{"id":"EX033"},{"id":"EX051"},{"id":"EX084"},{"id":"EX093"},{"id":"EX095"},{"id":"EX301"},{"id":"EX307"},{"id":"EX309"},{"id":"EX321"}]'; b text; m int; x jsonb; result jsonb:='[]';
begin
 insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at) values(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-free-series-'||u||'@example.invalid',now(),now());
 insert into public.profiles(id,weight,experience,subscription_tier) values(u,80,'intermediate','FREE') on conflict(id) do update set weight=80,experience='intermediate',subscription_tier='FREE';
 perform set_config('request.jwt.claim.sub',u::text,true);
 select array_agg(name order by id) into eq from public.equipment_catalog_v2;
 ctx:=jsonb_build_object('preferences','{"version":"composer-preferences-v1","preferred_regions":["Lower"]}'::jsonb,'session_minutes',60,'block_minutes',45,'environment_code','HOME','focus','Strength','equipment_names',to_jsonb(eq),'readiness','normal','progression_intent','MAINTAIN','exercises',ids,'selection_mode','MANUAL');
 foreach b in array array['SKILL','STRENGTH'] loop
  foreach m in array array[12,27,45] loop
   p:=public.week_composer_free_series_v1(u,ctx||jsonb_build_object('block_type',b,'block_minutes',m));
   if p->>'status'<>'CANDIDATE' or jsonb_array_length(p->'exercises')<>10 then raise exception 'FREE_SELECTION_%_%: %',b,m,p;end if;
   if array(select v->>'id' from jsonb_array_elements(p->'exercises') v) is distinct from array(select v->>'id' from jsonb_array_elements(ids) v) then raise exception 'SELECTION_CHANGED';end if;
   result:=result||jsonb_build_array(jsonb_build_object('block',b,'minutes',m,'seconds',p#>'{time,prescribed_seconds}','sets',p#>'{exercises,0,prescription,sets}','count',jsonb_array_length(p->'exercises'),'advisories',p->'advisories'));
  end loop;
 end loop;
 p:=public.week_composer_free_series_v1(u,ctx||jsonb_build_object('block_type','SKILL','exercises','[{"id":"EX033","manual_dose":{"sets":4,"reps":12,"rest_seconds":90}},{"id":"EX301"}]'::jsonb));
 if p#>>'{exercises,0,prescription,sets}'<>'4' or p#>>'{exercises,0,prescription,execution_target_reps}'<>'12' or p#>>'{exercises,0,prescription,rest_seconds}'<>'90' then raise exception 'MANUAL_DOSE_DRIFT: %',p;end if;
 if p#>>'{exercises,1,prescription,execution_target_distance_meters}' is null or p#>>'{exercises,1,prescription,execution_target_duration_seconds}' is not null then raise exception 'DISTANCE_DRIFT';end if;
 result:=result||jsonb_build_array(jsonb_build_object('manual_dose_preserved',true,'seconds',p#>'{time,prescribed_seconds}'));
 p:=public.week_composer_free_series_v1(u,ctx||'{"preferences":{"version":"composer-preferences-v1","skill_target_path_key":"HANDSTAND_HSPU"},"block_type":"SKILL"}');
 if p->>'status'<>'NOT_APPLICABLE' then raise exception 'TECHNICAL_PATH_OVERWRITTEN';end if;
 p:=public.week_composer_free_series_v1(u,ctx||'{"exercises":[{"id":"EX301"}],"equipment_names":[]}');
 if p->>'status'<>'REJECTED' then raise exception 'MISSING_EQUIPMENT_ACCEPTED';end if;
 p:=public.week_composer_free_series_v1(u,ctx||'{"exercises":[{"id":"EX033"},{"id":"EX033"}]}');
 if p->>'status'<>'REJECTED' then raise exception 'DUPLICATE_ACCEPTED';end if;
 begin perform public.week_composer_free_series_v1(gen_random_uuid(),ctx);raise exception 'FOREIGN_ACCOUNT_ACCEPTED';exception when insufficient_privilege then null;end;
 perform set_config('ugerod.qa_free_series',result::text,true);
end $qa$;
select current_setting('ugerod.qa_free_series')::jsonb result;
-- Additional post-CAT48 qualification: independent catalogue gates and venue quantities.
do $post48$
declare u uuid:=gen_random_uuid(); ctx jsonb; p jsonb; mode text; result jsonb:='[]'; loc text;
begin
 insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at) values(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-free-post48-'||u||'@example.invalid',now(),now());
 insert into public.profiles(id,weight,experience,subscription_tier) values(u,80,'advanced','FREE') on conflict(id) do update set weight=80,experience='advanced',subscription_tier='FREE';
 perform set_config('request.jwt.claim.sub',u::text,true);
 insert into public.user_equipment_inventory(user_id,equipment_id,inventory_mode,quantity,load_kg) values(u,'E03','fixed_load',2,12);
 insert into public.user_environment_equipment_presets(user_id,environment_code,equipment_id,quantity) values(u,'GYM','E03',1),(u,'BOX','E03',2) on conflict(user_id,environment_code,equipment_id) do update set quantity=excluded.quantity;
 ctx:=jsonb_build_object('session_minutes',60,'block_minutes',27,'environment_code','GYM','focus','Strength','equipment_names',jsonb_build_array('E03'),'readiness','normal','progression_intent','MAINTAIN','exercises','[{"id":"EX115"}]'::jsonb,'block_type','STRENGTH');
 foreach mode in array array['MANUAL','AUTOMATIC'] loop
   p:=public.week_composer_free_series_v1(u,ctx||jsonb_build_object('selection_mode',mode));
   if p->>'status' is distinct from 'REJECTED' or p->>'reason' is distinct from 'SKILL_CONTEXT_INCOMPATIBLE' then raise exception 'GYM_PAIR_GUARD_% %',mode,p; end if;
   result:=result||jsonb_build_array(jsonb_build_object('case','GYM_ONE_DB','mode',mode,'status',p->>'status','reason',p->>'reason'));
   foreach loc in array array['HOME','BOX'] loop
     p:=public.week_composer_free_series_v1(u,ctx||jsonb_build_object('environment_code',loc,'selection_mode',mode));
     if p->>'status' is distinct from 'CANDIDATE' then raise exception 'PAIR_AVAILABLE_%_% %',loc,mode,p;end if;
     result:=result||jsonb_build_array(jsonb_build_object('case',loc||'_TWO_DB','mode',mode,'status',p->>'status'));
   end loop;
   p:=public.week_composer_free_series_v1(u,ctx||jsonb_build_object('selection_mode',mode,'exercises','[{"id":"EX601"}]'::jsonb));
   if p->>'reason' is distinct from 'EXERCISE_SELECTION_CLOSED' then raise exception 'CLOSED_V23_% %',mode,p;end if;
   result:=result||jsonb_build_array(jsonb_build_object('case','V23_CLOSED','mode',mode,'status',p->>'status','reason',p->>'reason'));
 end loop;
 update public.user_environment_equipment_presets set quantity=2 where user_id=u and environment_code='GYM' and equipment_id='E03';
 foreach mode in array array['MANUAL','AUTOMATIC'] loop
   p:=public.week_composer_free_series_v1(u,ctx||jsonb_build_object('selection_mode',mode));
   if p->>'status' is distinct from 'CANDIDATE' then raise exception 'GYM_TWO_DB_% %',mode,p;end if;
   result:=result||jsonb_build_array(jsonb_build_object('case','GYM_TWO_DB','mode',mode,'status',p->>'status'));
 end loop;
 if has_function_privilege('anon','public.week_composer_free_series_v1(uuid,jsonb)','EXECUTE') or has_function_privilege('authenticated','public.week_composer_free_series_v1(uuid,jsonb)','EXECUTE') then raise exception 'UNINTENDED_DIRECT_RPC'; end if;
 perform set_config('ugerod.qa_free_post48',result::text,true);
end $post48$;
select current_setting('ugerod.qa_free_post48')::jsonb post48_result;
rollback;
