-- Qualification V2.2. Function definitions only, with the exact deployed inputs
-- recorded for reversal. No catalogue or user rows are changed.
create schema if not exists ugerod_private;
create table if not exists ugerod_private.catalogue_v22_function_backups (
  signature text primary key,
  phase text not null,
  original_sql text not null,
  installed_hash text not null
);
revoke all on ugerod_private.catalogue_v22_function_backups from public, anon, authenticated;

do $v22_performance$
declare
  r record;
  original text;
  updated text;
  installed_hash text;
begin
  for r in select * from (values
    ('public.c2_candidate_pool_pre_p2b(uuid,text,integer,text,text,text,text[],jsonb,text,integer,text,integer)', 'c53d1ecef4f6732136cb4a0442105ce7'),
    ('public.c4_apply_full_body_balance_v1(uuid,jsonb,text,integer,text,text,text,text[],jsonb,integer,text,integer,text)', 'f4cf0edb1bcbe4c5e7a6fc167f8cf9a6'),
    ('public.c4_adapt_candidate_to_m2_contract_pre_m41(jsonb,uuid,text,integer,text,text,text,text[],jsonb,integer,text)', '620b3ecd74f3d552fc88439302e11d42'),
    ('public.pi_coaching_directives_pre_swap_feedback_v1(uuid,date,integer)', 'fb37fdfcea6fe7b4509a914b763a48ab')
  ) as patches(signature, original_hash) loop
    original := pg_get_functiondef(r.signature::regprocedure);
    select b.installed_hash into installed_hash
      from ugerod_private.catalogue_v22_function_backups b where b.signature=r.signature;
    if found then
      if md5(original) <> installed_hash then
        raise exception 'La définition de % a changé depuis la qualification V2.2',r.signature;
      end if;
      continue;
    end if;
    if md5(original) <> r.original_hash then
      raise exception 'La définition de référence de % a changé',r.signature;
    end if;

    if r.signature like 'public.c2_candidate_pool_pre_p2b(%' then
      -- The projected fit is used in the score and three JSON fields. The
      -- materialized result evaluates the same weekly fit once per candidate.
      updated := replace(original, '), fitted as (', '), fitted as materialized (');
    elsif r.signature like 'public.c4_apply_full_body_balance_v1(%' then
      -- A slot has the same excluded exercise group for every replacement in
      -- the pass. Recompute when the selected exercises change at the next pass.
      updated := replace(original, $old$    ), alternatives as ($old$, $new$    ), allowed_slots as materialized (
      select s.*, public.exercise_expand_functional_exclusions_v1(
        (select coalesce(array_agg(coalesce(ex->>'exercise_id',ex->>'id')),'{}'::text[])
         from jsonb_array_elements(v_candidate->'exercises') with ordinality z(ex,ord) where ord<>s.slot)
      ) as excluded_ids
      from slots s
    ), alternatives as ($new$);
      updated := replace(updated, 'from slots s cross join jsonb_array_elements(v_pool) cp',
                                  'from allowed_slots s cross join jsonb_array_elements(v_pool) cp');
      updated := replace(updated, $old$        and not (cp->>'exercise_id'=any(public.exercise_expand_functional_exclusions_v1(
          (select coalesce(array_agg(coalesce(ex->>'exercise_id',ex->>'id')),'{}'::text[])
           from jsonb_array_elements(v_candidate->'exercises') with ordinality z(ex,ord) where ord<>s.slot)
        )))$old$, $new$        and not (cp->>'exercise_id'=any(s.excluded_ids))$new$);
    elsif r.signature like 'public.c4_adapt_candidate_to_m2_contract_pre_m41(%' then
      -- Every original station in both passes uses the same medical,
      -- equipment, difficulty and WOD eligibility check.
      updated := replace(original, '  v_patterns text[]', $new$  v_eligible_original_ids text[];
  v_patterns text[]$new$);
      updated := replace(updated, $old$  select coalesce(jsonb_agg(x->>'exercise_id'),'[]'::jsonb)
  into v_incompatible_removed$old$, $new$  select coalesce(array_agg(hg.exercise_id),'{}'::text[])
  into v_eligible_original_ids
  from public.session_hard_gate_candidates(public.normalize_body_zone_ids(coalesce(p_zone_terms,'{}'::text[])),
    p_inventory,'WOD',p_max_complexity,p_max_difficulty) hg
  where hg.exercise_id=any(array(select x->>'exercise_id' from jsonb_array_elements(v_original) x));

  select coalesce(jsonb_agg(x->>'exercise_id'),'[]'::jsonb)
  into v_incompatible_removed$new$);
      updated := replace(updated, $old$where not exists(
      select 1 from public.session_hard_gate_candidates(public.normalize_body_zone_ids(coalesce(p_zone_terms,'{}'::text[])),p_inventory,'WOD',p_max_complexity,p_max_difficulty) hg
      where hg.exercise_id=e.id
    )$old$, $new$where not (e.id=any(v_eligible_original_ids))$new$);
      updated := replace(updated, $old$where exists(
        select 1 from public.session_hard_gate_candidates(public.normalize_body_zone_ids(coalesce(p_zone_terms,'{}'::text[])),p_inventory,'WOD',p_max_complexity,p_max_difficulty) hg
        where hg.exercise_id=e.id)$old$, $new$where e.id=any(v_eligible_original_ids)$new$);
      if (length(updated)-length(replace(updated,'public.session_hard_gate_candidates(','')))/length('public.session_hard_gate_candidates(') <> 1 then
        raise exception 'Un contrôle d’admissibilité est resté dans une passe de composition C4';
      end if;
    else
      -- The complete directives are already in the response. Derive hints and
      -- shortlists from these same ordered results, for the same user/date.
      updated := replace(original,
        'public.pi_pattern_directives(p_user_id,v_anchor,v_days) where',
        'jsonb_to_recordset(v_patterns) as p(movement_pattern text,directive text,confidence numeric) where');
      updated := replace(updated,
        'public.pi_exercise_directives(p_user_id,v_anchor,v_days) where',
        'jsonb_to_recordset(v_exercises) as e(exercise_id text,directive text,confidence numeric) where');
      updated := replace(updated,
        'select movement_pattern,priority_score from public.pi_pattern_directives(p_user_id,v_anchor,v_days)',
        'select movement_pattern,priority_score from jsonb_to_recordset(v_patterns) as p(movement_pattern text,directive text,priority_score numeric,confidence numeric)');
      updated := replace(updated,
        'select exercise_id,priority_score from public.pi_exercise_directives(p_user_id,v_anchor,v_days)',
        'select exercise_id,priority_score from jsonb_to_recordset(v_exercises) as e(exercise_id text,directive text,priority_score numeric)');
      if (length(updated)-length(replace(updated,'public.pi_pattern_directives(','')))/length('public.pi_pattern_directives(') <> 1
         or (length(updated)-length(replace(updated,'public.pi_exercise_directives(','')))/length('public.pi_exercise_directives(') <> 1 then
        raise exception 'Les listes de progression n’ont pas été mutualisées';
      end if;
    end if;
    if updated = original then raise exception 'Point de remplacement absent dans %',r.signature; end if;
    execute updated;
    insert into ugerod_private.catalogue_v22_function_backups(signature,phase,original_sql,installed_hash)
      values (r.signature,'performance',original,md5(pg_get_functiondef(r.signature::regprocedure)));
  end loop;
end $v22_performance$;
