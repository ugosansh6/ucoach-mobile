-- #48: enumerate qualified directional choices using the existing search input.
CREATE FUNCTION ugerod_private.next_workout_swap_alternative_v1(p_session_exercise_id uuid,p_current_exercise_id text,p_direction text,p_excluded_exercise_ids text[])
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO '' SET statement_timeout TO '8s'
AS $fn$
DECLARE
 v_uid uuid:=auth.uid(); v_station record;
 v_excluded text[]:=coalesce(p_excluded_exercise_ids,'{}'::text[]);
 v_block text; v_gym boolean; v_result jsonb; v_id text; v_relation text;
BEGIN
 IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
 IF p_direction IS NULL OR p_direction NOT IN ('equivalent','easier','harder')
   OR p_current_exercise_id IS NULL OR array_position(v_excluded,NULL) IS NOT NULL
   OR cardinality(v_excluded)>(SELECT count(*) FROM public.exercises)
 THEN RETURN jsonb_build_object('status','INVALID_SELECTION'); END IF;
 SELECT wse.exercise_id,wse.block_key,wse.solver_decision_json,wse.prescription_json,
 ws.status,ws.planned_environment_code,ws.planning_context_json INTO v_station
 FROM public.workout_session_exercises wse JOIN public.workout_sessions ws ON ws.id=wse.session_id
 WHERE wse.id=p_session_exercise_id AND ws.user_id=v_uid;
 IF NOT FOUND THEN RAISE EXCEPTION 'Session exercise instance not found' USING ERRCODE='42501'; END IF;
 IF v_station.exercise_id IS DISTINCT FROM p_current_exercise_id THEN RETURN jsonb_build_object('status','SWAP_CANDIDATE_CHANGED'); END IF;
 IF v_station.status NOT IN ('generated','in_progress') THEN RETURN jsonb_build_object('status','NO_SAFE_SWAP'); END IF;
 -- Use the same context exclusions as the confirmation Edge handler.
 SELECT ARRAY(SELECT DISTINCT x FROM unnest(v_excluded||ARRAY[v_station.exercise_id]||
 ARRAY(SELECT e.exercise_id FROM public.exercise_environment_requirements e WHERE e.requirement_key IN
 (SELECT jsonb_array_elements_text(CASE WHEN jsonb_typeof(v_station.planning_context_json#>'{runtime_environment,unavailable_requirements}')='array'
 THEN v_station.planning_context_json#>'{runtime_environment,unavailable_requirements}' ELSE '[]'::jsonb END)))) x)
 INTO v_excluded;
 v_block:=CASE v_station.block_key WHEN 'warm_up' THEN 'warmup' ELSE v_station.block_key END;
 v_gym:=upper(coalesce(v_station.planned_environment_code,''))='GYM' AND
 (upper(coalesce(v_station.solver_decision_json->>'module_code',''))='STRENGTH'
 OR public.gym_composer_strength_swap_route_v1(v_station.planned_environment_code,v_station.block_key,v_station.solver_decision_json,v_station.prescription_json));
 -- Exhausting a strict variant graph must not unlock an unrelated fallback.
 IF NOT v_gym AND p_direction IN ('easier','harder') AND NOT
 (v_block='skill' AND public.c4_skill_path_for_exercise_v1(v_station.exercise_id) IS NOT NULL) THEN
 v_relation:=CASE p_direction WHEN 'easier' THEN 'regression' ELSE 'progression' END;
 IF EXISTS(SELECT 1 FROM public.exercise_variants WHERE exercise_id=v_station.exercise_id AND lower(variant_type)=v_relation)
 AND NOT EXISTS(SELECT 1 FROM public.exercise_variants WHERE exercise_id=v_station.exercise_id AND lower(variant_type)=v_relation
 AND NOT(target_exercise_id=ANY(v_excluded))) THEN RETURN jsonb_build_object('status','NO_SAFE_SWAP'); END IF;
 END IF;
 IF v_gym THEN v_result:=public.gym_strength_swap_candidate_v1(v_uid,p_session_exercise_id,p_direction,v_excluded,NULL);
 ELSIF v_block='wod' THEN v_result:=public.c4_wod_swap_candidate_v3(v_uid,p_session_exercise_id,p_direction,v_excluded,NULL);
 ELSIF v_block IN ('unlock','warmup','tabata','skill') THEN v_result:=public.c4_non_wod_swap_candidate_v3(v_uid,p_session_exercise_id,p_direction,v_excluded,NULL);
 ELSE RETURN jsonb_build_object('status','NO_SAFE_SWAP'); END IF;
 v_id:=v_result->>'new_exercise_id';
 IF v_result->>'status' IS DISTINCT FROM 'AVAILABLE' OR v_id IS NULL OR v_id=ANY(v_excluded) THEN RETURN jsonb_build_object('status','NO_SAFE_SWAP'); END IF;
 RETURN jsonb_build_object('status','AVAILABLE','exercise_id',v_station.exercise_id,'session_exercise_id',p_session_exercise_id,
 'direction',p_direction,'candidate_exercise_id',v_id,'excluded_exercise_ids',to_jsonb(v_excluded));
END
$fn$;
REVOKE ALL ON FUNCTION ugerod_private.next_workout_swap_alternative_v1(uuid,text,text,text[]) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION ugerod_private.next_workout_swap_alternative_v1(uuid,text,text,text[]) TO authenticated;
CREATE FUNCTION public.next_workout_swap_alternative_v1(p_session_exercise_id uuid,p_current_exercise_id text,p_direction text,p_excluded_exercise_ids text[])
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path TO '' SET statement_timeout TO '8s'
AS $rpc$ SELECT ugerod_private.next_workout_swap_alternative_v1(p_session_exercise_id,p_current_exercise_id,p_direction,p_excluded_exercise_ids) $rpc$;
REVOKE ALL ON FUNCTION public.next_workout_swap_alternative_v1(uuid,text,text,text[]) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.next_workout_swap_alternative_v1(uuid,text,text,text[]) TO authenticated;
