BEGIN;
DO $qa$
DECLARE u uuid:=gen_random_uuid(); eq text[]; env text; mode text; intent text; inv jsonb; before_pool jsonb; after_pool jsonb; x record; report jsonb:='[]'; new_ids text[]; pre_count int; post_count int;
BEGIN
 INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-cat48-rel-coach-pool-'||u||'@example.invalid',now(),now());
 INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 SELECT array_agg(name ORDER BY id) INTO eq FROM public.equipment_catalog_v2;
 SELECT array_agg(id) INTO new_ids FROM public.exercises WHERE catalogue_v23_managed;
 INSERT INTO public.user_environment_equipment_presets(user_id,environment_code,equipment_id,quantity)
 SELECT u,envs.code,e.id,2 FROM public.equipment e CROSS JOIN (VALUES('HOME'),('BOX'),('GYM'),('OUTDOOR')) envs(code) WHERE e.name=any(eq)
 ON CONFLICT(user_id,environment_code,equipment_id) DO UPDATE SET quantity=excluded.quantity;
 CREATE TEMP TABLE qa48_pool_before(env text,mode text,intent text,pool jsonb) ON COMMIT DROP;
 FOREACH env IN ARRAY ARRAY['HOME','BOX','GYM','OUTDOOR'] LOOP
  PERFORM set_config('ugerod.session_environment',env,true);
  inv:=public.resolve_user_equipment_inventory(u,eq,'c4-final-default',env);
  FOREACH mode IN ARRAY ARRAY['STRENGTH','WOD','Skill'] LOOP
   FOREACH intent IN ARRAY ARRAY['MAINTAIN','PROGRESS','DELOAD'] LOOP
    SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY p.exercise_id),'[]') INTO before_pool FROM public.c2_candidate_pool(u,'General Fitness',45,'normal','Full Body',intent,ARRAY['Aucune'],inv,mode,5,'Avancé',450) p;
    IF EXISTS(SELECT 1 FROM jsonb_array_elements(before_pool) e WHERE e->>'exercise_id'=ANY(new_ids)) THEN RAISE EXCEPTION 'new source leaked before % % %',env,mode,intent; END IF;
    INSERT INTO qa48_pool_before VALUES(env,mode,intent,before_pool);
   END LOOP;
  END LOOP;
 END LOOP;
 INSERT INTO public.exercise_variants(exercise_id,target_exercise_id,variant_type) VALUES
 ('EX601','EX062','equivalent'),('EX603','EX009','regression'),('EX604','EX071','equivalent'),('EX615','EX515','equivalent'),('EX624','EX071','progression'),('EX625','EX472','progression'),('EX633','GYM014','equivalent'),('EX670','EX009','regression'),('EX679','EX141','equivalent'),('EX683','EX033','progression');
 FOR x IN SELECT * FROM qa48_pool_before ORDER BY env,mode,intent LOOP
  PERFORM set_config('ugerod.session_environment',x.env,true);
  inv:=public.resolve_user_equipment_inventory(u,eq,'c4-final-default',x.env);
  SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY p.exercise_id),'[]') INTO after_pool FROM public.c2_candidate_pool(u,'General Fitness',45,'normal','Full Body',x.intent,ARRAY['Aucune'],inv,x.mode,5,'Avancé',450) p;
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(after_pool) e WHERE e->>'exercise_id'=ANY(new_ids)) THEN RAISE EXCEPTION 'new source leaked after % % %',x.env,x.mode,x.intent;END IF;
  IF after_pool IS DISTINCT FROM x.pool THEN RAISE EXCEPTION 'historical pool changed % % %',x.env,x.mode,x.intent;END IF;
  report:=report||jsonb_build_array(jsonb_build_object('environment',x.env,'block',x.mode,'intent',x.intent,'candidates',jsonb_array_length(after_pool),'equal',true,'v23_candidates',0));
 END LOOP;
 PERFORM set_config('qa.cat48_pool',report::text,true);
END $qa$;
SELECT current_setting('qa.cat48_pool')::jsonb AS report;
ROLLBACK;