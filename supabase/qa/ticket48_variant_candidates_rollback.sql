-- #48 variant qualification: candidate fixtures only, never persisted.
BEGIN;
CREATE TEMP TABLE ticket48_variant_candidates (
 id text PRIMARY KEY, parent_id text NOT NULL, en text NOT NULL, fr text NOT NULL,
 side text NOT NULL, description text NOT NULL, instructions text NOT NULL
) ON COMMIT DROP;
INSERT INTO ticket48_variant_candidates VALUES
 ('EX586','GYM008','Alternating Dumbbell Biceps Curl','Curl biceps alterné','Alternating','Flexion des coudes avec deux haltères, un bras après l’autre.','Tiens un haltère dans chaque main, coudes près du corps. Fléchis un bras sans balancer le buste, redescends sous contrôle, puis alterne. Chaque flexion d’un bras compte pour une répétition totale.'),
 ('EX587','GYM021','Alternating Dumbbell Hammer Curl','Curl marteau alterné','Alternating','Flexion des coudes en prise neutre, un bras après l’autre.','Tiens un haltère dans chaque main, paumes face à face. Fléchis un bras en gardant le coude près du corps, redescends sous contrôle puis alterne. Chaque flexion compte pour une répétition totale.'),
 ('EX588','EXW028','Alternating Seated Compression Lift','Compression assise alternée','Alternating','Activation des fléchisseurs de hanche et du tronc en soulevant une jambe à la fois.','Assieds-toi jambes tendues ou légèrement fléchies, mains au sol près des cuisses. Décolle un pied brièvement, repose-le avec contrôle puis alterne. Chaque levée d’une jambe compte pour une répétition totale.'),
 ('EX589','EXW028','Bilateral Seated Compression Lift','Compression assise deux jambes','Bilateral','Activation des fléchisseurs de hanche et du tronc en soulevant les deux jambes simultanément.','Assieds-toi jambes tendues ou légèrement fléchies, mains au sol près des cuisses. Décolle les deux pieds ensemble sur une petite amplitude puis repose-les avec contrôle. Une levée simultanée compte pour une répétition.');
DO $qa$
DECLARE v record; x record; u uuid:='00000000-0000-4000-8000-000000000048'; dose jsonb; est jsonb; n int:=0; def text; report jsonb:='[]'; m text; i text; d int;
BEGIN
 IF EXISTS(SELECT 1 FROM public.exercises e JOIN ticket48_variant_candidates c ON c.id=e.id) THEN RAISE EXCEPTION 'Candidate identity already used'; END IF;
 CREATE TEMP TABLE variant_parent_snapshot ON COMMIT DROP AS SELECT e.id,to_jsonb(e) AS row FROM public.exercises e WHERE e.id IN ('GYM008','GYM021','EXW028');
 CREATE TEMP TABLE variant_parent_dose ON COMMIT DROP AS SELECT s.id,mm.mechanic m,ii.intent i,dd.density d,public.c2_solver_prescription(u,s.id,jsonb_build_object('density',jsonb_build_object('score',dd.density)),mm.mechanic,ii.intent,'[]') AS dose FROM variant_parent_snapshot s CROSS JOIN unnest(ARRAY['STRENGTH','SETS_REPS','CIRCUIT','WARMUP','TABATA']) mm(mechanic) CROSS JOIN unnest(ARRAY['MAINTAIN','PROGRESS','DELOAD']) ii(intent) CROSS JOIN unnest(ARRAY[50,75]) dd(density);
 INSERT INTO public.exercises
 SELECT (jsonb_populate_record(NULL::public.exercises,to_jsonb(e)||jsonb_build_object('id',c.id,'name',c.en,'display_name',c.fr,'description',c.description,'instructions',c.instructions,'movement_side',c.side,'image_path',null,'created_at',now(),'notes','Ticket #48 qualification fixture; no legacy performance transfer'))).* 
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
 IF md5(def)<>'817a89935f6eae9cede48e998eeebda8' THEN RAISE EXCEPTION 'Unexpected C2 source';END IF;
 -- Extend the same reviewed modality rule, not separate rules per mechanic.
 IF (length(def)-length(replace(def,$anchor$('EX153','EX517','EX166','EX518','EXW008')$anchor$,'')))/length($anchor$('EX153','EX517','EX166','EX518','EXW008')$anchor$)<>1 THEN RAISE EXCEPTION 'Missing common modality anchor'; END IF;
 def:=replace(def,$anchor$('EX153','EX517','EX166','EX518','EXW008')$anchor$,$anchor$('EX153','EX517','EX166','EX518','EXW008','EX586','EX587','EX588')$anchor$);
 EXECUTE replace(def,'  return r;',$patch$  -- Load unit is independent of the mechanic and numeric load availability.
  if p_exercise_id in ('EX586','EX587') and 'load'=ANY(ARRAY(SELECT jsonb_array_elements_text(coalesce(r->'tracking_modes','[]'::jsonb)))) then
    r:=r||jsonb_build_object('load_scope','per_implement');
  end if;
  return r;$patch$);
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
      IF dose->>'reps_semantics' IS DISTINCT FROM 'total' OR dose->>'capability_source' IS DISTINCT FROM 'generic_catalog_default' OR dose?'load_kg' THEN RAISE EXCEPTION 'Unexpected dose % % %',v.id,m,dose;END IF;
      IF v.side='Alternating' AND dose->>'execution_side_mode' IS DISTINCT FROM 'alternating' THEN RAISE EXCEPTION 'Mode missing %',v.id;END IF;
      IF v.side='Bilateral' AND dose?'execution_side_mode' THEN RAISE EXCEPTION 'Bilateral mode corrupted';END IF;
      IF v.id IN ('EX586','EX587') AND (dose->>'load_scope' IS DISTINCT FROM 'per_implement' OR dose->>'capability_family' IS DISTINCT FROM 'load_reps') THEN RAISE EXCEPTION 'Load contract mismatch';END IF;
      est:=public.c3_unit_estimate(v.id,dose,'c3-sim-default');
      IF coalesce((est->>'estimated_active_work_seconds')::numeric,0)<=0 THEN RAISE EXCEPTION 'Time estimate missing % %',v.id,est;END IF;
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

-- Candidate scoped transport fix, also rolled back with the catalogue fixture.
DO $transport$
DECLARE def text; anchor text:='      -- Numeric loads only from confirmed engine prescriptions (never inferred).';
BEGIN
 def:=pg_get_functiondef('public.week_compile_composer_day_j_v1(uuid,uuid,date,integer,text[],text[],text)'::regprocedure);
 IF md5(def)<>'fd0d06403417f5376ee790050e4f9110' OR (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Unexpected Composer source'; END IF;
 EXECUTE replace(def,anchor,$patch$      -- New alternating curls: load scope describes the implement even if kg is not yet known.
      if v_type='STRENGTH' and v_id in ('EX586','EX587') and v_solver->>'load_scope'='per_implement' then
        v_pres:=v_pres||jsonb_build_object('load_scope','per_implement');
      end if;
      -- Numeric loads only from confirmed engine prescriptions (never inferred).$patch$);
END $transport$;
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
 expected:=CASE WHEN i<=2 THEN '{"reps_semantics":"total","execution_side_mode":"alternating","load_scope":"per_implement"}'::jsonb WHEN i=3 THEN '{"reps_semantics":"total","execution_side_mode":"alternating"}'::jsonb ELSE '{"reps_semantics":"total"}'::jsonb END;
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
 result:=result||jsonb_build_array(jsonb_build_object('id',ex_id,'environment',env,'status','PASS','reps',dose->'reps_min','mode',dose->'execution_side_mode','budget',b->'minutes'));
END LOOP;
PERFORM set_config('qa.flow',result::text,true);
END $flow$;
SELECT current_setting('qa.flow')::jsonb report;
ROLLBACK;