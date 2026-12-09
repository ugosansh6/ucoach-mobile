-- Ticket #48 : activer le référentiel musculaire V2.2 déjà installé.
-- La date réelle d'application préserve les lectures historiques.
-- Ne pas rejouer le rollback complet V2.2 : les fonctions ont évolué depuis.
DO $activate_v22$
DECLARE before_config jsonb; cutoff timestamptz:=statement_timestamp(); affected integer;
BEGIN
 SELECT config INTO STRICT before_config FROM public.session_engine_policy WHERE policy_key='c4-final-default' FOR UPDATE;
 IF md5(before_config::text)<>'09c4f6d30448183824aaf33882d5b1fc'
    OR before_config?'catalogue_muscles_v22' OR catalogue_v22.active_at() THEN
   RAISE EXCEPTION 'V2.2: politique de référence différente, activation interrompue';
 END IF;
 IF (SELECT count(*) FROM catalogue_v22.profiles)<>490
    OR (SELECT count(*) FROM catalogue_v22.associations)<>1513
    OR (SELECT array_agg(id ORDER BY id) FROM catalogue_v22.profiles WHERE review_status='BLOCKED_EXPLICIT') IS DISTINCT FROM ARRAY['EX555']
    OR (SELECT count(*) FROM public.exercises WHERE manual_selectable)<>360
    OR (SELECT count(*) FROM public.exercises WHERE coach_selectable)<>360 THEN
   RAISE EXCEPTION 'V2.2: référentiel ou périmètre de sélection différent';
 END IF;
 UPDATE public.session_engine_policy
 SET config=jsonb_set(config,'{catalogue_muscles_v22}',jsonb_build_object('enabled_from',cutoff),true)
 WHERE policy_key='c4-final-default';
 GET DIAGNOSTICS affected=ROW_COUNT;
 IF affected<>1 OR NOT catalogue_v22.active_at(cutoff)
    OR catalogue_v22.active_at(cutoff-interval '1 microsecond')
    OR (SELECT config-'catalogue_muscles_v22' FROM public.session_engine_policy WHERE policy_key='c4-final-default') IS DISTINCT FROM before_config
    OR (SELECT count(*) FROM public.exercises e WHERE EXISTS(SELECT 1 FROM public.catalogue_exercise_muscles_v22(e.id,false)))<>443
    OR (SELECT count(*) FROM catalogue_v22.profiles p WHERE p.routine_exercise_id IS NOT NULL AND EXISTS(SELECT 1 FROM public.catalogue_exercise_muscles_v22(p.id,true)))<>47 THEN
   RAISE EXCEPTION 'V2.2: contrôle atomique post-activation en échec';
 END IF;
END;
$activate_v22$;
