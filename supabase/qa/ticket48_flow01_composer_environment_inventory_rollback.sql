-- CAT48-FLOW-01 lot A. DEV only; all fixture writes rolled back.
BEGIN;
SET LOCAL statement_timeout='55s';
DO $qa$
DECLARE u uuid:=gen_random_uuid(); item uuid; d jsonb; result jsonb; preview jsonb; inv jsonb; home_inv jsonb; rejected boolean:=false; persisted jsonb; replay jsonb;
BEGIN
 INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-flow01-'||u||'@example.invalid',now(),now());
 INSERT INTO public.profiles(id) VALUES(u) ON CONFLICT DO NOTHING;
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 INSERT INTO public.user_equipment_inventory(user_id,equipment_id,inventory_mode,quantity,load_kg) VALUES(u,'E03','fixed_load',2,12);
 INSERT INTO public.user_environment_equipment_presets(user_id,environment_code,equipment_id,quantity) VALUES(u,'GYM','E03',1), (u,'BOX','E03',2) ON CONFLICT(user_id,environment_code,equipment_id) DO UPDATE SET quantity=excluded.quantity;
 home_inv:=public.resolve_user_equipment_inventory(u,ARRAY['E03'],'c4-final-default','HOME');
 inv:=public.resolve_user_equipment_inventory(u,ARRAY['E03'],'c4-final-default','GYM');
 IF (home_inv#>>'{0,quantity}')::int IS DISTINCT FROM 2 OR (home_inv#>>'{0,load_kg}')::numeric IS DISTINCT FROM 12::numeric OR (inv#>>'{0,quantity}')::int IS DISTINCT FROM 1 OR inv#>>'{0,load_confidence}' IS DISTINCT FROM 'unknown' OR inv#>>'{0,load_kg}' IS NOT NULL THEN RAISE EXCEPTION 'FLOW01 inventory fixture invalid'; END IF;
 IF NOT public.exercise_equipment_compatible('EX115',home_inv) OR public.exercise_equipment_compatible('EX115',inv) THEN RAISE EXCEPTION 'FLOW01 historical exercise contrast invalid'; END IF;
 d:='{"version":"w11-composer-draft-v1","structure_stable":true,"duration_minutes":60,"environment_code":"GYM","target_region":"Full Body","progression_intent":"MAINTAIN","intent":{"focus":"Strength","key":"STRENGTH"},"architecture":{"key":"strength","blocks":[{"type":"STRENGTH","label":"Renforcement","minutes":21,"exercises":[{"id":"EX115"},{"id":"EX006"}]}]}}';
 INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_target_region,planned_progression_intent,planning_context_json)
 VALUES(u,0,current_date,'available',60,'Strength','Full Body','MAINTAIN',jsonb_build_object('w11',jsonb_build_object('composer_draft',d))) RETURNING id INTO item;
 BEGIN
  result:=public.week_compile_composer_day_j_v1(u,item,current_date,6,ARRAY['Aucune'],ARRAY['E03'],'GYM');
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM='COMPOSER_EXERCISE_INCOMPATIBLE_EX115' THEN rejected:=true; ELSE RAISE; END IF;
 END;
 IF NOT rejected THEN RAISE EXCEPTION 'FLOW01 expected material refusal, result %',result; END IF;
 IF EXISTS(SELECT 1 FROM public.workout_sessions WHERE user_id=u) THEN RAISE EXCEPTION 'FLOW01 session persisted after refusal'; END IF;
 UPDATE public.user_environment_equipment_presets SET quantity=2 WHERE user_id=u AND environment_code='GYM' AND equipment_id='E03';
 inv:=public.resolve_user_equipment_inventory(u,ARRAY['E03'],'c4-final-default','GYM');
 IF NOT public.exercise_equipment_compatible('EX115',inv) OR inv#>>'{0,load_kg}' IS NOT NULL THEN RAISE EXCEPTION 'FLOW01 pair/unknown load failed'; END IF;
 -- BOX tests the successful non-HOME path without weakening the existing GYM budget guard.
 d:=jsonb_set(d,'{environment_code}','"BOX"');
 UPDATE public.user_training_plan_items SET planning_context_json=jsonb_build_object('w11',jsonb_build_object('composer_draft',d)) WHERE id=item;
 preview:=public.week_composer_prescription_preview_v1(u,d,ARRAY['E03']);
 IF preview->>'status' IS DISTINCT FROM 'PREVIEW' THEN RAISE EXCEPTION 'FLOW01 preview not available: %',preview->>'reason'; END IF;
 IF preview#>>'{blocks,0,exercises,0,load_kg}' IS NOT NULL THEN RAISE EXCEPTION 'FLOW01 unexpected numerical preview load: %',preview#>>'{blocks,0,exercises,0,load_kg}'; END IF;
 result:=public.week_compile_composer_day_j_v1(u,item,current_date,6,ARRAY['Aucune'],ARRAY['E03'],'BOX');
 IF result->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'FLOW01 two dumbbells did not compile: %',result->>'status'; END IF;
 SELECT prescription_json INTO persisted FROM public.workout_session_exercises WHERE session_id=(result->>'session_id')::uuid AND exercise_id='EX115';
 IF persisted IS NULL OR persisted->>'load_kg' IS NOT NULL THEN RAISE EXCEPTION 'FLOW01 invalid persisted load: %',persisted; END IF;
 replay:=public.week_compile_composer_day_j_v1(u,item,current_date,6,ARRAY['Aucune'],ARRAY['E03'],'BOX');
 IF replay->>'status' IS DISTINCT FROM 'ALREADY_READY' OR replay->>'session_id' IS DISTINCT FROM result->>'session_id' THEN RAISE EXCEPTION 'FLOW01 duplicate session'; END IF;
 PERFORM set_config('ugerod.qa_flow01_result',jsonb_build_object('home_quantity',2,'gym_quantity_1_refused_day_j',true,'gym_quantity_2_compatible',true,'gym_load_unknown',true,'no_session_after_refusal',true,'box_preview',preview->>'status','box_compiled',result->>'status','load_kg',persisted->'load_kg','replay',replay->>'status')::text,true);
END;
$qa$;
SELECT current_setting('ugerod.qa_flow01_result')::jsonb AS result;
ROLLBACK;
