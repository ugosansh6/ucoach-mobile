-- #48: keep a legacy set editor in place when an untouched future station changes.
DO $candidate$
DECLARE d text; anchor text; prior text;
BEGIN
 d:=pg_get_functiondef('public.composer_strength_future_station_v1(jsonb,jsonb,text,jsonb)'::regprocedure);
 IF md5(d)<>'922135a568e3d47d3ac6afc2384faeeb' THEN RAISE EXCEPTION 'Unexpected strength future helper'; END IF;
 d:=replace(d,'found_target boolean:=false; idx int;','found_target boolean:=false; idx int; legacy boolean:=false; station_order int:=0; cursor_order int; cursor_count int; draft jsonb;');
 d:=replace(d,$p$ OR jsonb_typeof(rt->'index') IS DISTINCT FROM 'number'$p$,$p$ OR (coalesce(rt,'null')<>'null' AND jsonb_typeof(rt->'index') IS DISTINCT FROM 'number')$p$);
 anchor:=$p$ idx:=(rt->>'index')::int;$p$;
 IF strpos(d,anchor)=0 THEN RAISE EXCEPTION 'Strength cursor anchor'; END IF;
 d:=replace(d,anchor,$p$ legacy:=coalesce(rt,'null')='null';
 IF legacy THEN
   IF p_progress#>>'{playerCursor,blockId}' IS DISTINCT FROM 'strength'
     OR p_progress#>>'{setRestRuntime,sessionExerciseId}'=p_instance
     OR (p_progress#>>'{setRestRuntime,until}' IS NOT NULL AND p_progress#>>'{setRestRuntime,sessionExerciseId}' IS NULL)
   THEN RETURN false; END IF;
   SELECT min(ord)::int,count(*) INTO cursor_order,cursor_count
     FROM jsonb_array_elements(p_block->'exercises') WITH ORDINALITY x(v,ord)
     WHERE v->>'session_exercise_id'=p_progress#>>'{playerCursor,sessionExerciseId}';
   IF cursor_count<>1 THEN RETURN false; END IF;
 ELSE
   idx:=(rt->>'index')::int;
 END IF;$p$);
 anchor:=$p$   n:=(oldp->>'sets')::int;$p$;
 d:=replace(d,anchor,anchor||$p$
   station_order:=station_order+1;
   -- A different exercise must still fit the same legacy controls.
   IF legacy AND (coalesce(oldp->>'execution_side_mode','')<>'' OR oldp ?| ARRAY[
     'execution_target_duration_seconds','duration_seconds','duration_seconds_min',
     'execution_target_distance_meters','distance_meters','distance_meters_min'])
   THEN RETURN false; END IF;$p$);
 anchor:=$p$     found_target:=true;$p$;
 d:=replace(d,anchor,$p$     IF legacy THEN
       IF station_order<=cursor_order OR coalesce(p_pres->>'execution_side_mode','')<>''
         OR p_pres ?| ARRAY['execution_target_duration_seconds','duration_seconds','duration_seconds_min',
           'execution_target_distance_meters','distance_meters','distance_meters_min']
         OR p_pres->'load_scope' IS DISTINCT FROM oldp->'load_scope'
         OR p_pres->'rest_between_sets_seconds' IS DISTINCT FROM oldp->'rest_between_sets_seconds'
       THEN RETURN false; END IF;
       IF EXISTS(SELECT 1 FROM jsonb_array_elements(p_block->'exercises') WITH ORDINALITY x(v,ord)
         JOIN LATERAL jsonb_array_elements(coalesce(p_progress#>array['strengthDrafts',v->>'session_exercise_id','sets'],'[]')) r ON true
         WHERE ord>station_order AND r->>'done'='true') THEN RETURN false; END IF;
       draft:=p_progress#>array['strengthDrafts',p_instance];
       IF EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(draft->'sets','[]')) r
             WHERE r->>'done'='true' OR nullif(btrim(r->>'load'),'') IS NOT NULL OR r->>'reps' IS NOT NULL)
         OR (draft->>'reps' IS NOT NULL AND draft->>'reps' IS DISTINCT FROM coalesce(
              oldp->>'execution_target_reps',oldp->>'reps',oldp->>'reps_max',oldp->>'reps_min'))
       THEN RETURN false; END IF;
     END IF;
$p$||anchor);
 EXECUTE d;

 d:=pg_get_functiondef('public.gym_strength_swap_candidate_v1(uuid,uuid,text,text[],text)'::regprocedure);
 IF md5(d)<>'4884db930efe1368a3b34b7fa9160810' THEN RAISE EXCEPTION 'Unexpected strength candidate'; END IF;
 anchor:=$p$      if v_progress#>'{environmentPartialProgress,sessionExerciseIds}' ? target.id::text then v_partial:=true;end if;$p$;
 IF strpos(d,anchor)=0 THEN RAISE EXCEPTION 'Strength progress guard anchor'; END IF;
 d:=replace(d,anchor,anchor||$p$
      if v_progress#>>'{setRestRuntime,until}' is not null then v_partial:=true;end if;
      if coalesce(v_progress->'strengthRuntime','null')='null' and (
        exists(select 1 from jsonb_array_elements(coalesce(v_progress#>array['strengthDrafts',target.id::text,'sets'],'[]')) r
          where nullif(btrim(r->>'load'),'') is not null or r->>'reps' is not null)
        or (v_progress#>>array['strengthDrafts',target.id::text,'reps'] is not null
          and v_progress#>>array['strengthDrafts',target.id::text,'reps'] is distinct from coalesce(
            target.prescription_json->>'execution_target_reps',target.prescription_json->>'reps',
            target.prescription_json->>'reps_max',target.prescription_json->>'reps_min'))
      ) then v_partial:=true;end if;
$p$);
 anchor:=$p$    and coalesce(e.warmup_only,false)=false$p$;
 IF strpos(d,anchor)=0 THEN RAISE EXCEPTION 'Strength selection anchor'; END IF;
 d:=replace(d,anchor,anchor||$p$
    and (not (v_partial and coalesce(v_progress->'strengthRuntime','null')='null'
         and coalesce(v_progress#>>'{playerCursor,blockId}','')='strength')
      or (lower(coalesce(e.movement_side,''))='bilateral' and 'reps'=any(e.tracking_modes)))
$p$);
 EXECUTE d;
END $candidate$;

-- #48: a paused EMOM can substitute only a station that has not had its first window.
DO $candidate$
DECLARE d text; a text;
BEGIN
 d:=pg_get_functiondef('public.composer_wod_future_station_v1(jsonb,jsonb,text)'::regprocedure);
 IF md5(d)<>'24bb184ee357494457041a8bb410192f' THEN RAISE EXCEPTION 'Unexpected WOD future helper'; END IF;
 d:=replace(d,$p$NOT IN ('CHIPPER','REP_TARGET')$p$,$p$NOT IN ('CHIPPER','REP_TARGET','EMOM')$p$);
 a:=$p$ idx:=(rt->>'currentItemIndex')::int;$p$;
 IF strpos(d,a)=0 THEN RAISE EXCEPTION 'Future WOD index anchor'; END IF;
 d:=replace(d,a,$p$ IF rt->>'mechanic'='EMOM' THEN
   IF jsonb_typeof(rt#>'{parameters,station_seconds}') IS DISTINCT FROM 'number'
      OR (rt#>>'{parameters,station_seconds}')::numeric<=0
      OR trunc((rt#>>'{parameters,station_seconds}')::numeric)<>(rt#>>'{parameters,station_seconds}')::numeric
      OR jsonb_typeof(rt#>'{parameters,cycles}') IS DISTINCT FROM 'number'
      OR (rt#>>'{parameters,cycles}')::numeric<2
      OR trunc((rt#>>'{parameters,cycles}')::numeric)<>(rt#>>'{parameters,cycles}')::numeric
      OR (rt->>'elapsedSeconds')::numeric >= (rt#>>'{parameters,station_seconds}')::numeric*jsonb_array_length(p_block->'exercises')
   THEN RETURN false; END IF;
   idx:=floor((rt->>'elapsedSeconds')::numeric/(rt#>>'{parameters,station_seconds}')::numeric)::int;
 ELSE
   idx:=(rt->>'currentItemIndex')::int;
 END IF;$p$);
 a:=$p$generate_series(0,idx-1) g$p$;
 IF strpos(d,a)=0 THEN RAISE EXCEPTION 'Future WOD event anchor'; END IF;
 d:=replace(d,a,$p$generate_series(0,case when rt->>'mechanic'='EMOM' then -1 else idx-1 end) g$p$);
 EXECUTE d;

 d:=pg_get_functiondef('public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)'::regprocedure);
 IF md5(d)<>'1c82691e59a0fb703324e1faf8c053c8' THEN RAISE EXCEPTION 'Unexpected WOD candidate'; END IF;
 a:=$p$        or (v_final->>'mechanic'='REP_TARGET'$p$;
 IF strpos(d,a)=0 THEN RAISE EXCEPTION 'Future WOD schedule anchor'; END IF;
 d:=replace(d,a,$p$        or (v_final->>'mechanic'='EMOM' and (
           v_final#>'{c4_final,mechanic_json,parameters,station_seconds}' is distinct from v_block#>'{mechanic_json,parameters,station_seconds}'
           or v_final#>'{c4_final,mechanic_json,parameters,cycles}' is distinct from v_block#>'{mechanic_json,parameters,cycles}'))
$p$||a);
 EXECUTE d;
END $candidate$;
