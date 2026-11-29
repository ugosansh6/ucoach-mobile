BEGIN;
DO $fixture$
DECLARE u uuid; eq text[]; draft jsonb; it uuid; co jsonb; sid uuid; se uuid; i int; oldid text; newid text; prev jsonb; selected jsonb; t int; strength jsonb; v_budget int; report jsonb:='[]'; decision jsonb;
BEGIN
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 FOR i IN 1..2 LOOP
  u:=('00000000-0000-4000-8000-0000000489'||lpad(i::text,2,'0'))::uuid;
  PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-strength48-'||i||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  INSERT INTO public.user_equipment_inventory(user_id,equipment_id,inventory_mode,quantity,load_kg) VALUES(u,'E03','fixed_load',2,8);
  oldid:=(ARRAY['GYM008','GYM021'])[i];newid:=(ARRAY['EX586','EX587'])[i];
  selected:=jsonb_build_array(jsonb_build_object('id',oldid),jsonb_build_object('id','GYM009'),jsonb_build_object('id','GYM010'));
  v_budget:=NULL;
  FOR t IN 8..35 LOOP
   strength:=public.week_composer_strength_authority_v2(u,selected,45,t,'MAINTAIN',eq,'Strength','Upper','normal','GYM');
   IF strength->>'status'='READY' THEN v_budget:=t;EXIT;END IF;
  END LOOP;
  IF v_budget IS NULL THEN RAISE EXCEPTION 'No feasible fixture';END IF;
  draft:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'duration_minutes',45,'environment_code','GYM','progression_intent','MAINTAIN','intent',jsonb_build_object('key','STRENGTH','focus','Strength'),'architecture',jsonb_build_object('key','gym-swap-qa','blocks',jsonb_build_array(jsonb_build_object('type','STRENGTH','minutes',v_budget,'exercises',selected))));
  INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(u,0,current_date,'available',45,'Strength','MAINTAIN','{"w11":{}}') RETURNING id INTO it;
  PERFORM public.week_save_composer_draft_v1(u,it,draft);
  co:=public.week_compile_composer_day_j_v1(u,it,current_date,6,ARRAY['Aucune'],eq,'GYM');
  IF co->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Fixture compile failed %',co->>'status';END IF;
  sid:=(co->>'session_id')::uuid;
  SELECT id,solver_decision_json INTO se,decision FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=oldid;
  prev:=public.gym_strength_swap_candidate_v1(u,se,'equivalent',ARRAY[]::text[],newid);
  IF prev->>'status' IS DISTINCT FROM 'NOT_SUPPORTED' OR prev->>'reason' IS DISTINCT FROM 'GYM_STRENGTH_SWAP_REQUIRES_GYM_STRENGTH_INSTANCE' THEN RAISE EXCEPTION 'Baseline differs %',prev->>'status';END IF;
  report:=report||jsonb_build_array(jsonb_build_object('from',oldid,'to',newid,'status',prev->>'status','reason',prev->>'reason','module_code',decision->'module_code','original_block_type',decision->'original_block_type'));
 END LOOP;
 PERFORM set_config('qa.report',report::text,true);
END $fixture$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;