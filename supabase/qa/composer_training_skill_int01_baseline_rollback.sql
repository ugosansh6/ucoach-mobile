-- INT-01/02/09: reproducible baseline and candidate-path comparison.
-- Baseline c10408a; DEV synthetic users only. No runtime changes, no CI acceptance.
-- Existing authorities only. This probe intentionally keeps known failures visible.
-- The C3 component sum is NOT a complete Skill elapsed-time estimate.
begin;
do $qa$
declare
  athlete uuid; level public.experience_level; eq text[]; m int; n int;
  ctx jsonb; skill jsonb; strength jsonb; wod jsonb; ex jsonb; p jsonb; u jsonb;
  ids jsonb:='[{"id":"EX321"},{"id":"EX009"},{"id":"EX051"},{"id":"EX033"},{"id":"EX087"},{"id":"EX301"}]';
  subset jsonb; baseline jsonb:='[]'; trials jsonb:='[]'; units jsonb:='[]'; output jsonb;
  active_s numeric; rest_s numeric; transition_s numeric; sides_s numeric; sets int;
  exercise_id text; fixture jsonb; preview jsonb; exact_units int;
begin
  select array_agg(name order by id) into eq from public.equipment_catalog_v2;
  foreach level in array enum_range(null::public.experience_level) loop
    athlete:=gen_random_uuid();
    perform set_config('request.jwt.claim.sub','',true);
    insert into auth.users(id,instance_id,aud,role,email,created_at,updated_at)
      values(athlete,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
      'qa-composer-int01-'||athlete::text||'@example.invalid',now(),now());
    insert into public.profiles(id,weight,experience,subscription_tier) values(athlete,80,level,'PREMIUM')
      on conflict(id) do update set weight=80,experience=level,subscription_tier='PREMIUM';
    perform set_config('request.jwt.claim.sub',athlete::text,true);
    ctx:=jsonb_build_object('preferences','{"version":"composer-preferences-v1","preferred_regions":["Upper","Lower"],"skill_target_path_key":null}'::jsonb,
      'session_minutes',60,'environment_code','HOME','focus','Strength','equipment_names',to_jsonb(eq),
      'readiness','normal','progression_intent','MAINTAIN','propose',true);
    select jsonb_agg(value order by ord) into subset from jsonb_array_elements(ids) with ordinality t(value,ord) where ord<=3;
    foreach m in array array[12,27,45] loop
      skill:=public.week_composer_skill_authority_v1(athlete,ctx||jsonb_build_object('block_minutes',m,'exercises',subset));
      strength:=public.week_composer_strength_authority_v2(athlete,subset,60,m,'MAINTAIN',eq,'Strength',null,'normal','HOME');
      if skill->>'status' is distinct from 'READY' then raise exception 'BASELINE_SKILL_UNEXPECTED_%_%: %',level,m,skill; end if;
      baseline:=baseline||jsonb_build_array(jsonb_build_object('experience',level,'minutes',m,
        'skill_seconds',skill#>'{time,prescribed_seconds}','skill_status',skill->>'status',
        'skill_doses',(select jsonb_agg(jsonb_build_object('id',v->>'id','sets',v#>'{prescription,sets}','reps',v#>'{prescription,execution_target_reps}','rest',v#>'{prescription,rest_seconds}')) from jsonb_array_elements(skill->'exercises') v),
        'strength_status',strength->>'status','strength_seconds',strength#>'{time,prescribed_seconds}',
        'strength_sets',strength->'sets','strength_rest',strength->'rest_seconds'));
    end loop;
    if level::text<>'intermediate' then continue; end if;
    foreach m in array array[12,27,45] loop
      for n in 2..6 loop
        select jsonb_agg(value order by ord) into subset from jsonb_array_elements(ids) with ordinality t(value,ord) where ord<=n;
        strength:=public.week_composer_strength_authority_v2(athlete,subset,60,m,'MAINTAIN',eq,'Strength',null,'normal','HOME');
        wod:=public.week_composer_wod_authority_v2(athlete,ctx||jsonb_build_object('mechanic_key','SETS_REPS','block_minutes',m,'exercises',subset));
        active_s:=0; rest_s:=0; transition_s:=0; sides_s:=0;
        if coalesce((strength->>'sets')::int,0)>0 then
          for ex in select value from jsonb_array_elements(strength->'exercises') loop
            -- Reuse the authority's returned exact execution quantities, not midpoint guesses.
            -- Preserve all solver metadata; reject ambiguous/no units rather than invent reps.
            exact_units:=num_nonnulls(ex->>'reps',ex->>'duration_seconds',ex->>'distance_meters');
            if exact_units<>1 then raise exception 'AMBIGUOUS_AUTHORITY_UNIT_%: %',ex->>'id',ex; end if;
            p:=(ex->'solver_reference')||jsonb_strip_nulls(jsonb_build_object(
              'execution_target_reps',ex->'reps','execution_target_duration_seconds',ex->'duration_seconds',
              'execution_target_distance_meters',ex->'distance_meters','sets',ex->'sets',
              'rest_seconds',ex->'rest_seconds','rest_between_sets_seconds',ex->'rest_seconds'));
            p:=public.week_composer_manual_exercise_v1(ex->>'id',p,'{}'::jsonb,'SKILL',null);
            u:=public.c3_unit_estimate(ex->>'id',p,'c3-sim-default');
            if u->>'estimate_basis'='fallback_20_seconds' then raise exception 'C3_UNIT_FALLBACK_%',ex->>'id'; end if;
            if ex->>'reps' is not null and (u->>'reps_each')::numeric is distinct from (ex->>'reps')::numeric then raise exception 'REPS_DRIFT_%',ex->>'id'; end if;
            if ex->>'duration_seconds' is not null and (u->>'duration_seconds')::numeric is distinct from (ex->>'duration_seconds')::numeric then raise exception 'TIME_DRIFT_%',ex->>'id'; end if;
            if ex->>'distance_meters' is not null and (u->>'distance_meters')::numeric is distinct from (ex->>'distance_meters')::numeric then raise exception 'DISTANCE_DRIFT_%',ex->>'id'; end if;
            sets:=(ex->>'sets')::int;
            active_s:=active_s+sets*(u->>'estimated_active_work_seconds')::numeric;
            transition_s:=transition_s+sets*(u->>'estimated_transition_seconds')::numeric;
            rest_s:=rest_s+greatest(0,sets-1)*(ex->>'rest_seconds')::numeric;
            if (ex->>'reps' is not null and p->>'reps_semantics'='per_side') or
               (ex->>'duration_seconds' is not null and p->>'duration_semantics'='per_side') or
               (ex->>'distance_meters' is not null and p->>'distance_semantics'='per_side') then
              sides_s:=sides_s+sets*greatest(0,coalesce((p->>'rest_between_sides_seconds')::numeric,0));
            end if;
          end loop;
        end if;
        trials:=trials||jsonb_build_array(jsonb_build_object('minutes',m,'count',n,'strength_status',strength->>'status',
          'sets',strength->'sets','rest',strength->'rest_seconds','legacy_seconds',strength#>'{time,prescribed_seconds}',
          'c3_active',active_s,'c3_between_sets',rest_s,'c3_transition',transition_s,'c3_between_sides',sides_s,
          'c3_component_sum',active_s+rest_s+transition_s+sides_s,'c3_sum_is_complete_elapsed',false,
          'wod_sets_reps_status',wod->>'status','wod_sets_reps_reason',wod->>'reason','wod_workload_pass',wod#>'{candidate,athlete_workload_contract,pass}',
          'wod_sets_reps_seconds',wod#>'{time,prescribed_seconds}'));
      end loop;
    end loop;
    foreach exercise_id in array array['EX087','EX301','EX051'] loop
      skill:=public.week_composer_skill_authority_v1(athlete,ctx||jsonb_build_object('block_minutes',27,'exercises',jsonb_build_array(jsonb_build_object('id',exercise_id))));
      strength:=public.week_composer_strength_authority_v2(athlete,jsonb_build_array(jsonb_build_object('id',exercise_id)),60,27,'MAINTAIN',eq,'Strength',null,'normal','HOME');
      units:=units||jsonb_build_array(jsonb_build_object('id',exercise_id,'skill_status',skill->>'status','skill_reason',skill->>'reason',
        'skill_dose',skill#>'{exercises,0,prescription}','strength_dose',strength#>'{exercises,0}'));
    end loop;
    fixture:='{"version":"w11-composer-draft-v1","structure_stable":true,"skill_engine_version":"C4_COMPOSER_SKILL_V1","wod_engine_version":"C4_COMPOSER_V2","mechanic":{"key":"FOR_TIME"},"duration_minutes":60,"environment_code":"HOME","progression_intent":"MAINTAIN","preferences":{"version":"composer-preferences-v1","preferred_regions":["Upper","Lower"],"skill_target_path_key":null},"intent":{"key":"STRENGTH","focus":"Strength"},"architecture":{"key":"skill","blocks":[{"type":"WARMUP","minutes":6,"exercises":[{"id":"EX158"}]},{"type":"TABATA","minutes":4,"exercises":[{"id":"EX087"}]},{"type":"SKILL","minutes":27,"exercises":[{"id":"EX321"},{"id":"EX009"},{"id":"EX051"}]},{"type":"WOD","minutes":18,"exercises":[{"id":"EX033"},{"id":"EX539"},{"id":"EX401"},{"id":"EX020"}]}]}}'::jsonb;
    preview:=public.week_composer_prescription_preview_v1(athlete,fixture,eq);
    output:=jsonb_build_object('preview_status',preview->>'status','reason',preview->'reason','reasons',preview->'reasons',
      'not_a_replay_of_real_user',true,'warmup_and_tabata_fixture',true);
  end loop;
  if jsonb_array_length(baseline)<>9 or jsonb_array_length(trials)<>15 or jsonb_array_length(units)<>3 then raise exception 'INCOMPLETE_BASELINE'; end if;
  perform set_config('ugerod.qa_composer_int01',jsonb_build_object('baseline',baseline,'trials',trials,'unit_probes',units,'capture_fixture',output)::text,true);
end $qa$;
select current_setting('ugerod.qa_composer_int01')::jsonb result;
rollback;
