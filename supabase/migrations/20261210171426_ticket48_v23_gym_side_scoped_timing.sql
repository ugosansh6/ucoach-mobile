-- CAT48: account for explicit per-side work of new V2.3 exercises in Gym timing-only adapter.
DO $time$
DECLARE original text; revised text; anchor text; md text; oid_ oid:='public.gym_estimate_real_elapsed_time_v1(jsonb,integer)'::regprocedure;
BEGIN
 original:=pg_get_functiondef(oid_);
 IF md5(original) IS DISTINCT FROM 'e9407df1981da5cc02ee1054c89d6781' THEN RAISE EXCEPTION 'Unexpected Gym time adapter'; END IF;
 SELECT md5((to_jsonb(p)-'prosrc')::text) INTO md FROM pg_proc p WHERE oid=oid_;
 anchor:='  v_common jsonb;';
 IF (length(original)-length(replace(original,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'declaration anchor';END IF;
 revised:=replace(original,anchor,anchor||E'\n  v_ex jsonb; v_pres jsonb; v_scalar jsonb; v_unit jsonb; v_single jsonb; v_rows jsonb:=\'[]\'::jsonb; v_id text; v_sets int; v_active numeric;');
 anchor:='  v_common:=public.ugerod_estimate_block_elapsed_v1(';
 IF (length(revised)-length(replace(revised,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'body anchor';END IF;
 revised:=replace(revised,anchor,$body$
  FOR v_ex IN SELECT value FROM jsonb_array_elements(coalesce(p_candidate->'exercises','[]'::jsonb)) LOOP
    v_id:=coalesce(v_ex->>'exercise_id',v_ex->>'id');
    v_pres:=coalesce(v_ex->'prescription',v_ex->'prescription_json','{}'::jsonb);
    IF (v_pres->>'reps_semantics'='per_side' OR v_pres->>'duration_semantics'='per_side')
      AND EXISTS(SELECT 1 FROM public.exercises WHERE id=v_id AND catalogue_v23_managed) THEN
      v_sets:=greatest(1,coalesce(nullif(v_pres#>>'{block_parameters,sets}','')::int,nullif(v_pres->>'sets','')::int,nullif(p_candidate#>>'{c4_final,mechanic_json,parameters,sets}','')::int,1));
      v_scalar:=v_pres;
      IF jsonb_typeof(v_scalar->'execution_target_reps')='number' THEN
        v_scalar:=v_scalar||jsonb_build_object('reps_min',v_scalar->'execution_target_reps','reps_max',v_scalar->'execution_target_reps');
      END IF;
      IF jsonb_typeof(v_scalar->'duration_seconds')='number' THEN
        v_scalar:=v_scalar||jsonb_build_object('duration_seconds_min',v_scalar->'duration_seconds','duration_seconds_max',v_scalar->'duration_seconds');
      END IF;
      v_unit:=public.c3_unit_estimate(v_id,v_scalar,'c3-sim-default');
      v_single:=public.ugerod_estimate_block_elapsed_v1(jsonb_build_object('block_key','strength','mechanic',coalesce(p_candidate->>'mechanic','SETS_REPS'),'mechanic_json',coalesce(p_candidate#>'{c4_final,mechanic_json}','{}'::jsonb),'exercises',jsonb_build_array(v_ex)));
      v_active:=greatest((v_unit->>'estimated_active_work_seconds')::numeric,(v_single->>'active_seconds')::numeric/v_sets);
      v_ex:=v_ex||jsonb_build_object('prescription',v_pres||jsonb_build_object('execution_target_seconds',v_active));
    END IF;
    v_rows:=v_rows||jsonb_build_array(v_ex);
  END LOOP;
  p_candidate:=jsonb_set(p_candidate,'{exercises}',v_rows);
$body$||anchor);
 EXECUTE revised;
 IF (SELECT md5((to_jsonb(p)-'prosrc')::text) FROM pg_proc p WHERE oid=oid_) IS DISTINCT FROM md THEN RAISE EXCEPTION 'metadata drift';END IF;
END $time$;
