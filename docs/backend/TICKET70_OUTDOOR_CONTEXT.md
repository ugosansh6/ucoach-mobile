# Contexte extérieur et exclusion de la course

Le ticket #70 couvre Aujourd’hui → Préparation, le Composer de Ma semaine et leurs séances générées. La validation du panneau enregistre le lieu, le terrain applicable et l’autorisation de courir pour la séance. La piste d’athlétisme fournit automatiquement le terrain Piste et la plage fournit le terrain Sable. Le matériel reste déclaré dans l’étape dédiée.

## Contrat et points d’application

- L’audit du référentiel DEV a examiné les 443 exercices sportifs, dont 23 classés dans la famille ou le pattern Locomotion, et les intitulés des 47 exercices de routines. La course correspond à EX312 (Shuttle Run), EX313 (Course) et EX512 (Course sur tapis). Le pas chassé, la marche, le Bear Crawl et les déplacements en équilibre gardent leur éligibilité.
- La génération Outdoor transmet le choix aux producteurs C2/C4 via un paramètre transactionnel restauré à la sortie du planificateur. C2 applique l’exclusion avant son premier classement. L’éligibilité Outdoor et les sélections de préparation la reprennent. Le compilateur de course conserve son contrat initial.
- Le contexte persiste à la création de la séance, y compris via le Plan B. Les remplacements, Undo, l’adaptation et les replis WOD utilisent leurs listes d’exclusions existantes. Deux contrôles à l’écriture couvrent le plan JSON et ses exercices persistés. Ils vérifient uniquement la contrainte de course d’une séance Outdoor active.
- Ma semaine applique ce choix à son catalogue de sélection et contrôle l’aperçu, la sauvegarde et la compilation Jour J. La compilation peut refuser une composition incompatible en conservant le brouillon. Une séance automatiquement générée sous un autre réglage passe par le parcours existant de remplacement explicite.
- L’Edge Function `environment-session-handler` transmet déjà `p_running_allowed`. Le handler du Plan B passe par `change_workout_session_plan_fast_v3`, qui appelle l’autorité Outdoor pour cet environnement. Les signatures des RPC et les fichiers Edge sont conservés.

## Recette reproductible

Le script [ticket70_outdoor_running_rollback.sql](../../supabase/qa/ticket70_outdoor_running_rollback.sql) génère des profils fictifs et lit les IDs des exercices effectivement persistés. Les fixtures sont annulées dans un sous-bloc puis leur absence est contrôlée dans `auth.users`, `profiles`, `workout_sessions` et les éléments de Ma semaine. La transaction extérieure se termine par `ROLLBACK`.

```sh
psql -X -v ON_ERROR_STOP=1 -f supabase/qa/ticket70_outdoor_running_rollback.sql
PGOPTIONS='-c ugerod.qa_ticket70=park-30,week-day-j' psql -X -v ON_ERROR_STOP=1 \
  -f supabase/qa/ticket70_outdoor_running_rollback.sql
```

Utiliser une connexion PostgreSQL à une copie isolée ou à DEV. Les tests de la CI Web couvrent les interactions du panneau en clair et sombre, la parité des IDs JavaScript/SQL et le transport Jour J. Le script SQL intégral est exécuté séparément pour conserver la recette sur une base qualifiée.

## Résultats Supabase DEV

La migration [20261215163750](../../supabase/migrations/20261215163750_ticket70_outdoor_running_constraint.sql) est enregistrée en DEV. Les contrôles suivants ont été rejoués après l’application du correctif #71.

| Séance | Format | Course | Exercices persistés | Temps SQL |
| --- | --- | --- | --- | ---: |
| Parc, bitume, 30 min, poids du corps | Conditioning | Désactivée | 5, dont EX144 et EX314 | 2 122 ms |
| Piste, 45 min, poids du corps | Conditioning + WOD | Désactivée | 10, dont EX144, EX314 et EX539 | 2 949 ms |
| Plage, sable, 60 min, poids du corps | Conditioning + Tabata | Désactivée | 8, dont EX315 et EX316 au Tabata | 1 499 ms |
| Street workout, bitume, 45 min, matériel déclaré | Conditioning + Gym | Désactivée | 8, dont EX411 au Skill | 1 568 ms |
| Forêt, sentier, 60 min, matériel déclaré | Conditioning + WOD | Désactivée | 12, dont EX314, EX418 et EX319 | 5 186 ms |
| Montagne, sentier, 45 min, matériel déclaré | Conditioning + WOD multizone | Désactivée | 10, dont EX112, EX138 et EX318 | 4 292 ms |
| Piste, 45 min, poids du corps | Conditioning | Autorisée | 5, dont EX313 dans le Conditioning | 1 795 ms |

Avant le classement, le pool témoin contenait EX312 et EX313. Le même pool sous restriction a exclu les trois IDs de course et conservé l’éligibilité d’EX151 et d’EX442. Le parcours de remplacement a rejeté EX312 et enregistré EX149. Le Plan B a enregistré sept exercices compatibles et la reprise a retrouvé la séance attendue. Les deux écritures forcées ont été rejetées.

Ma semaine a rejeté une course dans l’aperçu, à la sauvegarde et au Jour J, y compris pour un brouillon historique. Le Jour J compatible a conservé le contexte sans course et enregistré EX087, EX158, EX033 et EX006. Les générations Maison, Box et Salle ont chacune produit des exercices persistés.

Le registre confirme les deux protections à l’écriture. Après la recette, le contrôle d’empreinte des 443 exercices est identique à la référence et les vues manuelle et coach comptent chacune 360 exercices. Aucun compte de qualification ne subsiste. Les durées ci-dessus correspondent aux appels SQL de recette sur DEV. La recette tactile sur iPhone reste à réaliser.

## Revenir à la version précédente

La migration est atomique et ne modifie aucune ligne du catalogue ou de l’historique à l’installation. Avant une restauration, reprendre les définitions `pg_get_functiondef` capturées sur la cible juste avant l’application. Une migration corrective restaure ces définitions et retire les deux triggers `ticket70_guard_outdoor_running_session` et `ticket70_guard_outdoor_running_exercise` dans une même transaction. Le Web revient via un revert publié sur la branche DEV. Les séances déjà générées conservent leur réglage enregistré. Aucun déploiement Edge n’est nécessaire pour ce retour arrière.

[Ticket #70](https://github.com/ugosansh6/ucoach-mobile/issues/70)
