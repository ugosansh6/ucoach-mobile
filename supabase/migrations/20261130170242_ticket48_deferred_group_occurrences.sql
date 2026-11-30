CREATE FUNCTION public.wod_manual_schedule_limit_v1(p_schedule integer[])
RETURNS integer LANGUAGE sql IMMUTABLE SET search_path TO 'public' AS $$
  SELECT CASE WHEN p_schedule[1]=0 THEN coalesce(p_schedule[2],2147483647) ELSE cardinality(p_schedule) END
$$;

CREATE FUNCTION public.wod_manual_group_cursor_v1(p_runtime jsonb)
RETURNS numeric LANGUAGE sql IMMUTABLE SET search_path TO 'public' AS $$
  SELECT CASE WHEN p_runtime->>'mechanic' IN ('AMRAP','CIRCUIT','FOR_TIME')
    THEN public.jsonb_num(p_runtime,'completedRounds')
    WHEN p_runtime->>'mechanic' IN ('LADDER','COUPLET','PYRAMID')
    THEN public.jsonb_num(p_runtime,'manualStep')-1 END
$$;

CREATE OR REPLACE FUNCTION public.wod_manual_next_slot_v1(p_schedule integer[],p_position integer,p_start integer)
RETURNS integer LANGUAGE sql IMMUTABLE SET search_path TO 'public' AS $$
  SELECT CASE WHEN p_schedule[1]=0 THEN
      CASE WHEN p_start<public.wod_manual_schedule_limit_v1(p_schedule) THEN p_start END
    ELSE array_position(p_schedule,p_position,p_start+1)-1 END
$$;

DO $migration$
DECLARE d text; anchor text;
BEGIN
  d:=pg_get_functiondef('public.wod_manual_schedule_v1(jsonb)'::regprocedure);
  IF md5(d)<>'debcfcfd9fb2cd94d26052341ff2ee21' THEN RAISE EXCEPTION 'Unexpected manual schedule'; END IF;
  anchor:=$sql$  ELSIF p_block->>'mechanic'='CIRCUIT' THEN
    sets:=public.jsonb_num(p,'rounds');
    IF sets IS NULL OR trunc(sets)<>sets OR sets NOT BETWEEN 1 AND 32767 THEN RETURN NULL; END IF;
    schedule:=array_fill(0,ARRAY[sets::int]);$sql$;
  IF strpos(d,anchor)=0 THEN RAISE EXCEPTION 'Missing grouped schedule'; END IF;
  d:=replace(d,anchor,$sql$  ELSIF p_block->>'mechanic'='AMRAP' THEN
    RETURN ARRAY[0,NULL::int];
  ELSIF p_block->>'mechanic' IN ('CIRCUIT','FOR_TIME','LADDER','COUPLET','PYRAMID') THEN
    sets:=CASE WHEN p_block->>'mechanic' IN ('CIRCUIT','FOR_TIME') THEN public.jsonb_num(p,'rounds')
      WHEN p_block->>'mechanic' IN ('LADDER','COUPLET') THEN public.jsonb_num(p,'rungs')
      WHEN jsonb_typeof(p->'multipliers')='array' THEN jsonb_array_length(p->'multipliers')*public.jsonb_num(p,'cycles') END;
    IF sets IS NULL OR trunc(sets)<>sets OR sets NOT BETWEEN 1 AND 32767 THEN RETURN NULL; END IF;
    RETURN ARRAY[0,sets::int];$sql$);
  EXECUTE d;

  d:=pg_get_functiondef('public.wod_manual_prefix_matches_v1(jsonb,integer[],jsonb,integer)'::regprocedure);
  IF md5(d)<>'b36a2a3f1ce85cf3b2ecc6ff290f3a71' THEN RAISE EXCEPTION 'Unexpected manual confirmations'; END IF;
  d:=replace(d,'cardinality(p_schedule)','public.wod_manual_schedule_limit_v1(p_schedule)');
  d:=replace(d,$sql$WHEN p_block->>'mechanic'='CIRCUIT' THEN 'ROUND_COMPLETED'$sql$,
    $sql$WHEN p_block->>'mechanic' IN ('CIRCUIT','AMRAP','FOR_TIME') THEN 'ROUND_COMPLETED'
    WHEN p_block->>'mechanic' IN ('LADDER','COUPLET','PYRAMID') THEN 'STEP_COMPLETED'$sql$);
  d:=replace(d,'  SELECT coalesce(jsonb_agg(jsonb_build_object(',
    '  IF jsonb_array_length(actual)<>p_confirmed THEN RETURN false; END IF;'||chr(10)||
    '  SELECT coalesce(jsonb_agg(jsonb_build_object(');
  d:=replace(d,'WHERE p_schedule[i] IN (0,ord)','WHERE p_schedule[1]=0 OR p_schedule[i]=ord');
  EXECUTE d;

  d:=pg_get_functiondef('public.wod_manual_occurrence_cutover_v1(jsonb,jsonb,text)'::regprocedure);
  IF md5(d)<>'b093481f81a466c83213ea1dca0c9fa6' THEN RAISE EXCEPTION 'Unexpected manual cutover'; END IF;
  d:=replace(d,$sql$WHEN p_block->>'mechanic'='CIRCUIT' THEN public.jsonb_num(p_runtime,'completedRounds')$sql$,
    'WHEN schedule[1]=0 THEN public.wod_manual_group_cursor_v1(p_runtime)');
  d:=replace(d,'cardinality(schedule)','public.wod_manual_schedule_limit_v1(schedule)');
  anchor:=$sql$  IF p_block->>'mechanic'='CIRCUIT' THEN$sql$;
  IF strpos(d,anchor)=0 THEN RAISE EXCEPTION 'Missing grouped cutover'; END IF;
  d:=overlay(d placing $sql$  IF schedule[1]=0 THEN
    IF p_block->>'mechanic'='AMRAP'
      AND NOT coalesce(public.jsonb_num(p_runtime,'elapsedSeconds') <
        public.jsonb_num(p_runtime->'parameters','duration_minutes')*60,false) THEN RETURN NULL; END IF;
    IF p_block->>'mechanic'='FOR_TIME'
      AND NOT coalesce(public.jsonb_num(p_runtime,'elapsedSeconds') <
        public.jsonb_num(p_runtime->'parameters','cap_seconds'),false) THEN RETURN NULL; END IF;
    IF p_block->>'mechanic'='CIRCUIT' AND cursor_value>0
      AND public.jsonb_num(p_runtime,'restRemaining')>0
      AND public.jsonb_num(p_runtime,'restRemaining')<=public.jsonb_num(p_runtime->'parameters','rest_between_rounds_seconds')
    THEN RETURN cursor_value::int; END IF;
    RETURN public.wod_manual_next_slot_v1(schedule,target_pos,cursor_value::int+1);
  END IF;
$sql$ from strpos(d,anchor) for strpos(d,'  RETURN public.wod_manual_next_slot_v1(schedule,target_pos,cursor_value::int+1);')-strpos(d,anchor));
  EXECUTE d;

  d:=pg_get_functiondef('public.composer_wod_future_station_v1(jsonb,jsonb,text)'::regprocedure);
  IF md5(d)<>'cec1be6c13e6559a6f5e2ba90bc907fa' THEN RAISE EXCEPTION 'Unexpected station validator'; END IF;
  d:=replace(d,'manual_future boolean;','manual_future boolean; manual_cutover integer;');
  d:=replace(d,'manual_future:=public.wod_manual_occurrence_cutover_v1(p_block,rt,p_instance) IS NOT NULL;',
    'manual_cutover:=public.wod_manual_occurrence_cutover_v1(p_block,rt,p_instance);'||chr(10)||
    ' manual_future:=manual_cutover IS NOT NULL;');
  d:=replace(d,$sql$ IF coalesce(rt#>'{sideConfirmations,entries}','{}') ? p_instance OR EXISTS($sql$,
    $sql$ IF NOT coalesce(manual_cutover>public.wod_manual_group_cursor_v1(rt),false)
   AND (coalesce(rt#>'{sideConfirmations,entries}','{}') ? p_instance OR EXISTS($sql$);
  d:=replace(d,$sql$WHERE split_part(k,':',1)=p_instance) THEN RETURN false;END IF;$sql$,
    $sql$WHERE split_part(k,':',1)=p_instance)) THEN RETURN false;END IF;$sql$);
  EXECUTE d;

  d:=pg_get_functiondef('ugerod_private.record_manual_wod_assignment_v1(uuid,jsonb,jsonb)'::regprocedure);
  IF md5(d)<>'089f936288eecfbc3cedf82a467c5d94' THEN RAISE EXCEPTION 'Unexpected assignment recorder'; END IF;
  d:=replace(d,$sql$'first_slot',first_slot,'until_slot',until_slot,'prescription',prescription$sql$,
    $sql$'first_slot',first_slot,'until_slot',until_slot,'exercise_name',exercise_name,
    'prescription_text',public.c4_prescription_text(prescription),'prescription',prescription$sql$);
  EXECUTE d;

  d:=pg_get_functiondef('ugerod_private.apply_manual_wod_assignments_v1(uuid,jsonb,jsonb,jsonb,jsonb)'::regprocedure);
  IF md5(d)<>'9a6abdcf3e5f5f94770786abcc240f5b' THEN RAISE EXCEPTION 'Unexpected manual completion'; END IF;
  d:=replace(d,'  not_reached boolean;','  not_reached boolean; observed boolean; partial boolean; expected_context text;');
  d:=replace(d,$sql$WHEN p_block->>'mechanic'='CIRCUIT' THEN public.jsonb_num(p_outcome,'rounds_completed')$sql$,
    $sql$WHEN p_block->>'mechanic' IN ('CIRCUIT','AMRAP','FOR_TIME') THEN public.jsonb_num(p_outcome,'rounds_completed')
    WHEN p_block->>'mechanic' IN ('LADDER','COUPLET') THEN public.jsonb_num(p_outcome,'last_completed_stage')
    WHEN p_block->>'mechanic'='PYRAMID' THEN public.jsonb_num(p_outcome,'steps_completed')$sql$);
  d:=replace(d,$sql$WHEN p_block->>'mechanic'='CIRCUIT' THEN public.jsonb_num(p_checkpoint,'completedRounds')$sql$,
    'WHEN schedule[1]=0 THEN public.wod_manual_group_cursor_v1(p_checkpoint)');
  d:=replace(d,'cardinality(schedule)','public.wod_manual_schedule_limit_v1(schedule)');
  d:=replace(d,$sql$    IF coalesce(public.wod_manual_next_slot_v1(schedule,a.position,a.first_slot),public.wod_manual_schedule_limit_v1(schedule))>=least(a.until_slot,confirmed)
    THEN RAISE EXCEPTION 'WOD_OCCURRENCE_PRIOR_RANGE_MISMATCH'; END IF;$sql$,
    $sql$    observed:=coalesce(public.wod_manual_next_slot_v1(schedule,a.position,a.first_slot),public.wod_manual_schedule_limit_v1(schedule))<least(a.until_slot,confirmed);
    IF NOT observed AND NOT (schedule[1]=0 AND a.first_slot<=confirmed)
    THEN RAISE EXCEPTION 'WOD_OCCURRENCE_PRIOR_RANGE_MISMATCH'; END IF;$sql$);
  anchor:=$sql$    scope:=jsonb_build_object('version','wod-occurrences-v1','station_instance_id',a.station_id,$sql$;
  IF strpos(d,anchor)=0 THEN RAISE EXCEPTION 'Missing archived occurrence evidence'; END IF;
  d:=replace(d,anchor,$sql$    partial:=false;
    IF NOT observed AND measurement IS NOT NULL THEN
      expected_context:=(p_block->>'mechanic')||':'||(confirmed::int+
        CASE WHEN p_block->>'mechanic' IN ('LADDER','COUPLET','PYRAMID') THEN 1 ELSE 0 END);
      IF measurement#>>'{wod_partial_sides,context}' IS DISTINCT FROM expected_context
        OR measurement#>>'{wod_partial_sides,source}' IS DISTINCT FROM 'explicit_side_confirmation'
        OR measurement->>'wod_partial_side_only' IS DISTINCT FROM 'true'
        OR NOT coalesce((p_checkpoint#>'{sideConfirmations,entries}') ? a.station_id::text,false)
        OR p_checkpoint#>>'{sideConfirmations,context}' IS DISTINCT FROM expected_context
        OR NOT (confirmed<a.until_slot)
      THEN RAISE EXCEPTION 'WOD_MANUAL_OCCURRENCE_CONFIRMATION_REQUIRED'; END IF;
      partial:=true;
    END IF;
$sql$||anchor);
  d:=replace(d,$sql$'observation','confirmed_manual'$sql$,
    $sql$'observation',CASE WHEN observed THEN 'confirmed_manual' WHEN partial THEN 'partial_manual' ELSE 'unconfirmed_manual' END$sql$);
  d:=replace(d,$sql$'exercise_id',a.exercise_id,'user_execution_status','completed',$sql$,
    $sql$'exercise_id',a.exercise_id,'user_execution_status',CASE WHEN observed THEN 'completed' ELSE 'adapted' END,$sql$);
  EXECUTE d;

  d:=pg_get_functiondef('ugerod_private.apply_timed_wod_assignments_v1(uuid,jsonb,jsonb)'::regprocedure);
  IF md5(d)<>'a17e86b1f4200900fac50d9da4a88ca1' THEN RAISE EXCEPTION 'Unexpected assignment completion router'; END IF;
  d:=replace(d,$sql$IF b->>'mechanic' IN ('CIRCUIT','DECK','SETS_REPS','STRENGTH') THEN$sql$,
    'IF public.wod_manual_schedule_v1(b) IS NOT NULL THEN');
  EXECUTE d;

  d:=pg_get_functiondef('public.complete_workout_session_v1_pre_block_filter(uuid,integer,integer,text,jsonb,jsonb)'::regprocedure);
  IF md5(d)<>'8b0d202f9abcfaea671380893568c81d' THEN RAISE EXCEPTION 'Unexpected locked closure'; END IF;
  d:=replace(d,$sql$v_wse.prescription_json#>>'{wod_occurrence_scope,observation}'='timed_window_only'$sql$,
    $sql$v_wse.prescription_json#>>'{wod_occurrence_scope,observation}' IN ('timed_window_only','unconfirmed_manual')$sql$);
  EXECUTE d;

  d:=pg_get_functiondef('public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure);
  IF md5(d)<>'6dc0e78181b5db40025bad16f9c142d7' THEN RAISE EXCEPTION 'Unexpected future station candidate'; END IF;
  anchor:=$sql$        or (v_final->>'mechanic'='REP_TARGET'$sql$;
  d:=replace(d,anchor,$sql$        or (v_final->>'mechanic' IN ('AMRAP','FOR_TIME','LADDER','COUPLET','PYRAMID') AND (
          public.wod_manual_schedule_v1(jsonb_build_object('mechanic',v_final->'mechanic',
            'mechanic_json',v_final#>'{c4_final,mechanic_json}','exercises',v_final->'exercises'))
            IS DISTINCT FROM public.wod_manual_schedule_v1(v_block)
          or v_final#>'{c4_final,mechanic_json,parameters,cap_seconds}' IS DISTINCT FROM v_block#>'{mechanic_json,parameters,cap_seconds}'
          or v_final#>'{c4_final,mechanic_json,parameters,duration_minutes}' IS DISTINCT FROM v_block#>'{mechanic_json,parameters,duration_minutes}'
          or v_final#>'{c4_final,mechanic_json,parameters,multipliers}' IS DISTINCT FROM v_block#>'{mechanic_json,parameters,multipliers}'))
$sql$||anchor);
  EXECUTE d;
END $migration$;
