BEGIN;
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
 FOR opt IN SELECT value FROM jsonb_array_elements(public.week_composer_mechanic_catalog_v2(u)->'options') WHERE value->>'entitled'='true' AND value#>>'{contract,found}'='true' AND value->>'key'='PROGRESSIVE_INTERVAL' LOOP
   count_ex:=least(4,greatest(1,(opt#>>'{contract,target_exercises}')::int));
   IF count_ex NOT BETWEEN (opt#>>'{contract,min_exercises}')::int AND (opt#>>'{contract,max_exercises}')::int THEN CONTINUE;END IF;
   chosen:=(SELECT jsonb_agg(jsonb_build_object('id',id) ORDER BY ord) FROM unnest((ARRAY['EX153','EX006','EX033','EX104'])[1:count_ex]) WITH ORDINALITY t(id,ord));
   ctx:=jsonb_build_object('mechanic_key',opt->>'key','variant_key',opt->>'variant_key','session_minutes',45,'block_minutes',12,'exercises',chosen,'equipment_names',to_jsonb(eq),'environment_code','BOX','focus','Conditioning','progression_intent','MAINTAIN','readiness','normal','pain_zones','["Aucune"]'::jsonb);
   b:=public.week_composer_wod_authority_v2(u,ctx);
   INSERT INTO t48_context VALUES(ctx,b);
 END LOOP;

END $qa$;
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

DO $compare$ DECLARE r record; actual jsonb; n int:=0; u uuid:='00000000-0000-4000-8000-000000004899'; BEGIN
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 FOR r IN SELECT * FROM t48_context LOOP
   actual:=public.week_composer_wod_authority_v2(u,r.ctx);
   IF actual IS DISTINCT FROM r.b THEN RAISE EXCEPTION 'Composer generation changed %',r.ctx->>'variant_key';END IF;
   n:=n+1;
 END LOOP;
 IF n<>4 THEN RAISE EXCEPTION 'Unexpected coverage %',n;END IF;
 PERFORM set_config('qa.compare',n::text,true);
 END $compare$;
 SELECT current_setting('qa.compare')::int unchanged_composer_protocols;
 ROLLBACK;