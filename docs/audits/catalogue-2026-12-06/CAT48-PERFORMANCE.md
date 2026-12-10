# #48 · Performance de génération

## Protocole

Les mesures du 10 décembre 2026 portent sur les fonctions de génération PostgreSQL 17.12. La copie isolée charge le catalogue V2.3 et les derniers contrats V2.2. La référence et le candidat contiennent le même lot FLOW-01 B. Le candidat ajoute `20261210014523` et `20261210014650`. Les sept scénarios, les profils synthétiques, les inventaires, la date d’ancrage et les graines sont identiques. Chaque série comprend un passage d’échauffement suivi de sept passages mesurés. L’ordre est candidat, référence, candidat, référence. Les empreintes vérifiées par le runner sont identiques avant et après `ROLLBACK`. [Mesures par passage](cat48-performance-evidence.json)

## Résultats avant et après FLOW-02

Les durées sont en millisecondes. Le p95 utilise une interpolation continue entre les mesures observées. La Salle agrège quatre scénarios et les autres lieux un scénario chacun.

| Lieu | Mesures par version | Médiane avant → après | p95 avant → après | Maximum avant → après |
| --- | ---: | ---: | ---: | ---: |
| Maison | 14 | 5 630 → 4 169 | 6 597 → 4 415 | 6 677 → 4 436 |
| Box | 14 | 3 270 → 1 841 | 4 275 → 2 073 | 4 304 → 2 077 |
| Salle | 56 | 780 → 801 | 1 269 → 1 266 | 1 339 → 1 361 |
| Extérieur | 14 | 617 → 626 | 733 → 760 | 752 → 786 |

Les 98 générations mesurées par version sont `READY`. Pour les mêmes entrées et graines, la comparaison retrouve les mêmes exercices, prescriptions, statuts, vérifications de matériel et de sécurité et indicateurs Full Body. Chaque série sélectionne sept nouvelles fiches distinctes sur les quatre scénarios Salle. EX601, EX607, EX609, EX611, EX630 et EX653 se trouvent dans le renforcement et EX646 dans le cardio. Maison, Box et Extérieur font appel aux fiches historiques de cette matrice. [Définition des sept cas](../../../supabase/qa/catalogue_v23_stabilisation_bench_local.sql)

## Diagnostic du p95

La première comparaison du lot B donnait 3 966 à 4 520 ms à la Maison avec trois mesures par version. Avec trois valeurs, le p95 se trouve à 90 % de l’intervalle entre l’avant-dernière et la dernière valeur. Sur deux nouvelles séries de contrôle sans changement de code, il passe déjà de 3 947 à 4 742 ms à la Maison et de 1 704 à 2 395 ms en Box. Les deux références appariées suivantes avec les mêmes définitions montent de 4 886 à 6 640 ms à la Maison. Cette amplitude empêche d’attribuer la hausse du premier essai au code du lot B.

Dans les séries appariées, les appels aux filtres matériel, zones et cohérence hebdomadaire, au pool C2, à la réparation C4 et aux directives demeurent identiques. Le contrôle de lieu est appelé 17 472 fois dans une série complète, échauffements et contrôles compris. Son temps propre passe de 281–297 ms sur les deux références à 384–394 ms sur les deux candidats. Le coût supplémentaire de ce contrôle est mesurable sur la série. Il reste bien inférieur à la variabilité des durées observées. À volume d’appels constant, le seul filtre matériel varie de 4 977 à 6 872 ms de temps propre sur l’ensemble de la transaction. La limitation CPU relevée ne suit pas les séries les plus lentes. Ces compteurs agrégés ne permettent pas d’attribuer la variance résiduelle à une requête ou à une attente précise.

Un essai séparé isole un coût réel sur le moteur de référence. Sur quatre passages par scénario, la désactivation du JIT pour la connexion de test fait passer le p95 Maison de 4 695 à 3 832 ms et le p95 Box de 2 159 à 1 557 ms, avec des sorties identiques. Une trace PostgreSQL de deux générations Maison localise encore des compilations dans les requêtes de couverture du matériel (`program_coach_equipment_opportunity_shadow_v1_base`, 299 à 397 ms de temps JIT par plan) et de préparation (`c4_warmup_candidate_for_target_v1`, 99 à 153 ms par plan). Les compteurs de compilation peuvent inclure des workers parallèles. Ce diagnostic établit une source de coût sur la référence locale. La part du JIT dans la hausse du premier essai et dans la latence DEV reste à mesurer. Le réglage du moteur livré conserve les optimisations JIT ciblées de la V2.2.

Les mesures ne montrent pas de ralentissement systématique du moteur. Le p95 Extérieur augmente de 27 ms et la médiane Salle de 21 ms sur cette copie. L’ampleur des écarts entre exécutions identiques empêche de conclure à un effet reproductible comme de garantir la non-régression de la latence perçue. Avant ouverture, mesurer le même parcours côté RPC, Edge et application à charge comparable, avec des entrées identiques et assez de passages pour observer le p95. L’appareil physique complète cette mesure lors de la recette du Product Owner.

## Mesures PostgreSQL en DEV

Les mesures du jour de l’application des quatre premières migrations utilisent six passages par lieu et version, après échauffement. Les 24 plans appariés gardent les mêmes exercices, prescriptions et résultats de contrôle. Le contrôle final cible la Salle, où intervient la correction de durée. Il réutilise le même profil synthétique, les mêmes graines, la même date, le même matériel et une séance Full Body de 50 minutes. Le compte de recette est annulé dans la transaction et sa disparition a été confirmée en lecture seule.

| Série DEV | Passages mesurés | Médiane (s) | p95 (s) | Maximum (s) |
| --- | ---: | ---: | ---: | ---: |
| Maison après les quatre migrations | 6 | 7,598 | 8,021 | 8,042 |
| Box après les quatre migrations | 6 | 2,478 | 2,748 | 2,827 |
| Salle après les quatre migrations | 6 | 2,339 | 2,549 | 2,598 |
| Extérieur après les quatre migrations | 6 | 0,916 | 0,950 | 0,954 |
| Salle après les trois migrations complémentaires | 6 | 2,405 | 2,688 | 2,735 |

Les six plans Salle du contrôle final sont identiques à leur référence, y compris les prescriptions et le résultat Full Body. Avec les sélections V2.3 fermées, les dix mouvements de chaque plan sont historiques et satisfont les contrôles de lieu et de matériel. Les durées, dans l’ordre des graines 1 à 6, sont 2,431, 2,358, 2,311, 2,379, 2,549 et 2,735 s. La médiane augmente de 66 ms et le p95 de 139 ms, soit 5,5 % pour ce dernier. Six mesures sur une instance partagée ne permettent pas d’attribuer cet écart à la correction. La latence Edge et la latence perçue sur iPhone restent à relever sur un parcours authentifié.

## Rejouer

Utiliser le fixture PostgreSQL `ugerod_v22_fixture_resolved` via son socket Unix. Charger les définitions de référence de DEV et le lot FLOW-01 B dans le fichier de définitions de la copie. Le runner installe les données V2.3 dans la transaction de qualification. Alterner les exécutions avec et sans les deux arguments `--post-catalogue-sql`, sans autre test SQL sur la même instance pendant la mesure.

```bash
python scripts/qa-catalogue-v23.py --socket "$socket_recette" --port "$port_recette" \
  --mode stabilized --targeted --reps 7 --anchor 2026-12-10 \
  --runtime-definitions "$definitions_recette" \
  --post-catalogue-sql supabase/migrations/20261210102908_ticket48_flow02_declared_catalogue_venues.sql \
  --post-catalogue-sql supabase/migrations/20261210102921_ticket48_flow02_runtime_physical_constraints.sql \
  --output "$resultat_recette"
```
