-- #48: automatic Skill one-leg L-sit, alternate between series, no extra volume.
BEGIN;
DO $qa$
DECLARE def text; patched text; anchor text:='  if v_objective <> ''TEST'' then'; u uuid; rec record; base jsonb; c jsonb; n int:=0; changed int:=0; eq text[]; ctx jsonb; before_row jsonb; after_row jsonb; draft jsonb; pr jsonb; co jsonb; item uuid; sid uuid; stored jsonb; generated jsonb; i int; e text; report jsonb:='[]';
BEGIN
 def:=pg_get_functiondef('public.c4_skill_contract_v1(uuid,text,text,integer,text,text,jsonb)'::regprocedure);
 IF md5(def)<>'deac1eb423ba08a737a27f5a749c9ded' THEN RAISE EXCEPTION 'Unexpected skill contract';END IF;
 CREATE TEMP TABLE qa_contract ON COMMIT DROP AS
 SELECT ex.id,ii.intent,rd.readiness,mm.minutes,
 public.c2_solver_prescription(NULL,ex.id,'{}','SKILL',ii.intent,'[]') AS dose
 FROM public.exercises ex CROSS JOIN unnest(ARRAY['MAINTAIN','PROGRESS','DELOAD']) ii(intent)
 CROSS JOIN unnest(ARRAY['normal','low']) rd(readiness) CROSS JOIN unnest(ARRAY[8,12]) mm(minutes);
 ALTER TABLE qa_contract ADD COLUMN old jsonb;
 UPDATE qa_contract x SET old=public.c4_skill_contract_v1(NULL,x.id,'composer_mastery',x.minutes,x.intent,x.readiness,x.dose||'{"practice_only":true}'::jsonb);
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 CREATE TEMP TABLE qa_skill_flow(u uuid,e text,ctx jsonb,b jsonb) ON COMMIT DROP;
 FOR i IN 1..2 LOOP
  u:=('00000000-0000-4000-8000-0000000486'||lpad(i::text,2,'0'))::uuid;
  PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-skill48-'||i||'@example.invalid',now(),now());
  INSERT INTO profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  e:=(ARRAY['EX474','EX481'])[i];
  ctx:=jsonb_build_object('session_minutes',45,'block_minutes',12,'environment_code','BOX','focus','Strength','progression_intent','MAINTAIN','readiness','normal','pain_zones','["Aucune"]'::jsonb,'equipment_names',to_jsonb(eq),'exercises',jsonb_build_array(jsonb_build_object('id',e)));
  c:=public.week_composer_skill_authority_v1(u,ctx);
  IF c->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Baseline skill infeasible % %',e,c;END IF;
  INSERT INTO qa_skill_flow VALUES(u,e,ctx,c);
 END LOOP;
 PERFORM set_config('request.jwt.claim.sub','',true);
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Unexpected anchor';END IF;
 patched:=replace(def,anchor,$patch$  -- #48: one-leg hold stays one timed unit per set; change leg between sets.
  -- Tests and historical evidence are not reinterpreted.
  if v_objective <> 'TEST' and p_exercise_id in ('EX474','EX481')
    and v_target_seconds is not null and v_target_reps is null and v_target_distance is null
    and coalesce(p_base_prescription->>'duration_semantics','total')='total'
    and not (p_base_prescription?'execution_side_mode') then
    v_patch:=v_patch||'{"duration_semantics":"total","execution_side_mode":"alternate_sets"}'::jsonb;
  end if;
  if v_objective <> 'TEST' then$patch$);
 EXECUTE patched;
 FOR rec IN SELECT * FROM qa_contract LOOP
  c:=public.c4_skill_contract_v1(NULL,rec.id,'composer_mastery',rec.minutes,rec.intent,rec.readiness,rec.dose||'{"practice_only":true}'::jsonb);
  base:=rec.old;
  IF rec.id IN ('EX474','EX481') THEN
   IF c#>'{prescription_patch}' IS DISTINCT FROM (base#>'{prescription_patch}')||'{"duration_semantics":"total","execution_side_mode":"alternate_sets"}'::jsonb OR c-'prescription_patch' IS DISTINCT FROM base-'prescription_patch' THEN RAISE EXCEPTION 'Target contract drift %',rec.id;END IF;
   IF public.c3_unit_estimate(rec.id,rec.dose||(c->'prescription_patch'),'c3-sim-default') IS DISTINCT FROM public.c3_unit_estimate(rec.id,rec.dose||(base->'prescription_patch'),'c3-sim-default') THEN RAISE EXCEPTION 'Cost changed %',rec.id;END IF;
   changed:=changed+1;
  ELSIF c IS DISTINCT FROM base THEN RAISE EXCEPTION 'Unrelated contract changed %',rec.id; END IF;
  n:=n+1;
 END LOOP;
 FOR rec IN SELECT * FROM qa_skill_flow LOOP
  u:=rec.u;e:=rec.e;ctx:=rec.ctx;before_row:=rec.b;
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  after_row:=public.week_composer_skill_authority_v1(u,ctx);
  c:=after_row#>'{exercises,0,prescription}';base:=before_row#>'{exercises,0,prescription}';
  IF after_row->>'status' IS DISTINCT FROM 'READY' OR after_row->'time' IS DISTINCT FROM before_row->'time' OR c IS DISTINCT FROM base||'{"duration_semantics":"total","execution_side_mode":"alternate_sets"}'::jsonb THEN RAISE EXCEPTION 'Skill transport or fit % % %',e,c,base;END IF;
  draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'skill_engine_version','C4_COMPOSER_SKILL_V1','duration_minutes',45,'environment_code','BOX','progression_intent','MAINTAIN','intent',jsonb_build_object('key','STRENGTH','focus','Strength'),'architecture',jsonb_build_object('key','skill-side-qa','blocks',jsonb_build_array(jsonb_build_object('type','SKILL','minutes',12,'exercises',ctx->'exercises'))));
  pr:=public.week_composer_prescription_preview_v1(u,draft,eq);
  IF pr->>'status' IS DISTINCT FROM 'PREVIEW' OR NOT coalesce((pr#>'{blocks,0,exercises,0,prescription_json}') @> '{"duration_semantics":"total","execution_side_mode":"alternate_sets"}',false) THEN RAISE EXCEPTION 'Preview missing mode % %',e,pr;END IF;
  INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(u,0,current_date,'available',45,'Strength','MAINTAIN','{"w11":{}}') RETURNING id INTO item;
  PERFORM public.week_save_composer_draft_v1(u,item,draft);
  co:=public.week_compile_composer_day_j_v1(u,item,current_date,6,ARRAY['Aucune'],eq,'BOX');
  IF co->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Compile failed % %',e,co;END IF;
  sid:=(co->>'session_id')::uuid;
  SELECT prescription_json INTO stored FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=e;
  SELECT coalesce(generated_workout#>'{blocks,0,exercises,0,prescription_json}',generated_workout#>'{blocks,0,exercises,0,prescription}') INTO generated FROM public.workout_sessions WHERE id=sid;
  IF NOT coalesce(stored @> '{"duration_semantics":"total","execution_side_mode":"alternate_sets"}',false) OR NOT coalesce(generated @> '{"duration_semantics":"total","execution_side_mode":"alternate_sets"}',false) THEN RAISE EXCEPTION 'Persist mode missing % % %',e,stored,generated;END IF;
  report:=report||jsonb_build_array(jsonb_build_object('id',e,'sets',stored->'sets','duration',stored->'execution_target_duration_seconds','status','PASS'));
 END LOOP;
 PERFORM set_config('qa.report',jsonb_build_object('contracts',n,'changed',changed,'unchanged',n-changed,'flows',report)::text,true);
END $qa$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;
