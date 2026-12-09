-- Prefer an explicit shared target between equally suitable substitutes.
-- Keep explicit choices, variants, safety checks and the existing scores.
create type catalogue_v22.target_match as enum ('priority','primary','secondary','none');

create function catalogue_v22.selection_affinity(p_source text,p_candidate text)
returns catalogue_v22.target_match language sql stable set search_path = '' as $$
  select coalesce((
    select case
      when source.selection_target_ids && candidate.selection_target_ids then 'priority'
      when source.selection_target_ids && candidate.anatomical_primary_ids then 'primary'
      when exists(select 1 from catalogue_v22.associations a where a.profile_id=candidate.id
        and a.visual_role='secondary' and a.muscle_id=any(source.selection_target_ids)) then 'secondary'
      else 'none' end
    from catalogue_v22.profiles source cross join catalogue_v22.profiles candidate
    where source.exercise_id=p_source and candidate.exercise_id=p_candidate
      and source.review_status<>'BLOCKED_EXPLICIT' and candidate.review_status<>'BLOCKED_EXPLICIT'
  ),'none')::catalogue_v22.target_match
  where catalogue_v22.active_at();
$$;
revoke all on function catalogue_v22.selection_affinity(text,text) from public, anon;
grant execute on function catalogue_v22.selection_affinity(text,text) to authenticated, service_role;

do $v22_swaps$
declare
  consumer record;
  original text;
  updated text;
begin
  for consumer in select * from (values
    ('public.c4_non_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)','d907c9bcf37aef298cc5e3f19582742d'),
    ('public.c4_wod_swap_candidate_v3_base(uuid,uuid,text,text[],text)','c9cfa7c9b65d9158507c7a05d9b2607f'),
    ('public.gym_strength_swap_candidate_v1(uuid,uuid,text,text[],text)','5fc9067b2ed68e8fd849ec9cc25cab4e')
  ) as patches(signature,original_hash) loop
    original:=pg_get_functiondef(consumer.signature::regprocedure);
    if md5(original)<>consumer.original_hash then
      raise exception 'La définition de référence de % a changé',consumer.signature;
    end if;
    if consumer.signature like 'public.c4_non_wod%' then
      updated:=replace(original,'coalesce(e.selection_weight,0) desc,e.id',
        'coalesce(e.selection_weight,0) desc,catalogue_v22.selection_affinity(target.exercise_id,e.id),e.id');
    elsif consumer.signature like 'public.gym_strength%' then
      updated:=replace(original,$old$    coalesce(e.selection_weight,0) desc,
    e.id$old$,$new$    coalesce(e.selection_weight,0) desc,
    catalogue_v22.selection_affinity(target.exercise_id,e.id),
    e.id$new$);
    else
      updated:=replace(original,'v_best_score numeric:=-1e9;',
        'v_best_score numeric:=-1e9; v_best_affinity catalogue_v22.target_match;');
      updated:=replace(updated,'select cp.*,ne.technical_complexity as new_complexity,ne.name as new_name,',
        $new$select cp.*,ne.technical_complexity as new_complexity,ne.name as new_name,
           catalogue_v22.selection_affinity(target.exercise_id,cp.exercise_id) as target_affinity,$new$);
      updated:=replace(updated,'cp.candidate_score desc,cp.exercise_id',
        'cp.candidate_score desc,target_affinity,cp.exercise_id');
      updated:=replace(updated,'if v_score>v_best_score then',
        $new$if v_score>v_best_score or (v_score=v_best_score and r.target_affinity<v_best_affinity) then
      v_best_affinity:=r.target_affinity;$new$);
    end if;
    if updated=original then raise exception 'Point de remplacement absent dans %',consumer.signature; end if;
    execute updated;
    insert into ugerod_private.catalogue_v22_function_backups(signature,phase,original_sql,installed_hash)
      values (consumer.signature,'profils',original,md5(pg_get_functiondef(consumer.signature::regprocedure)));
  end loop;
end $v22_swaps$;
