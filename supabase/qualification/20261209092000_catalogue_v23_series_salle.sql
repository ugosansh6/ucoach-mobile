-- The scope belongs to the Gym strength compiler and is restored on return.
-- C2, expansion, repair and workload validation use the same role throughout.
create schema catalogue_v23;
revoke all on schema catalogue_v23 from public,anon;
grant usage on schema catalogue_v23 to authenticated,service_role;

create function catalogue_v23.work_block_role()
returns text language sql stable set search_path = '' as $$
  select case when current_setting('ugerod.gym_strength_pool',true)='STRENGTH'
    then 'STRENGTH' else 'WOD' end;
$$;
revoke all on function catalogue_v23.work_block_role() from public,anon;
grant execute on function catalogue_v23.work_block_role() to authenticated,service_role;

do $v23_strength$
declare def text; patch record;
  sig constant text:='public.gym_compile_strength_candidate_v1(uuid,text,integer,integer,text,text,text,text[],jsonb,integer,text,integer,text,text)';
begin
  for patch in select * from (values
    ('simulate_session_engine_c2_raw(uuid,text,integer,text,text,text,text[],jsonb,integer,text,integer)','329569c0dcb7391eab4014b6ed67399a'),
    ('simulate_session_engine_c2_raw_mechanic_policy_shadow_v1(uuid,text,integer,text,text,text,text[],jsonb,integer,text,integer)','3f377b0c57621f35c5d8fa509eb9589e')
  ) as patches(signature,hash) loop
    def:=pg_temp.v23_definition('public.'||patch.signature,patch.hash);
    def:=pg_temp.v23_replace(def,'p_zone_terms,p_inventory,''WOD'',p_max_complexity',
      'p_zone_terms,p_inventory,catalogue_v23.work_block_role(),p_max_complexity');
    def:=pg_temp.v23_replace(def,$old$where wm.active and wm.auto_free_eligible and wm.mechanic_kind='core'$old$,
      $new$where wm.active and wm.auto_free_eligible and wm.mechanic_kind='core'
    and (catalogue_v23.work_block_role()='WOD' or wm.mechanic_key='SETS_REPS')$new$);
    execute def;
  end loop;

  for patch in select * from (values
    ('c4_shared_composition_repair_pool_v1(uuid,text,integer,text,text,text,text[],jsonb,integer,text)','b26f0aa95513178c3b4698504a80a3af'),
    ('c4_apply_full_body_balance_v1(uuid,jsonb,text,integer,text,text,text,text[],jsonb,integer,text,integer,text)','0e244b0e098c077382697adc19cf3f98'),
    ('c4_adapt_candidate_to_m2_contract(jsonb,uuid,text,integer,text,text,text,text[],jsonb,integer,text)','4b4a14a6ffbd5b6a273f4724025db48f'),
    ('c4_expand_candidate_to_block_rules_pre_m51(jsonb,uuid,text,integer,text,text,text,text[],jsonb,integer,text)','330b5dbed7015bc1166712b14202f147'),
    ('c4_expand_candidate_to_block_rules_pre_m84(jsonb,uuid,text,integer,text,text,text,text[],jsonb,integer,text)','3534adcb4c6c3db44681697d4a72b6ee')
  ) as patches(signature,hash) loop
    def:=pg_temp.v23_definition('public.'||patch.signature,patch.hash);
    execute pg_temp.v23_replace(def,'p_zone_terms,p_inventory,''WOD'',p_max_complexity',
      'p_zone_terms,p_inventory,catalogue_v23.work_block_role(),p_max_complexity');
  end loop;

  def:=pg_temp.v23_definition(
    'public.c4_expand_candidate_to_block_rules(jsonb,uuid,text,integer,text,text,text,text[],jsonb,integer,text)',
    '9864d9640161378557c77f91fdabeaee');
  execute pg_temp.v23_replace(def,
    $old$ r:=public.c4_repair_wod_role_composition_v1(r,p_user_id,p_focus,p_duration_minutes,p_readiness,p_target_region,p_progression_intent,p_zone_terms,p_inventory,p_max_complexity,p_max_difficulty);$old$,
    $new$ if catalogue_v23.work_block_role()='WOD' then
   r:=public.c4_repair_wod_role_composition_v1(r,p_user_id,p_focus,p_duration_minutes,p_readiness,p_target_region,p_progression_intent,p_zone_terms,p_inventory,p_max_complexity,p_max_difficulty);
 end if;$new$);

  def:=pg_temp.v23_definition('public.c4_wod_role_contract_v1(jsonb)','c3b0cc7e09b77fdf6e63ec1cd293cdc9');
  execute pg_temp.v23_replace(def,
    $old$declare n int; wod_count int; adaptation_count int; prep int;
begin$old$,
    $new$declare n int; wod_count int; adaptation_count int; prep int; strength_count int;
begin
  if catalogue_v23.work_block_role()='STRENGTH' then
    select count(*),count(*) filter(
      where e.coach_selectable and 'STRENGTH'=any(e.usable_for) and not e.warmup_only
    ) into n,strength_count
    from jsonb_array_elements(coalesce(p_candidate->'exercises','[]'::jsonb)) x
    left join public.exercises e on e.id=x->>'exercise_id';
    return jsonb_build_object('version','strength-role-contract-v1','training_role','STRENGTH',
      'exercise_count',n,'strength_count',strength_count,'pass',n>0 and n=strength_count);
  end if;$new$);

  def:=pg_temp.v23_definition('public.gym_compile_strength_candidate_item_v1(jsonb,uuid,text,integer,integer,text,text,text,text[],jsonb,integer,text,text,jsonb,text)','afc956e0f508f1b68ab71f143b1a09c0');
  execute pg_temp.v23_replace(def,
    $old$  v_expanded:=public.c4_expand_candidate_to_block_rules(
    v_candidate,p_user_id,p_solver_focus,p_duration_minutes,p_readiness,p_target_region,p_progression_intent,
    coalesce(p_zone_terms,'{}'::text[]),coalesce(p_inventory,'[]'::jsonb),p_max_complexity,p_max_difficulty
  );$old$,
    $new$  if catalogue_v23.work_block_role()='STRENGTH' and current_setting('ugerod.gym_preserve_balance',true)='on' then
    -- C4 already repaired and qualified these exact exercises. Keep them
    -- through the Gym duration compiler and final hard gates below.
    v_expanded:=v_candidate;
  else
    v_expanded:=public.c4_expand_candidate_to_block_rules(
      v_candidate,p_user_id,p_solver_focus,p_duration_minutes,p_readiness,p_target_region,p_progression_intent,
      coalesce(p_zone_terms,'{}'::text[]),coalesce(p_inventory,'[]'::jsonb),p_max_complexity,p_max_difficulty
    );
  end if;$new$);

  def:=pg_temp.v23_definition(sig,'c16f55b8af35b52fa9114c909e0caf6f');
  def:=pg_temp.v23_replace(def,'  v_c2 jsonb;',
    $new$  v_c2 jsonb;
  v_trace jsonb:='[]'::jsonb;
  v_trace_enabled boolean:=coalesce(current_setting('ugerod.catalogue_trace',true),'')='on';$new$);
  def:=pg_temp.v23_replace(def,
    $old$  v_c2:=public.simulate_session_engine_c2(
    p_user_id,v_solver_focus,p_duration_minutes,p_readiness,v_target,p_progression_intent,$old$,
    $new$  for v_attempt in 1..2 loop
  v_c2:=public.simulate_session_engine_c2(
    p_user_id,v_solver_focus,p_duration_minutes,p_readiness,v_target,p_progression_intent,$new$);
  def:=pg_temp.v23_replace(def,$old$  if v_sets_count=0 then$old$,
    $new$  if v_sets_count=0 and (catalogue_v23.work_block_role()='WOD' or v_solver_focus<>'Strength') then$new$);
  def:=pg_temp.v23_replace(def,$old$    if v_compiled->>'status'='READY' then$old$,
    $new$    if v_trace_enabled then
      v_trace:=v_trace||jsonb_build_array(jsonb_build_object(
        'role',catalogue_v23.work_block_role(),'ranked_pool_count',v_c2->'pool_count',
        'selected',v_raw->'exercises','compiled',v_compiled#>'{candidate,exercises}',
        'repair',jsonb_strip_nulls(jsonb_build_object('role',v_compiled#>'{candidate,c4_wod_role_adapter}',
          'mechanic',v_compiled#>'{candidate,c4_mechanic_profile_adapter}',
          'composition',v_compiled#>'{candidate,c4_exercise_coherence}')),
        'gate',v_compiled->'quality_gate','status',v_compiled->'status'));
    end if;
    if v_compiled->>'status'='READY' then$new$);
  def:=pg_temp.v23_replace(def,$old$  end loop;

  if jsonb_array_length(v_accepted)=0 then$old$,
    $new$  end loop;
  exit when jsonb_array_length(v_accepted)>0 or catalogue_v23.work_block_role()='WOD';
  -- Keep the existing valid Gym fallback when the inventory cannot form a
  -- strength-pool plan. The fallback runs the complete legacy WOD contract.
  perform set_config('ugerod.gym_strength_pool','WOD',true);
  v_solver_focus:=coalesce(nullif(p_user_focus,''),'General Fitness');
  end loop;

  if jsonb_array_length(v_accepted)=0 then$new$);
  def:=pg_temp.v23_replace(def,$old$      v_recompiled:=public.gym_compile_strength_candidate_item_v1($old$,
    $new$      perform set_config('ugerod.gym_preserve_balance','on',true);
      v_recompiled:=public.gym_compile_strength_candidate_item_v1($new$);
  def:=pg_temp.v23_replace(def,$old$      v_balance_after:=public.c4_full_body_exposure_v1($old$,
    $new$      perform set_config('ugerod.gym_preserve_balance','off',true);
      v_balance_after:=public.c4_full_body_exposure_v1($new$);
  def:=pg_temp.v23_replace(def,$old$    'solver_focus',v_solver_focus,
    'user_focus',$old$,
    $new$    'solver_focus',v_solver_focus,
    'training_pool_role',catalogue_v23.work_block_role(),
    'trace',case when v_trace_enabled then v_trace end,
    'user_focus',$new$);
  execute def;
  execute 'alter function '||sig||' set ugerod.gym_strength_pool to ''STRENGTH''';
  execute 'alter function '||sig||' set ugerod.gym_preserve_balance to ''off''';
end $v23_strength$;
