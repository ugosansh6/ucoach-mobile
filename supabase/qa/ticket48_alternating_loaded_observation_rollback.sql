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
 IF md5(def)<>'53f012ccee7e00ff283cd67cc9e74243' THEN RAISE EXCEPTION 'Unexpected C2 source';END IF;
 -- Extend the same reviewed modality rule, not separate rules per mechanic.
 IF (length(def)-length(replace(def,$anchor$('EX153','EX517','EX166','EX518','EXW008')$anchor$,'')))/length($anchor$('EX153','EX517','EX166','EX518','EXW008')$anchor$)<>1 THEN RAISE EXCEPTION 'Missing common modality anchor'; END IF;
 def:=replace(def,$anchor$('EX153','EX517','EX166','EX518','EXW008')$anchor$,$anchor$('EX153','EX517','EX166','EX518','EXW008','EX586','EX587','EX588')$anchor$);
 -- The live shared catalogue scope now handles all explicitly declared loads.
 -- Compare an explicit per-member prescription without changing the historical parent or new identity.
 EXECUTE replace(def,'  return r;',$side$  if p_exercise_id in ('EX586','EX587','EX588') and r->>'execution_side_mode'='alternating'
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
-- #48: explicit alternating loaded series, only comparable confirmed repetitions at one load.
DO $guard$
DECLARE def text; patched text; anchor text:='    elsif v_mode in (''alternating'',''successive'') then';
BEGIN
 def:=pg_get_functiondef('public.build_capability_observation_inputs(bigint,text)'::regprocedure);
 IF md5(def)<>'1370755f54f7395086a5a81891b11250' OR (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Unexpected adapter source';END IF;
 patched:=replace(def,'  v_sets numeric;','  v_declared_scope text; v_load_min numeric; v_load_max numeric; v_sets numeric;');
 patched:=replace(patched,anchor,$body$    elsif v_mode='alternating' and v_result->>'family'='load_reps' then
      -- Do not combine a load from one series with repetitions from another.
      -- Only the explicit catalogue reference unit may enter the existing envelope.
      v_exclusion:='SIDE_MODE_NOT_COMPARABLE';
      v_scope:=v_pres->>'reps_semantics';
      v_rows:=case when v_block='skill' then v_actual->'skill_sets' when v_block='strength' then v_actual->'gym_sets' end;
      v_sets:=public.jsonb_num(v_pres,'sets');
      select min(s.load_scope) into v_declared_scope
      from public.exercise_load_semantics s where s.exercise_id=v_result->>'exercise_id' having count(*)=1;
      if v_exec='completed' and v_scope in ('total','per_side')
        and v_scope is not distinct from v_result#>>'{observation_context,side_semantics}'
        and v_declared_scope in ('per_implement','single_implement','total_external')
        and v_pres->>'load_scope'=v_declared_scope
        and v_sets between 1 and 100 and trunc(v_sets)=v_sets
        and jsonb_typeof(v_rows)='array'
        and v_actual->>'protocol_completed'='true'
      then
        v_multiplier:=case when v_scope='per_side' then 2 else 1 end;
        select count(*),count(distinct z->>'set_index'),min(public.jsonb_num(z,'reps')),
          min(public.jsonb_num(z,'load_kg')),max(public.jsonb_num(z,'load_kg')),
          coalesce(bool_and(coalesce(
            jsonb_typeof(z->'set_index')='number' and public.jsonb_num(z,'set_index') between 1 and v_sets
            and trunc(public.jsonb_num(z,'set_index'))=public.jsonb_num(z,'set_index')
            and z->>'status'='completed' and z->>'side' is null
            and z->>'execution_side_mode'='alternating' and z->>'reps_semantics'='total'
            and jsonb_typeof(z->'reps')='number' and public.jsonb_num(z,'reps')>0
            and trunc(public.jsonb_num(z,'reps'))=public.jsonb_num(z,'reps')
            and (v_multiplier=1 or mod(public.jsonb_num(z,'reps'),2)=0)
            and z->>'load_scope'=v_declared_scope and jsonb_typeof(z->'load_kg')='number'
            and public.jsonb_num(z,'load_kg')>0,false)),false)
        into v_count,v_unique,v_min,v_load_min,v_load_max,v_valid from jsonb_array_elements(v_rows) z;
        if v_valid and v_count=v_sets and v_unique=v_count and v_load_min=v_load_max then
          v_min:=v_min/v_multiplier;
          v_actual:=v_actual||jsonb_build_object('reps',v_min,'capability_reps',v_min,
             'load_kg',v_load_min,'load_scope',v_declared_scope,
             'capability_observation_unit','per_set','side_observation_contract','ticket48-comparable-loaded-unit-v1');
          v_result:=jsonb_set(v_result,'{actual}',v_actual,true);
          v_result:=jsonb_set(v_result,'{observation_context,capability_observation_unit}',to_jsonb('per_set'::text),true);
          v_result:=jsonb_set(v_result,'{observation_context,side_observation_contract}',to_jsonb('ticket48-comparable-loaded-unit-v1'::text),true);
          v_exclusion:=null;
        end if;
      end if;
    elsif v_mode in ('alternating','successive') then$body$);
 IF patched=def OR patched NOT LIKE '%v_declared_scope text;%' THEN RAISE EXCEPTION 'Unexpected adapter anchors';END IF;
 EXECUTE patched;
END $guard$;

DO $obs$
DECLARE x record; i int; j int; lid bigint; rows jsonb; reps int; result jsonb; report jsonb:='[]'; pres jsonb; start_result jsonb; valid boolean; status text; n int; expected numeric; v_scope text;
BEGIN
 FOR x IN SELECT w.id,w.session_id,w.exercise_id,w.prescription_json,ws.user_id
 FROM public.workout_session_exercises w JOIN public.workout_sessions ws ON ws.id=w.session_id
 WHERE ws.user_id IN ('00000000-0000-4000-8000-000000005801','00000000-0000-4000-8000-000000005802','00000000-0000-4000-8000-000000005803','00000000-0000-4000-8000-000000005804')
 AND w.exercise_id IN ('EX586','EX587','EX588','EX589') ORDER BY w.exercise_id LOOP
  PERFORM set_config('request.jwt.claim.sub',x.user_id::text,true);
  start_result:=public.e_mark_session_started(x.session_id,current_date);
  IF start_result->>'status' IS DISTINCT FROM 'IN_PROGRESS' THEN RAISE EXCEPTION 'Session start rejected'; END IF;
  pres:=x.prescription_json; n:=(pres->>'sets')::int;
  FOR i IN 1..CASE WHEN x.exercise_id IN ('EX586','EX587') THEN 13 ELSE 1 END LOOP
   -- Cases 1-2: explicit mismatch, then matched candidate reference. Test-only metadata on new IDs.
   IF i=2 THEN UPDATE public.exercises SET prescription_type='reps_unilateral' WHERE id=x.exercise_id;END IF;
   IF i=12 THEN
    UPDATE public.exercises SET prescription_type='load_reps' WHERE id=x.exercise_id;
    pres:=pres||'{"reps_semantics":"total"}'::jsonb;
    UPDATE public.workout_session_exercises SET prescription_json=pres WHERE id=x.id;
   END IF;
   v_scope:=pres->>'reps_semantics';
   reps:=(pres->>'reps_min')::int*CASE WHEN v_scope='per_side' THEN 2 ELSE 1 END;
   rows:='[]';status:=CASE WHEN i=10 THEN 'adapted' ELSE 'completed' END;
   FOR j IN 1..(n-CASE WHEN i=8 THEN 1 ELSE 0 END) LOOP
    rows:=rows||jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
     'set_index',CASE WHEN i=9 AND j=2 THEN 1 ELSE j END,
     'reps',CASE WHEN i IN (3,12) AND j=1 THEN reps-1 ELSE reps END,
     'status','completed','execution_side_mode',pres->>'execution_side_mode','reps_semantics','total',
     'load_kg',CASE WHEN x.exercise_id IN ('EX588','EX589') OR (i=4 AND j=1) THEN NULL WHEN i=5 AND j=1 THEN 10 WHEN i=11 THEN 0 ELSE 8 END,
     'load_scope',CASE WHEN i=6 AND j=1 THEN NULL WHEN i=7 AND j=1 THEN 'total_external' ELSE pres->>'load_scope' END)));
   END LOOP;
   lid:=-4800000-substring(x.exercise_id from 3)::int*100-i;
   IF EXISTS(SELECT 1 FROM public.exercise_logs WHERE id=lid) THEN RAISE EXCEPTION 'Synthetic ID collision';END IF;
   INSERT INTO public.exercise_logs(id,user_id,exercise_id,session_id,session_exercise_id,status,user_execution_status,source_kind,capability_eligible,prescription_json,reps_completed,weight_kg,actual_json)
   VALUES(lid,x.user_id,x.exercise_id,x.session_id,x.id,'completed',status,'internal',true,pres,reps*n,8,
    jsonb_build_object('reps',reps*n,'load_kg',99,CASE WHEN x.exercise_id IN ('EX586','EX587') THEN 'gym_sets' ELSE 'warmup_sets' END,rows,'protocol_completed',i<>13));
   result:=public.build_capability_observation_inputs(lid);
   valid:=x.exercise_id IN ('EX586','EX587') AND i IN (2,12);
   expected:=CASE WHEN i=12 THEN reps-1 ELSE reps/2.0 END;
   IF valid THEN
    IF result->>'excluded' IS DISTINCT FROM 'false' OR jsonb_array_length(result->'updates')<>2 OR (result#>>'{actual,reps}')::numeric IS DISTINCT FROM expected OR result#>>'{actual,load_kg}' IS DISTINCT FROM '8' OR result#>>'{actual,load_scope}' IS DISTINCT FROM 'per_implement' THEN RAISE EXCEPTION 'Valid case rejected % % %',x.exercise_id,i,result;END IF;
   ELSIF result->>'excluded' IS DISTINCT FROM 'true' OR result->'updates' IS DISTINCT FROM '[]'::jsonb THEN RAISE EXCEPTION 'Ambiguous case accepted % %',x.exercise_id,i;END IF;
   report:=report||jsonb_build_array(jsonb_build_object('id',x.exercise_id,'case',i,'accepted',valid,'reason',result->>'exclusion_reason','reps',CASE WHEN valid THEN result#>'{actual,reps}' END));
   DELETE FROM public.exercise_logs WHERE id=lid;
  END LOOP;
 END LOOP;
 IF jsonb_array_length(report)<>28 THEN RAISE EXCEPTION 'Fixture missing';END IF;
 PERFORM set_config('qa.obs',jsonb_build_object('checks',jsonb_array_length(report),'report',report)::text,true);
END $obs$;
SELECT current_setting('qa.obs')::jsonb observation_report;
ROLLBACK;
