# V2.2 — Diagnostic initial de performance DEV

Lecture seule, 7 décembre 2026. `pg_stat_statements.track=top`, `track_functions=none` au moment de la lecture ; statistiques cumulées disponibles depuis reset pg_stat_statements du 7 novembre. Les compteurs de fonctions sont des mesures historiques collectées antérieurement ; les fenêtres ne sont pas prouvées identiques. Les temps inclusifs imbriqués ne doivent pas être additionnés. Les entrées SQL contenant des noms de fonctions peuvent être des tests composites : pas de mesure isolée ni de p95 produit.

## Observations

| Requête contenant C4 | Appels | Moyenne ms | Max ms |
|---|---:|---:|---:|
| Groupe A | 11 | 24031.4 | 36004.7 |
| Groupe B | 30 | 8751.4 | 18521.2 |
| Groupe C | 3 | 24213.4 | 28598.5 |
| Exécution isolée dans les stats | 1 | 48033.6 | 48033.6 |

Le groupe A cumule 607212 blocs temporaires écrits, groupe B 418990. Vérifier plans et débordements de tri/hachage, sans changer work_mem globalement.

| Fonction | Appels | Temps inclusif cumulé ms | Temps propre cumulé ms |
|---|---:|---:|---:|
| c4_plan_full_session_v2 | 28 | 295314.1 | 129.4 |
| c4_expand_candidate_to_block_rules | 1258 | 160608.7 | 481.9 |
| c2_candidate_pool_v2 | 631 | 120164.0 | 3328.5 |
| c4_shared_composition_repair_pool_v1 | 521 | 104667.9 | 3394.7 |
| pi_exercise_directives | 17948 | 42565.9 | 42565.9 |
| c4_apply_full_body_balance_v1 | 28 | 41989.1 | 18154.1 |
| exercise_equipment_compatible | 632750 | 41025.7 | 41025.7 |
| c2_weekly_coherence_from_snapshot_v1 | 159168 | 34573.1 | 34573.1 |
| exercise_safe_for_zones | 612635 | 7874.2 | 7874.2 |
| c3_unit_estimate | 43944 | 5934.2 | 3413.1 |

Le code SQL de c4_shared_composition_repair_pool_v1 et c4_apply_full_body_balance_v1 appelle le pool C2. Les statistiques donnent un signal de répétition coûteuse, pas le nombre par séance. Le PK de exercise_muscles couvre (exercise_id,muscle_id), index priority existant. Ne pas ajouter d'index sans EXPLAIN et preuve. Les données de catalogue sont petites ; les traitements répétés et intermédiaires sont les premiers suspects.

## Protocole à exécuter dans environnement de qualification isolé

- Instrumenter C1, C2, C3, C4 et le temps bout en bout client/Edge/DB, nombre d'appels et plans imbriqués. Aucun changement de configuration globale DEV. Utiliser un jeu synthétique reproductible et semences appariées.
- 4 environnements, 2 intentions/durées, profil débutant et confirmé ; inclure restrictions, historique, équipement, séances manuelles et régénération. Répéter à froid/chaud ; rapporter médiane, p95, max, erreurs, temps DB et réseau. Ne pas faire passer les tests composites pour une latence utilisateur.
- Comparer baseline au même commit/référentiel, puis profil enrichi en shadow, puis adaptations fonctionnelles. Conserver les mêmes objectifs et critères de qualité. Mesurer aussi la qualité des séances : disponibilité matériel, hard gates, durée, variété, équilibre, progression, exclusions et substitution. Un gain de temps qui supprime des règles n'est pas acceptable.
- Examiner en priorité la réutilisation des pools candidats par contexte complet (inventaire, exclusions, focus, zone, historique, état, semence, etc.), les appels directs de directives, le recalcul des réparations et les lectures répétées. Ne pas mettre en cache global des données utilisateur. Si cache local à la génération, invalidation sur chaque changement de contexte significatif.
- Critère de livraison : aucune dégradation mesurable de médiane/p95 à charge comparable, pas de baisse de qualité ou de régression de sécurité. Objectifs produit 15 s, 8 s, 5 s à distinguer de la performance constatée ; ne pas promettre un gain avant mesure.

Aucun benchmark end-to-end neuf réalisé, aucune modification durable, aucune remise à zéro des statistiques.
