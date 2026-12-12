-- Historical full inverse for both original migrations, before the separate RPC release gate.
-- On the gated DEV candidate use the Swap-only inverse to preserve the installed release gate and series.
\ir composer_free_lot1_swap_only_rollback.sql
do $lot1_guard$
declare
  fn regprocedure;
  old_def text;
  new_def text;
  metadata jsonb;
begin
  fn:='public.week_composer_skill_context_v1(jsonb,jsonb,text[],text[],text)'::regprocedure;
  old_def:=pg_get_functiondef(fn);
  if md5(old_def) is distinct from '95d52d548d2a3fd57cb25042300d671f' then
    raise exception 'Lot 1: unexpected source for %',fn;
  end if;
  new_def:=old_def;
  select to_jsonb(p)-'prosrc' into metadata from pg_proc p where p.oid=fn;
  new_def:=replace(new_def,$patch0$ select public.week_composer_outdoor_context_v1(p_draft)||jsonb_build_object('preferences',public.week_composer_preferences_v1(p_draft),
   'session_minutes',p_draft->'duration_minutes','block_minutes',p_block->'minutes',
   'free_selection_version',p_draft->'free_selection_version','block_type',p_block->'type','selection_mode',coalesce(p_block->>'selection_mode','MANUAL'),
   'environment_code',p_draft->'environment_code','focus',p_draft#>'{intent,focus}',
   'progression_intent',coalesce(p_draft->>'progression_intent','MAINTAIN'),
$patch0$,$patch0$ select public.week_composer_outdoor_context_v1(p_draft)||jsonb_build_object('preferences',public.week_composer_preferences_v1(p_draft),
   'session_minutes',p_draft->'duration_minutes','block_minutes',p_block->'minutes',
   'environment_code',p_draft->'environment_code','focus',p_draft#>'{intent,focus}',
   'progression_intent',coalesce(p_draft->>'progression_intent','MAINTAIN'),
$patch0$);
  if md5(new_def) is distinct from '787d5a3736e6a056d8f8fa0066146055' then
    raise exception 'Lot 1: ambiguous patch for %',fn;
  end if;
  execute new_def;
  if (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=fn) is distinct from metadata
    or pg_get_functiondef(fn) is distinct from new_def then
    raise exception 'Lot 1: metadata or definition changed for %',fn;
  end if;

  fn:='public.week_composer_skill_authority_v1(uuid,jsonb)'::regprocedure;
  old_def:=pg_get_functiondef(fn);
  if md5(old_def) is distinct from '37fd879a6cef51142aa16ac92292e54c' then
    raise exception 'Lot 1: unexpected source for %',fn;
  end if;
  new_def:=old_def;
  select to_jsonb(p)-'prosrc' into metadata from pg_proc p where p.oid=fn;
  new_def:=replace(new_def,$patch0$   or minutes>duration or env not in ('HOME','BOX','GYM','OUTDOOR') or jsonb_typeof(chosen)<>'array' then
   raise exception 'INVALID_COMPOSER_SKILL_CONTEXT';
 end if;
 if p_context->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1'
   and (env in ('HOME','BOX','GYM') or (env='OUTDOOR' and p_context->>'outdoor_engine_version'='COMPOSER_OUTDOOR_V1'))
   and (coalesce(p_context->>'block_type','SKILL')='STRENGTH' or target is null) then
   if env='OUTDOOR' and coalesce(p_context->>'block_type','SKILL')='SKILL' and propose
     and coalesce(p_context->>'selection_mode','MANUAL')='AUTOMATIC' then
     select coalesce(array_agg(value),'{}') into equipment from jsonb_array_elements_text(coalesce(p_context->'equipment_names','[]'));
     select coalesce(array_agg(value),'{}') into pain from jsonb_array_elements_text(coalesce(p_context->'pain_zones','[]'));
     inventory:=public.resolve_user_equipment_inventory(p_user_id,equipment,'c4-final-default',env);
     complexity:=public.c4_user_max_swap_complexity(p_user_id,readiness);
     plan:=public.outdoor_build_street_gym_block_v1(p_user_id,pain,inventory,complexity,'Intermédiaire',minutes,intent);
     if plan->>'status' is distinct from 'READY' then
       return jsonb_build_object('status','NEEDS_RECOMPOSITION','reason','OUTDOOR_GYM_UNAVAILABLE','block_type','SKILL');
     end if;
     select coalesce(jsonb_agg(jsonb_build_object('id',coalesce(value->>'id',value->>'exercise_id')) order by ord),'[]')
       into b from jsonb_array_elements(plan->'exercises') with ordinality e(value,ord)
       where jsonb_typeof(p_context->'candidates') is distinct from 'array'
         or p_context->'candidates' @> jsonb_build_array(jsonb_build_object('id',coalesce(value->>'id',value->>'exercise_id')));
     if jsonb_array_length(b)=0 then
       return jsonb_build_object('status','NEEDS_RECOMPOSITION','reason','OUTDOOR_GYM_UNAVAILABLE','block_type','SKILL');
     end if;
     plan:=public.week_composer_free_series_autopick_v1(p_user_id,p_context||jsonb_build_object('candidates',b));
     if plan->>'status'='CANDIDATE' then return plan||jsonb_build_object('status','READY','minutes',minutes); end if;
     return plan||jsonb_build_object('status','NEEDS_RECOMPOSITION');
   end if;
   if propose and jsonb_typeof(p_context->'candidates')='array' then
     plan:=public.week_composer_free_series_autopick_v1(p_user_id,p_context);
   else
     plan:=public.week_composer_free_series_v1(p_user_id,p_context);
   end if;
   if plan->>'status'='CANDIDATE' then return plan||jsonb_build_object('status','READY','minutes',minutes);end if;
   return plan||jsonb_build_object('status','NEEDS_RECOMPOSITION');
 end if;
 if jsonb_array_length(chosen)>3 then
$patch0$,$patch0$   or minutes>duration or env not in ('HOME','BOX','GYM','OUTDOOR') or jsonb_typeof(chosen)<>'array' then
   raise exception 'INVALID_COMPOSER_SKILL_CONTEXT';
 end if;
 if jsonb_array_length(chosen)>3 then
$patch0$);
  if md5(new_def) is distinct from '65c1a97fab73d404e2092d92fbf86932' then
    raise exception 'Lot 1: ambiguous patch for %',fn;
  end if;
  execute new_def;
  if (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=fn) is distinct from metadata
    or pg_get_functiondef(fn) is distinct from new_def then
    raise exception 'Lot 1: metadata or definition changed for %',fn;
  end if;

  fn:='public.week_composer_prescription_preview_v1(uuid,jsonb,text[])'::regprocedure;
  old_def:=pg_get_functiondef(fn);
  if md5(old_def) is distinct from 'ec37368b4df9c97989d0cfc2095f3407' then
    raise exception 'Lot 1: unexpected source for %',fn;
  end if;
  new_def:=old_def;
  select to_jsonb(p)-'prosrc' into metadata from pg_proc p where p.oid=fn;
  new_def:=replace(new_def,$patch0$   IF k NOT IN ('WARMUP','TABATA','STRENGTH','SKILL','WOD','CARDIO') OR n NOT BETWEEN 2 AND 90
     OR k=ANY(seen) OR jsonb_typeof(b->'exercises')<>'array'
     OR jsonb_array_length(b->'exercises')<1
     OR (jsonb_array_length(b->'exercises')>8 AND NOT coalesce((p_draft->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1' AND (p_draft->>'environment_code' IN ('HOME','BOX','GYM') OR (p_draft->>'environment_code'='OUTDOOR' AND p_draft->>'outdoor_engine_version'='COMPOSER_OUTDOOR_V1'))) AND (k IN ('STRENGTH','WARMUP') OR (k='SKILL' AND public.week_composer_preferences_v1(p_draft)->>'skill_target_path_key' IS NULL)),false)) THEN
     RAISE EXCEPTION 'INVALID_PREVIEW_BLOCK';
   END IF;
$patch0$,$patch0$   IF k NOT IN ('WARMUP','TABATA','STRENGTH','SKILL','WOD','CARDIO') OR n NOT BETWEEN 2 AND 90
     OR k=ANY(seen) OR jsonb_typeof(b->'exercises')<>'array'
     OR jsonb_array_length(b->'exercises') NOT BETWEEN 1 AND 8 THEN
     RAISE EXCEPTION 'INVALID_PREVIEW_BLOCK';
   END IF;
$patch0$);
  new_def:=replace(new_def,$patch1$       'variant_key',p_draft#>>'{mechanic,variant_key}','parameters',wod_plan->'parameters',
       'time',wod_plan->'time','exercises',exercises,'source',wod_plan->>'source'));
     continue;
   end if;
   if (p_draft->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1' AND (p_draft->>'environment_code' IN ('HOME','BOX','GYM') OR (p_draft->>'environment_code'='OUTDOOR' AND p_draft->>'outdoor_engine_version'='COMPOSER_OUTDOOR_V1'))) and (k='STRENGTH' or (k='SKILL' and public.week_composer_preferences_v1(p_draft)->>'skill_target_path_key' is null)) then
     skill_plan:=public.week_composer_skill_authority_v1(p_user_id,public.week_composer_skill_context_v1(p_draft,b,p_equipment_names));
     if skill_plan->>'status'<>'READY' then return skill_plan||jsonb_build_object('block_minutes',n);end if;
     select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id',e->>'exercise_id','name',e->>'name',
       'reps',e#>'{prescription,execution_target_reps}','reps_semantics',e#>'{prescription,reps_semantics}',
       'duration_seconds',e#>'{prescription,execution_target_duration_seconds}','duration_semantics',e#>'{prescription,duration_semantics}',
       'distance_meters',e#>'{prescription,execution_target_distance_meters}','distance_semantics',e#>'{prescription,distance_semantics}',
       'sets',e#>'{prescription,sets}','rest_seconds',e#>'{prescription,rest_seconds}',
       'load_kg',e#>'{prescription,load_kg}','load_scope',e#>'{prescription,load_scope}',
       'prescription_json',e->'prescription')) order by ord) into exercises
       from jsonb_array_elements(skill_plan->'exercises') with ordinality t(e,ord);
     blocks:=blocks||jsonb_build_array(jsonb_build_object('type',k,'minutes',n,'source','COMPOSER_FREE_SERIES_V1',
       'time',skill_plan->'time','advisories',skill_plan->'advisories','selection_mode',skill_plan->'selection_mode','exercises',exercises));
     continue;
   end if;
$patch1$,$patch1$       'variant_key',p_draft#>>'{mechanic,variant_key}','parameters',wod_plan->'parameters',
       'time',wod_plan->'time','exercises',exercises,'source',wod_plan->>'source'));
     continue;
   end if;
$patch1$);
  new_def:=replace(new_def,$patch2$     'rounds',rounds_count,'work_seconds',CASE WHEN k='TABATA' THEN 20 WHEN k='WOD' AND mechanic='HIIT' THEN 40 ELSE NULL END,
     'rest_seconds',CASE WHEN k='TABATA' THEN 10 WHEN k='WOD' AND mechanic='HIIT' THEN 20 ELSE NULL END,
     'exercises',exercises,'time',CASE WHEN k='STRENGTH' THEN strength_plan->'time'
       WHEN k='WARMUP' AND p_draft->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1' AND (p_draft->>'environment_code' IN ('HOME','BOX','GYM') OR (p_draft->>'environment_code'='OUTDOOR' AND p_draft->>'outdoor_engine_version'='COMPOSER_OUTDOOR_V1')) THEN public.week_composer_free_warmup_time_v1(exercises,n)
       ELSE NULL END));
 END LOOP;
 IF total>duration THEN RAISE EXCEPTION 'PREVIEW_TIME_BUDGET_EXCEEDED'; END IF;
 SELECT jsonb_agg(CASE WHEN q.value->>'type' IN ('STRENGTH','SKILL') AND q.value->>'source' IS DISTINCT FROM 'COMPOSER_FREE_SERIES_V1' THEN public.week_composer_manual_series_preview_v1(q.value,a.value) ELSE q.value END ORDER BY q.ordinality)
 INTO blocks FROM jsonb_array_elements(blocks) WITH ORDINALITY q(value,ordinality)
 JOIN jsonb_array_elements(p_draft#>'{architecture,blocks}') a(value) ON a.value->>'type'=q.value->>'type';
$patch2$,$patch2$     'rounds',rounds_count,'work_seconds',CASE WHEN k='TABATA' THEN 20 WHEN k='WOD' AND mechanic='HIIT' THEN 40 ELSE NULL END,
     'rest_seconds',CASE WHEN k='TABATA' THEN 10 WHEN k='WOD' AND mechanic='HIIT' THEN 20 ELSE NULL END,
     'exercises',exercises,'time',CASE WHEN k='STRENGTH' THEN strength_plan->'time' ELSE NULL END));
 END LOOP;
 IF total>duration THEN RAISE EXCEPTION 'PREVIEW_TIME_BUDGET_EXCEEDED'; END IF;
 SELECT jsonb_agg(CASE WHEN q.value->>'type' IN ('STRENGTH','SKILL') THEN public.week_composer_manual_series_preview_v1(q.value,a.value) ELSE q.value END ORDER BY q.ordinality)
 INTO blocks FROM jsonb_array_elements(blocks) WITH ORDINALITY q(value,ordinality)
 JOIN jsonb_array_elements(p_draft#>'{architecture,blocks}') a(value) ON a.value->>'type'=q.value->>'type';
$patch2$);
  if md5(new_def) is distinct from '23b0e18fc0d1db490b80902bbb6ee576' then
    raise exception 'Lot 1: ambiguous patch for %',fn;
  end if;
  execute new_def;
  if (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=fn) is distinct from metadata
    or pg_get_functiondef(fn) is distinct from new_def then
    raise exception 'Lot 1: metadata or definition changed for %',fn;
  end if;

  fn:='public.week_compile_composer_day_j_v1(uuid,uuid,date,integer,text[],text[],text)'::regprocedure;
  old_def:=pg_get_functiondef(fn);
  if md5(old_def) is distinct from '0afacb0ec3ad056a02a634d5b77fd030' then
    raise exception 'Lot 1: unexpected source for %',fn;
  end if;
  new_def:=old_def;
  select to_jsonb(p)-'prosrc' into metadata from pg_proc p where p.oid=fn;
  new_def:=replace(new_def,$patch0$    v_total_minutes:=v_total_minutes+v_minutes;
    if jsonb_typeof(v_b->'exercises')<>'array' or jsonb_array_length(v_b->'exercises')=0
       or (jsonb_array_length(v_b->'exercises')>8 and not coalesce((v_draft->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1' AND v_env IN ('HOME','BOX','GYM')) and (v_type IN ('STRENGTH','WARMUP') or (v_type='SKILL' and public.week_composer_preferences_v1(v_draft)->>'skill_target_path_key' is null)),false)) then
      raise exception 'COMPOSER_BLOCK_EXERCISES_INVALID_%',v_type;
    end if;
$patch0$,$patch0$    v_total_minutes:=v_total_minutes+v_minutes;
    if jsonb_typeof(v_b->'exercises')<>'array' or jsonb_array_length(v_b->'exercises')=0
       or jsonb_array_length(v_b->'exercises')>8 then
      raise exception 'COMPOSER_BLOCK_EXERCISES_INVALID_%',v_type;
    end if;
$patch0$);
  new_def:=replace(new_def,$patch1$      v_params:=jsonb_build_object('rounds',8,'work_seconds',20,'rest_seconds',10,
        'duration_minutes',4,'exercise_count',v_count);
    elsif (v_draft->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1' AND v_env IN ('HOME','BOX','GYM')) and (v_type='STRENGTH' or (v_type='SKILL' and public.week_composer_preferences_v1(v_draft)->>'skill_target_path_key' is null)) then
      v_skill_plan:=public.week_composer_skill_authority_v1(p_user_id,public.week_composer_skill_context_v1(v_draft,v_b,p_available_equipment,p_pain_zones,p_readiness::text));
      if v_skill_plan->>'status'<>'READY' then raise exception 'COMPOSER_FREE_SERIES_RECOMPOSITION_REQUIRED_%',v_skill_plan->>'reason';end if;
      v_sets:=null;
      v_params:=jsonb_build_object('duration_minutes',v_minutes,'dose_authority','COMPOSER_FREE_SERIES_V1','time',v_skill_plan->'time','manual_per_exercise',true);
    elsif v_type='STRENGTH' then
      v_strength_plan:=public.week_composer_strength_authority_v2(
$patch1$,$patch1$      v_params:=jsonb_build_object('rounds',8,'work_seconds',20,'rest_seconds',10,
        'duration_minutes',4,'exercise_count',v_count);
    elsif v_type='STRENGTH' then
      v_strength_plan:=public.week_composer_strength_authority_v2(
$patch1$);
  new_def:=replace(new_def,$patch2$        if v_pres?'execution_target_count' and v_pres?'count_semantics' then v_pres:=v_pres-'reps_semantics';end if;
      end if;
      IF v_program_preview IS NULL AND v_type IN ('STRENGTH','SKILL') AND v_pres->>'composer_series_version' IS DISTINCT FROM 'COMPOSER_FREE_SERIES_V1' THEN
        v_pres:=public.week_composer_manual_exercise_v1(v_id,v_pres,v_e->'manual_dose',v_type,null);
      END IF;
$patch2$,$patch2$        if v_pres?'execution_target_count' and v_pres?'count_semantics' then v_pres:=v_pres-'reps_semantics';end if;
      end if;
      IF v_program_preview IS NULL AND v_type IN ('STRENGTH','SKILL') THEN
        v_pres:=public.week_composer_manual_exercise_v1(v_id,v_pres,v_e->'manual_dose',v_type,null);
      END IF;
$patch2$);
  new_def:=replace(new_def,$patch3$      raise exception 'COMPOSER_DENSITY_EXCEEDS_BUDGET';
    end if;
    IF v_program_preview IS NULL AND v_type IN ('SKILL','STRENGTH') AND (v_skill_plan->>'version') IS DISTINCT FROM 'COMPOSER_FREE_SERIES_V1' THEN
      v_ctx:=public.week_composer_manual_series_preview_v1(jsonb_build_object('type',v_type,'minutes',v_minutes,'time',v_params->'time','exercises',v_out_exercises),jsonb_build_object('exercises','[]'::jsonb));
      IF v_ctx#>>'{time,manual_estimate}'='true' THEN
$patch3$,$patch3$      raise exception 'COMPOSER_DENSITY_EXCEEDS_BUDGET';
    end if;
    IF v_program_preview IS NULL AND v_type IN ('SKILL','STRENGTH') THEN
      v_ctx:=public.week_composer_manual_series_preview_v1(jsonb_build_object('type',v_type,'minutes',v_minutes,'time',v_params->'time','exercises',v_out_exercises),jsonb_build_object('exercises','[]'::jsonb));
      IF v_ctx#>>'{time,manual_estimate}'='true' THEN
$patch3$);
  new_def:=replace(new_def,$patch4$      END IF;
    END IF;
    if v_type='WARMUP' and v_draft->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1' and v_env in ('HOME','BOX','GYM') then
      v_params:=v_params||jsonb_build_object('time',public.week_composer_free_warmup_time_v1(v_out_exercises,v_minutes));
    end if;
    if v_type='WOD' then
      v_wod_mechanic:=v_mechanic;
$patch4$,$patch4$      END IF;
    END IF;
    if v_type='WOD' then
      v_wod_mechanic:=v_mechanic;
$patch4$);
  new_def:=replace(new_def,$patch5$      'exercises',v_out_exercises,'user_editable',true,'manual_selection',true,
      'block_order',v_block_idx,'warmup_rounds',case when v_type='WARMUP' then v_sets else null end
    )||case when v_type='WARMUP' and v_draft->>'free_selection_version'='COMPOSER_FREE_SELECTION_V1' and v_env in ('HOME','BOX','GYM') then jsonb_build_object('time',v_params->'time') else '{}'::jsonb end||case when v_skill_plan is not null then jsonb_build_object(
      'skill_contract',v_skill_plan->'skill_contract','curriculum',v_skill_plan->'curriculum',
      'skill_path',v_skill_plan->'skill_path','time',v_skill_plan->'time') else '{}'::jsonb end
    ||case when v_skill_plan->>'version'='COMPOSER_FREE_SERIES_V1' then jsonb_build_object('advisories',v_skill_plan->'advisories') else '{}'::jsonb end);
  end loop;

$patch5$,$patch5$      'exercises',v_out_exercises,'user_editable',true,'manual_selection',true,
      'block_order',v_block_idx,'warmup_rounds',case when v_type='WARMUP' then v_sets else null end
    )||case when v_skill_plan is not null then jsonb_build_object(
      'skill_contract',v_skill_plan->'skill_contract','curriculum',v_skill_plan->'curriculum',
      'skill_path',v_skill_plan->'skill_path','time',v_skill_plan->'time') else '{}'::jsonb end);
  end loop;

$patch5$);
  if md5(new_def) is distinct from 'b698afdd74e22b2be5a146115acaa8cd' then
    raise exception 'Lot 1: ambiguous patch for %',fn;
  end if;
  execute new_def;
  if (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=fn) is distinct from metadata
    or pg_get_functiondef(fn) is distinct from new_def then
    raise exception 'Lot 1: metadata or definition changed for %',fn;
  end if;

  fn:='public.week_compile_composer_outdoor_day_j_v1(uuid,uuid,date,integer,text[],text[],text,jsonb)'::regprocedure;
  old_def:=pg_get_functiondef(fn);
  if md5(old_def) is distinct from '8ea594430f0744acb447b9d4c0d12539' then
    raise exception 'Lot 1: unexpected source for %',fn;
  end if;
  new_def:=old_def;
  select to_jsonb(p)-'prosrc' into metadata from pg_proc p where p.oid=fn;
  new_def:=replace(new_def,$patch0$  v_block_key text;
  v_type text;
  v_free_selection boolean;
  v_pres jsonb;
  v_solver jsonb;
$patch0$,$patch0$  v_block_key text;
  v_type text;
  v_pres jsonb;
  v_solver jsonb;
$patch0$);
  new_def:=replace(new_def,$patch1$    raise exception 'OUTDOOR_SURFACE_REQUIRED'; end if;
  v_draft:=jsonb_set(v_draft,'{outdoor_context}',p_outdoor_context);
  v_free_selection:=v_draft->>'free_selection_version' IS NOT DISTINCT FROM 'COMPOSER_FREE_SELECTION_V1';
  v_blocks:=v_draft #> '{architecture,blocks}';
  if jsonb_typeof(v_blocks)<>'array' or jsonb_array_length(v_blocks) not between 1 and 6 then
$patch1$,$patch1$    raise exception 'OUTDOOR_SURFACE_REQUIRED'; end if;
  v_draft:=jsonb_set(v_draft,'{outdoor_context}',p_outdoor_context);
  v_blocks:=v_draft #> '{architecture,blocks}';
  if jsonb_typeof(v_blocks)<>'array' or jsonb_array_length(v_blocks) not between 1 and 6 then
$patch1$);
  new_def:=replace(new_def,$patch2$    v_total_minutes:=v_total_minutes+v_minutes;
    if jsonb_typeof(v_b->'exercises')<>'array' or jsonb_array_length(v_b->'exercises')=0
       or (jsonb_array_length(v_b->'exercises')>8 and not (v_free_selection
         and (v_type in ('WARMUP','STRENGTH') or (v_type='SKILL' and public.week_composer_preferences_v1(v_draft)->>'skill_target_path_key' is null)))) then
      raise exception 'COMPOSER_BLOCK_EXERCISES_INVALID_%',v_type;
    end if;
$patch2$,$patch2$    v_total_minutes:=v_total_minutes+v_minutes;
    if jsonb_typeof(v_b->'exercises')<>'array' or jsonb_array_length(v_b->'exercises')=0
       or jsonb_array_length(v_b->'exercises')>8 then
      raise exception 'COMPOSER_BLOCK_EXERCISES_INVALID_%',v_type;
    end if;
$patch2$);
  new_def:=replace(new_def,$patch3$      end if;
      v_sets:=null;
    elsif v_free_selection and (v_type='STRENGTH' or (v_type='SKILL' and public.week_composer_preferences_v1(v_draft)->>'skill_target_path_key' is null)) then
      v_skill_plan:=public.week_composer_skill_authority_v1(p_user_id,
        public.week_composer_skill_context_v1(v_draft,v_b,p_available_equipment,p_pain_zones,p_readiness::text));
      if v_skill_plan->>'status' is distinct from 'READY' then
        raise exception 'COMPOSER_FREE_RECOMPOSITION_REQUIRED_%',v_skill_plan->>'reason';
      end if;
      v_sets:=null;
      v_params:=jsonb_build_object('duration_minutes',v_minutes,'dose_authority',v_skill_plan->>'source','time',v_skill_plan->'time');
    elsif v_type='WARMUP' then
      v_sets:=case when v_draft->>'skill_engine_version'='C4_COMPOSER_SKILL_V1' then 3 when v_minutes>=6 then 2 else 1 end;
$patch3$,$patch3$      end if;
      v_sets:=null;
    elsif v_type='WARMUP' then
      v_sets:=case when v_draft->>'skill_engine_version'='C4_COMPOSER_SKILL_V1' then 3 when v_minutes>=6 then 2 else 1 end;
$patch3$);
  new_def:=replace(new_def,$patch4$      raise exception 'COMPOSER_DENSITY_EXCEEDS_BUDGET';
    end if;
    if v_type='WARMUP' and v_free_selection then
      v_params:=v_params||jsonb_build_object('time',public.week_composer_free_warmup_time_v1(v_out_exercises,v_minutes));
    end if;
    if v_type='WOD' then
      v_wod_mechanic:=v_mechanic;
$patch4$,$patch4$      raise exception 'COMPOSER_DENSITY_EXCEEDS_BUDGET';
    end if;
    if v_type='WOD' then
      v_wod_mechanic:=v_mechanic;
$patch4$);
  new_def:=replace(new_def,$patch5$      'exercises',v_out_exercises,'user_editable',true,'manual_selection',true,
      'block_order',v_block_idx,'warmup_rounds',case when v_type='WARMUP' then v_sets else null end
    )||case when v_type='WARMUP' and v_free_selection then jsonb_build_object('time',v_params->'time') else '{}'::jsonb end
      ||case when v_skill_plan is not null then jsonb_build_object(
      'skill_contract',v_skill_plan->'skill_contract','curriculum',v_skill_plan->'curriculum',
      'skill_path',v_skill_plan->'skill_path','time',v_skill_plan->'time') else '{}'::jsonb end
    ||case when v_skill_plan->>'version'='COMPOSER_FREE_SERIES_V1' then jsonb_build_object('advisories',v_skill_plan->'advisories') else '{}'::jsonb end);
  end loop;

$patch5$,$patch5$      'exercises',v_out_exercises,'user_editable',true,'manual_selection',true,
      'block_order',v_block_idx,'warmup_rounds',case when v_type='WARMUP' then v_sets else null end
    )||case when v_skill_plan is not null then jsonb_build_object(
      'skill_contract',v_skill_plan->'skill_contract','curriculum',v_skill_plan->'curriculum',
      'skill_path',v_skill_plan->'skill_path','time',v_skill_plan->'time') else '{}'::jsonb end);
  end loop;

$patch5$);
  if md5(new_def) is distinct from 'c0cf386fc85817da4dfe695653f81134' then
    raise exception 'Lot 1: ambiguous patch for %',fn;
  end if;
  execute new_def;
  if (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=fn) is distinct from metadata
    or pg_get_functiondef(fn) is distinct from new_def then
    raise exception 'Lot 1: metadata or definition changed for %',fn;
  end if;

  fn:='public.composer_player_progress_save_v1(uuid,text,integer,jsonb)'::regprocedure;
  old_def:=pg_get_functiondef(fn);
  if md5(old_def) is distinct from 'd0d22215b83de5f6daaa1077a3fce8cf' then
    raise exception 'Lot 1: unexpected source for %',fn;
  end if;
  new_def:=old_def;
  select to_jsonb(p)-'prosrc' into metadata from pg_proc p where p.oid=fn;
  new_def:=replace(new_def,$patch0$ SET search_path TO 'public', 'pg_temp'
AS $function$
declare s public.workout_sessions%rowtype; stored jsonb; revision int; key text; ex jsonb; expected jsonb; rows jsonb; n int; expected_exercise_id text;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
$patch0$,$patch0$ SET search_path TO 'public', 'pg_temp'
AS $function$
declare s public.workout_sessions%rowtype; stored jsonb; revision int; key text; ex jsonb; expected jsonb; rows jsonb; n int;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
$patch0$);
  new_def:=replace(new_def,$patch1$ if exists(select 1 from jsonb_array_elements(p_progress->'exercises') x group by x->>'sessionExerciseId' having count(*)>1) then raise exception 'DUPLICATE_PROGRESS_INSTANCE'; end if;
 for ex in select value from jsonb_array_elements(p_progress->'exercises') loop
   select e.exercise_id,e.prescription_json||jsonb_build_object('sets',coalesce(nullif(e.prescription_json->>'sets','')::int,
   (select coalesce(nullif(b#>>'{mechanic_json,parameters,sets}','')::int,nullif(b->>'warmup_rounds','')::int)
      from jsonb_array_elements(s.generated_workout->'blocks') b where b->>'block_key'=e.block_key limit 1))) into expected_exercise_id,expected from public.workout_session_exercises e
     where e.session_id=p_session_id and e.id::text=ex->>'sessionExerciseId';
   if not found then raise exception 'UNKNOWN_PROGRESS_INSTANCE'; end if;
$patch1$,$patch1$ if exists(select 1 from jsonb_array_elements(p_progress->'exercises') x group by x->>'sessionExerciseId' having count(*)>1) then raise exception 'DUPLICATE_PROGRESS_INSTANCE'; end if;
 for ex in select value from jsonb_array_elements(p_progress->'exercises') loop
   select e.prescription_json||jsonb_build_object('sets',coalesce(nullif(e.prescription_json->>'sets','')::int,
   (select coalesce(nullif(b#>>'{mechanic_json,parameters,sets}','')::int,nullif(b->>'warmup_rounds','')::int)
      from jsonb_array_elements(s.generated_workout->'blocks') b where b->>'block_key'=e.block_key limit 1))) into expected from public.workout_session_exercises e
     where e.session_id=p_session_id and e.id::text=ex->>'sessionExerciseId';
   if not found then raise exception 'UNKNOWN_PROGRESS_INSTANCE'; end if;
$patch1$);
  new_def:=replace(new_def,$patch2$   rows:=coalesce(ex#>'{performanceActualJson,skill_sets}',ex#>'{performanceActualJson,gym_sets}',ex#>'{performanceActualJson,warmup_sets}');
   if rows is not null and (jsonb_typeof(rows)<>'array' or jsonb_array_length(rows)>
     coalesce(nullif(expected->>'test_attempts','')::int,nullif(expected->>'sets','')::int,0)*case when expected->>'execution_side_mode' IN ('alternating','single_side','alternate_sets') then 1 when expected->>'reps_semantics'='per_side' or expected->>'duration_semantics'='per_side' or (expected->>'distance_semantics'='per_side' and coalesce(nullif(expected->>'execution_target_reps','')::numeric,nullif(expected->>'reps','')::numeric,nullif(expected->>'reps_min','')::numeric,0)<=0 and coalesce(nullif(expected->>'execution_target_duration_seconds','')::numeric,nullif(expected->>'duration_seconds','')::numeric,nullif(expected->>'duration_seconds_min','')::numeric,0)<=0) or (expected_exercise_id='EXW026' and expected->>'count_unit'='pas'
       and expected->>'count_semantics'='per_side' and expected->>'execution_side_mode'='successive') then 2 else 1 end) then
     raise exception 'PROGRESS_EXCEEDS_PRESCRIBED_SETS';
   end if;
$patch2$,$patch2$   rows:=coalesce(ex#>'{performanceActualJson,skill_sets}',ex#>'{performanceActualJson,gym_sets}',ex#>'{performanceActualJson,warmup_sets}');
   if rows is not null and (jsonb_typeof(rows)<>'array' or jsonb_array_length(rows)>
     coalesce(nullif(expected->>'test_attempts','')::int,nullif(expected->>'sets','')::int,0)*case when expected->>'execution_side_mode' IN ('alternating','single_side','alternate_sets') then 1 when expected->>'reps_semantics'='per_side' or expected->>'duration_semantics'='per_side' or (expected->>'distance_semantics'='per_side' and coalesce(nullif(expected->>'execution_target_reps','')::numeric,nullif(expected->>'reps','')::numeric,nullif(expected->>'reps_min','')::numeric,0)<=0 and coalesce(nullif(expected->>'execution_target_duration_seconds','')::numeric,nullif(expected->>'duration_seconds','')::numeric,nullif(expected->>'duration_seconds_min','')::numeric,0)<=0) then 2 else 1 end) then
     raise exception 'PROGRESS_EXCEEDS_PRESCRIBED_SETS';
   end if;
$patch2$);
  if md5(new_def) is distinct from '9b8397b6bc2bd19e151f1e02fd919ebf' then
    raise exception 'Lot 1: ambiguous patch for %',fn;
  end if;
  execute new_def;
  if (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=fn) is distinct from metadata
    or pg_get_functiondef(fn) is distinct from new_def then
    raise exception 'Lot 1: metadata or definition changed for %',fn;
  end if;

end $lot1_guard$;
