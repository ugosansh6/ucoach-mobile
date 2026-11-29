BEGIN;
CREATE TEMP TABLE ticket48_variant_candidates (
 id text PRIMARY KEY, parent_id text NOT NULL, en text NOT NULL, fr text NOT NULL,
 side text NOT NULL, description text NOT NULL, instructions text NOT NULL
) ON COMMIT DROP;
INSERT INTO ticket48_variant_candidates VALUES
 ('EX586','GYM008','Alternating Dumbbell Biceps Curl','Curl biceps alterné','Alternating','Flexion des coudes avec deux haltères, un bras après l’autre.','Tiens un haltère dans chaque main, coudes près du corps. Fléchis un bras sans balancer le buste, redescends sous contrôle, puis alterne. Effectue le nombre prescrit de répétitions par bras en alternant les côtés.'),
 ('EX587','GYM021','Alternating Dumbbell Hammer Curl','Curl marteau alterné','Alternating','Flexion des coudes en prise neutre, un bras après l’autre.','Tiens un haltère dans chaque main, paumes face à face. Fléchis un bras en gardant le coude près du corps, redescends sous contrôle puis alterne. Effectue le nombre prescrit de répétitions par bras en alternant les côtés.'),
 ('EX588','EXW028','Alternating Seated Compression Lift','Relevés de jambes en position assise alternés','Alternating','Activation des fléchisseurs de hanche et du tronc en soulevant une jambe à la fois.','Assieds-toi jambes tendues ou légèrement fléchies, mains au sol près des cuisses. Décolle un pied brièvement, repose-le avec contrôle puis alterne. Effectue le nombre prescrit de répétitions par jambe en alternant les côtés.'),
 ('EX589','EXW028','Bilateral Seated Compression Lift','Relevés de jambes en position assise simultanés','Bilateral','Activation des fléchisseurs de hanche et du tronc en soulevant les deux jambes simultanément.','Assieds-toi jambes tendues ou légèrement fléchies, mains au sol près des cuisses. Décolle les deux pieds ensemble sur une petite amplitude puis repose-les avec contrôle. Une levée simultanée compte pour une répétition.');
DO $qa$
DECLARE v record; x record; u uuid:='00000000-0000-4000-8000-000000000048'; dose jsonb; est jsonb; n int:=0; def text; report jsonb:='[]'; m text; i text; d int;
BEGIN
 IF EXISTS(SELECT 1 FROM public.exercises e JOIN ticket48_variant_candidates c ON c.id=e.id) THEN RAISE EXCEPTION 'Candidate identity already used'; END IF;
 CREATE TEMP TABLE variant_parent_snapshot ON COMMIT DROP AS SELECT e.id,to_jsonb(e) AS row FROM public.exercises e WHERE e.id IN ('GYM008','GYM021','EXW028');
 CREATE TEMP TABLE variant_parent_dose ON COMMIT DROP AS SELECT s.id,mm.mechanic m,ii.intent i,dd.density d,public.c2_solver_prescription(u,s.id,jsonb_build_object('density',jsonb_build_object('score',dd.density)),mm.mechanic,ii.intent,'[]') AS dose FROM variant_parent_snapshot s CROSS JOIN unnest(ARRAY['STRENGTH','SETS_REPS','CIRCUIT','WARMUP','TABATA']) mm(mechanic) CROSS JOIN unnest(ARRAY['MAINTAIN','PROGRESS','DELOAD']) ii(intent) CROSS JOIN unnest(ARRAY[50,75]) dd(density);
 INSERT INTO public.exercises
 SELECT (jsonb_populate_record(NULL::public.exercises,to_jsonb(e)||jsonb_build_object('id',c.id,'name',c.en,'display_name',c.fr,'description',c.description,'instructions',c.instructions,'movement_side',c.side,'prescription_type',CASE WHEN c.id IN ('EX586','EX587') THEN 'reps_unilateral' ELSE e.prescription_type END,'image_path',null,'created_at',now(),'notes','Ticket #48: nouvelle variante, référence de capacité indépendante'))).* 
 FROM ticket48_variant_candidates c JOIN public.exercises e ON e.id=c.parent_id;
 INSERT INTO public.exercise_equipment(exercise_id,equipment_id)
 SELECT c.id,e.equipment_id FROM ticket48_variant_candidates c JOIN public.exercise_equipment e ON e.exercise_id=c.parent_id;
 INSERT INTO public.exercise_equipment_requirements_v2(exercise_id,option_group,equipment_id,min_quantity,is_optional,notes)
 SELECT c.id,e.option_group,e.equipment_id,CASE WHEN c.id IN ('EX586','EX587') AND e.equipment_id='E03' THEN 2 ELSE e.min_quantity END,e.is_optional,CASE WHEN c.id IN ('EX586','EX587') THEN 'Deux haltères de même charge pour cette variante' ELSE e.notes END
 FROM ticket48_variant_candidates c JOIN public.exercise_equipment_requirements_v2 e ON e.exercise_id=c.parent_id;
 INSERT INTO public.exercise_load_semantics(exercise_id,equipment_id,load_scope,expected_implement_count,symmetric_load,notes)
 VALUES ('EX586','E03','per_implement',2,true,'kg par haltère'),('EX587','E03','per_implement',2,true,'kg par haltère');
 INSERT INTO public.exercise_muscles(exercise_id,muscle_id,priority)
 SELECT c.id,e.muscle_id,e.priority FROM ticket48_variant_candidates c JOIN public.exercise_muscles e ON e.exercise_id=c.parent_id WHERE c.id<>'EX587'
 UNION ALL SELECT 'EX587','M04','primary';
 INSERT INTO public.exercise_body_zones(exercise_id,body_zone_id,involvement,source,notes)
 SELECT c.id,e.body_zone_id,e.involvement,e.source,e.notes FROM ticket48_variant_candidates c JOIN public.exercise_body_zones e ON e.exercise_id=c.parent_id;
 INSERT INTO public.exercise_environment_compatibility(exercise_id,environment_code,compatibility,reason_code,source)
 SELECT c.id,e.environment_code,e.compatibility,e.reason_code,e.source FROM ticket48_variant_candidates c JOIN public.exercise_environment_compatibility e ON e.exercise_id=c.parent_id;
 def:=pg_get_functiondef('public.c2_solver_prescription(uuid,text,jsonb,text,text,jsonb)'::regprocedure);
 IF md5(def)<>'9e4eac660cc5ee207b21b585bd693eb1' THEN RAISE EXCEPTION 'Unexpected C2 source';END IF;
 -- Extend the same reviewed modality rule, not separate rules per mechanic.
 IF (length(def)-length(replace(def,$anchor$('EX153','EX517','EX166','EX518','EXW008')$anchor$,'')))/length($anchor$('EX153','EX517','EX166','EX518','EXW008')$anchor$)<>1 THEN RAISE EXCEPTION 'Missing common modality anchor'; END IF;
 def:=replace(def,$anchor$('EX153','EX517','EX166','EX518','EXW008')$anchor$,$anchor$('EX153','EX517','EX166','EX518','EXW008','EX588')$anchor$);
 -- The live shared catalogue scope now handles all explicitly declared loads.
 -- Compare an explicit per-member prescription without changing the historical parent or new identity.
 EXECUTE replace(def,'  return r;',$side$  if p_exercise_id in ('EX586','EX587') and r->>'reps_semantics'='per_side' and r?'reps_min' and r?'reps_max' then
    r:=r||'{"execution_side_mode":"alternating"}'::jsonb;
  end if;
  if p_exercise_id='EX588' and r->>'execution_side_mode'='alternating'
    and r->>'reps_semantics'='total' and r?'reps_min' and r?'reps_max' then
    r:=r||'{"reps_semantics":"per_side"}'::jsonb;
  end if;
  return r;$side$);
END $qa$;
-- Candidate preparation links and near-identical movement exclusion.
-- No relative difficulty or numeric dose policy is asserted.
INSERT INTO public.exercise_preparation_links(target_exercise_id,warmup_exercise_id,link_type,priority,active,rationale)
SELECT l.target_exercise_id,c.id,l.link_type,l.priority,l.active,l.rationale
FROM public.exercise_preparation_links l
JOIN ticket48_variant_candidates c ON c.parent_id=l.warmup_exercise_id
WHERE c.id IN ('EX588','EX589');
INSERT INTO public.exercise_functional_groups(group_key,display_name,block_exclusive,rationale) VALUES
('DB_BICEPS_CURL_MODE','Curl biceps haltères',true,'Même prise et mouvement : simultané ou alterné'),
('DB_HAMMER_CURL_MODE','Curl marteau haltères',true,'Même prise neutre : simultané ou alterné'),
('SEATED_COMPRESSION_MODE','Compression assise',true,'Même exercice de préparation, modalités distinctes');
INSERT INTO public.exercise_functional_group_members(exercise_id,group_key,notes) VALUES
('GYM008','DB_BICEPS_CURL_MODE','Parent'),('EX586','DB_BICEPS_CURL_MODE','Variante alternée'),
('GYM021','DB_HAMMER_CURL_MODE','Parent'),('EX587','DB_HAMMER_CURL_MODE','Variante alternée'),
('EXW028','SEATED_COMPRESSION_MODE','Parent historique'),('EX588','SEATED_COMPRESSION_MODE','Alternée'),('EX589','SEATED_COMPRESSION_MODE','Simultanée');
INSERT INTO public.exercise_tags(exercise_id,tag)
SELECT c.id,t.tag FROM ticket48_variant_candidates c JOIN public.exercise_tags t ON t.exercise_id=c.parent_id WHERE t.tag IN ('unlock','pull');
DO $qa$
DECLARE v record; x record; u uuid:='00000000-0000-4000-8000-000000000048'; dose jsonb; est jsonb; n int:=0; report jsonb:='[]'; m text; i text; d int;
BEGIN
 -- Exact equipment gate: paired symmetric implements, not any two unmatched weights.
 FOR v IN SELECT * FROM ticket48_variant_candidates WHERE id IN ('EX586','EX587') LOOP
   IF public.exercise_equipment_compatible(v.id,'[]') OR public.exercise_equipment_compatible(v.id,'[{"equipment_id":"E03","quantity":1,"inventory_mode":"fixed_load","load_kg":8}]') OR public.exercise_equipment_compatible(v.id,'[{"equipment_id":"E03","quantity":1,"inventory_mode":"fixed_load","load_kg":8},{"equipment_id":"E03","quantity":1,"inventory_mode":"fixed_load","load_kg":10}]') OR NOT public.exercise_equipment_compatible(v.id,'[{"equipment_id":"E03","quantity":2,"inventory_mode":"fixed_load","load_kg":8}]') THEN RAISE EXCEPTION 'Equipment gate %',v.id;END IF;
   dose:=public.c4_resolve_numeric_load(v.id,'[{"equipment_id":"E03","quantity":2,"inventory_mode":"fixed_load","load_kg":8,"load_confidence":"confirmed"}]','{"repeatable":{"numeric_load_confirmed_max_kg":10}}');
   IF NOT dose @> '{"confirmed":true,"load_scope":"per_implement","load_kg":8,"total_external_load_kg":16}' THEN RAISE EXCEPTION 'Confirmed load mismatch %',dose;END IF;
   IF public.c4_resolve_numeric_load(v.id,'[{"equipment_id":"E03","quantity":2,"inventory_mode":"fixed_load","load_kg":8,"load_confidence":"confirmed"}]','{}')->>'confirmed'<>'false' THEN RAISE EXCEPTION 'Invented load %',v.id;END IF;
 END LOOP;
 FOR v IN SELECT * FROM ticket48_variant_candidates LOOP
   FOR m IN SELECT DISTINCT mechanic_key FROM public.workout_mechanic_composition_contracts WHERE active UNION SELECT unnest(ARRAY['WARMUP','SKILL','STRENGTH','TABATA']) LOOP
    FOR i IN SELECT unnest(ARRAY['MAINTAIN','PROGRESS','DELOAD']) LOOP
     FOR d IN SELECT unnest(ARRAY[50,75]) LOOP
      dose:=public.c2_solver_prescription(u,v.id,jsonb_build_object('density',jsonb_build_object('score',d)),m,i,'[]');
      IF dose->>'reps_semantics' IS DISTINCT FROM (CASE WHEN v.side='Alternating' THEN 'per_side' ELSE 'total' END) OR dose->>'capability_source' IS DISTINCT FROM 'generic_catalog_default' OR dose?'load_kg' THEN RAISE EXCEPTION 'Unexpected dose % % %',v.id,m,dose;END IF;
      IF v.side='Alternating' AND dose->>'execution_side_mode' IS DISTINCT FROM 'alternating' THEN RAISE EXCEPTION 'Mode missing %',v.id;END IF;
      IF v.side='Bilateral' AND dose?'execution_side_mode' THEN RAISE EXCEPTION 'Bilateral mode corrupted';END IF;
      IF v.id IN ('EX586','EX587') AND (dose->>'load_scope' IS DISTINCT FROM 'per_implement' OR dose->>'capability_family' IS DISTINCT FROM 'load_reps') THEN RAISE EXCEPTION 'Load contract mismatch';END IF;
      est:=public.c3_unit_estimate(v.id,dose,'c3-sim-default');
      IF coalesce((est->>'estimated_active_work_seconds')::numeric,0)<=0 THEN RAISE EXCEPTION 'Time estimate missing % %',v.id,est;END IF;
      IF v.side='Alternating' AND ((est->>'reps_total')::numeric IS DISTINCT FROM ((dose->>'reps_min')::numeric+(dose->>'reps_max')::numeric)
        OR (est->>'estimated_active_work_seconds')::numeric IS DISTINCT FROM round((public.c3_unit_estimate(v.id,dose||'{"reps_semantics":"total"}'::jsonb,'c3-sim-default')->>'estimated_active_work_seconds')::numeric*2,2)) THEN RAISE EXCEPTION 'Physical volume mismatch % %',v.id,m; END IF;
      n:=n+1;
     END LOOP;
    END LOOP;
   END LOOP;
   report:=report||jsonb_build_array(jsonb_build_object('id',v.id,'parent',v.parent_id,'mode',v.side,'status','PASS'));
 END LOOP;
 FOR x IN SELECT * FROM variant_parent_dose LOOP
   IF public.c2_solver_prescription(u,x.id,jsonb_build_object('density',jsonb_build_object('score',x.d)),x.m,x.i,'[]') IS DISTINCT FROM x.dose THEN RAISE EXCEPTION 'Parent dose changed %',x.id; END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM variant_parent_snapshot s JOIN public.exercises e ON e.id=s.id WHERE to_jsonb(e) IS DISTINCT FROM s.row) THEN RAISE EXCEPTION 'Parent row changed'; END IF;
 PERFORM set_config('qa.report',jsonb_build_object('variants',report,'new_doses',n,'parent_doses',(SELECT count(*) FROM variant_parent_dose))::text,true);
END $qa$;
SELECT current_setting('qa.report')::jsonb report;

-- Live shared Composer transport preserves load scope without a numeric load.
DO $flow$
DECLARE u uuid; env text; eq text[]; d jsonb; pr jsonb; co jsonb; ex_id text; sid uuid; it uuid; i int; dose jsonb; gen jsonb; result jsonb:='[]'; t int; strength jsonb; b jsonb; selected jsonb; expected jsonb; found_budget int;
BEGIN
SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
FOR i IN 1..4 LOOP
 u:=('00000000-0000-4000-8000-00000000580'||i)::uuid;
 PERFORM set_config('request.jwt.claim.sub','',true);
 INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-variants-'||i||'@example.invalid',now(),now());
 INSERT INTO public.profiles(id,weight,experience,subscription_tier) VALUES(u,80,'advanced','PREMIUM') ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM';
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 ex_id:=(ARRAY['EX586','EX587','EX588','EX589'])[i];
 expected:=CASE WHEN i<=2 THEN '{"reps_semantics":"per_side","execution_side_mode":"alternating","load_scope":"per_implement"}'::jsonb WHEN i=3 THEN '{"reps_semantics":"per_side","execution_side_mode":"alternating"}'::jsonb ELSE '{"reps_semantics":"total"}'::jsonb END;
 IF i<=2 THEN
  env:='GYM';selected:=jsonb_build_array(jsonb_build_object('id',ex_id),jsonb_build_object('id','GYM009'),jsonb_build_object('id','GYM010'));
  found_budget:=NULL;
  FOR t IN 8..35 LOOP
   strength:=public.week_composer_strength_authority_v2(u,selected,45,t,'MAINTAIN',eq,'Strength','Upper','normal',env);
   IF strength->>'status'='READY' THEN found_budget:=t;EXIT;END IF;
  END LOOP;
  IF found_budget IS NULL THEN RAISE EXCEPTION 'No feasible strength budget %',ex_id;END IF;
  b:=jsonb_build_object('type','STRENGTH','minutes',found_budget,'exercises',selected);
 ELSE
  env:='HOME';
  b:=jsonb_build_object('type','WARMUP','minutes',5,'exercises',jsonb_build_array(jsonb_build_object('id',ex_id)));
 END IF;
 d:=jsonb_build_object('version','w11-composer-draft-v1','structure_stable',true,'duration_minutes',45,'environment_code',env,'progression_intent','MAINTAIN','intent',jsonb_build_object('key','STRENGTH','focus','Strength'),'architecture',jsonb_build_object('key','variant-qa','blocks',jsonb_build_array(b)));
 pr:=public.week_composer_prescription_preview_v1(u,d,eq);
 IF pr->>'status'<>'PREVIEW' OR NOT coalesce((pr#>'{blocks,0,exercises,0}') @> expected,false) THEN RAISE EXCEPTION 'Preview mismatch % %',ex_id,pr#>'{blocks,0,exercises,0}';END IF;
 INSERT INTO public.user_training_plan_items(user_id,sequence_index,recommended_date,status,planned_duration_minutes,planned_focus,planned_progression_intent,planning_context_json) VALUES(u,0,current_date,'available',45,'Strength','MAINTAIN','{"w11":{}}') RETURNING id INTO it;
 PERFORM public.week_save_composer_draft_v1(u,it,d);
 co:=public.week_compile_composer_day_j_v1(u,it,current_date,6,ARRAY['Aucune'],eq,env);
 IF co->>'status'<>'READY' THEN RAISE EXCEPTION 'Compile failed % %',ex_id,co;END IF;
 sid:=(co->>'session_id')::uuid;
 SELECT prescription_json INTO dose FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=ex_id;
 SELECT coalesce(generated_workout#>'{blocks,0,exercises,0,prescription_json}',generated_workout#>'{blocks,0,exercises,0,prescription}') INTO gen FROM public.workout_sessions WHERE id=sid;
 IF NOT coalesce(dose @> expected,false) OR NOT coalesce(gen @> expected,false) OR (i=4 AND dose?'execution_side_mode') OR (i<=2 AND dose?'load_kg') THEN RAISE EXCEPTION 'Stored dose mismatch % % %',ex_id,dose,gen;END IF;
 result:=result||jsonb_build_array(jsonb_build_object('id',ex_id,'environment',env,'status','PASS','reps_per_member',dose->'reps_min','scope',dose->'reps_semantics','mode',dose->'execution_side_mode','budget',b->'minutes'));
END LOOP;
PERFORM set_config('qa.flow',result::text,true);
END $flow$;
SELECT current_setting('qa.flow')::jsonb report;

DO $links$
DECLARE c record; x record; expected text[]; actual text[]; n int:=0; links int:=0; q int:=0; profile jsonb;
BEGIN
 FOR c IN SELECT * FROM (VALUES
 ('GYM008',ARRAY['GYM008','EX586']),('EX586',ARRAY['GYM008','EX586']),
 ('GYM021',ARRAY['GYM021','EX587']),('EX587',ARRAY['GYM021','EX587']),
 ('EXW028',ARRAY['EXW028','EX588','EX589']),('EX588',ARRAY['EXW028','EX588','EX589']),('EX589',ARRAY['EXW028','EX588','EX589'])) t(id,members) LOOP
   SELECT array_agg(v ORDER BY v) INTO expected FROM unnest(c.members) v;
   actual:=public.exercise_expand_functional_exclusions_v1(ARRAY[c.id]);
   IF actual IS DISTINCT FROM expected THEN RAISE EXCEPTION 'Unexpected exclusion % %',c.id,actual;END IF;
   n:=n+1;
 END LOOP;
 FOR x IN SELECT * FROM ticket48_variant_candidates WHERE id IN ('EX588','EX589') LOOP
   IF EXISTS(SELECT target_exercise_id,link_type,priority,active FROM public.exercise_preparation_links WHERE warmup_exercise_id=x.parent_id
     EXCEPT SELECT target_exercise_id,link_type,priority,active FROM public.exercise_preparation_links WHERE warmup_exercise_id=x.id) THEN RAISE EXCEPTION 'Missing inherited preparation link %',x.id; END IF;
   SELECT count(*)+links INTO links FROM public.exercise_preparation_links WHERE warmup_exercise_id=x.id;
 END LOOP;
 FOR x IN SELECT vc.*,m.mechanic_key,m.variant_key FROM ticket48_variant_candidates vc CROSS JOIN public.workout_mechanic_composition_contracts m WHERE m.active LOOP
   profile:=public.c4_exercise_mechanic_profile(NULL,x.id,x.mechanic_key,x.variant_key,'normal','MAINTAIN');
   IF profile->>'compatible' IS DISTINCT FROM public.c4_exercise_mechanic_profile(NULL,x.parent_id,x.mechanic_key,x.variant_key,'normal','MAINTAIN')->>'compatible' THEN RAISE EXCEPTION 'Unexpected mechanic gate drift % %',x.id,x.mechanic_key; END IF;
   q:=q+1;
 END LOOP;
 PERFORM set_config('qa.links',jsonb_build_object('exclusion_checks',n,'inherited_preparation_links',links,'mechanic_profile_comparisons',q)::text,true);
END $links$;
SELECT current_setting('qa.links')::jsonb links_report;


-- Existing real candidate context: equipment and usage remain authoritative.
DO $selection$
DECLARE u uuid:='00000000-0000-4000-8000-000000005804'; e text; i int; inv jsonb; ctx jsonb; checks int:=0; results jsonb:='[]';
BEGIN
 FOR e IN SELECT unnest(ARRAY['EX586','EX587']) LOOP
  FOR i IN 1..4 LOOP
   inv:=(ARRAY['[]','[{"equipment_id":"E03","quantity":1,"inventory_mode":"fixed_load","load_kg":8}]','[{"equipment_id":"E03","quantity":1,"inventory_mode":"fixed_load","load_kg":8},{"equipment_id":"E03","quantity":1,"inventory_mode":"fixed_load","load_kg":10}]','[{"equipment_id":"E03","quantity":2,"inventory_mode":"fixed_load","load_kg":8}]'])[i]::jsonb;
   ctx:=public.user_session_builder_candidate_context_v1(u,e,'STRENGTH','GYM',NULL,ARRAY[]::text[],inv,'normal',5,'Avancé');
   IF (ctx->>'selectable')::boolean IS DISTINCT FROM (i=4) THEN RAISE EXCEPTION 'Unexpected strength eligibility % % %',e,i,ctx;END IF;
   checks:=checks+1;
   results:=results||jsonb_build_array(jsonb_build_object('id',e,'inventory_case',i,'selectable',ctx->'selectable'));
  END LOOP;
 END LOOP;
 FOR e IN SELECT unnest(ARRAY['EX588','EX589']) LOOP
  ctx:=public.user_session_builder_candidate_context_v1(u,e,'WARMUP','HOME',NULL,ARRAY[]::text[],'[]','normal',5,'Avancé');
  IF ctx->>'selectable' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Preparation gate % %',e,ctx;END IF;
  checks:=checks+1;
  ctx:=public.user_session_builder_candidate_context_v1(u,e,'STRENGTH','HOME',NULL,ARRAY[]::text[],'[]','normal',5,'Avancé');
  IF ctx->>'selectable' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'Preparation only gate % %',e,ctx;END IF;
  checks:=checks+1;
 END LOOP;
 PERFORM set_config('qa.selection',jsonb_build_object('candidate_context_checks',checks,'curl_inventory',results)::text,true);
END $selection$;
SELECT current_setting('qa.selection')::jsonb selection_report;


ROLLBACK;