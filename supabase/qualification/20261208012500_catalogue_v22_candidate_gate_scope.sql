-- C4 already knows the original station IDs. Evaluate the same hard gates
-- against those stations; only a caller building a pool needs the full catalogue.
do $v22_gate$
declare
  gate_signature constant text:='public.session_hard_gate_candidates(text[],jsonb,text,integer,text)';
  adapter_signature constant text:='public.c4_adapt_candidate_to_m2_contract_pre_m41(jsonb,uuid,text,integer,text,text,text,text[],jsonb,integer,text)';
  gate_sql text:=pg_get_functiondef(gate_signature::regprocedure);
  adapter_sql text:=pg_get_functiondef(adapter_signature::regprocedure);
  narrowed text;
  updated text;
begin
  if exists(select 1 from ugerod_private.catalogue_v22_function_backups
      where signature=gate_signature and installed_hash=md5(gate_sql))
     and exists(select 1 from ugerod_private.catalogue_v22_function_backups
      where signature=adapter_signature and installed_hash=md5(adapter_sql))
     and to_regprocedure('public.session_hard_gate_candidates_for_exercises(text[],jsonb,text,integer,text,text[])') is not null then
    return;
  end if;
  if md5(gate_sql)<>'dd9b372ced3f59be20a1024162d5486b'
     or md5(adapter_sql)<>'9a7ea174e9362dc4e173e9322a00d7ce' then
    raise exception 'La référence du contrôle d’admissibilité a changé';
  end if;

  narrowed:=replace(gate_sql,'FUNCTION public.session_hard_gate_candidates(',
    'FUNCTION public.session_hard_gate_candidates_for_exercises(');
  narrowed:=replace(narrowed,'p_max_difficulty text)','p_max_difficulty text, p_exercise_ids text[])');
  narrowed:=replace(narrowed,'WHERE p_usable_for = ANY(e.usable_for)', $new$WHERE (p_exercise_ids is null or e.id=any(p_exercise_ids))
    AND p_usable_for = ANY(e.usable_for)$new$);
  execute narrowed;

  execute split_part(gate_sql,'AS $function$',1) || $delegate$AS $function$
  select * from public.session_hard_gate_candidates_for_exercises(
    p_zone_ids,p_inventory,p_usable_for,p_max_complexity,p_max_difficulty,null::text[])
  order by exercise_id;
$function$;$delegate$;
  insert into ugerod_private.catalogue_v22_function_backups(signature,phase,original_sql,installed_hash)
    values(gate_signature,'performance',gate_sql,md5(pg_get_functiondef(gate_signature::regprocedure)));

  updated:=replace(adapter_sql,$old$  from public.session_hard_gate_candidates(public.normalize_body_zone_ids(coalesce(p_zone_terms,'{}'::text[])),
    p_inventory,'WOD',p_max_complexity,p_max_difficulty) hg
  where hg.exercise_id=any(array(select x->>'exercise_id' from jsonb_array_elements(v_original) x));$old$,
  $new$  from public.session_hard_gate_candidates_for_exercises(public.normalize_body_zone_ids(coalesce(p_zone_terms,'{}'::text[])),
    p_inventory,'WOD',p_max_complexity,p_max_difficulty,
    array(select x->>'exercise_id' from jsonb_array_elements(v_original) x)) hg;$new$);
  if updated=adapter_sql then raise exception 'Le point d’appel C4 a changé'; end if;
  execute updated;
  update ugerod_private.catalogue_v22_function_backups
  set installed_hash=md5(pg_get_functiondef(adapter_signature::regprocedure))
  where signature=adapter_signature and installed_hash=md5(adapter_sql);
  if not found then raise exception 'La sauvegarde C4 est introuvable'; end if;
end $v22_gate$;
