-- Keep C4 as the sole selector. A stale selection must roll back the mutation
-- and all its effects, including history, prescription and checkpoint rebase.
CREATE FUNCTION public.confirm_workout_swap_candidate_v1(
  p_session_id uuid, p_session_exercise_id uuid, p_current_exercise_id text,
  p_expected_exercise_id text, p_direction text, p_excluded_exercise_ids text[], p_undo boolean
) RETURNS jsonb
LANGUAGE plpgsql SECURITY INVOKER SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid:=auth.uid();
  v_current_exercise_id text;
  v_result jsonb;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501';
  END IF;
  IF p_current_exercise_id IS NULL OR p_expected_exercise_id IS NULL OR p_expected_exercise_id=''
    OR p_direction IS NULL OR p_direction NOT IN ('equivalent','easier','harder') OR p_undo IS NULL
  THEN
    RETURN jsonb_build_object('status','INVALID_SELECTION','mutated',false);
  END IF;

  SELECT wse.exercise_id INTO v_current_exercise_id
  FROM public.workout_session_exercises wse
  JOIN public.workout_sessions ws ON ws.id=wse.session_id
  WHERE wse.id=p_session_exercise_id AND ws.id=p_session_id AND ws.user_id=v_user_id;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('status','SESSION_EXERCISE_NOT_FOUND','mutated',false);
  END IF;
  IF v_current_exercise_id IS DISTINCT FROM p_current_exercise_id THEN
    RETURN jsonb_build_object('status','SWAP_CANDIDATE_CHANGED','mutated',false);
  END IF;

  BEGIN
    -- C4 locks the station and session. Verify both identities again using
    -- the result of that locked operation to cover concurrent requests.
    v_result:=public.c4_swap_session_exercise_v3(v_user_id,p_session_exercise_id,p_direction,
      p_excluded_exercise_ids,p_undo);
    IF v_result->>'status' IS DISTINCT FROM 'APPLIED'
      OR v_result->>'old_exercise_id' IS DISTINCT FROM p_current_exercise_id
      OR v_result->>'new_exercise_id' IS DISTINCT FROM p_expected_exercise_id
      OR v_result->>'session_id' IS DISTINCT FROM p_session_id::text
    THEN
      RAISE EXCEPTION 'The selected swap no longer matches C4' USING ERRCODE='UG001';
    END IF;
  EXCEPTION WHEN SQLSTATE 'UG001' THEN
    RETURN jsonb_build_object('status','SWAP_CANDIDATE_CHANGED','mutated',false);
  END;

  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.confirm_workout_swap_candidate_v1(uuid,uuid,text,text,text,text[],boolean)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.confirm_workout_swap_candidate_v1(uuid,uuid,text,text,text,text[],boolean)
  TO authenticated;
