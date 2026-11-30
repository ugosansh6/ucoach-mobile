-- #48: variable alternating loads, exact completed pairs only.
DO $guard$
DECLARE def text; patched text; anchor text; n text; sig text; h text;
BEGIN
 def:=pg_get_functiondef('public.build_capability_observation_inputs(bigint,text)'::regprocedure);
 IF md5(def)<>'bf03628f24f98e93589026af5365bd63' THEN RAISE EXCEPTION 'Unexpected adapter';END IF;
 patched:=replace(def,'v_exclusion text;','v_exclusion text; v_fresh_row jsonb; v_repeat_row jsonb; v_mode_actual jsonb; v_mode_updates jsonb;');
 anchor:=$x$          v_exclusion:=null;
        end if;
      end if;
    elsif v_mode in ('alternating','successive') then$x$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Variable load anchor';END IF;
 patched:=replace(patched,anchor,$x$          v_exclusion:=null;
        elsif v_valid and v_count=v_sets and v_unique=v_count and v_load_min<v_load_max then
          -- Same complete/scope/side/quality guards as the constant-load branch.
          -- Fresh: reuse the existing heaviest completed set ordering.
          select z into v_fresh_row from jsonb_array_elements(v_rows) z
          order by public.jsonb_num(z,'load_kg') desc,public.jsonb_num(z,'reps') desc,public.jsonb_num(z,'set_index') desc limit 1;
          -- Repeatable: only an actual observed pair bounded by EVERY completed set.
          -- Do not synthesize the minimum load and minimum reps from different rows.
          select z into v_repeat_row from jsonb_array_elements(v_rows) z
          where public.jsonb_num(z,'load_kg')=v_load_min and public.jsonb_num(z,'reps')=v_min
          order by public.jsonb_num(z,'set_index') limit 1;
          v_actual:=(v_actual-'weight_kg')||jsonb_build_object(
            'reps',public.jsonb_num(v_fresh_row,'reps')/v_multiplier,'capability_reps',public.jsonb_num(v_fresh_row,'reps')/v_multiplier,
            'load_kg',public.jsonb_num(v_fresh_row,'load_kg'),'load_scope',v_declared_scope,
            'capability_observation_unit','per_set','side_observation_contract','ticket48-variable-loaded-unit-v1',
            'capability_observation_set_index',v_fresh_row->'set_index','capability_observation_mode','fresh',
            'variable_load_repeatable_pair_available',v_repeat_row is not null);
          v_result:=jsonb_set(v_result,'{actual}',v_actual,true);
          v_result:=jsonb_set(v_result,'{observation_context,capability_observation_unit}',to_jsonb('per_set'::text),true);
          v_result:=jsonb_set(v_result,'{observation_context,side_observation_contract}',to_jsonb('ticket48-variable-loaded-unit-v1'::text),true);
          v_mode_actual:=null;
          if v_repeat_row is not null then
            v_mode_actual:=v_actual||jsonb_build_object(
              'reps',public.jsonb_num(v_repeat_row,'reps')/v_multiplier,'capability_reps',public.jsonb_num(v_repeat_row,'reps')/v_multiplier,
              'load_kg',public.jsonb_num(v_repeat_row,'load_kg'),'capability_observation_set_index',v_repeat_row->'set_index','capability_observation_mode','repeatable');
          end if;
          select coalesce(jsonb_agg(case when u->>'capability_mode'='repeatable' then u||jsonb_build_object('actual',v_mode_actual)
            else u||jsonb_build_object('actual',v_actual) end order by ord),'[]') into v_mode_updates
          from jsonb_array_elements(coalesce(v_result->'updates','[]')) with ordinality t(u,ord)
          where u->>'capability_mode'='fresh' or (u->>'capability_mode'='repeatable' and v_mode_actual is not null);
          v_result:=jsonb_set(v_result,'{updates}',v_mode_updates,true);
          v_exclusion:=null;
        end if;
      end if;
    elsif v_mode in ('alternating','successive') then$x$);
 EXECUTE patched;

 -- All three learning consumers use the trusted adapter's mode-specific pair, or
 -- the unchanged legacy actual. No change to eligibility, quality or event identity.
 FOR n,sig,h IN SELECT * FROM (VALUES
 ('run_capability_live_session','uuid,text,text','06394b6a0520cbeca4562cda75946e84'),
 ('run_capability_shadow_session','uuid,text,text','0a6e42445da1ad60efc61794aafcf2c5'),
 ('shadow_capability_observation_from_state','bigint,jsonb,text,text','671c5afed8493df1db68637472208d3c')) t(n,sig,h) LOOP
  def:=pg_get_functiondef(('public.'||n||'('||sig||')')::regprocedure);
  IF md5(def) IS DISTINCT FROM h THEN RAISE EXCEPTION 'Unexpected learning consumer %',n;END IF;
  anchor:=$x$coalesce(v_adapter->'actual','{}'::jsonb)$x$;
  IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>(case when n='run_capability_live_session' then 2 else 1 end) THEN RAISE EXCEPTION 'Learning actual anchor %',n;END IF;
  patched:=replace(def,anchor,$x$coalesce(v_update->'actual',v_adapter->'actual','{}'::jsonb)$x$);
  EXECUTE patched;
 END LOOP;
 def:=pg_get_functiondef('public.progression_session_learning_snapshot_v1(uuid)'::regprocedure);
 IF md5(def)<>'5231bcb23da5ac3140318d3501d314fd' THEN RAISE EXCEPTION 'Unexpected snapshot';END IF;
 anchor:=$x$coalesce(adapter.payload->'actual', '{}'::jsonb)
      )), false) as has_complete_metric$x$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Snapshot metric anchor';END IF;
 patched:=replace(def,anchor,$x$coalesce(u.value->'actual',adapter.payload->'actual', '{}'::jsonb)
      )), false) as has_complete_metric$x$);
 EXECUTE patched;
END $guard$;
