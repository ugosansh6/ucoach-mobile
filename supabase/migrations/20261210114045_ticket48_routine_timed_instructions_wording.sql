-- #48 — Ajustements rédactionnels approuvés par le PO.
-- Correctif à intégrer par Codex dans une nouvelle migration versionnée,
-- après coordination avec son chantier DEV. Ne pas modifier une migration appliquée.
-- Ne modifie que instructions sur deux fiches existantes ; aucune dose ni aucun gate.
-- Réexécution sans effet si les deux textes sont déjà conformes.
DO $cat48_routine_wording$
DECLARE
    r record;
    v_current text;
    v_changes integer := 0;
BEGIN
    FOR r IN
        SELECT * FROM (VALUES
            ('RTN_QUAD_SET',
             $old$1. Allonge-toi, la jambe étendue et soutenue.
2. Contracte l’avant de la cuisse en appuyant doucement l’arrière du genou vers le support.
3. Relâche la cuisse en gardant la jambe posée.$old$,
             $new$1. Allonge-toi, la jambe étendue et soutenue.
2. Contracte l’avant de la cuisse en appuyant doucement l’arrière du genou vers le support.
3. Maintiens la contraction pendant la durée indiquée.
4. Relâche la cuisse en gardant la jambe posée.$new$),
            ('RTN_SUPPORTED_SINGLE_LEG_BALANCE',
             $old$1. Place-toi debout à côté d’un appui stable et pose une main dessus.
2. Transfère ton poids sur une jambe et décolle l’autre pied du sol en gardant le buste droit.
3. Repose le pied en gardant l’appui à portée de main.$old$,
             $new$1. Place-toi debout à côté d’un appui stable et pose une main dessus.
2. Transfère ton poids sur une jambe et décolle l’autre pied du sol en gardant le buste droit.
3. Maintiens ton équilibre pendant la durée indiquée.
4. Repose doucement le pied.$new$)
        ) AS t(id, expected_text, revised_text)
        ORDER BY id
    LOOP
        SELECT instructions INTO STRICT v_current
        FROM public.routine_catalogue_exercises
        WHERE id = r.id
        FOR UPDATE;

        IF v_current IS NOT DISTINCT FROM r.revised_text THEN
            CONTINUE;
        END IF;
        IF v_current IS DISTINCT FROM r.expected_text THEN
            RAISE EXCEPTION 'CAT48: texte concurrent ou inattendu pour %, vérifier avant intégration', r.id;
        END IF;

        UPDATE public.routine_catalogue_exercises
        SET instructions = r.revised_text
        WHERE id = r.id;
        v_changes := v_changes + 1;
    END LOOP;
    RAISE NOTICE 'CAT48 : % consigne(s) ajustée(s)', v_changes;
END;
$cat48_routine_wording$;
