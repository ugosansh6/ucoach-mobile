BEGIN;
DO $qa$
DECLARE def text; patched text; u uuid:='00000000-0000-4000-8000-000000004899'; eq text[]; opt jsonb; ex_id text; ctx jsonb; r jsonb; b jsonb; rec record; n int; count_ex int; chosen jsonb; report jsonb:='[]'; t int;
BEGIN
 def:=pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure);
 IF md5(def)<>'b910cc8e6a15de79fb74b12579794492' THEN RAISE EXCEPTION 'Unexpected C2 source';END IF;
 PERFORM set_config('request.jwt.claim.sub','',true);
 INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-transverse-48@example.invalid',now(),now());
 INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 CREATE TEMP TABLE t48_context(ctx jsonb,b jsonb) ON COMMIT DROP;
 FOR opt IN SELECT value FROM jsonb_array_elements(public.week_composer_mechanic_catalog_v2(u)->'options') WHERE value->>'entitled'='true' AND value#>>'{contract,found}'='true' LOOP
   count_ex:=least(4,greatest(1,(opt#>>'{contract,target_exercises}')::int));
   IF count_ex NOT BETWEEN (opt#>>'{contract,min_exercises}')::int AND (opt#>>'{contract,max_exercises}')::int THEN CONTINUE;END IF;
   chosen:=(SELECT jsonb_agg(jsonb_build_object('id',id) ORDER BY ord) FROM unnest((ARRAY['EX153','EX006','EX033','EX104'])[1:count_ex]) WITH ORDINALITY t(id,ord));
   ctx:=jsonb_build_object('mechanic_key',opt->>'key','variant_key',opt->>'variant_key','session_minutes',45,'block_minutes',12,'exercises',chosen,'equipment_names',to_jsonb(eq),'environment_code','BOX','focus','Conditioning','progression_intent','MAINTAIN','readiness','normal','pain_zones','["Aucune"]'::jsonb);
   b:=public.week_composer_wod_authority_v2(u,ctx);
   INSERT INTO t48_context VALUES(ctx,b);
 END LOOP;
 PERFORM set_config('request.jwt.claim.sub','',true);
 patched:=replace(def,$old$  -- Approved continuous alternating preparation; retain the exact total dose.
  -- No new modes in fixed intervals or WOD mechanics.
  if upper(p_mechanic_key)='WARMUP' and p_exercise_id in ('EX166','EX518','EXW008')
    and r->>'reps_semantics'='total' and r?'reps_min' and r?'reps_max'
    and not (r?'duration_seconds_min' or r?'distance_meters_min') then
    r:=r||'{"execution_side_mode":"alternating"}'::jsonb;
  end if;
$old$,'');
 patched:=replace(patched,$old$  -- #48: preserve total repetitions, specify alternating Step-up only in supported manual WOD mechanics.
  if upper(p_mechanic_key) in ('AMRAP','FOR_TIME','CIRCUIT') and p_exercise_id in ('EX153','EX517')
     and r->>'reps_semantics'='total' and r?'reps_min' and r?'reps_max'
     and not (r?'duration_seconds_min' or r?'distance_meters_min') then
    r:=r||'{"execution_side_mode":"alternating"}'::jsonb;
  end if;
$old$,$new$  -- #48: reviewed movement modality, independent of mechanic.
  -- Do not infer the execution mode from anatomical movement_side.
  if p_exercise_id in ('EX153','EX517','EX166','EX518','EXW008')
     and r->>'reps_semantics'='total' and r?'reps_min' and r?'reps_max'
     and not (r?'duration_seconds_min' or r?'distance_meters_min') then
    r:=r||'{"execution_side_mode":"alternating"}'::jsonb;
  end if;
$new$);
 IF patched=def OR patched LIKE '%only in supported manual WOD%' OR patched LIKE '%Approved continuous alternating preparation%' THEN RAISE EXCEPTION 'Anchor mismatch';END IF;
 EXECUTE patched;

 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 FOR rec IN SELECT * FROM t48_context LOOP
   ctx:=rec.ctx;b:=rec.b;r:=public.week_composer_wod_authority_v2(u,ctx);
   IF r->>'status' IS DISTINCT FROM b->>'status' OR r->'time' IS DISTINCT FROM b->'time' OR r->'parameters' IS DISTINCT FROM b->'parameters' OR r->'reasons' IS DISTINCT FROM b->'reasons' THEN RAISE EXCEPTION 'Protocol changed % % before % after %',ctx->>'mechanic_key',ctx->>'variant_key',b->'reasons',r->'reasons';END IF;
   report:=report||jsonb_build_array(jsonb_build_object('mechanic',ctx->>'mechanic_key','variant',ctx->>'variant_key','status',r->>'status','reason',r->'reasons','mode',r#>>'{candidate,exercises,0,prescription,execution_side_mode}'));
 END LOOP;
 PERFORM set_config('qa.report',report::text,true);
END $qa$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;
