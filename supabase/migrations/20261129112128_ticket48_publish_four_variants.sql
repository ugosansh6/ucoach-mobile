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

