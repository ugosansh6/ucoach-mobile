-- #48 — Sondage relationnel DEV 10/12/2026, jamais une migration.
-- Baseline exacte 356 relations. Défauts de colonnes employés seulement dans le test.
-- Toute mutation est annulée. Pas d'utilisateur ou séance persisté.
BEGIN;
DO $qa$
DECLARE
 v_user uuid:=gen_random_uuid();
 v_before jsonb;
 v_after jsonb;
 v_n integer;
 v_hash text;
BEGIN
 SELECT count(*),md5(string_agg(to_jsonb(v)::text,E'\n' order by exercise_id,target_exercise_id,variant_type)) INTO v_n,v_hash FROM public.exercise_variants v;
 IF v_n<>356 OR v_hash<>'d7947461a650389db2daf6898b942254' THEN RAISE EXCEPTION 'baseline changed'; END IF;
 v_before:=public.w5_mastery_next_variant_v1(v_user,'EX683',NULL,'{}'::text[],'[]'::jsonb,3,CURRENT_DATE);
 INSERT INTO public.exercise_variants(exercise_id,target_exercise_id,variant_type) VALUES
 ('EX601','EX062','equivalent'),
 ('EX604','EX071','equivalent'),
 ('EX615','EX515','equivalent'),
 ('EX628','EX131','equivalent'),
 ('EX633','GYM014','equivalent'),
 ('EX659','EX131','equivalent'),
 ('EX603','EX009','regression'),
 ('EX670','EX009','regression'),
 ('EX624','EX071','progression'),
 ('EX683','EX033','progression');
 IF (SELECT count(*) FROM public.exercise_variants)<>366 THEN RAISE EXCEPTION 'unexpected relation count'; END IF;
 IF (SELECT count(*) FROM public.exercise_coach_v23)<>360 OR (SELECT count(*) FROM public.exercise_manual_v23)<>360 OR (SELECT count(*) FROM public.routine_manual_v23)<>42 THEN RAISE EXCEPTION 'gate changed'; END IF;
 v_after:=public.w5_mastery_next_variant_v1(v_user,'EX683',NULL,'{}'::text[],'[]'::jsonb,3,CURRENT_DATE);
 IF v_after#>>'{preferred_progression,exercise_id}' IS DISTINCT FROM 'EX033' THEN RAISE EXCEPTION 'expected W5 progression missing'; END IF;
 IF coalesce((v_after->>'should_prioritize_progression')::boolean,false) THEN RAISE EXCEPTION 'progression prioritized without evidence'; END IF;
 CREATE TEMP TABLE cat48_relation_probe ON COMMIT DROP AS SELECT v_before#>>'{preferred_progression,exercise_id}' AS before_target,v_after#>>'{preferred_progression,exercise_id}' AS after_target,v_after#>>'{mastery,mastery_state}' AS mastery_state,v_after->>'should_prioritize_progression' AS prioritize, v_n AS baseline_count,366 AS simulated_count;
END $qa$;
SELECT * FROM cat48_relation_probe;
ROLLBACK;
SELECT count(*) n,md5(string_agg(to_jsonb(v)::text,E'\n' order by exercise_id,target_exercise_id,variant_type)) fingerprint FROM public.exercise_variants v;
