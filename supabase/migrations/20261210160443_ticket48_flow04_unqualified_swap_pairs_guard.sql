-- CAT48: protect only unqualified directional pairs pending final eligibility, preserving Undo.
DO $cat48$
DECLARE t record; oid_ oid; original text; revised text; meta jsonb; anchor text; addition text;
BEGIN
 FOR t IN SELECT * FROM (VALUES
 ('public.gym_strength_swap_candidate_v1(uuid,uuid,text,text[],text)','d6861e5f59c7916a182fce9f9c01ac6f','e.id'),
 ('public.c4_non_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)','cc0c2174c3df079c9175e0fabf4ae4c3','e.id'),
 ('public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)','5805ce17933483925097e48c7271cc5a','cp.exercise_id')
 ) v(signature,hash,candidate_id) LOOP
  oid_:=to_regprocedure(t.signature);
  original:=pg_get_functiondef(oid_);
  IF md5(original) IS DISTINCT FROM t.hash THEN RAISE EXCEPTION 'CAT48 unexpected authority %',t.signature; END IF;
  SELECT to_jsonb(p)-'prosrc' INTO meta FROM pg_proc p WHERE oid=oid_;
  anchor:='  v_environment_exclusions text[];';
  IF (length(original)-length(replace(original,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'CAT48 declaration anchor %',t.signature; END IF;
  revised:=replace(original,anchor,anchor||E'\n  v_cat48_hold_targets text[];');
  anchor:='  v_environment_exclusions := ugerod_private.exercise_ids_requiring_unavailable_environment_v1(ws.planning_context_json->''runtime_environment'');';
  addition:=$held$
  -- PO-approved relation reserves, pending dose and context qualification.
  -- This does not forbid independent exercise selection or change historical roles.
  v_cat48_hold_targets := case when v_direction='undo' then '{}'::text[] else
    case target.exercise_id
      when 'EX602' then array['EX062']
      when 'EX606' then array['EX420']
      when 'EX609' then array['EX153']
      when 'EX613' then array['RTN_COPENHAGEN_SHORT']
      when 'EX614' then array['EX087']
      when 'EX628' then array['EX131']
      when 'EX641' then array['EX009']
      when 'EX659' then array['EX131']
      when 'EX673' then array['EX153']
      when 'EX675' then array['EX420']
      when 'EX680' then array['EX513']
      when 'EX682' then array['GYM012']
      else '{}'::text[] end end;
  if p_target_exercise_id = any(v_cat48_hold_targets) then
    return jsonb_build_object('status','NO_SAFE_SWAP','reason','CAT48_RELATION_NOT_QUALIFIED',
      'session_exercise_id',p_session_exercise_id,'mutated',false);
  end if;
$held$;
  IF (length(revised)-length(replace(revised,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'CAT48 runtime anchor %',t.signature; END IF;
  revised:=replace(revised,anchor,addition||anchor);
  anchor:='and not ('||t.candidate_id||'=any(v_environment_exclusions))';
  IF (length(revised)-length(replace(revised,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'CAT48 candidate anchor %',t.signature; END IF;
  revised:=replace(revised,anchor,anchor||E'\n    and not ('||t.candidate_id||'=any(v_cat48_hold_targets))');
  EXECUTE revised;
  IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE oid=oid_) IS DISTINCT FROM meta OR pg_get_functiondef(oid_) IS DISTINCT FROM revised THEN RAISE EXCEPTION 'CAT48 unexpected metadata %',t.signature; END IF;
 END LOOP;
END $cat48$;
