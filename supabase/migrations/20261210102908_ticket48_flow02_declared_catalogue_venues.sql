-- CAT48-FLOW-02. Apply after the V2.3 catalogue installation.
-- Preserve the historical HOME/BOX fallback and UNKNOWN session contract.
do $flow02$
declare
  target record;
  function_id oid;
  definition text;
  revised_definition text;
  metadata jsonb;
begin
  for target in select * from (values
    (
      'public.exercise_environment_eligible_v1(text,text)', '836f7ed70d0ab76e0e1853f78a252c4e',
      $old$  select case public.normalize_session_environment_v1(p_environment_code)
    when 'UNKNOWN' then true
    when 'HOME' then true
    when 'BOX' then true
    else exists(
      select 1 from public.exercise_environment_compatibility c
      where c.exercise_id=p_exercise_id
        and c.environment_code=public.normalize_session_environment_v1(p_environment_code)
        and c.compatibility in ('SUPPORTED','CONDITIONAL')
    )
  end;$old$,
      $new$  select case
    when venue.code = 'UNKNOWN' then true
    when venue.code in ('HOME','BOX') and not exists (
      select 1 from public.exercises e
      where e.id = p_exercise_id and e.catalogue_v23_managed
    ) then true
    else exists (
      select 1 from public.exercise_environment_compatibility c
      where c.exercise_id = p_exercise_id and c.environment_code = venue.code
        and c.compatibility in ('SUPPORTED','CONDITIONAL')
    )
  end
  from (values (public.normalize_session_environment_v1(p_environment_code))) venue(code);$new$
    ), (
      'public.week_composer_exercise_compatibility_v1(text[],text[],text)', 'bee31270f9518f5e046ca19551091168',
      $old$(public.exercise_environment_eligible_v1(e.id,p_environment_code) and catalogue_v23.declared_environment(e.id,e.catalogue_v23_managed,p_environment_code))$old$,
      $new$public.exercise_environment_eligible_v1(e.id,p_environment_code)$new$
    ), (
      'public.week_compile_composer_day_j_v1(uuid,uuid,date,integer,text[],text[],text)', '4300ae3bf33cc180171c8715b956ca38',
      $old$      if not public.exercise_environment_eligible_v1(v_id,v_env)$old$,
      $new$      if (v_ex.catalogue_v23_managed and not (v_ex.manual_selectable or v_ex.coach_selectable))
        or not public.exercise_environment_eligible_v1(v_id,v_env)$new$
    ), (
      'public.week_compile_composer_outdoor_day_j_v1(uuid,uuid,date,integer,text[],text[],text,jsonb)', '0cf75ae26dea8a3148b9372c51dbce12',
      $old$      if not public.exercise_environment_eligible_v1(v_id,v_env)$old$,
      $new$      if (v_ex.catalogue_v23_managed and not (v_ex.manual_selectable or v_ex.coach_selectable))
        or not public.exercise_environment_eligible_v1(v_id,v_env)$new$
    )
  ) as patches(signature, expected_hash, before_fragment, after_fragment)
  loop
    function_id := to_regprocedure(target.signature);
    select pg_get_functiondef(p.oid), to_jsonb(p) - 'prosrc'
    into definition, metadata from pg_proc p where p.oid = function_id;

    if md5(definition) is distinct from target.expected_hash then
      if md5(replace(definition, target.after_fragment, target.before_fragment)) = target.expected_hash then
        continue;
      end if;
      raise exception 'FLOW02 venue baseline drift %', target.signature;
    end if;
    if cardinality(string_to_array(definition, target.before_fragment)) <> 2 then
      raise exception 'FLOW02 venue anchor drift %', target.signature;
    end if;

    revised_definition := replace(definition, target.before_fragment, target.after_fragment);
    execute revised_definition;
    if (select to_jsonb(p) - 'prosrc' from pg_proc p where p.oid = function_id) is distinct from metadata
      or pg_get_functiondef(function_id) is distinct from revised_definition then
      raise exception 'FLOW02 venue unexpected function or permission change %', target.signature;
    end if;
  end loop;
end;
$flow02$;
