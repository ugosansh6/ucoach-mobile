BEGIN;
DO $verify$ BEGIN
 IF md5(pg_get_functiondef('public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure))<>'16243d9cea150a1596eca2e1f2484f8a' OR md5(pg_get_functiondef('public.c4_apply_wod_candidate_pre_m82(uuid,uuid,jsonb,jsonb,text)'::regprocedure))<>'a0843fa6133d535bef67de370bc05fba' OR md5(pg_get_functiondef('public.c4_finalize_chipper_candidate_m41(jsonb,jsonb,integer,integer,text,text)'::regprocedure))<>'931076b4b0c6743bdf57e91f24492152' OR md5(pg_get_functiondef('public.c4_finalize_rep_target_candidate_m41(jsonb,jsonb,integer,integer,text,text)'::regprocedure))<>'6bb941c2c572267b461f8d54feb0c142' THEN RAISE EXCEPTION 'Unexpected live WOD preservation functions';END IF;
 END $verify$;
-- #48: share the existing Composer progressive-duration advisory, not a new sports threshold.
CREATE FUNCTION public.c4_composer_progressive_underfill_advisory_v1(p_candidate jsonb,p_gate jsonb,p_minutes integer)
RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path TO 'public' AS $fn$
 SELECT coalesce(
  upper(p_candidate->>'mechanic')='PROGRESSIVE_INTERVAL'
  AND NOT coalesce((p_candidate#>>'{c4_final,feasible}')::boolean,false)
  AND p_candidate#>>'{athlete_workload_contract,pass}'='true'
  AND p_gate->'hard_gate_reasons'='["FINAL_SOLVER_INFEASIBLE"]'::jsonb
  AND p_candidate#>'{c4_final,reasons}'='["PROGRESSIVE_EXPECTED_FAILURE_TOO_EARLY_FOR_BUDGET"]'::jsonb
  AND (p_candidate#>>'{c4_final,mechanic_json,predicted_elapsed_seconds}')::numeric>0
  AND (p_candidate#>>'{c4_final,mechanic_json,predicted_elapsed_seconds}')::numeric<=p_minutes*60
  AND coalesce((p_candidate#>>'{c4_final,mechanic_json,parameters,expected_stage}')::int,0)>0
  AND coalesce((p_candidate#>>'{c4_final,mechanic_json,parameters,interval_seconds}')::int,0)>0
  AND coalesce((p_candidate#>>'{c4_final,mechanic_json,parameters,time_limit_seconds}')::int,0)>=coalesce((p_candidate#>>'{c4_final,mechanic_json,parameters,interval_seconds}')::int,0)
  AND p_candidate#>>'{c4_final,mechanic_json,parameters,stop_rule}'='stop_when_full_prescribed_stage_cannot_finish_inside_interval',false)
$fn$;
DO $guard$
DECLARE def text; patched text; anchor text; a int; b int;
BEGIN
 def:=pg_get_functiondef('public.week_composer_wod_authority_v2(uuid,jsonb)'::regprocedure);
 IF md5(def)<>'a12e9c925e0482f8de265dbabdfff2a7' THEN RAISE EXCEPTION 'Unexpected Composer authority';END IF;
 a:=strpos(def,$x$(m='PROGRESSIVE_INTERVAL' AND candidate#>'{c4_final,reasons}'=$x$);
 b:=strpos(def,$x$AND params->>'stop_rule'='stop_when_full_prescribed_stage_cannot_finish_inside_interval')$x$);
 IF a<1 OR b<a THEN RAISE EXCEPTION 'Composer progressive anchor';END IF;
 patched:=substring(def from 1 for a-1)||'public.c4_composer_progressive_underfill_advisory_v1(candidate,gate,minutes)'||substring(def from b+length($x$AND params->>'stop_rule'='stop_when_full_prescribed_stage_cannot_finish_inside_interval')$x$));
 EXECUTE patched;
 def:=pg_get_functiondef('public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure);
 IF md5(def)<>'16243d9cea150a1596eca2e1f2484f8a' THEN RAISE EXCEPTION 'Unexpected WOD candidate';END IF;
 anchor:=$x$    if coalesce((v_gate->>'pass')::boolean,false)=false or coalesce((v_final#>>'{c4_final,feasible}')::boolean,false)=false then continue; end if;$x$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Swap progressive anchor';END IF;
 patched:=replace(def,anchor,$x$    -- Composer already permits this exact advisory. Every other gate remains mandatory.
    if ws.planning_context_json->>'session_source'='W11_COMPOSER_DAY_J' and auth.uid()=p_user_id
       and public.c4_composer_progressive_underfill_advisory_v1(v_final,v_gate,v_wod_min) then
      v_gate:=v_gate||jsonb_build_object('pass',true,'hard_gate_reasons','[]'::jsonb,
        'composer_duration_advisories',v_final#>'{c4_final,reasons}');
    end if;
    if not coalesce((v_gate->>'pass')::boolean,false) or
      (not coalesce((v_final#>>'{c4_final,feasible}')::boolean,false) and not (v_gate?'composer_duration_advisories')) then continue; end if;$x$);
 EXECUTE patched;
END $guard$;

DO $qa$
DECLARE def text; patched text; u uuid:='00000000-0000-4000-8000-000000004899'; eq text[]; opt jsonb; ex_id text; ctx jsonb; r jsonb; b jsonb; rec record; n int; count_ex int; chosen jsonb; report jsonb:='[]'; t int; preview jsonb; draft jsonb; item uuid; compiled jsonb; sid uuid; stored jsonb; generated jsonb; n_case int:=0; se uuid; before_block jsonb; after_block jsonb; prev jsonb; swapped jsonb; target_id text; old_rows jsonb; new_rows jsonb; rpe_before jsonb; rpe_after jsonb; estimated numeric; active numeric; transitions numeric; undo_count int:=0; unchanged_count int:=0; base_user uuid:='00000000-0000-4000-8000-000000004899';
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
   IF ctx->>'mechanic_key'='PROGRESSIVE_INTERVAL' AND coalesce(ctx->>'variant_key','')<>'DEATH_BY' THEN
      IF prev->>'status' IS DISTINCT FROM 'AVAILABLE' OR NOT public.c4_composer_progressive_underfill_advisory_v1(prev->'candidate',jsonb_build_object('hard_gate_reasons','["FINAL_SOLVER_INFEASIBLE"]'::jsonb),12) OR prev#>'{quality_gate,composer_duration_advisories}' IS DISTINCT FROM '["PROGRESSIVE_EXPECTED_FAILURE_TOO_EARLY_FOR_BUDGET"]'::jsonb THEN RAISE EXCEPTION 'Progressive advisory missing % %',ctx->>'variant_key',prev->>'status';END IF;
   END IF;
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
   IF ctx->>'mechanic_key'='PROGRESSIVE_INTERVAL' THEN
     swapped:=public.c4_swap_session_exercise_v3(u,se,'equivalent',ARRAY[]::text[],true);
     IF swapped->>'status' IS DISTINCT FROM 'APPLIED' OR swapped->>'new_exercise_id' IS DISTINCT FROM 'EX153' THEN RAISE EXCEPTION 'Progressive undo failed % %',ctx->>'variant_key',swapped->>'status';END IF;
     IF (SELECT jsonb_agg(jsonb_build_object('id',exercise_id,'prescription',prescription_json-ARRAY['block_parameters']) ORDER BY position) FROM public.workout_session_exercises WHERE session_id=sid AND id<>se) IS DISTINCT FROM (SELECT jsonb_agg(jsonb_build_object('id',z->>'id','prescription',(z->'prescription')-ARRAY['block_parameters']) ORDER BY ord) FROM jsonb_array_elements(old_rows) WITH ORDINALITY t(z,ord)) THEN RAISE EXCEPTION 'Progressive undo changed another station';END IF;
     undo_count:=undo_count+1;
   END IF;
 END LOOP;
 IF undo_count<>4 THEN RAISE EXCEPTION 'Progressive undo coverage changed';END IF;
 IF unchanged_count<>20 OR jsonb_array_length(report)<>20 THEN RAISE EXCEPTION 'Fixture coverage changed %',unchanged_count;END IF;
 PERFORM set_config('qa.report',report::text,true);
END $qa$;
SELECT current_setting('qa.report')::jsonb report;
DO $negative$
DECLARE c jsonb:='{"mechanic":"PROGRESSIVE_INTERVAL","athlete_workload_contract":{"pass":true},"c4_final":{"feasible":false,"reasons":["PROGRESSIVE_EXPECTED_FAILURE_TOO_EARLY_FOR_BUDGET"],"mechanic_json":{"predicted_elapsed_seconds":180,"parameters":{"expected_stage":3,"interval_seconds":60,"time_limit_seconds":720,"stop_rule":"stop_when_full_prescribed_stage_cannot_finish_inside_interval"}}}}'; g jsonb:='{"hard_gate_reasons":["FINAL_SOLVER_INFEASIBLE"]}'; x record;
BEGIN
 IF NOT public.c4_composer_progressive_underfill_advisory_v1(c,g,12) THEN RAISE EXCEPTION 'Valid advisory rejected'; END IF;
 FOR x IN SELECT * FROM (VALUES
 ('workload',jsonb_set(c,'{athlete_workload_contract,pass}','false'),g,12),
 ('other_gate',c,'{"hard_gate_reasons":["FINAL_SOLVER_INFEASIBLE","CONDITIONING_ANCHOR_REQUIRED"]}'::jsonb,12),
 ('no_stage',jsonb_set(c,'{c4_final,mechanic_json,parameters,expected_stage}','0'),g,12),
 ('start_does_not_fit',jsonb_set(c,'{c4_final,reasons}','["PROGRESSIVE_START_DOES_NOT_FIT"]'),g,12),
 ('other_reason',jsonb_set(c,'{c4_final,reasons}','["PROGRESSIVE_EXPECTED_FAILURE_TOO_EARLY_FOR_BUDGET","OTHER"]'),g,12),
 ('budget',c,g,2),
 ('missing_interval',c#-'{c4_final,mechanic_json,parameters,interval_seconds}',g,12),
 ('wrong_stop',jsonb_set(c,'{c4_final,mechanic_json,parameters,stop_rule}','"other"'),g,12),
 ('wrong_mechanic',jsonb_set(c,'{mechanic}','"AMRAP"'),g,12),
 ('missing_workload',c-'athlete_workload_contract',g,12),
 ('no_estimate',c#-'{c4_final,mechanic_json,predicted_elapsed_seconds}',g,12),
 ('cap_too_short',jsonb_set(c,'{c4_final,mechanic_json,parameters,time_limit_seconds}','30'),g,12)
 ) t(label,candidate,gate,minutes) LOOP
 IF public.c4_composer_progressive_underfill_advisory_v1(x.candidate,x.gate,x.minutes) THEN RAISE EXCEPTION 'False acceptance %',x.label;END IF;
 END LOOP;
END $negative$;

ROLLBACK;


