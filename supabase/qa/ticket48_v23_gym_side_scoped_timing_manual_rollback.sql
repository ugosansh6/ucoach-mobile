-- Manual recovery only; verify exact deployed definition before restoration. Never replay as migration.
DO $rollback$
BEGIN
 IF md5(pg_get_functiondef('public.gym_estimate_real_elapsed_time_v1(jsonb,integer)'::regprocedure)) IS DISTINCT FROM '1209602f74123dc3809f2d282b9ff022' THEN RAISE EXCEPTION 'Unexpected Gym time adapter'; END IF;
 EXECUTE $original$CREATE OR REPLACE FUNCTION public.gym_estimate_real_elapsed_time_v1(p_candidate jsonb, p_strength_budget_minutes integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_common jsonb;
begin
  v_common:=public.ugerod_estimate_block_elapsed_v1(
    jsonb_build_object(
      'block_key','strength',
      'mechanic',coalesce(p_candidate->>'mechanic','SETS_REPS'),
      'mechanic_json',coalesce(p_candidate#>'{c4_final,mechanic_json}','{}'::jsonb),
      'duration_minutes',p_strength_budget_minutes,
      'exercises',coalesce(p_candidate->'exercises','[]'::jsonb)
    )
  );

  return v_common || jsonb_build_object(
    'version','gym-real-elapsed-time-v3-common-engine',
    'budget_minutes',p_strength_budget_minutes,
    'estimated_utilization_percent',
      round(
        coalesce(nullif(v_common->>'estimated_total_seconds','')::numeric,0)
        / greatest(1,p_strength_budget_minutes*60)::numeric * 100.0,
        2
      ),
    'target_band_percent',jsonb_build_array(82,108),
    'status',case
      when coalesce(nullif(v_common->>'estimated_total_seconds','')::numeric,0)
            / greatest(1,p_strength_budget_minutes*60)::numeric * 100.0 < 82 then 'UNDERFILLED'
      when coalesce(nullif(v_common->>'estimated_total_seconds','')::numeric,0)
            / greatest(1,p_strength_budget_minutes*60)::numeric * 100.0 > 108 then 'OVERFILLED'
      else 'ON_TARGET'
    end,
    'common_time_engine',true
  );
end;
$function$
$original$;
 IF md5(pg_get_functiondef('public.gym_estimate_real_elapsed_time_v1(jsonb,integer)'::regprocedure)) IS DISTINCT FROM 'e9407df1981da5cc02ee1054c89d6781' THEN RAISE EXCEPTION 'Rollback verification failed';END IF;
END $rollback$;
