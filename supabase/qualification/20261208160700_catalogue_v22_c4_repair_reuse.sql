-- Reuse the existing repair pool within one solver invocation. The adapter
-- returns it on demand, so a candidate set that needs no repair still costs zero pools.
do $v22_c4_repair$
declare
  adapter_signature constant text:='public.c4_adapt_candidate_to_m2_contract_pre_m41(jsonb,uuid,text,integer,text,text,text,text[],jsonb,integer,text)';
  solver_signature constant text:='public.solve_session_engine_c4_mechanic_policy_shadow_v1(uuid,text,integer,text,text,text,text[],jsonb,integer,text,integer,integer,text)';
  adapter_sql text:=pg_get_functiondef(adapter_signature::regprocedure);
  solver_sql text:=pg_get_functiondef(solver_signature::regprocedure);
  updated text;
begin
  if md5(adapter_sql)<>'2f87399b98655cbc34dfd96906947f47'
     or md5(solver_sql)<>'8ec8d5d312ebf2b2150c4a832659fcc6' then
    raise exception 'La référence du pool de réparation C4 a changé';
  end if;

  updated:=replace(adapter_sql,$old$        p_zone_terms,p_inventory,p_max_complexity,p_max_difficulty
      );
    end if;$old$,$new$        p_zone_terms,p_inventory,p_max_complexity,p_max_difficulty
      );
      if p_candidate->'_c4_return_repair_pool'='true'::jsonb then
        p_candidate:=p_candidate||jsonb_build_object('_c4_shared_composition_repair_pool',v_pool);
      end if;
    end if;$new$);
  if updated=adapter_sql then raise exception 'Le chargement du pool de réparation est introuvable'; end if;
  execute updated;
  update ugerod_private.catalogue_v22_function_backups b
  set installed_hash=md5(pg_get_functiondef(adapter_signature::regprocedure))
  where b.signature=adapter_signature and b.installed_hash=md5(adapter_sql);
  if not found then raise exception 'La sauvegarde de l’adaptateur C4 est introuvable'; end if;

  updated:=replace(solver_sql,$old$  v_cache_signature text;$old$,$new$  v_cache_signature text;
  v_repair_pool jsonb;$new$);
  updated:=replace(updated,$old$    v_expanded := public.c4_expand_candidate_to_block_rules(
      v_candidate,p_user_id,p_focus,p_duration_minutes,p_readiness,p_target_region,p_progression_intent,
      p_zone_terms,p_inventory,p_max_complexity,p_max_difficulty
    );$old$,$new$    v_expanded := public.c4_expand_candidate_to_block_rules(
      v_candidate||jsonb_build_object('_c4_return_repair_pool',true)||
        case when v_repair_pool is not null then jsonb_build_object('_c4_shared_composition_repair_pool',v_repair_pool)
             else '{}'::jsonb end,
      p_user_id,p_focus,p_duration_minutes,p_readiness,p_target_region,p_progression_intent,
      p_zone_terms,p_inventory,p_max_complexity,p_max_difficulty
    );
    v_repair_pool:=coalesce(v_expanded->'_c4_shared_composition_repair_pool',v_repair_pool);
    v_expanded:=v_expanded - array['_c4_return_repair_pool','_c4_shared_composition_repair_pool'];$new$);
  if updated=solver_sql or position('v_repair_pool:=coalesce' in updated)=0 then
    raise exception 'La boucle des candidats C4 est introuvable';
  end if;
  execute updated;
  insert into ugerod_private.catalogue_v22_function_backups(signature,phase,original_sql,installed_hash)
    values(solver_signature,'performance',solver_sql,md5(pg_get_functiondef(solver_signature::regprocedure)));
end $v22_c4_repair$;
