-- DEV only: fjjhzzwupjhcasoyerym. One transaction. Never apply automatically.
set local lock_timeout='1500ms';
set local statement_timeout='10s';
do $library_preflight$
begin
 if to_regclass('ugerod_private.catalogue_v23_release_function_backups') is null
 or (select count(*) from public.exercises where catalogue_v23_managed and id=any(array['EX601','EX602','EX603','EX604','EX605','EX606','EX607','EX608','EX609','EX610','EX611','EX612','EX613','EX614','EX615','EX616','EX617','EX618','EX619','EX620','EX621','EX622','EX623','EX624','EX625','EX626','EX627','EX628','EX629','EX630','EX631','EX632','EX633','EX634','EX635','EX636','EX637','EX638','EX639','EX640','EX641','EX642','EX643','EX644','EX645','EX646','EX647','EX648','EX649','EX650','EX651','EX652','EX653','EX654','EX655','EX656','EX657','EX658','EX659','EX660','EX661','EX662','EX663','EX664','EX665','EX666','EX667','EX668','EX669','EX670','EX671','EX672','EX673','EX674','EX675','EX676','EX677','EX678','EX679','EX680','EX681','EX682','EX683']::text[]))<>83
 or (select count(*) from public.exercises where catalogue_v23_managed)<>83
 or (select count(*) from public.routine_catalogue_exercises where id=any(array['RTN_COBRA_STRETCH','RTN_FOAM_ROLLING_UPPER_BACK','RTN_NINETY_NINETY_HIP_STRETCH','RTN_STANDING_HAMSTRING_STRETCH','RTN_THORACIC_EXTENSIONS']::text[]))<>5
 or exists(select 1 from public.exercises where catalogue_v23_managed and (manual_selectable or coach_selectable or cardinality(usable_for)<>0))
 or exists(select 1 from public.routine_catalogue_exercises where id=any(array['RTN_COBRA_STRETCH','RTN_FOAM_ROLLING_UPPER_BACK','RTN_NINETY_NINETY_HIP_STRETCH','RTN_STANDING_HAMSTRING_STRETCH','RTN_THORACIC_EXTENSIONS']::text[]) and manual_selectable)
 or catalogue_v22.active_at()
 then raise exception 'Le contrat bibliotheque seule DEV a change'; end if;
 if exists(select 1 from ugerod_private.catalogue_v23_release_function_backups b
 where to_regprocedure(b.signature) is null or md5(pg_get_functiondef(to_regprocedure(b.signature))) is distinct from b.installed_hash)
 then raise exception 'Les fonctions du lot ont change'; end if;
end $library_preflight$;
-- Open consultation only. Keep the 83/5 exact IDs out of authoring and coach.
update public.exercises set library_visible=true where catalogue_v23_managed and id=any(array['EX601','EX602','EX603','EX604','EX605','EX606','EX607','EX608','EX609','EX610','EX611','EX612','EX613','EX614','EX615','EX616','EX617','EX618','EX619','EX620','EX621','EX622','EX623','EX624','EX625','EX626','EX627','EX628','EX629','EX630','EX631','EX632','EX633','EX634','EX635','EX636','EX637','EX638','EX639','EX640','EX641','EX642','EX643','EX644','EX645','EX646','EX647','EX648','EX649','EX650','EX651','EX652','EX653','EX654','EX655','EX656','EX657','EX658','EX659','EX660','EX661','EX662','EX663','EX664','EX665','EX666','EX667','EX668','EX669','EX670','EX671','EX672','EX673','EX674','EX675','EX676','EX677','EX678','EX679','EX680','EX681','EX682','EX683']::text[]) and not library_visible;
update public.routine_catalogue_exercises set library_visible=true where id=any(array['RTN_COBRA_STRETCH','RTN_FOAM_ROLLING_UPPER_BACK','RTN_NINETY_NINETY_HIP_STRETCH','RTN_STANDING_HAMSTRING_STRETCH','RTN_THORACIC_EXTENSIONS']::text[]) and not library_visible;
do $library_open$
begin
 if (select count(*) from public.exercise_library_v23)<>443 or (select count(*) from public.routine_library_v23)<>47
 or (select count(*) from public.exercise_manual_v23)<>360 or (select count(*) from public.exercise_coach_v23)<>360
 or (select count(*) from public.routine_manual_v23)<>42 then raise exception 'Ouverture bibliotheque seule invalide'; end if;
end $library_open$;
