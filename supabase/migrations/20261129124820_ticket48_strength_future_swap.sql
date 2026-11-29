-- #48: narrowly allow an untouched future repetition station in the sequential Composer strength Player.
CREATE FUNCTION public.composer_strength_future_station_v1(p_block jsonb,p_progress jsonb,p_instance text,p_pres jsonb)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path TO 'public' AS $fn$
DECLARE e jsonb; oldp jsonb; rt jsonb:=p_progress->'strengthRuntime'; first_index int:=0; n int; found_target boolean:=false; idx int;
BEGIN
 IF p_block->>'block_key' IS DISTINCT FROM 'strength' OR p_block->>'mechanic' IS DISTINCT FROM 'SETS_REPS'
   OR jsonb_typeof(p_block->'exercises') IS DISTINCT FROM 'array' OR jsonb_typeof(rt->'index') IS DISTINCT FROM 'number'
   OR (rt->>'index')::numeric<0 OR trunc((rt->>'index')::numeric)<>(rt->>'index')::numeric
   OR (rt->>'index')::numeric>10000 OR p_progress#>>'{playerCursor,sessionExerciseId}'=p_instance
   OR coalesce(p_progress#>>'{timedRuntimes,strength,started}','false')='true'
   OR p_progress#>'{environmentPartialProgress,sessionExerciseIds}' ? p_instance THEN RETURN false;END IF;
 idx:=(rt->>'index')::int;
 IF EXISTS(SELECT 1 FROM jsonb_object_keys(coalesce(rt->'results','{}')) k WHERE split_part(k,':',1)=p_instance)
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(p_progress->'exercises','[]')) x WHERE x->>'sessionExerciseId'=p_instance
   AND (coalesce(x->>'status','pending')<>'pending' OR coalesce(x->>'userExecutionStatus','pending')<>'pending'
     OR (x->>'performanceActualJson') IS NOT NULL OR (x->>'repsCompleted') IS NOT NULL OR (x->>'durationSeconds') IS NOT NULL
     OR (x->>'distanceMeters') IS NOT NULL OR (x->>'rpe') IS NOT NULL))
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(p_progress#>array['strengthDrafts',p_instance,'sets'],'[]')) z WHERE z->>'done'='true')
 THEN RETURN false;END IF;
 -- Match the Player's stable :both keys. This first increment deliberately qualifies
 -- ordinary repetition sets and alternating repetition sets, not split-side/test/count units.
 FOR e IN SELECT value FROM jsonb_array_elements(p_block->'exercises') LOOP
   oldp:=coalesce(e->'prescription_json',e->'prescription');
   IF jsonb_typeof(oldp->'sets') IS DISTINCT FROM 'number' OR (oldp->>'sets')::numeric NOT BETWEEN 1 AND 100
     OR trunc((oldp->>'sets')::numeric)<>(oldp->>'sets')::numeric
     OR coalesce((oldp->>'execution_target_reps')::numeric,(oldp->>'reps_min')::numeric,0)<=0
     OR oldp?'test_attempts' OR coalesce(oldp->>'test_score_required','false')='true' OR oldp?'execution_target_count'
     OR (coalesce(oldp->>'execution_side_mode','') NOT IN ('','alternating'))
     OR (coalesce(oldp->>'execution_side_mode','')='' AND (oldp->>'reps_semantics'='per_side' OR oldp->>'duration_semantics'='per_side'))
     OR (oldp->>'execution_side_mode'='alternating' AND (coalesce(oldp->>'reps_semantics','') NOT IN ('total','per_side') OR coalesce((oldp->>'rest_between_sides_seconds')::numeric,0)>0))
     THEN RETURN false; END IF;
   n:=(oldp->>'sets')::int;
   IF e->>'session_exercise_id'=p_instance THEN
     IF found_target OR idx>=first_index OR jsonb_typeof(p_pres->'sets') IS DISTINCT FROM 'number' OR p_pres->'sets' IS DISTINCT FROM oldp->'sets'
       OR p_pres->'rest_seconds' IS DISTINCT FROM oldp->'rest_seconds'
       OR coalesce((p_pres->>'execution_target_reps')::numeric,(p_pres->>'reps_min')::numeric,0)<=0
       OR p_pres?'test_attempts' OR coalesce(p_pres->>'test_score_required','false')='true' OR p_pres?'execution_target_count'
       OR coalesce(p_pres->>'execution_side_mode','') NOT IN ('','alternating')
       OR (coalesce(p_pres->>'execution_side_mode','')='' AND (p_pres->>'reps_semantics'='per_side' OR p_pres->>'duration_semantics'='per_side'))
       OR (p_pres->>'execution_side_mode'='alternating' AND (coalesce(p_pres->>'reps_semantics','') NOT IN ('total','per_side') OR coalesce((p_pres->>'rest_between_sides_seconds')::numeric,0)>0))
       THEN RETURN false;END IF;
     found_target:=true;
   END IF;
   first_index:=first_index+n;
 END LOOP;
 RETURN found_target;
END $fn$;
DO $guard$
DECLARE def text; patched text; anchor text;
BEGIN
 def:=pg_get_functiondef('public.gym_strength_swap_candidate_v1(uuid,uuid,text,text[],text)'::regprocedure);
 IF md5(def)<>'6c9a2c0794e56e12279f54ac2469de11' THEN RAISE EXCEPTION 'Unexpected strength candidate';END IF;
 patched:=replace(def,'v_saved jsonb; v_progress jsonb;','v_saved jsonb; v_progress jsonb; v_partial boolean:=false;');
 patched:=replace(patched,$x$if v_structured and coalesce(target.user_execution_status,'pending')<>'pending' then$x$,$x$if v_structured and (coalesce(target.user_execution_status,'pending')<>'pending' OR coalesce(target.status,'pending')<>'pending') then$x$);
 anchor:=$x$        ))) then return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_REALIZED_BLOCK_PROTECTED','mutated',false);end if;$x$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Candidate progress anchor';END IF;
 patched:=replace(patched,anchor,$x$        ))) then v_partial:=true;end if;
      if v_progress#>'{strengthRuntime,index}' is not null and (coalesce((v_progress#>>'{strengthRuntime,index}')::numeric,0)>0 or v_progress#>>'{strengthRuntime,runningSince}' is not null or v_progress#>>'{strengthRuntime,actual}' is not null or nullif(v_progress#>>'{strengthRuntime,load}','') is not null or coalesce((v_progress#>>'{strengthRuntime,elapsedSeconds}')::numeric,0)>0 or v_progress#>>'{strengthRuntime,restUntil}' is not null) then v_partial:=true;end if;
      if v_progress#>'{environmentPartialProgress,sessionExerciseIds}' ? target.id::text then v_partial:=true;end if;$x$);
 anchor:=$x$    v_pres:=public.week_composer_manual_exercise_v1(v_candidate.id,v_pres,null,'STRENGTH',null);$x$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Candidate prescription anchor';END IF;
 patched:=replace(patched,anchor,anchor||$x$
    if v_partial and not public.composer_strength_future_station_v1(v_block,v_progress,target.id::text,v_pres) then
      return jsonb_build_object('status','NO_SAFE_SWAP','reason','STRENGTH_SWAP_REALIZED_BLOCK_PROTECTED','mutated',false);
    end if;$x$);
 EXECUTE patched;

 def:=pg_get_functiondef('public.composer_player_progress_rebase_v1(uuid,text)'::regprocedure);
 IF md5(def)<>'0767c375dbb58c321711fb6112c9bc0b' THEN RAISE EXCEPTION 'Unexpected rebase source';END IF;
 patched:=replace(def,'newp jsonb; result jsonb;','newp jsonb; result jsonb; partial_strength boolean:=false; changed_instance text; changed_pres jsonb; n_changed int;');
 anchor:=$x$     return jsonb_build_object('status','INCOMPATIBLE_REALIZED_WORK');
   end if;
 end loop;
 select jsonb_agg$x$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Rebase protection anchor';END IF;
 patched:=replace(patched,anchor,$x$     -- Only a single future strength station may change. The rest of the block
     -- (including station order and all timing/protocol fields except recalculated time estimates) remains identical.
     if oldblock->>'block_key'='strength' and b is not null
       and (oldblock-'exercises')#-'{mechanic_json,parameters,time}'=(b-'exercises')#-'{mechanic_json,parameters,time}'
       and jsonb_array_length(oldblock->'exercises')=jsonb_array_length(b->'exercises') then
       select count(*) filter(where o.value is distinct from z.value),min(o.value->>'session_exercise_id') filter(where o.value is distinct from z.value)
       into n_changed,changed_instance from jsonb_array_elements(oldblock->'exercises') with ordinality o(value,ord)
       join jsonb_array_elements(b->'exercises') with ordinality z(value,ord) using(ord);
       select coalesce(z->'prescription_json',z->'prescription') into changed_pres from jsonb_array_elements(b->'exercises') z where z->>'session_exercise_id'=changed_instance;
       if n_changed=1 AND changed_instance is not null AND NOT (changed_instance=any(protected))
          AND public.composer_strength_future_station_v1(oldblock,p,changed_instance,changed_pres)
          AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(oldblock->'exercises') with ordinality o(value,ord) join jsonb_array_elements(b->'exercises') with ordinality z(value,ord) using(ord) WHERE o.value->>'session_exercise_id' IS DISTINCT FROM z.value->>'session_exercise_id') then
         partial_strength:=true; continue;
       end if;
     end if;
     return jsonb_build_object('status','INCOMPATIBLE_REALIZED_WORK');
   end if;
 end loop;
 select jsonb_agg$x$);
 patched:=replace(patched,$x$if b is distinct from oldblock and exists(select 1 from jsonb_array_elements(stored->'contract_instances') e
      where e->>'block_key'=oldblock->>'block_key' and e->>'id'=any(protected)) then$x$,$x$if b is distinct from oldblock and (exists(select 1 from jsonb_array_elements(stored->'contract_instances') e
      where e->>'block_key'=oldblock->>'block_key' and e->>'id'=any(protected)) OR (oldblock->>'block_key'='strength' and
        (coalesce((p#>>'{strengthRuntime,index}')::numeric,0)>0 OR p#>>'{strengthRuntime,runningSince}' is not null OR p#>>'{strengthRuntime,actual}' is not null OR nullif(p#>>'{strengthRuntime,load}','') is not null OR coalesce((p#>>'{strengthRuntime,elapsedSeconds}')::numeric,0)>0 OR p#>>'{strengthRuntime,restUntil}' is not null))) then$x$);
 patched:=replace(patched,$x$if oldblock->>'block_key'='strength' then newp:=jsonb_set(newp,'{strengthRuntime}','null'); end if;$x$,$x$if oldblock->>'block_key'='strength' and not partial_strength then newp:=jsonb_set(newp,'{strengthRuntime}','null'); end if;$x$);
 EXECUTE patched;
END $guard$;

