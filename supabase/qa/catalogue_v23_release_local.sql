-- Translate the signed dossier into the real authorities in the test transaction.
-- The original fixture records expected policies and never changes historical rows.
update public.equipment e set catalogue_v23_managed=true
from pg_temp.v23_payload
cross join lateral jsonb_to_recordset(bundle->'equipment') new_equipment(id text)
where e.id=new_equipment.id;

update public.exercises e set library_visible=false,manual_selectable=false,coach_selectable=false,
  catalogue_v23_managed=true,
  continuous_cardio=i.source_number in (63,64,65)
from pg_temp.v23_items i where e.id=i.id;

update public.routine_catalogue_exercises r set library_visible=false,manual_selectable=false
from pg_temp.v23_items i where r.id=i.id;

create function pg_temp.v23_project_release()
returns integer language plpgsql set search_path = '' as $$
declare affected integer;
begin
  update public.exercises e set
    library_visible=i.library_open,manual_selectable=i.manual_open,
    coach_selectable=policy.enabled,
    usable_for=case when policy.enabled then
      case when e.continuous_cardio then array['CARDIO']::text[] else sport.usable_for end
      else array[]::text[] end,
    warmup_eligible=policy.enabled and sport.warmup,
    warmup_only=policy.enabled and sport.warmup_only,
    warmup_role=case when policy.enabled and sport.warmup then sport.warmup_role end,
    warmup_intensity=case when policy.enabled and sport.warmup then sport.warmup_intensity end,
    wod_role=case when policy.enabled then sport.wod_role else 'prep_only' end
  from pg_temp.v23_items i
  cross join lateral jsonb_to_record(i.item->'sport') sport(
    usable_for text[],warmup boolean,warmup_only boolean,warmup_role text,warmup_intensity smallint,
    wod_role text,coach_mode text
  )
  cross join lateral (select i.coach_open and (
    sport.coach_mode in ('CANDIDAT_APRES_RECETTE','WARMUP_APRES_RECETTE') or i.source_number in (63,64,65)
  ) enabled) policy
  where i.id=e.id and i.item->>'kind'='sport';
  get diagnostics affected=row_count;
  update public.routine_catalogue_exercises r
  set library_visible=i.library_open,manual_selectable=i.manual_open
  from pg_temp.v23_items i where r.id=i.id;
  return affected;
end $$;
