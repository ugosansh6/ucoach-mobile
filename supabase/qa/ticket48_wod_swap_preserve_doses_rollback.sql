BEGIN;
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
DO $qa$
DECLARE def text; patched text; u uuid:='00000000-0000-4000-8000-000000004899'; eq text[]; opt jsonb; ex_id text; ctx jsonb; r jsonb; b jsonb; rec record; n int; count_ex int; chosen jsonb; report jsonb:='[]'; t int; preview jsonb; draft jsonb; item uuid; compiled jsonb; sid uuid; stored jsonb; generated jsonb; n_case int:=0; se uuid; before_block jsonb; after_block jsonb; prev jsonb; swapped jsonb; target_id text; old_rows jsonb; new_rows jsonb; rpe_before jsonb; rpe_after jsonb; estimated numeric; active numeric; transitions numeric; unchanged_count int:=0; base_user uuid:='00000000-0000-4000-8000-000000004899';
BEGIN
 def:=pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure);
 IF md5(def)<>'eb51262876023989b9eb54b09fac17be' THEN RAISE EXCEPTION 'Unexpected C2 source';END IF;
 PERFORM set_config('request.jwt.claim.sub','',true);
 INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-transverse-48@example.invalid',now(),now());
 INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 CREATE TEMP TABLE t48_context(ctx jsonb,b jsonb) ON COMMIT DROP;
 FOR opt IN SELECT value FROM jsonb_array_elements(public.week_composer_mechanic_catalog_v2(u)->'options') WHERE value->>'entitled'='true' AND value#>>'{contract,found}'='true' LOOP
   count_ex:=least(4,greatest(1,(opt#>>'{contract,target_exercises}')::int));
   IF count_ex NOT BETWEEN (opt#>>'{contract,min_exercises}')::int AND (opt#>>'{contract,max_exercises}')::int THEN CONTINUE;END IF;
   chosen:=(SELECT jsonb_agg(jsonb_build_object('id',id) ORDER BY ord) FROM unnest((ARRAY['EX153','EX006','EX033','EX104'])[1:count_ex]) WITH ORDINALITY t(id,ord));
   ctx:=jsonb_build_object('mechanic_key',opt->>'key','variant_key',opt->>'variant_key','session_minutes',45,'block_minutes',12,'exercises',chosen,'equipment_names',to_jsonb(eq),'environment_code','BOX','focus','Conditioning','progression_intent','MAINTAIN','readiness','normal','pain_zones','["Aucune"]'::jsonb);
   b:=public.week_composer_wod_authority_v2(u,ctx);
   INSERT INTO t48_context VALUES(ctx,b);
 END LOOP;
 PERFORM set_config('request.jwt.claim.sub','',true);
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 FOR rec IN SELECT * FROM t48_context LOOP
   u:=base_user; PERFORM set_config('request.jwt.claim.sub',u::text,true);
   ctx:=rec.ctx;b:=rec.b;r:=public.week_composer_wod_authority_v2(u,ctx);
   IF r->>'status' IS DISTINCT FROM b->>'status' OR r->'time' IS DISTINCT FROM b->'time' OR r->'parameters' IS DISTINCT FROM b->'parameters' OR r->'reasons' IS DISTINCT FROM b->'reasons' THEN RAISE EXCEPTION 'Protocol changed % % before % after %',ctx->>'mechanic_key',ctx->>'variant_key',b->'reasons',r->'reasons';END IF;
   IF r->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Fixture not feasible %',ctx->>'mechanic_key'; END IF;
   IF r#>>'{candidate,exercises,0,prescription,execution_side_mode}' IS DISTINCT FROM 'alternating' THEN RAISE EXCEPTION 'Mode lost %',ctx->>'mechanic_key';END IF;
   n_case:=n_case+1;
   u:=('00000000-0000-4000-8000-0000000489'||lpad(n_case::text,2,'0'))::uuid;
   PERFORM set_config('request.jwt.claim.sub','',true);
   INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-transverse-48-'||n_case||'@example.invalid',now(),now());
   INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
   PERFORM set_config('request.jwt.claim.sub',u::text,true);
   draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'wod_engine_version','C4_COMPOSER_V2','mechanic',jsonb_strip_nulls(jsonb_build_object('key',ctx->>'mechanic_key','variant_key',ctx->>'variant_key')),'duration_minutes',45,'environment_code','BOX','progression_intent','MAINTAIN','intent',jsonb_build_object('key','CONDITIONING','focus','Conditioning'),'architecture',jsonb_build_object('key','transverse-qa','blocks',jsonb_build_array(jsonb_build_object('type','WOD','minutes',12,'exercises',ctx->'exercises'))));
   preview:=public.week_composer_prescription_preview_v1(u,draft,eq);
   IF preview->>'status' IS DISTINCT FROM 'PREVIEW' OR preview#>>'{blocks,0,exercises,0,prescription_json,execution_side_mode}' IS DISTINCT FROM 'alternating' THEN RAISE EXCEPTION 'Preview lost mode % %',ctx->>'mechanic_key',preview;END IF;
   INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(u,0,current_date,'available',45,'Conditioning','MAINTAIN','{"w11":{}}') RETURNING id INTO item;
   PERFORM public.week_save_composer_draft_v1(u,item,draft);
   compiled:=public.week_compile_composer_day_j_v1(u,item,current_date,6,ARRAY['Aucune'],eq,'BOX');
   IF compiled->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Compile failed % %',ctx->>'mechanic_key',compiled;END IF;
   sid:=(compiled->>'session_id')::uuid;
   SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id='EX153';
   SELECT coalesce(generated_workout#>'{blocks,0,exercises,0,prescription_json}',generated_workout#>'{blocks,0,exercises,0,prescription}') INTO generated FROM public.workout_sessions WHERE id=sid;
   IF stored->>'execution_side_mode' IS DISTINCT FROM 'alternating' OR generated->>'execution_side_mode' IS DISTINCT FROM 'alternating' THEN RAISE EXCEPTION 'Stored mode lost % % %',ctx->>'mechanic_key',stored,generated;END IF;
   SELECT id INTO se FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id='EX153';
   SELECT generated_workout#>'{blocks,0}' INTO before_block FROM public.workout_sessions WHERE id=sid;
   SELECT jsonb_agg(jsonb_build_object('id',exercise_id,'prescription',prescription_json) ORDER BY position) INTO old_rows FROM public.workout_session_exercises WHERE session_id=sid AND id<>se;
   SELECT jsonb_agg(jsonb_build_object('id',id,'min',expected_rpe_min,'max',expected_rpe_max) ORDER BY position) INTO rpe_before FROM public.workout_session_exercises WHERE session_id=sid AND id<>se;
   prev:=public.c4_wod_swap_candidate_v3(u,se,'equivalent',ARRAY[]::text[],NULL);
   IF prev->>'status'='AVAILABLE' THEN
     target_id:=prev->>'new_exercise_id';
     swapped:=public.c4_swap_session_exercise_v3(u,se,'equivalent',(SELECT array_agg(id) FROM public.exercises WHERE id<>target_id),false);
     SELECT generated_workout#>'{blocks,0}' INTO after_block FROM public.workout_sessions WHERE id=sid;
     SELECT jsonb_agg(jsonb_build_object('id',exercise_id,'prescription',prescription_json) ORDER BY position) INTO new_rows FROM public.workout_session_exercises WHERE session_id=sid AND id<>se;
   ELSE swapped:='{}'; after_block:=before_block; new_rows:=old_rows; END IF;
   IF prev->>'status'='AVAILABLE' THEN
     IF swapped->>'status' IS DISTINCT FROM 'APPLIED' THEN RAISE EXCEPTION 'Apply failed %',ctx->>'mechanic_key';END IF;
     IF before_block->'mechanic' IS DISTINCT FROM after_block->'mechanic' OR before_block->'duration_minutes' IS DISTINCT FROM after_block->'duration_minutes' THEN RAISE EXCEPTION 'Mechanic or budget drift';END IF;
     SELECT jsonb_agg(jsonb_build_object('id',id,'min',expected_rpe_min,'max',expected_rpe_max) ORDER BY position) INTO rpe_after FROM public.workout_session_exercises WHERE session_id=sid AND id<>se;
     IF rpe_before IS DISTINCT FROM rpe_after THEN RAISE EXCEPTION 'RPE row drift %',ctx->>'mechanic_key';END IF;
     IF ctx->>'mechanic_key' IN ('CHIPPER','REP_TARGET') THEN
       SELECT sum((est.unit->>'estimated_active_work_seconds')::numeric),sum((est.unit->>'estimated_transition_seconds')::numeric) INTO active,transitions
       FROM public.workout_session_exercises w CROSS JOIN LATERAL public.c3_unit_estimate(w.exercise_id,w.prescription_json,'c3-sim-default') est(unit) WHERE w.session_id=sid AND w.block_key='wod';
       estimated:=(after_block#>>'{mechanic_json,predicted_elapsed_seconds}')::numeric;
       IF estimated IS NULL OR abs(estimated-active-transitions)>0.1 OR estimated>(before_block->>'duration_minutes')::int*60*1.05 THEN RAISE EXCEPTION 'Finite workload metrics mismatch % % % %',ctx->>'mechanic_key',estimated,active,transitions;END IF;
     END IF;
     IF ctx->>'mechanic_key'='CHIPPER' AND EXISTS(SELECT 1 FROM jsonb_array_elements(new_rows) z WHERE z#>>'{prescription,reps_min}' IS DISTINCT FROM '37') THEN RAISE EXCEPTION 'Chipper re-scaled';END IF;
     IF EXISTS(SELECT 1 FROM public.workout_session_exercises w CROSS JOIN LATERAL jsonb_array_elements(after_block->'exercises') e WHERE w.session_id=sid AND w.id<>se AND e->>'session_exercise_id'=w.id::text AND (e->'prescription_json')-ARRAY['block_parameters'] IS DISTINCT FROM w.prescription_json-ARRAY['block_parameters']) THEN RAISE EXCEPTION 'Generated prescription drift';END IF;
     unchanged_count:=unchanged_count+1;
     IF EXISTS(SELECT 1 FROM jsonb_array_elements(old_rows) oa JOIN jsonb_array_elements(new_rows) nb ON oa->>'id'=nb->>'id' WHERE (oa->'prescription')-ARRAY['block_parameters'] IS DISTINCT FROM (nb->'prescription')-ARRAY['block_parameters']) THEN
       RAISE EXCEPTION 'Other dose drift % %',ctx->>'mechanic_key', (SELECT jsonb_agg(jsonb_build_object('id',oa->>'id','keys',(SELECT jsonb_agg(k) FROM (SELECT jsonb_object_keys((oa->'prescription')||(nb->'prescription')) k) z WHERE k<>'block_parameters' AND oa->'prescription'->k IS DISTINCT FROM nb->'prescription'->k))) FROM jsonb_array_elements(old_rows) oa JOIN jsonb_array_elements(new_rows) nb ON oa->>'id'=nb->>'id' WHERE (oa->'prescription')-ARRAY['block_parameters'] IS DISTINCT FROM (nb->'prescription')-ARRAY['block_parameters']);
     END IF;
   END IF;
   report:=report||jsonb_build_array(jsonb_build_object('mechanic',ctx->>'mechanic_key','variant',ctx->>'variant_key','preview',prev->>'status','apply',swapped->>'status','to',prev->>'new_exercise_id','mechanic_before',before_block->'mechanic','mechanic_after',after_block->'mechanic','budget_before',before_block->'duration_minutes','budget_after',after_block->'duration_minutes','parameters_equal',before_block#>'{mechanic_json,parameters}' IS NOT DISTINCT FROM after_block#>'{mechanic_json,parameters}','others_equal',old_rows IS NOT DISTINCT FROM new_rows,'other_dose_diff',(SELECT coalesce(jsonb_agg(jsonb_build_object('id',oa->>'id','before',(oa->'prescription')-ARRAY['target_rpe_min','target_rpe_max','block_parameters'],'after',(nb->'prescription')-ARRAY['target_rpe_min','target_rpe_max','block_parameters'])),'[]') FROM jsonb_array_elements(coalesce(old_rows,'[]')) oa JOIN jsonb_array_elements(coalesce(new_rows,'[]')) nb ON oa->>'id'=nb->>'id' WHERE (oa->'prescription')-ARRAY['target_rpe_min','target_rpe_max','block_parameters'] IS DISTINCT FROM (nb->'prescription')-ARRAY['target_rpe_min','target_rpe_max','block_parameters']), 'other_rpe_diff',(SELECT coalesce(jsonb_agg(jsonb_build_object('id',oa->>'id','before',jsonb_build_array(oa#>'{prescription,target_rpe_min}',oa#>'{prescription,target_rpe_max}'),'after',jsonb_build_array(nb#>'{prescription,target_rpe_min}',nb#>'{prescription,target_rpe_max}'))),'[]') FROM jsonb_array_elements(coalesce(old_rows,'[]')) oa JOIN jsonb_array_elements(coalesce(new_rows,'[]')) nb ON oa->>'id'=nb->>'id' WHERE jsonb_build_array(oa#>'{prescription,target_rpe_min}',oa#>'{prescription,target_rpe_max}') IS DISTINCT FROM jsonb_build_array(nb#>'{prescription,target_rpe_min}',nb#>'{prescription,target_rpe_max}'))));
 END LOOP;
 IF unchanged_count<>17 OR jsonb_array_length(report)<>20 THEN RAISE EXCEPTION 'Fixture coverage changed %',unchanged_count;END IF;
 PERFORM set_config('qa.report',report::text,true);
END $qa$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;


