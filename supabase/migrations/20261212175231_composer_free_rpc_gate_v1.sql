-- #42. Check release authorization on the server for versioned free drafts.
-- Historical drafts and already persisted execution contracts keep their routes.
set local lock_timeout = '2s';

create function ugerod_private.composer_free_release_enabled_v1()
returns boolean language sql immutable security invoker set search_path to ''
as $$ select false $$;

revoke all on function ugerod_private.composer_free_release_enabled_v1()
  from public, anon, authenticated, service_role;

do $lot1_rpc_gate$
declare
  patch record;
  old_def text;
  new_def text;
  metadata jsonb;
begin
  for patch in select * from (values
    ('public.week_composer_skill_authority_v1(uuid,jsonb)'::regprocedure,
     '37fd879a6cef51142aa16ac92292e54c', '6cf18906214638333255cf1ead1bfe50',
$old$ if auth.uid() is null or auth.uid()<>p_user_id then raise exception 'FORBIDDEN_COMPOSER_SKILL' using errcode='42501'; end if;
$old$,
$new$ if auth.uid() is null or auth.uid()<>p_user_id then raise exception 'FORBIDDEN_COMPOSER_SKILL' using errcode='42501'; end if;
 if p_context->>'free_selection_version' = 'COMPOSER_FREE_SELECTION_V1'
   and not ugerod_private.composer_free_release_enabled_v1() then
   raise exception 'COMPOSER_FREE_SELECTION_DISABLED' using errcode='55000';
 end if;
$new$),
    ('public.week_composer_prescription_preview_v1(uuid,jsonb,text[])'::regprocedure,
     'ec37368b4df9c97989d0cfc2095f3407', '48c1ec975b05bba138ed630b1b3c7c9c',
$old$ IF auth.uid() IS NULL OR auth.uid()<>p_user_id THEN
   RAISE EXCEPTION 'FORBIDDEN_PREVIEW' USING ERRCODE='42501';
 END IF;
$old$,
$new$ IF auth.uid() IS NULL OR auth.uid()<>p_user_id THEN
   RAISE EXCEPTION 'FORBIDDEN_PREVIEW' USING ERRCODE='42501';
 END IF;
 if p_draft->>'free_selection_version' = 'COMPOSER_FREE_SELECTION_V1'
   and not ugerod_private.composer_free_release_enabled_v1() then
   raise exception 'COMPOSER_FREE_SELECTION_DISABLED' using errcode='55000';
 end if;
$new$),
    ('public.week_save_composer_draft_v1(uuid,uuid,jsonb)'::regprocedure,
     'f643c92617ba67dd55c0d0fd55cf0a6c', 'd55b1f1bedce2d5fc8920422b8626ebd',
$old$  if jsonb_typeof(v_draft) <> 'object' then
    raise exception 'Composer draft must be a JSON object';
  end if;
$old$,
$new$  if jsonb_typeof(v_draft) <> 'object' then
    raise exception 'Composer draft must be a JSON object';
  end if;
  if v_draft->>'free_selection_version' = 'COMPOSER_FREE_SELECTION_V1'
    and not ugerod_private.composer_free_release_enabled_v1() then
    raise exception 'COMPOSER_FREE_SELECTION_DISABLED' using errcode='55000';
  end if;
$new$),
    ('public.week_save_composer_revision_v1(uuid,uuid,jsonb,jsonb,boolean)'::regprocedure,
     '438ac171398391db6911a9886d1513e8', 'c756ce33dc06966c71c1772f9dd9eb21',
$old$ if auth.uid() is null or auth.uid()<>p_user_id then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
$old$,
$new$ if auth.uid() is null or auth.uid()<>p_user_id then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_draft->>'free_selection_version' = 'COMPOSER_FREE_SELECTION_V1'
   and not ugerod_private.composer_free_release_enabled_v1() then
   raise exception 'COMPOSER_FREE_SELECTION_DISABLED' using errcode='55000';
 end if;
$new$),
    ('public.week_create_composer_plan_v1(uuid,date,jsonb,jsonb,text)'::regprocedure,
     '42b4e58f9c4ea373c4a4515c72391773', '6c4d60f100112c5b02a829aee078c241',
$old$ IF auth.uid() IS NULL OR auth.uid()<>p_user_id THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='42501';END IF;
$old$,
$new$ IF auth.uid() IS NULL OR auth.uid()<>p_user_id THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='42501';END IF;
 if p_draft->>'free_selection_version' = 'COMPOSER_FREE_SELECTION_V1'
   and not ugerod_private.composer_free_release_enabled_v1() then
   raise exception 'COMPOSER_FREE_SELECTION_DISABLED' using errcode='55000';
 end if;
$new$),
    ('public.week_compile_composer_day_j_v1(uuid,uuid,date,integer,text[],text[],text)'::regprocedure,
     '0afacb0ec3ad056a02a634d5b77fd030', '5bb8e97b26c010017e50d37b5fd549e2',
$old$  if not found or v_item.recommended_date is distinct from p_local_date then
    raise exception 'COMPOSER_DAY_MISMATCH';
  end if;
$old$,
$new$  if not found or v_item.recommended_date is distinct from p_local_date then
    raise exception 'COMPOSER_DAY_MISMATCH';
  end if;
  if (v_item.planning_context_json #> '{w11,composer_draft}')->>'free_selection_version' = 'COMPOSER_FREE_SELECTION_V1'
    and not ugerod_private.composer_free_release_enabled_v1() then
    raise exception 'COMPOSER_FREE_SELECTION_DISABLED' using errcode='55000';
  end if;
$new$),
    ('public.week_compile_composer_outdoor_day_j_v1(uuid,uuid,date,integer,text[],text[],text,jsonb)'::regprocedure,
     '8ea594430f0744acb447b9d4c0d12539', '34accb70de9172476b2647ff730f5aea',
$old$  if not found or v_item.recommended_date is distinct from p_local_date then
    raise exception 'COMPOSER_DAY_MISMATCH';
  end if;
$old$,
$new$  if not found or v_item.recommended_date is distinct from p_local_date then
    raise exception 'COMPOSER_DAY_MISMATCH';
  end if;
  if (v_item.planning_context_json #> '{w11,composer_draft}')->>'free_selection_version' = 'COMPOSER_FREE_SELECTION_V1'
    and not ugerod_private.composer_free_release_enabled_v1() then
    raise exception 'COMPOSER_FREE_SELECTION_DISABLED' using errcode='55000';
  end if;
$new$)
  ) as patches(routine, source_hash, target_hash, old_body, new_body) loop
    old_def := pg_get_functiondef(patch.routine);
    if md5(old_def) is distinct from patch.source_hash then
      raise exception 'Unexpected Composer release source for %', patch.routine;
    end if;
    select to_jsonb(p)-'prosrc' into strict metadata from pg_proc p where p.oid=patch.routine;
    new_def := replace(old_def, patch.old_body, patch.new_body);
    if md5(new_def) is distinct from patch.target_hash then
      raise exception 'Ambiguous Composer release patch for %', patch.routine;
    end if;
    execute new_def;
    if (select to_jsonb(p)-'prosrc' from pg_proc p where p.oid=patch.routine) is distinct from metadata
      or pg_get_functiondef(patch.routine) is distinct from new_def then
      raise exception 'Composer routine metadata or definition changed for %', patch.routine;
    end if;
  end loop;
end $lot1_rpc_gate$;
