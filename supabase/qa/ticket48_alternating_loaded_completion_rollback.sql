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
 SELECT (jsonb_populate_record(NULL::public.exercises,to_jsonb(e)||jsonb_build_object('id',c.id,'name',c.en,'display_name',c.fr,'description',c.description,'instructions',c.instructions,'movement_side',c.side,'prescription_type',CASE WHEN c.id IN ('EX586','EX587') THEN 'reps_unilateral' ELSE e.prescription_type END,'image_path',null,'created_at',now(),'notes','Ticket #48 qualification fixture; no legacy performance transfer'))).* 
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
 IF md5(def)<>'53f012ccee7e00ff283cd67cc9e74243' THEN RAISE EXCEPTION 'Unexpected C2 source';END IF;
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

-- First reproduce the old exclusion for the actual candidate, then test a catalogue-aligned reference.
DO $verify$ BEGIN IF md5(pg_get_functiondef('public.build_capability_observation_inputs(bigint,text)'::regprocedure))<>'bf03628f24f98e93589026af5365bd63' THEN RAISE EXCEPTION 'Unexpected live adapter';END IF;END $verify$;
DO $normalization$
DECLARE sample jsonb:='[{"set_index":1,"status":"completed","reps":16,"load_kg":8,"load_scope":"per_implement","execution_side_mode":"alternating","reps_semantics":"total","side":null}]';
 legacy jsonb:='[{"set_index":1,"status":"completed","reps":10,"load_kg":8,"rpe":7},{"set_index":2,"status":"adapted","duration_seconds":20,"side":"left"}]';
 old_legacy jsonb; old_actual jsonb;
BEGIN
 old_legacy:=public.gym_normalize_set_actuals_v1(legacy);
 old_actual:=public.gym_normalize_set_actuals_v1(sample);
 IF old_actual->0?'execution_side_mode' OR old_actual->0?'load_scope' THEN RAISE EXCEPTION 'Baseline not reproduced';END IF;
 CREATE TEMP TABLE qa_norm48(legacy jsonb,old_legacy jsonb,sample jsonb) ON COMMIT DROP;
 INSERT INTO qa_norm48 VALUES(legacy,old_legacy,sample);
END $normalization$;
-- #48: retain explicit series measurement semantics through the real completion path.
DO $guard$
DECLARE def text; anchor text; patched text;
BEGIN
 def:=pg_get_functiondef('public.gym_normalize_set_actuals_v1(jsonb)'::regprocedure);
 anchor:=$a$    'side',case when s->>'side' IN ('left','right') then s->>'side' else null end,$a$;
 IF md5(def)<>'fcf97e1f623982c79a096f6312e9d3c8' OR (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Unexpected normalization source'; END IF;
 EXECUTE replace(def,anchor,anchor||$a$
    -- Do not promote repaired legacy data to explicit alternating evidence.
    'execution_side_mode',case when s->>'execution_side_mode'='alternating'
      and jsonb_typeof(s->'set_index')='number' and (s->>'set_index')::numeric=trunc((s->>'set_index')::numeric)
      and (s->>'set_index')::numeric>0 and s->>'side' is null
      and (not (s?'reps') or s->'reps'='null'::jsonb or jsonb_typeof(s->'reps')='number')
      then 'alternating' else null end,
    'reps_semantics',case when s->>'execution_side_mode'='alternating' and s->>'reps_semantics'='total'
      and jsonb_typeof(s->'reps')='number' then 'total' else null end,
    'load_scope',case when s->>'load_scope' in ('per_implement','single_implement','total_external')
      and jsonb_typeof(s->'load_kg')='number' and (s->>'load_kg')::numeric>=0 then s->>'load_scope' else null end,$a$);
 def:=pg_get_functiondef('public.gym_enrich_completion_payload_v1(uuid,jsonb)'::regprocedure);
 anchor:=$a$      if v_rep_set is not null and jsonb_typeof(v_rep_set)='object' then$a$;
 IF md5(def)<>'85bdf46dfedb83d24660c5c243e36f7a' OR (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Unexpected enrichment source'; END IF;
 EXECUTE replace(def,anchor,$a$      -- Alternating history stays cumulative; the adapter qualifies a per-set reference.
      if v_wse.prescription_json->>'execution_side_mode'='alternating' then
        v_actual:=v_actual||jsonb_build_object('capability_observation_unit','confirmed_series_pending_comparison');
      elsif v_rep_set is not null and jsonb_typeof(v_rep_set)='object' then$a$);
END $guard$;

DO $verify_norm$
DECLARE x record; a jsonb; malformed jsonb; z jsonb; n int:=0;
BEGIN
 SELECT * INTO x FROM qa_norm48;
 IF public.gym_normalize_set_actuals_v1(x.legacy) IS DISTINCT FROM x.old_legacy THEN RAISE EXCEPTION 'Legacy drift';END IF;
 a:=public.gym_normalize_set_actuals_v1(x.sample);
 IF NOT (a->0 @> '{"execution_side_mode":"alternating","reps_semantics":"total","load_scope":"per_implement","reps":16,"load_kg":8}') OR public.gym_normalize_set_actuals_v1(a) IS DISTINCT FROM a THEN RAISE EXCEPTION 'Explicit semantics lost';END IF;
 FOR malformed IN SELECT * FROM (VALUES
 ((x.sample->0)-'set_index'),((x.sample->0)||'{"set_index":"1"}'),((x.sample->0)||'{"side":"unknown"}'),((x.sample->0)||'{"reps":"16"}')) z(v) LOOP
   IF public.gym_normalize_set_actuals_v1(jsonb_build_array(malformed))->0?'execution_side_mode' THEN RAISE EXCEPTION 'Malformed evidence promoted';END IF;
   n:=n+1;
 END LOOP;
 FOR malformed IN SELECT * FROM (VALUES
 ((x.sample->0)-'load_scope'),((x.sample->0)||'{"load_kg":"8"}'),((x.sample->0)||'{"load_scope":"unknown"}')) z(v) LOOP
   IF public.gym_normalize_set_actuals_v1(jsonb_build_array(malformed))->0?'load_scope' THEN RAISE EXCEPTION 'Malformed load promoted';END IF;
   n:=n+1;
 END LOOP;
 PERFORM set_config('qa.norm',jsonb_build_object('malformed_checks',n,'legacy_unchanged',true,'idempotent',true)::text,true);
END $verify_norm$;
DO $completion$
DECLARE x record; j int; rows jsonb; reps int; pres jsonb; payload jsonb; result jsonb; actual jsonb; adapter jsonb; lid bigint; state jsonb; report jsonb:='[]'; saved_reps int; inv jsonb:='[{"equipment_id":"E03","quantity":2,"inventory_mode":"fixed_load","load_kg":8,"load_confidence":"confirmed"}]';
BEGIN
 FOR x IN SELECT w.id,w.session_id,w.exercise_id,w.prescription_json,ws.user_id
 FROM public.workout_session_exercises w JOIN public.workout_sessions ws ON ws.id=w.session_id
 WHERE ws.user_id IN ('00000000-0000-4000-8000-000000005801','00000000-0000-4000-8000-000000005802') AND w.exercise_id IN ('EX586','EX587') ORDER BY w.exercise_id LOOP
  PERFORM set_config('request.jwt.claim.sub',x.user_id::text,true);
  IF public.e_mark_session_started(x.session_id,current_date)->>'status'<>'IN_PROGRESS' THEN RAISE EXCEPTION 'Start failed';END IF;
  pres:=x.prescription_json;reps:=(pres->>'reps_min')::int;rows:='[]';
  FOR j IN 1..(pres->>'sets')::int LOOP
   rows:=rows||jsonb_build_array(jsonb_build_object('set_index',j,'reps',2*reps,'status','completed','side',NULL,'execution_side_mode','alternating','reps_semantics','total','load_kg',8,'load_scope','per_implement'));
  END LOOP;
  SELECT jsonb_agg(CASE WHEN w.id=x.id THEN jsonb_build_object('session_exercise_id',w.id,'user_execution_status','completed','reps_completed',2*reps*(pres->>'sets')::int,'performance_actual_json',jsonb_build_object('gym_sets',rows,'protocol_completed',true,'source','composer_skill_player_v1')) ELSE jsonb_build_object('session_exercise_id',w.id,'user_execution_status','not_completed') END ORDER BY w.id) INTO payload FROM public.workout_session_exercises w WHERE w.session_id=x.session_id;
  result:=public.complete_workout_session_v3(x.session_id,6,4,NULL,payload,NULL,'GYM',NULL,NULL,NULL);
  IF result->>'status' IS DISTINCT FROM 'COMPLETED' THEN RAISE EXCEPTION 'Completion failed %',result->>'status';END IF;
  SELECT id,actual_json,reps_completed INTO lid,actual,saved_reps FROM public.exercise_logs WHERE session_exercise_id=x.id AND source_kind='internal';
  IF lid IS NULL OR saved_reps IS DISTINCT FROM 2*reps*(pres->>'sets')::int OR jsonb_array_length(actual->'gym_sets')<>(pres->>'sets')::int OR EXISTS(SELECT 1 FROM jsonb_array_elements(actual->'gym_sets') z WHERE NOT z @> '{"execution_side_mode":"alternating","reps_semantics":"total","load_scope":"per_implement","load_kg":8}') THEN RAISE EXCEPTION 'Completion lost series semantics %',actual;END IF;
  adapter:=public.build_capability_observation_inputs(lid);
  IF adapter->>'excluded' IS DISTINCT FROM 'false' OR (adapter#>>'{actual,reps}')::numeric IS DISTINCT FROM reps::numeric OR (adapter#>>'{actual,load_kg}')::numeric IS DISTINCT FROM 8::numeric THEN RAISE EXCEPTION 'Adapter mismatch %',adapter-'user_id';END IF;
  result:=public.run_capability_live_session(x.session_id);
  IF result->>'applied_proposals'<>'2' THEN RAISE EXCEPTION 'Learning failed %',result-'user_id';END IF;
  SELECT load_envelope INTO state FROM public.user_exercise_capabilities WHERE user_id=x.user_id AND exercise_id=x.exercise_id;
  IF NOT coalesce(state#>'{repeatable,frontier}' @> jsonb_build_array(jsonb_build_object('load_kg',8,'reps',reps)),false) THEN RAISE EXCEPTION 'Frontier mismatch';END IF;
  result:=public.run_capability_live_session(x.session_id);
  IF result->>'applied_proposals'<>'0' OR result->>'skipped_existing_proposals'<>'2' THEN RAISE EXCEPTION 'Replay non-idempotent';END IF;
  report:=report||jsonb_build_array(jsonb_build_object('id',x.exercise_id,'history_reps',saved_reps,'per_member_reps',reps,'load',8,'completion_learning_replay','PASS'));
 END LOOP;
 IF jsonb_array_length(report)<>2 THEN RAISE EXCEPTION 'Fixture missing';END IF;
 PERFORM set_config('qa.complete',report::text,true);
END $completion$;
SELECT current_setting('qa.norm')::jsonb normalization,current_setting('qa.complete')::jsonb completion;
ROLLBACK;
