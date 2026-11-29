-- #48: preserve the already compiled stations of a prestart Composer WOD swap.
DO $guard$
DECLARE def text; patched text; anchor text; n text;
BEGIN
 FOR n IN SELECT unnest(ARRAY['c4_finalize_chipper_candidate_m41','c4_finalize_rep_target_candidate_m41']) LOOP
  def:=pg_get_functiondef(('public.'||n||'(jsonb,jsonb,integer,integer,text,text)')::regprocedure);
  IF md5(def) IS DISTINCT FROM (CASE WHEN n='c4_finalize_chipper_candidate_m41' THEN '462a642c7f4325843a9b8fbde599768a' ELSE 'd156a9c293182ba84b42d3b88c52d2f2' END) THEN RAISE EXCEPTION 'Unexpected finite workload finalizer %',n;END IF;
  patched:=replace(def,'  v_cfg jsonb; v_c3_cfg jsonb;','  v_cfg jsonb; v_c3_cfg jsonb; v_locked jsonb;');
  anchor:=$a$    v_unit:=public.c3_unit_estimate(v_ex->>'exercise_id',v_pres,p_c3_policy_key);$a$;
  IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Unexpected finite dose anchor %',n;END IF;
  patched:=replace(patched,anchor,anchor||$a$
    -- A lock is read from the actual owner-scoped, not-yet-started Composer session,
    -- never from caller-supplied dose metadata. The substituted station is not locked.
    if p_candidate#>>'{c4_swap_preserve,session_id}' is not null then
      select w.prescription_json into v_locked
      from public.workout_session_exercises w join public.workout_sessions s on s.id=w.session_id
      where s.id=(p_candidate#>>'{c4_swap_preserve,session_id}')::uuid and s.user_id=auth.uid()
        and s.status in ('generated','in_progress') and s.wod_started_at is null
        and s.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J'
        and w.block_key='wod' and w.status='pending' and w.user_execution_status='pending'
        and w.exercise_id=v_ex->>'exercise_id' and w.id<>(p_candidate#>>'{c4_swap_preserve,target_id}')::uuid
        and exists(select 1 from public.workout_session_exercises t where t.id=(p_candidate#>>'{c4_swap_preserve,target_id}')::uuid and t.session_id=s.id and t.block_key='wod')
        and not exists(select 1 from public.workout_session_exercises t where t.session_id=s.id and t.block_key='wod' and (t.status<>'pending' or t.user_execution_status<>'pending'));
      if v_locked is not null then
        v_unit:=public.c3_unit_estimate(v_ex->>'exercise_id',v_locked,p_c3_policy_key);
        v_active:=v_active+coalesce((v_unit->>'estimated_active_work_seconds')::numeric,0);
        v_transition:=v_transition+coalesce((v_unit->>'estimated_transition_seconds')::numeric,0);
$a$||case when n='c4_finalize_chipper_candidate_m41' then
$a$        v_final_exercises:=v_final_exercises||jsonb_build_array(jsonb_set(v_ex,'{prescription}',v_locked,true));
$a$ else
$a$        v_total_reps:=v_total_reps+coalesce((v_unit->>'reps_total')::numeric,0);
        v_final:=v_final||jsonb_build_array(jsonb_set(v_ex,'{prescription}',v_locked,true));
$a$ end||$a$        continue;
      end if;
    end if;
$a$);
  EXECUTE patched;
 END LOOP;

 def:=pg_get_functiondef('public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure);
 IF md5(def)<>'173507bc16a6efef7de0cb768577ce99' THEN RAISE EXCEPTION 'Unexpected WOD candidate';END IF;
 patched:=replace(def,'  v_saved jsonb;','  v_old_pres jsonb; v_final_pres jsonb; v_out jsonb; v_station record; v_saved jsonb;');
 anchor:='    v_prepared:=public.c4_prepare_candidate(v_candidate,''c4-final-default'');';
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Swap lock anchor';END IF;
 patched:=replace(patched,anchor,$a$    if ws.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J' and auth.uid()=p_user_id then
      v_candidate:=v_candidate||jsonb_build_object('c4_swap_preserve',jsonb_build_object('session_id',target.session_id,'target_id',target.id));
      -- Keep the original athlete volume context when it is present in the compiled protocol.
      if jsonb_typeof(ws.mechanic_json#>'{parameters,athlete_volume_context}')='object' then
        v_candidate:=v_candidate||jsonb_build_object('c4_volume_context',ws.mechanic_json#>'{parameters,athlete_volume_context}');
      end if;
    end if;
$a$||anchor);
 anchor:='    v_gate:=public.c4_candidate_quality_gate_v2(v_final,';
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Swap preservation anchor';END IF;
 patched:=replace(patched,anchor,$a$    if v_candidate?'c4_swap_preserve' then
      v_out:='[]';
      for v_station in select value,ordinality ord from jsonb_array_elements(v_final->'exercises') with ordinality loop
        v_final_pres:=v_station.value->'prescription';
        if v_station.ord<>target.position then
          v_old_pres:=v_base->'exercises'->((v_station.ord-1)::int)->'prescription';
          -- RPE belongs to this unchanged movement, not the new candidate or block prediction.
          v_final_pres:=v_final_pres-ARRAY['target_rpe_min','target_rpe_max'];
          if v_old_pres?'target_rpe_min' then v_final_pres:=v_final_pres||jsonb_build_object('target_rpe_min',v_old_pres->'target_rpe_min');end if;
          if v_old_pres?'target_rpe_max' then v_final_pres:=v_final_pres||jsonb_build_object('target_rpe_max',v_old_pres->'target_rpe_max');end if;
          -- Ladder provenance is retained only when the actual stage schedule is unchanged.
          if v_final->>'mechanic'='LADDER' and v_old_pres#>'{mechanic_overlay,start_reps}' is not distinct from v_final_pres#>'{mechanic_overlay,start_reps}'
            and v_old_pres#>'{mechanic_overlay,increment_reps}' is not distinct from v_final_pres#>'{mechanic_overlay,increment_reps}'
            and v_old_pres#>'{mechanic_overlay,exercise_position}' is not distinct from v_final_pres#>'{mechanic_overlay,exercise_position}'
            and jsonb_typeof(v_old_pres->'mechanic_overlay')='object' then
            v_final_pres:=jsonb_set(v_final_pres,'{mechanic_overlay}',v_old_pres->'mechanic_overlay',true);
          end if;
        end if;
        v_out:=v_out||jsonb_build_array(jsonb_set(v_station.value,'{prescription}',v_final_pres,true));
      end loop;
      v_final:=jsonb_set(v_final,'{exercises}',v_out,true);
    end if;
$a$||anchor);
 EXECUTE patched;

 def:=pg_get_functiondef('public.c4_apply_wod_candidate_pre_m82(uuid,uuid,jsonb,jsonb,text)'::regprocedure);
 IF md5(def)<>'8fa6407f678aef9a43554e7accf0ebf2' THEN RAISE EXCEPTION 'Unexpected WOD apply source';END IF;
 anchor:='        expected_rpe_min=v_rpe_min,expected_rpe_max=v_rpe_max,capacity_snapshot_json=coalesce(v_cap,''{}''::jsonb),';
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'RPE row anchor';END IF;
 patched:=replace(def,anchor,$a$        expected_rpe_min=case when p_action like 'SWAP_%' and ws.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J' and exercise_id=v_ex->>'exercise_id' then expected_rpe_min else v_rpe_min end,
        expected_rpe_max=case when p_action like 'SWAP_%' and ws.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J' and exercise_id=v_ex->>'exercise_id' then expected_rpe_max else v_rpe_max end,
        capacity_snapshot_json=coalesce(v_cap,'{}'::jsonb),$a$);
 EXECUTE patched;
END $guard$;

