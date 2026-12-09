-- CAT48-FLOW-01 / lot A : autorités Composer existantes.
-- Exact reviewed call sites only. Refuse drift; preserve signatures and grants.
DO $flow01$
DECLARE r record; f oid; before_def text; after_def text; meta_before jsonb; meta_after jsonb;
BEGIN
 FOR r IN SELECT * FROM (VALUES
('public.week_composer_prescription_preview_v1(uuid,jsonb,text[])','f71ae03e9366c051253ab365791804b9','public.resolve_user_equipment_inventory(p_user_id,coalesce(p_equipment_names,''{}''::text[]),''c4-final-default'')','public.resolve_user_equipment_inventory(p_user_id,coalesce(p_equipment_names,''{}''::text[]),''c4-final-default'',p_draft->>''environment_code'')'),
('public.week_composer_skill_authority_v1(uuid,jsonb)','5b386ba90aefece4fc7a1042f1eeafd1','public.resolve_user_equipment_inventory(p_user_id,equipment,''c4-final-default'')','public.resolve_user_equipment_inventory(p_user_id,equipment,''c4-final-default'',env)'),
('public.week_composer_wod_authority_v2(uuid,jsonb)','ffc35b8bf6a9cd4b64943a2aa3ead04a','public.resolve_user_equipment_inventory(p_user_id,equipment,''c4-final-default'')','public.resolve_user_equipment_inventory(p_user_id,equipment,''c4-final-default'',env)'),
('public.week_composer_cardio_authority_v1(uuid,jsonb)','b5421d6e3fe972ec8ab25bc7be93a208','public.resolve_user_equipment_inventory(p_user_id,equipment,''c4-final-default'')','public.resolve_user_equipment_inventory(p_user_id,equipment,''c4-final-default'',p_context->>''environment_code'')'),
('public.week_composer_outdoor_cardio_v1(uuid,jsonb)','e6fca3777c92cbad34b2348d71733ee9','public.resolve_user_equipment_inventory(p_user_id,equipment,''c4-final-default'')','public.resolve_user_equipment_inventory(p_user_id,equipment,''c4-final-default'',''OUTDOOR'')'),
('public.week_personal_program_preview_v1(uuid,jsonb,text[])','c7de8781ec5452c46a56ed44af2afd23','public.resolve_user_equipment_inventory(p_user_id,coalesce(p_equipment,''{}''),''c4-final-default'')','public.resolve_user_equipment_inventory(p_user_id,coalesce(p_equipment,''{}''),''c4-final-default'',env)'),
('public.week_compile_composer_day_j_v1(uuid,uuid,date,integer,text[],text[],text)','540ff741fa7b4e1dbd653ced339951a7','public.resolve_user_equipment_inventory(p_user_id,p_available_equipment,''c4-final-default'')','public.resolve_user_equipment_inventory(p_user_id,p_available_equipment,''c4-final-default'',v_env)'),
('public.week_compile_composer_outdoor_day_j_v1(uuid,uuid,date,integer,text[],text[],text,jsonb)','9fba271e816c0e57dad5165168fe47dc','public.resolve_user_equipment_inventory(p_user_id,p_available_equipment,''c4-final-default'')','public.resolve_user_equipment_inventory(p_user_id,p_available_equipment,''c4-final-default'',v_env)')
 ) AS targets(signature,expected_hash,old_call,new_call) LOOP
  f:=to_regprocedure(r.signature);
  IF f IS NULL THEN RAISE EXCEPTION 'FLOW01 missing %',r.signature; END IF;
  SELECT pg_get_functiondef(f),to_jsonb(p)-'prosrc' INTO before_def,meta_before FROM pg_proc p WHERE oid=f;
  IF md5(before_def)<>r.expected_hash OR (length(before_def)-length(replace(before_def,r.old_call,'')))<>length(r.old_call) THEN
   RAISE EXCEPTION 'FLOW01 baseline drift %',r.signature;
  END IF;
  after_def:=replace(before_def,r.old_call,r.new_call);
  EXECUTE after_def;
  SELECT to_jsonb(p)-'prosrc' INTO meta_after FROM pg_proc p WHERE oid=f;
  IF meta_before IS DISTINCT FROM meta_after OR pg_get_functiondef(f)<>after_def THEN
   RAISE EXCEPTION 'FLOW01 unexpected definition or metadata change %',r.signature;
  END IF;
 END LOOP;
END;
$flow01$;
