-- #48: DEV checks after ticket48_deck_progressive_side_accounting.
-- Synthetic candidates only, no session creation or user data mutations.
DO $qa$
DECLARE
  m text; scope text; mins int; variant text;
  c jsonb; f jsonb; params jsonb; x jsonb; u jsonb; draw jsonb; p jsonb;
  expected numeric; actual numeric; count_steps numeric; each_reps numeric; mult numeric; rate numeric;
  checked int:=0; progression int:=0; decks int:=0;
BEGIN
  FOR m IN SELECT unnest(ARRAY['DECK','LADDER','COUPLET','PYRAMID','PROGRESSIVE_INTERVAL']) LOOP
    FOR scope IN SELECT unnest(ARRAY['total','per_side','missing']) LOOP
      FOR mins IN SELECT unnest(ARRAY[8,20,30]) LOOP
        variant:=case when m='COUPLET' then 'DESCENDING_COUPLET' when m='PROGRESSIVE_INTERVAL' then 'DEATH_BY_COUPLET' else '' end;
        p:='{"reps_min":6,"reps_max":6,"mechanic_overlay":{"start_reps":3,"increment_reps":1,"base_reps":3}}'::jsonb;
        IF scope<>'missing' THEN p:=p||jsonb_build_object('reps_semantics',scope); END IF;
        c:=jsonb_build_object('mechanic',m,'variant_key',variant,'exercises',jsonb_build_array(
          jsonb_build_object('exercise_id','EX043','name','Pistol','prescription',p),
          jsonb_build_object('exercise_id','EX009','name','Push-up','prescription','{"reps_min":10,"reps_max":10,"reps_semantics":"total","mechanic_overlay":{"start_reps":4,"increment_reps":1,"base_reps":4}}'::jsonb)
        )||case when m='DECK' then '[{"exercise_id":"EX081","name":"Dead Bug","prescription":{"reps_min":8,"reps_max":8,"reps_semantics":"total"}},{"exercise_id":"EX144","name":"Sprawl","prescription":{"reps_min":8,"reps_max":8,"reps_semantics":"total"}}]'::jsonb else '[]'::jsonb end);
        f:=public.c4_finalize_candidate(c,'{}',60,mins);
        params:=f#>'{c4_final,mechanic_json,parameters}';
        IF m='DECK' THEN
          IF scope='per_side' AND f#>>'{exercises,0,prescription,reps_semantics}' IS DISTINCT FROM 'total' THEN RAISE EXCEPTION 'Deck scope mismatch'; END IF;
          IF coalesce((params->>'cards')::int,0)>0 THEN
            draw:=public.c4_build_deck_plan_v2('00000000-0000-4000-8000-000000000048'::uuid,(params->>'cards')::int,array[95,95,95,95]::numeric[]);
            IF NOT (draw->>'safe')::boolean THEN RAISE EXCEPTION 'Unsafe synthetic draw'; END IF;
            SELECT sum((z->>'reps')::numeric) INTO expected FROM jsonb_array_elements(draw->'deck_order') z;
            f:=jsonb_set(f,'{c4_final,mechanic_json,parameters,deck_suit_reps}',draw->'suit_reps',true);
            actual:=(public.c4_candidate_workload_projection_v1(f,'c3-sim-default')->>'total_reps')::numeric;
            IF actual IS DISTINCT FROM expected THEN RAISE EXCEPTION 'Deck physical count mismatch % % % %',scope,mins,actual,expected; END IF;
            decks:=decks+1;
          END IF;
        ELSE
          expected:=0;
          FOR x IN SELECT value FROM jsonb_array_elements(f->'exercises') LOOP
            p:=x->'prescription';
            u:=public.c3_unit_estimate(x->>'exercise_id',p,'c3-sim-default');
            rate:=(u->>'estimated_active_work_seconds')::numeric/(u->>'reps_total')::numeric;
            mult:=case when p->>'reps_semantics'='per_side' then 2 else 1 end;
            IF m='PYRAMID' THEN each_reps:=(params->>'cycles')::numeric*9*(p#>>'{mechanic_overlay,base_reps}')::numeric;
            ELSE
              count_steps:=coalesce((params->>'rungs')::numeric,(params->>'expected_stage')::numeric,0);
              each_reps:=count_steps*(p#>>'{mechanic_overlay,start_reps}')::numeric+count_steps*(count_steps-1)/2*(p#>>'{mechanic_overlay,increment_reps}')::numeric;
            END IF;
            expected:=expected+rate*mult*each_reps;
          END LOOP;
          actual:=(f#>>'{c4_final,predicted_volume,active_work_seconds}')::numeric;
          IF actual IS DISTINCT FROM round(expected,2) THEN RAISE EXCEPTION 'Progression effort mismatch % % % % %',m,scope,mins,actual,expected; END IF;
          progression:=progression+1;
        END IF;
        checked:=checked+1;
      END LOOP;
    END LOOP;
  END LOOP;
  IF checked<>45 OR progression<>36 THEN RAISE EXCEPTION 'Unexpected counts % %',checked,progression; END IF;
  IF decks=0 THEN RAISE EXCEPTION 'No materialized Deck draw checked'; END IF;
  RAISE NOTICE 'PASS % cases, % progression checks, % materialized Deck draws',checked,progression,decks;
END $qa$;
SELECT 'PASS 45 targeted finalizer cases and materialized Deck draws' AS result;
