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

