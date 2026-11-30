-- #48 P4 lot 3. Run in DEV against the qualified baseline or deployed migration.
BEGIN;
DO $verify$
DECLARE n text; sig text; h text;
BEGIN
 IF md5(pg_get_functiondef('public.build_capability_observation_inputs(bigint,text)'::regprocedure))
    = '15f1172613517e9188d93dd7f59491a4' THEN
  FOR n,sig,h IN SELECT * FROM (VALUES
   ('shadow_capability_observation_from_state','bigint,jsonb,text,text','5e57d99a35977bdb069de90d893a15a7'),
   ('run_capability_shadow_session','uuid,text,text','3c5e58a697cdde63bd049cb1950d4dc2'),
   ('run_capability_live_session','uuid,text,text','24b5922d9b9644780185235c73ed50c5'),
   ('build_capability_observation_inputs','bigint,text','15f1172613517e9188d93dd7f59491a4'),
   ('progression_session_learning_snapshot_v1','uuid','3d3c19a12cfcc4a333ec995b63b3fd51')
  ) t(n,sig,h) LOOP
   IF md5(pg_get_functiondef(('public.'||n||'('||sig||')')::regprocedure)) IS DISTINCT FROM h THEN
    RAISE EXCEPTION 'Unexpected deployed definition %',n;
   END IF;
  END LOOP;
  PERFORM set_config('qa.variable_load_deployed','true',true);
 ELSE
  PERFORM set_config('qa.variable_load_deployed','false',true);
 END IF;
END $verify$;
CREATE TEMP TABLE qa_variable(u uuid,e text,sid uuid,se uuid,lid bigint,case_no int,raw jsonb,old jsonb) ON COMMIT DROP;
DO $fixture$
DECLARE u uuid; e text; i int; j int; k int; eq text[]; selected jsonb; draft jsonb; pr jsonb; co jsonb; it uuid; sid uuid; se uuid; pres jsonb; rows jsonb; payload jsonb; result jsonb; lid bigint; raw jsonb; rowp jsonb; kg numeric; reps int; v_exec_status text; model uuid; day date;
BEGIN
 SELECT array_agg(name) INTO eq FROM public.equipment_catalog_v2;
 FOR e IN SELECT unnest(ARRAY['EX586','EX587']) LOOP
 FOR k IN 0..2 LOOP
  u:=('00000000-0000-4000-8000-00000005010'||(CASE WHEN e='EX586' THEN 1 ELSE 4 END+k)::text)::uuid;
  PERFORM set_config('request.jwt.claim.sub','',true);
  INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES(u,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-variable-'||e||'-'||k||'@example.invalid',now(),now());
  INSERT INTO public.profiles(id,weight,experience,subscription_tier,weekly_session_target) VALUES(u,80,'advanced','PREMIUM',2) ON CONFLICT(id) DO UPDATE SET weight=80,experience='advanced',subscription_tier='PREMIUM',weekly_session_target=2;
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  INSERT INTO public.user_equipment_inventory(user_id,equipment_id,inventory_mode,quantity,load_kg) VALUES(u,'E03','fixed_load',2,8),(u,'E03','fixed_load',2,10),(u,'E03','fixed_load',2,12);
  INSERT INTO public.personal_workout_models(user_id,name,origin,source_key,source_payload) VALUES(u,'QA charges variables','PROGRAM','qa-variable-'||e,jsonb_build_object('environment_code','HOME','exercises',jsonb_build_array(jsonb_build_object('candidate_ids',jsonb_build_array(e)),jsonb_build_object('candidate_ids',jsonb_build_array('EX517'))))) RETURNING id INTO model;
  FOR i IN (1+k*3)..least(8,3+k*3) LOOP
   day:=current_date;
   draft:=jsonb_build_object('creation_request_id','qa-variable-'||i,'personal_program_version','PERSONAL_PROGRAM_V1','environment_code','HOME','target_region','Upper','intent',jsonb_build_object('focus','Strength'),'equipment_ids','["E03","E11"]'::jsonb,'architecture',jsonb_build_object('title','QA variable','blocks',jsonb_build_array(
    jsonb_build_object('type','WARMUP','minutes',5,'exercises',jsonb_build_array(jsonb_build_object('id','EX588','authored_dose',jsonb_build_object('sets',2,'target',7,'mode','reps','rest_seconds',0)))),
    jsonb_build_object('type','STRENGTH','minutes',85,'exercises',jsonb_build_array(jsonb_build_object('id',e,'authored_dose',jsonb_build_object('sets',3,'target',8,'mode','reps','rest_seconds',60,'per_side',true)),jsonb_build_object('id','EX517','authored_dose',jsonb_build_object('sets',3,'target',7,'mode','reps','rest_seconds',60)))))));
   pr:=public.week_composer_prescription_preview_v1(u,draft,ARRAY['E03','E11']);
   IF pr->>'status' IS DISTINCT FROM 'PREVIEW' THEN RAISE EXCEPTION 'No feasible preview % %',e,pr->>'status';END IF;
   co:=public.week_plan_personal_program_v1(model,day,draft,NULL);
   IF co->>'status' IS DISTINCT FROM 'SAVED' THEN RAISE EXCEPTION 'Plan failed % %',e,co->>'status';END IF;
   it:=(co->>'plan_item_id')::uuid;
   co:=public.week_compile_composer_day_j_v1(u,it,day,6,ARRAY['Aucune'],ARRAY['E03','E11'],'HOME');
   IF co->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'Compile failed % %',e,co->>'status';END IF;
   sid:=(co->>'session_id')::uuid;
   SELECT id,prescription_json INTO se,pres FROM public.workout_session_exercises WHERE session_id=sid AND exercise_id=e;
   IF NOT pres @> '{"sets":3,"execution_side_mode":"alternating","reps_semantics":"per_side","load_scope":"per_implement"}' THEN RAISE EXCEPTION 'Prescription drift %',pres;END IF;
   IF public.e_mark_session_started(sid,day)->>'status'<>'IN_PROGRESS' THEN RAISE EXCEPTION 'Start failed';END IF;
   rows:='[]';
   FOR j IN 1..(CASE WHEN i=8 THEN 2 ELSE 3 END) LOOP
    kg:=CASE WHEN i=3 THEN 8 ELSE (ARRAY[8,10,12])[j] END;
    reps:=CASE WHEN i=3 THEN (ARRAY[20,18,16])[j] WHEN i=4 THEN (ARRAY[24,20,12])[j] ELSE (ARRAY[16,20,16])[j] END;
    rowp:=jsonb_build_object('set_index',j,'reps',reps,'status','completed','side',NULL,'execution_side_mode','alternating','reps_semantics','total','load_kg',kg,'load_scope','per_implement');
    IF i=5 AND j=2 THEN rowp:=rowp-'load_scope';END IF;
    IF i=6 AND j=2 THEN rowp:=rowp||'{"reps":19}'::jsonb;END IF;
    IF i=7 AND j=2 THEN rowp:=rowp||'{"load_kg":0}'::jsonb;END IF;
    rows:=rows||jsonb_build_array(rowp);
   END LOOP;
   v_exec_status:=CASE WHEN i=8 THEN 'adapted' ELSE 'completed' END;
   SELECT jsonb_agg(CASE WHEN w.id=se THEN jsonb_build_object('session_exercise_id',w.id,'user_execution_status',v_exec_status,'reps_completed',(SELECT sum((z->>'reps')::int) FROM jsonb_array_elements(rows) z),'performance_actual_json',jsonb_build_object('gym_sets',rows,'protocol_completed',i<>8,'source','composer_skill_player_v1')) ELSE jsonb_build_object('session_exercise_id',w.id,'user_execution_status','not_completed') END ORDER BY w.id) INTO payload FROM public.workout_session_exercises w WHERE w.session_id=sid;
   result:=public.complete_workout_session_v3(sid,6,4,NULL,payload,NULL,'HOME',NULL,NULL,NULL);
   IF result->>'status' IS DISTINCT FROM 'COMPLETED' THEN RAISE EXCEPTION 'Completion failed %',result->>'status';END IF;
   SELECT id,actual_json INTO lid,raw FROM public.exercise_logs WHERE session_exercise_id=se AND source_kind='internal';
   INSERT INTO qa_variable VALUES(u,e,sid,se,lid,i,raw,public.build_capability_observation_inputs(lid));
  END LOOP;
 END LOOP;
 END LOOP;
END $fixture$;
-- #48: variable alternating loads, exact completed pairs only.
DO $guard$
DECLARE def text; patched text; anchor text; n text; sig text; h text;
BEGIN
 IF current_setting('qa.variable_load_deployed')='true' THEN RETURN; END IF;
 def:=pg_get_functiondef('public.build_capability_observation_inputs(bigint,text)'::regprocedure);
 IF md5(def)<>'bf03628f24f98e93589026af5365bd63' THEN RAISE EXCEPTION 'Unexpected adapter';END IF;
 patched:=replace(def,'v_exclusion text;','v_exclusion text; v_fresh_row jsonb; v_repeat_row jsonb; v_mode_actual jsonb; v_mode_updates jsonb;');
 anchor:=$x$          v_exclusion:=null;
        end if;
      end if;
    elsif v_mode in ('alternating','successive') then$x$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Variable load anchor';END IF;
 patched:=replace(patched,anchor,$x$          v_exclusion:=null;
        elsif v_valid and v_count=v_sets and v_unique=v_count and v_load_min<v_load_max then
          -- Same complete/scope/side/quality guards as the constant-load branch.
          -- Fresh: reuse the existing heaviest completed set ordering.
          select z into v_fresh_row from jsonb_array_elements(v_rows) z
          order by public.jsonb_num(z,'load_kg') desc,public.jsonb_num(z,'reps') desc,public.jsonb_num(z,'set_index') desc limit 1;
          -- Repeatable: only an actual observed pair bounded by EVERY completed set.
          -- Do not synthesize the minimum load and minimum reps from different rows.
          select z into v_repeat_row from jsonb_array_elements(v_rows) z
          where public.jsonb_num(z,'load_kg')=v_load_min and public.jsonb_num(z,'reps')=v_min
          order by public.jsonb_num(z,'set_index') limit 1;
          v_actual:=(v_actual-'weight_kg')||jsonb_build_object(
            'reps',public.jsonb_num(v_fresh_row,'reps')/v_multiplier,'capability_reps',public.jsonb_num(v_fresh_row,'reps')/v_multiplier,
            'load_kg',public.jsonb_num(v_fresh_row,'load_kg'),'load_scope',v_declared_scope,
            'capability_observation_unit','per_set','side_observation_contract','ticket48-variable-loaded-unit-v1',
            'capability_observation_set_index',v_fresh_row->'set_index','capability_observation_mode','fresh',
            'variable_load_repeatable_pair_available',v_repeat_row is not null);
          v_result:=jsonb_set(v_result,'{actual}',v_actual,true);
          v_result:=jsonb_set(v_result,'{observation_context,capability_observation_unit}',to_jsonb('per_set'::text),true);
          v_result:=jsonb_set(v_result,'{observation_context,side_observation_contract}',to_jsonb('ticket48-variable-loaded-unit-v1'::text),true);
          v_mode_actual:=null;
          if v_repeat_row is not null then
            v_mode_actual:=v_actual||jsonb_build_object(
              'reps',public.jsonb_num(v_repeat_row,'reps')/v_multiplier,'capability_reps',public.jsonb_num(v_repeat_row,'reps')/v_multiplier,
              'load_kg',public.jsonb_num(v_repeat_row,'load_kg'),'capability_observation_set_index',v_repeat_row->'set_index','capability_observation_mode','repeatable');
          end if;
          select coalesce(jsonb_agg(case when u->>'capability_mode'='repeatable' then u||jsonb_build_object('actual',v_mode_actual)
            else u||jsonb_build_object('actual',v_actual) end order by ord),'[]') into v_mode_updates
          from jsonb_array_elements(coalesce(v_result->'updates','[]')) with ordinality t(u,ord)
          where u->>'capability_mode'='fresh' or (u->>'capability_mode'='repeatable' and v_mode_actual is not null);
          v_result:=jsonb_set(v_result,'{updates}',v_mode_updates,true);
          v_exclusion:=null;
        end if;
      end if;
    elsif v_mode in ('alternating','successive') then$x$);
 EXECUTE patched;

 -- All three learning consumers use the trusted adapter's mode-specific pair, or
 -- the unchanged legacy actual. No change to eligibility, quality or event identity.
 FOR n,sig,h IN SELECT * FROM (VALUES
 ('run_capability_live_session','uuid,text,text','06394b6a0520cbeca4562cda75946e84'),
 ('run_capability_shadow_session','uuid,text,text','0a6e42445da1ad60efc61794aafcf2c5'),
 ('shadow_capability_observation_from_state','bigint,jsonb,text,text','671c5afed8493df1db68637472208d3c')) t(n,sig,h) LOOP
  def:=pg_get_functiondef(('public.'||n||'('||sig||')')::regprocedure);
  IF md5(def) IS DISTINCT FROM h THEN RAISE EXCEPTION 'Unexpected learning consumer %',n;END IF;
  anchor:=$x$coalesce(v_adapter->'actual','{}'::jsonb)$x$;
  IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>(case when n='run_capability_live_session' then 2 else 1 end) THEN RAISE EXCEPTION 'Learning actual anchor %',n;END IF;
  patched:=replace(def,anchor,$x$coalesce(v_update->'actual',v_adapter->'actual','{}'::jsonb)$x$);
  EXECUTE patched;
 END LOOP;
 def:=pg_get_functiondef('public.progression_session_learning_snapshot_v1(uuid)'::regprocedure);
 IF md5(def)<>'5231bcb23da5ac3140318d3501d314fd' THEN RAISE EXCEPTION 'Unexpected snapshot';END IF;
 anchor:=$x$coalesce(adapter.payload->'actual', '{}'::jsonb)
      )), false) as has_complete_metric$x$;
 IF (length(def)-length(replace(def,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Snapshot metric anchor';END IF;
 patched:=replace(def,anchor,$x$coalesce(u.value->'actual',adapter.payload->'actual', '{}'::jsonb)
      )), false) as has_complete_metric$x$);
 EXECUTE patched;
END $guard$;
DO $qa$
DECLARE x record;a jsonb;upd jsonb;mode text;actual jsonb; state jsonb;dose jsonb;result jsonb;sh jsonb;snap jsonb;count_actual int;repeat_before int;repeat_after int;fresh_before int;fresh_after int;report jsonb:='[]';ctx jsonb;inv jsonb:='[{"equipment_id":"E03","quantity":2,"inventory_mode":"fixed_load","load_kg":8,"load_confidence":"confirmed"},{"equipment_id":"E03","quantity":2,"inventory_mode":"fixed_load","load_kg":10,"load_confidence":"confirmed"},{"equipment_id":"E03","quantity":2,"inventory_mode":"fixed_load","load_kg":12,"load_confidence":"confirmed"}]';
BEGIN
 FOR x IN SELECT * FROM qa_variable ORDER BY e,case_no LOOP
  PERFORM set_config('request.jwt.claim.sub',x.u::text,true);
  a:=public.build_capability_observation_inputs(x.lid);
  IF x.case_no=3 OR x.case_no>=5 THEN
   IF a IS DISTINCT FROM x.old THEN RAISE EXCEPTION 'Legacy/invalid observation drift % %',x.e,x.case_no;END IF;
  ELSE
   IF a->>'excluded' IS DISTINCT FROM 'false' OR
      (current_setting('qa.variable_load_deployed')='false' AND x.old->>'excluded' IS DISTINCT FROM 'true') OR
      (current_setting('qa.variable_load_deployed')='true' AND a IS DISTINCT FROM x.old) THEN RAISE EXCEPTION 'Variable qualification mismatch % %',x.e,x.case_no;END IF;
   IF a#>>'{actual,load_kg}' IS DISTINCT FROM '12' OR (a#>>'{actual,reps}')::numeric IS DISTINCT FROM (case when x.case_no=4 then 6 else 8 end)::numeric THEN RAISE EXCEPTION 'Fresh pair drift % %',x.e,a#>'{actual}';END IF;
   IF jsonb_array_length(a->'updates')<>(case when x.case_no=4 then 1 else 2 end) THEN RAISE EXCEPTION 'Mode count drift';END IF;
   FOR upd IN SELECT value FROM jsonb_array_elements(a->'updates') LOOP
    actual:=upd->'actual';mode:=upd->>'capability_mode';
    IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(x.raw->'gym_sets') z WHERE z->'set_index'=actual->'capability_observation_set_index' AND (z->>'reps')::numeric/2=(actual->>'reps')::numeric AND z->'load_kg'=actual->'load_kg') THEN RAISE EXCEPTION 'Fabricated pair';END IF;
    IF mode='repeatable' AND ((actual->>'load_kg')::numeric<>8 OR (actual->>'reps')::numeric<>8) THEN RAISE EXCEPTION 'Repeatable pair drift';END IF;
   END LOOP;
  END IF;
  IF (SELECT actual_json FROM public.exercise_logs WHERE id=x.lid) IS DISTINCT FROM x.raw THEN RAISE EXCEPTION 'History rewritten';END IF;
  repeat_before:=coalesce((public.c2_capability_read_context_v1(x.u,x.e,'load_reps','repeatable',now())->>'valid_evidence_count')::int,0);
  fresh_before:=coalesce((public.c2_capability_read_context_v1(x.u,x.e,'load_reps','fresh',now())->>'valid_evidence_count')::int,0);
  sh:=public.shadow_capability_observation(x.lid);
  IF (sh->>'proposal_count')::int<>(case when x.case_no<=3 then 2 when x.case_no=4 then 1 else 0 end) THEN RAISE EXCEPTION 'Shadow proposals drift';END IF;
  result:=public.run_capability_shadow_session(x.sid);
  IF (result->>'processed_proposals')::int<>(case when x.case_no<=3 then 2 when x.case_no=4 then 1 else 0 end) THEN RAISE EXCEPTION 'Shadow session proposal drift % %',x.case_no,result; END IF;
  result:=public.run_capability_live_session(x.sid);
  IF (result->>'applied_proposals')::int<>(case when x.case_no<=3 then 2 when x.case_no=4 then 1 else 0 end) THEN RAISE EXCEPTION 'Live proposal drift % % %',x.e,x.case_no,result;END IF;
  repeat_after:=coalesce((public.c2_capability_read_context_v1(x.u,x.e,'load_reps','repeatable',now())->>'valid_evidence_count')::int,0);
  fresh_after:=coalesce((public.c2_capability_read_context_v1(x.u,x.e,'load_reps','fresh',now())->>'valid_evidence_count')::int,0);
  IF repeat_after<>repeat_before+(case when x.case_no<=3 then 1 else 0 end) OR fresh_after<>fresh_before+(case when x.case_no<=4 then 1 else 0 end) THEN RAISE EXCEPTION 'Evidence drift % % % %',x.case_no,repeat_after,fresh_after,result;END IF;
  dose:=public.c2_solver_prescription(x.u,x.e,'{}','STRENGTH','MAINTAIN',inv);
  IF ((x.case_no=1 OR x.case_no>=4) AND dose?'load_kg') OR (x.case_no BETWEEN 2 AND 3 AND ((dose->>'load_kg')::numeric IS DISTINCT FROM 8::numeric OR dose->>'load_scope' IS DISTINCT FROM 'per_implement')) THEN RAISE EXCEPTION 'Unsafe load suggestion % %',x.case_no,dose;END IF;
  SELECT load_envelope INTO state FROM public.user_exercise_capabilities WHERE user_id=x.u AND exercise_id=x.e;
  IF x.case_no<=4 AND NOT coalesce(state#>'{fresh,frontier}' @> jsonb_build_array(jsonb_build_object('load_kg',12,'reps',case when x.case_no=4 then 6 else 8 end)),false) THEN RAISE EXCEPTION 'Fresh envelope missing % %',x.case_no,state;END IF;
  IF x.case_no<=3 AND NOT coalesce(state#>'{repeatable,frontier}' @> '[{"load_kg":8,"reps":8}]'::jsonb,false) THEN RAISE EXCEPTION 'Repeatable envelope missing %',state;END IF;
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(state#>'{repeatable,frontier}') z WHERE (z->>'load_kg')::numeric>8) THEN RAISE EXCEPTION 'Unsafe repeatable frontier';END IF;
  result:=public.run_capability_live_session(x.sid);
  IF result->>'applied_proposals'<>'0' OR (result->>'skipped_existing_proposals')::int<>(case when x.case_no<=3 then 2 when x.case_no=4 then 1 else 0 end) THEN RAISE EXCEPTION 'Replay drift';END IF;
  snap:=public.progression_session_learning_snapshot_v1(x.sid);
  IF x.case_no<=4 AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(snap->'observations') o WHERE o->>'exercise_id'=x.e AND o->>'proof_class'='MEASURABLE_REFERENCE' AND o->'actual'=a->'actual') THEN RAISE EXCEPTION 'Snapshot reference drift % %',x.case_no,snap; END IF;
  report:=report||jsonb_build_array(jsonb_build_object('id',x.e,'case',x.case_no,'fresh_evidence',fresh_after,'repeatable_evidence',repeat_after,'suggested_kg',dose->'load_kg','status',case when a->>'excluded'='true' then 'EXCLUDED' else 'PASS' end));
 END LOOP;
 IF jsonb_array_length(report)<>16 THEN RAISE EXCEPTION 'Fixture missing';END IF;
 PERFORM set_config('qa.report',report::text,true);
END $qa$;
SELECT current_setting('qa.report')::jsonb report;
ROLLBACK;
