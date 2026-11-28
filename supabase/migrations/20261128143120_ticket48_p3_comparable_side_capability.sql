-- #48 P3.8: only comparable explicit side observations feed capacity.
-- Preserve physical history, legacy observations, security invoker and existing rights.
DO $guard$ BEGIN
 IF md5(pg_get_functiondef('public.build_capability_observation_inputs(bigint,text)'::regprocedure)) IS DISTINCT FROM 'aa843e0d35c06eb1c53b4fd3e74621d2' THEN RAISE EXCEPTION 'Ticket48: unexpected source definition'; END IF;
END $guard$;
CREATE OR REPLACE FUNCTION public.build_capability_observation_inputs(p_exercise_log_id bigint, p_quality_policy_key text DEFAULT 'b2.6-adapter-draft-1'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_result jsonb;
  v_actual jsonb;
  v_block text;
  v_exec text;
  v_pres jsonb;
  v_target_reps numeric;
  v_load numeric;
  v_mode text; v_family text; v_metric text; v_scope text; v_rows jsonb;
  v_sets numeric; v_multiplier numeric; v_count integer; v_unique integer; v_min numeric; v_valid boolean; v_exclusion text;
begin
  v_result:=public.build_capability_observation_inputs_pre_m89(p_exercise_log_id,p_quality_policy_key);
  v_actual:=coalesce(v_result->'actual','{}'::jsonb);

  select lower(coalesce(wse.block_key,'')),
         lower(coalesce(el.user_execution_status,'')),
         coalesce(wse.prescription_json,'{}'::jsonb)
  into v_block,v_exec,v_pres
  from public.exercise_logs el
  left join public.workout_session_exercises wse on wse.id=el.session_exercise_id
  where el.id=p_exercise_log_id;

  -- A completed Skill with an exact M7.2 target and an optional load is an
  -- implicit confirmation of the prescribed per-set reps at that load.
  -- Never infer this for WOD protocols: their actual volume comes from the player.
  if v_block='skill' and v_exec='completed' then
    v_load:=coalesce(public.jsonb_num(v_actual,'load_kg'),public.jsonb_num(v_actual,'weight_kg'));
    v_target_reps:=public.jsonb_num(v_pres,'execution_target_reps');
    if v_load is not null
       and v_target_reps is not null
       and not (v_actual ? 'reps')
       and not (v_actual ? 'capability_reps') then
      v_actual:=v_actual||jsonb_build_object(
        'load_kg',v_load,
        'reps',v_target_reps,
        'capability_reps',v_target_reps,
        'capability_observation_unit','per_set',
        'actual_inference_contract','m8.9-completed-exact-skill-target-v1'
      );
      v_result:=jsonb_set(v_result,'{actual}',v_actual,true);
      v_result:=jsonb_set(v_result,'{observation_context,optional_load_exploited}',to_jsonb(true),true);
      v_result:=jsonb_set(v_result,'{observation_context,optional_load_rule}',to_jsonb('completed_skill_exact_target_pairs_optional_load_with_per_set_target'::text),true);
    end if;
  end if;


  -- Explicit side contracts must not turn cumulative history into a capacity.
  if coalesce(v_result->>'excluded','true')='false' then
    v_mode:=v_pres->>'execution_side_mode';
    if v_block='wod' and v_actual->>'wod_partial_side_only'='true' then
      v_exclusion:='PARTIAL_SIDE_HISTORY_ONLY';
    elsif v_mode in ('single_side','alternate_sets') then
      v_exclusion:='SIDE_SPECIFIC_HISTORY_ONLY';
    elsif v_mode in ('alternating','successive') then
      v_family:=v_result->>'family';
      v_metric:=case v_family when 'reps' then 'reps' when 'time' then 'duration_seconds' when 'distance' then 'distance_meters' end;
      v_scope:=case v_family when 'reps' then v_pres->>'reps_semantics' when 'time' then v_pres->>'duration_semantics' when 'distance' then v_pres->>'distance_semantics' end;
      v_rows:=case when v_block='skill' then v_actual->'skill_sets' when v_block='strength' then v_actual->'gym_sets' end;
      v_sets:=public.jsonb_num(v_pres,'sets');
      v_exclusion:='SIDE_MODE_NOT_COMPARABLE';
      if v_exec='completed' and v_metric is not null and v_scope in ('total','per_side')
         and v_scope is not distinct from v_result#>>'{observation_context,side_semantics}'
         and v_sets between 1 and 100 and trunc(v_sets)=v_sets and jsonb_typeof(v_rows)='array'
         and (v_mode<>'successive' or v_scope='per_side')
         and not (v_mode='alternating' and v_scope='per_side' and v_family<>'reps')
      then
        v_multiplier:=case when v_mode='alternating' and v_scope='per_side' then 2 else 1 end;
        select count(*),count(distinct ((z->>'set_index')||':'||coalesce(z->>'side','both'))),
          min(public.jsonb_num(z,v_metric)),
          coalesce(bool_and(coalesce(
            jsonb_typeof(z->'set_index')='number'
            and public.jsonb_num(z,'set_index') between 1 and v_sets
            and trunc(public.jsonb_num(z,'set_index'))=public.jsonb_num(z,'set_index')
            and z->>'status'='completed'
            and public.jsonb_num(z,v_metric)>0
            and (case when v_mode='successive' then z->>'side' in ('left','right')
              else z->>'side' is null and z->>'execution_side_mode'='alternating'
                and (v_family<>'reps' or z->>'reps_semantics'='total')
                and (v_multiplier=1 or mod(public.jsonb_num(z,v_metric),2)=0) end)
            and (v_family<>'reps' or trunc(public.jsonb_num(z,v_metric))=public.jsonb_num(z,v_metric)),false)),false)
        into v_count,v_unique,v_min,v_valid from jsonb_array_elements(v_rows) z;
        if v_valid and v_count=v_sets*(case when v_mode='successive' then 2 else 1 end) and v_unique=v_count then
          v_min:=v_min/v_multiplier;
          v_actual:=v_actual||jsonb_build_object(v_metric,v_min,'capability_'||v_metric,v_min,
             'capability_observation_unit','per_set','side_observation_contract','ticket48-comparable-confirmed-unit-v1');
          v_result:=jsonb_set(v_result,'{actual}',v_actual,true);
          v_result:=jsonb_set(v_result,'{observation_context,capability_observation_unit}',to_jsonb('per_set'::text),true);
          v_result:=jsonb_set(v_result,'{observation_context,side_observation_contract}',to_jsonb('ticket48-comparable-confirmed-unit-v1'::text),true);
          v_exclusion:=null;
        end if;
      end if;
    end if;
    if v_exclusion is not null then
      v_result:=v_result||jsonb_build_object('excluded',true,'capability_eligible',false,
        'observation_role','CAPABILITY_EXCLUDED','exclusion_reason',v_exclusion,'updates','[]'::jsonb);
    end if;
  end if;

  return v_result;
end;
$function$;
