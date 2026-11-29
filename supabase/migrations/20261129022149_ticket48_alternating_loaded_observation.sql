-- #48: explicit alternating loaded series, only comparable confirmed repetitions at one load.
DO $guard$
DECLARE def text; patched text; anchor text:='    elsif v_mode in (''alternating'',''successive'') then';
BEGIN
 def:=pg_get_functiondef('public.build_capability_observation_inputs(bigint,text)'::regprocedure);
 IF md5(def)<>'1370755f54f7395086a5a81891b11250' OR (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Unexpected adapter source';END IF;
 patched:=replace(def,'  v_sets numeric;','  v_declared_scope text; v_load_min numeric; v_load_max numeric; v_sets numeric;');
 patched:=replace(patched,anchor,$body$    elsif v_mode='alternating' and v_result->>'family'='load_reps' then
      -- Do not combine a load from one series with repetitions from another.
      -- Only the explicit catalogue reference unit may enter the existing envelope.
      v_exclusion:='SIDE_MODE_NOT_COMPARABLE';
      v_scope:=v_pres->>'reps_semantics';
      v_rows:=case when v_block='skill' then v_actual->'skill_sets' when v_block='strength' then v_actual->'gym_sets' end;
      v_sets:=public.jsonb_num(v_pres,'sets');
      select min(s.load_scope) into v_declared_scope
      from public.exercise_load_semantics s where s.exercise_id=v_result->>'exercise_id' having count(*)=1;
      if v_exec='completed' and v_scope in ('total','per_side')
        and v_scope is not distinct from v_result#>>'{observation_context,side_semantics}'
        and v_declared_scope in ('per_implement','single_implement','total_external')
        and v_pres->>'load_scope'=v_declared_scope
        and v_sets between 1 and 100 and trunc(v_sets)=v_sets
        and jsonb_typeof(v_rows)='array'
        and v_actual->>'protocol_completed'='true'
      then
        v_multiplier:=case when v_scope='per_side' then 2 else 1 end;
        select count(*),count(distinct z->>'set_index'),min(public.jsonb_num(z,'reps')),
          min(public.jsonb_num(z,'load_kg')),max(public.jsonb_num(z,'load_kg')),
          coalesce(bool_and(coalesce(
            jsonb_typeof(z->'set_index')='number' and public.jsonb_num(z,'set_index') between 1 and v_sets
            and trunc(public.jsonb_num(z,'set_index'))=public.jsonb_num(z,'set_index')
            and z->>'status'='completed' and z->>'side' is null
            and z->>'execution_side_mode'='alternating' and z->>'reps_semantics'='total'
            and jsonb_typeof(z->'reps')='number' and public.jsonb_num(z,'reps')>0
            and trunc(public.jsonb_num(z,'reps'))=public.jsonb_num(z,'reps')
            and (v_multiplier=1 or mod(public.jsonb_num(z,'reps'),2)=0)
            and z->>'load_scope'=v_declared_scope and jsonb_typeof(z->'load_kg')='number'
            and public.jsonb_num(z,'load_kg')>0,false)),false)
        into v_count,v_unique,v_min,v_load_min,v_load_max,v_valid from jsonb_array_elements(v_rows) z;
        if v_valid and v_count=v_sets and v_unique=v_count and v_load_min=v_load_max then
          v_min:=v_min/v_multiplier;
          v_actual:=v_actual||jsonb_build_object('reps',v_min,'capability_reps',v_min,
             'load_kg',v_load_min,'load_scope',v_declared_scope,
             'capability_observation_unit','per_set','side_observation_contract','ticket48-comparable-loaded-unit-v1');
          v_result:=jsonb_set(v_result,'{actual}',v_actual,true);
          v_result:=jsonb_set(v_result,'{observation_context,capability_observation_unit}',to_jsonb('per_set'::text),true);
          v_result:=jsonb_set(v_result,'{observation_context,side_observation_contract}',to_jsonb('ticket48-comparable-loaded-unit-v1'::text),true);
          v_exclusion:=null;
        end if;
      end if;
    elsif v_mode in ('alternating','successive') then$body$);
 IF patched=def OR patched NOT LIKE '%v_declared_scope text;%' THEN RAISE EXCEPTION 'Unexpected adapter anchors';END IF;
 EXECUTE patched;
END $guard$;

