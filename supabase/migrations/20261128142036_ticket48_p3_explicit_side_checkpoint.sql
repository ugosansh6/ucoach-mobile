-- #48 P3 explicit one-unit side modes in checkpoint validation.
DO $guard$ BEGIN
 IF md5(pg_get_functiondef('public.composer_player_progress_save_v1(uuid,text,integer,jsonb)'::regprocedure)) IS DISTINCT FROM '0a6d9844909ae3fe7b330c889157c380' THEN RAISE EXCEPTION 'Ticket48: unexpected source definition'; END IF;
END $guard$;
CREATE OR REPLACE FUNCTION public.composer_player_progress_save_v1(p_session_id uuid, p_contract_key text, p_expected_revision integer, p_progress jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare s public.workout_sessions%rowtype; stored jsonb; revision int; key text; ex jsonb; expected jsonb; rows jsonb; n int;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 select * into s from public.workout_sessions where id=p_session_id and user_id=auth.uid() for update;
 if not found then raise exception 'SESSION_NOT_ACCESSIBLE' using errcode='42501'; end if;
 if s.planning_context_json->>'session_source' is distinct from 'W11_COMPOSER_DAY_J' then raise exception 'NOT_A_COMPOSER_SESSION'; end if;
 if s.status not in ('generated','in_progress') or s.started_at is null then raise exception 'SESSION_NOT_RUNNING'; end if;
 key:=public.composer_player_contract_key_v1(s.generated_workout,s.mechanic_json);
 stored:=s.planning_context_json->'composer_player_progress_v1';
 revision:=coalesce((stored->>'revision')::int,0);
 if key is distinct from p_contract_key then return jsonb_build_object('status','CONTRACT_CHANGED'); end if;
 if p_expected_revision is distinct from revision then return jsonb_build_object('status','REVISION_CONFLICT','revision',revision); end if;
 if jsonb_typeof(p_progress) is distinct from 'object' or p_progress->>'version' is distinct from 'composer-player-progress-v1'
   or p_progress->>'sessionId' is distinct from p_session_id::text or octet_length(p_progress::text)>1048576
   or jsonb_typeof(p_progress->'exercises') is distinct from 'array' then raise exception 'INVALID_PLAYER_PROGRESS'; end if;
 if exists(select 1 from jsonb_array_elements(p_progress->'exercises') x group by x->>'sessionExerciseId' having count(*)>1) then raise exception 'DUPLICATE_PROGRESS_INSTANCE'; end if;
 for ex in select value from jsonb_array_elements(p_progress->'exercises') loop
   select e.prescription_json||jsonb_build_object('sets',coalesce(nullif(e.prescription_json->>'sets','')::int,
   (select coalesce(nullif(b#>>'{mechanic_json,parameters,sets}','')::int,nullif(b->>'warmup_rounds','')::int)
      from jsonb_array_elements(s.generated_workout->'blocks') b where b->>'block_key'=e.block_key limit 1))) into expected from public.workout_session_exercises e
     where e.session_id=p_session_id and e.id::text=ex->>'sessionExerciseId';
   if not found then raise exception 'UNKNOWN_PROGRESS_INSTANCE'; end if;
   if ex->>'status' is null or ex->>'userExecutionStatus' is null or ex->>'status' not in ('pending','completed','adapted','not_completed','skipped')
     or ex->>'userExecutionStatus' not in ('pending','completed','adapted','not_completed','skipped') then raise exception 'INVALID_PROGRESS_STATUS'; end if;
   if exists(select 1 from jsonb_each(ex) z where z.key in ('repsCompleted','durationSeconds','distanceMeters','rpe')
     and (jsonb_typeof(z.value) not in ('null','number') or (jsonb_typeof(z.value)='number' and (z.value#>>'{}')::numeric<0))) then
     raise exception 'INVALID_PROGRESS_ACTUAL';
   end if;
   rows:=coalesce(ex#>'{performanceActualJson,skill_sets}',ex#>'{performanceActualJson,gym_sets}',ex#>'{performanceActualJson,warmup_sets}');
   if rows is not null and (jsonb_typeof(rows)<>'array' or jsonb_array_length(rows)>
     coalesce(nullif(expected->>'test_attempts','')::int,nullif(expected->>'sets','')::int,0)*case when expected->>'execution_side_mode' IN ('alternating','single_side','alternate_sets') then 1 when expected->>'reps_semantics'='per_side' or expected->>'duration_semantics'='per_side' or (expected->>'distance_semantics'='per_side' and coalesce(nullif(expected->>'execution_target_reps','')::numeric,nullif(expected->>'reps','')::numeric,nullif(expected->>'reps_min','')::numeric,0)<=0 and coalesce(nullif(expected->>'execution_target_duration_seconds','')::numeric,nullif(expected->>'duration_seconds','')::numeric,nullif(expected->>'duration_seconds_min','')::numeric,0)<=0) then 2 else 1 end) then
     raise exception 'PROGRESS_EXCEEDS_PRESCRIBED_SETS';
   end if;
   -- New explicit single-unit modes have one row per set, with a precise side.
   -- Do not reinterpret or reject historical modes lacking these fields.
   if rows is not null and expected->>'execution_side_mode' in ('alternating','single_side','alternate_sets') then
     if exists(select 1 from jsonb_array_elements(rows) r where jsonb_typeof(r->'set_index') is distinct from 'number'
       or (r->>'set_index')::numeric<>trunc((r->>'set_index')::numeric)
       or (r->>'set_index')::numeric not between 1 and coalesce(nullif(expected->>'test_attempts','')::int,nullif(expected->>'sets','')::int,0))
       or exists(select 1 from jsonb_array_elements(rows) r group by r->>'set_index' having count(*)>1)
     then raise exception 'INVALID_PROGRESS_SIDE_SET'; end if;
     if exists(select 1 from jsonb_array_elements(rows) r where
       case expected->>'execution_side_mode'
        when 'single_side' then r->>'side' is distinct from expected->>'execution_side' or coalesce(expected->>'execution_side','') not in ('left','right')
        when 'alternate_sets' then r->>'side' is distinct from (case when mod((r->>'set_index')::int,2)=1 then 'left' else 'right' end)
        else r->>'side' is not null
       end)
     then raise exception 'INVALID_PROGRESS_SIDE'; end if;
   end if;
 end loop;
 update public.workout_sessions set planning_context_json=jsonb_set(coalesce(planning_context_json,'{}'::jsonb),'{composer_player_progress_v1}',
   jsonb_build_object('version','composer-player-progress-v1','revision',revision+1,'contract_key',key,
     'saved_at',now(),'progress',p_progress,'contract_blocks',s.generated_workout->'blocks',
     'contract_instances',(select jsonb_agg(jsonb_build_object('id',e.id,'block_key',e.block_key,'prescription',e.prescription_json))
       from public.workout_session_exercises e where e.session_id=p_session_id)),true),updated_at=now()
 where id=p_session_id and user_id=auth.uid();
 return jsonb_build_object('status','SAVED','revision',revision+1,'contract_key',key);
end $function$;
