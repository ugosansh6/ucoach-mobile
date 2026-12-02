BEGIN;

DO $qa$
DECLARE
  owner_id uuid := '00000000-0000-4000-8000-000000000752';
  other_id uuid := '00000000-0000-4000-8000-000000000753';
  core_id uuid;
  archived_id uuid;
  foreign_id uuid;
  dose jsonb := '[{"name":"Libre","exercise_id":null,"sets":1,"reps":5}]';
  totals jsonb;
BEGIN
  INSERT INTO auth.users(id, instance_id, aud, role, email, created_at, updated_at)
  VALUES (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'qa-routine-regularity-a@example.invalid', now(), now()),
         (other_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'qa-routine-regularity-b@example.invalid', now(), now());

  PERFORM set_config('request.jwt.claim.sub', other_id::text, true);
  PERFORM set_config('role', 'authenticated', true);
  INSERT INTO public.user_routines(name, category, planned_minutes, exercises)
  VALUES ('QA other account', 'CORE', 10, dose) RETURNING id INTO foreign_id;
  INSERT INTO public.user_routine_realizations(routine_id, local_date) VALUES (foreign_id, DATE '2026-11-30');

  PERFORM set_config('request.jwt.claim.sub', owner_id::text, true);
  INSERT INTO public.user_routines(name, category, planned_minutes, exercises)
  VALUES ('QA gainage', 'CORE', 10, dose) RETURNING id INTO core_id;
  INSERT INTO public.user_routines(name, category, planned_minutes, exercises)
  VALUES ('QA à archiver', 'PHYSIO', 10, dose) RETURNING id INTO archived_id;
  INSERT INTO public.user_routines(name, category, planned_minutes, exercises)
  VALUES ('QA jamais validée', 'MOBILITY', 10, dose);

  INSERT INTO public.user_routine_realizations(routine_id, local_date)
  VALUES (core_id, DATE '2026-11-30'), (core_id, DATE '2026-11-30'), (archived_id, DATE '2026-11-30'),
         (core_id, DATE '2026-12-06'), (archived_id, DATE '2026-11-29'), (core_id, DATE '2026-12-07')
  ON CONFLICT (user_id, routine_id, local_date) DO NOTHING;
  UPDATE public.user_routines SET archived_at = now() WHERE id = archived_id;

  SELECT jsonb_build_array(count(*), count(DISTINCT a.local_date), count(r.category),
           count(*) FILTER (WHERE a.local_date = DATE '2026-11-30'),
           count(*) FILTER (WHERE r.category = 'CORE'), count(*) FILTER (WHERE r.archived_at IS NOT NULL))
    INTO totals
    FROM public.user_routine_realizations a
    LEFT JOIN public.user_routines r ON (a.user_id, a.routine_id) = (r.user_id, r.id)
    WHERE a.local_date BETWEEN DATE '2026-11-30' AND DATE '2026-12-06';
  IF totals IS DISTINCT FROM '[3,2,3,2,2,1]'::jsonb THEN
    RAISE EXCEPTION 'Unexpected weekly totals or ownership leak: %', totals;
  END IF;

  IF (SELECT count(*) FROM public.user_routine_realizations
      WHERE local_date BETWEEN DATE '2026-11-23' AND DATE '2026-11-29' AND routine_id = archived_id) <> 1 THEN
    RAISE EXCEPTION 'Missing archived realization from prior week';
  END IF;
END $qa$;

SELECT 'PASS weekly totals, distinct days, duplicate suppression, categories, prior archived realization and RLS' AS result;
ROLLBACK;
