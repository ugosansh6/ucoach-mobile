# V2.2 — Implémentation et recette isolée

Branche `qualification/catalogue-20261206`, PR #60. Référence `1ae059d022fea0c128f897b5390026491e8a94b1`. Relevé du 8 décembre 2026.

Le bilan de stabilisation documente la suite de ce relevé, dont la levée de la réserve EX574, la diversité Full Body et les nouveaux temps Maison. [Stabilisation V2.2](V22-STABILISATION.md)

## Référentiel

Les propositions du Product Council fournissent 402 profils et 1 253 associations. Le chargement prépare 360 profils sportifs et 42 profils de routines dans des références distinctes. Les groupes M17, M18 et M19 font partie de la recette. [Propositions fonctionnelles](v22-profils-musculaires-proposes.csv)

| État des propositions | Fiches | Traitement |
|---|---:|---|
| Qualifiées | 395 | Profil V2.2 disponible après activation |
| Limites de taxonomie documentées | 5 | Profil V2.2 avec les limites déjà décrites |
| Exécution à confirmer | 2 | Lecture du référentiel antérieur |

Chaque association décrit le rôle anatomique, la priorité de sélection, l’importance qualitative et la politique de sollicitation. La nature du mouvement est portée par le profil. Le compilateur prépare les cibles et les listes d’exposition utilisées par le moteur. Les cibles fonctionnelles M15 et M16 restent utiles aux fiches et à la sélection. Elles sont exclues de la fatigue musculaire locale.

Le Superman illustre les trois lectures. Les fessiers et les lombaires sont principaux sur le mannequin, les lombaires constituent la cible de sélection, et les deux groupes participent à l’exposition locale. L’automassage des mollets conserve sa cible anatomique. Une activation à l’élastique compte dans la fatigue locale lorsque la prescription ou l’observation pertinente fournit une dose positive.

La date d’effet est lue dans la politique existante du moteur. Les séances antérieures continuent à lire leurs associations historiques. Le fil de progression, les prescriptions enregistrées et les résultats des séances synthétiques conservent leurs données brutes. [Contrats du Product Council](V22-QUALIFICATION.md)

## Moteur et contrôles fonctionnels

| Surface | Changement et preuve obtenue |
|---|---|
| C1 | Les objectifs, les contraintes et la récupération conservent leurs règles. Les quatre environnements ont produit des séances sur les profils de recette. |
| C2 | Le ciblage Dos et le filtre de la bibliothèque utilisent la même lecture anatomique. À score égal dans ce ciblage, le muscle prioritaire départage les candidats. La recette vérifie les candidats Dos et les associations affichées. |
| C3 | Les listes d’exposition utilisées pour la fatigue sont précalculées. Le test vérifie l’effet d’une dose sur les sollicitations conditionnelles. La prescription manuelle de huit répétitions et 40 s de repos reste identique avant et après. |
| C4 | Le diagnostic prend en compte plusieurs muscles principaux et garde les seuils existants. La recette vérifie la chaîne postérieure, le cardio et l’échauffement. Substitutions vérifiées sur les vrais sélecteurs SQL de Salle, d’échauffement et de WOD. À égalité selon les règles existantes, une cible commune prioritaire l’emporte sur un muscle principal complémentaire, puis sur un secondaire. |
| W1, W3, W4 | Les résultats sur des séances antérieures à la date d’effet sont identiques. Les séances plus récentes distinguent les cibles explicites, les observations effectuées et la fatigue locale. Le test inclut une suspension, un automassage, un effort cardio et une activation à l’élastique. |
| W2 | Le test confirme la même décision de progression pour l’observation synthétique avant et après activation. Les directives de progression avec un historique renseigné sont identiques après mutualisation. |
| Routines et accès | Les 42 routines sont chargées dans leur référentiel propre. Le test contrôle le tibial antérieur sur une routine, les lectures avec le rôle authentifié et les contrats de repli des fiches. |

Les quatre scripts de recette SQL et les 38 contrôles JavaScript de la publication web ont réussi en local. Les filtres catalogue et les filtres de stations C4 ont été comparés sur un inventaire vide, une paire de même charge, une paire de charges différentes et des restrictions de zones. Les contrôles d’historique vérifient aussi la présence des deux groupes dans le rapport W4 lorsque leurs expositions sont égales.

## Benchmark PostgreSQL

Le banc utilise PostgreSQL **17.12**, `work_mem=2184kB` et les fonctions DEV relevées en lecture seule. La base locale reproduit les tables, les index utiles et les référentiels nécessaires au moteur. Les huit scénarios emploient des profils et des inventaires synthétiques, des semences fixes et des durées de 25 à 60 min. Chaque série comporte 40 générations, dont un premier passage par scénario et quatre répétitions par scénario. Le tableau retient les 32 mesures à chaud, huit par environnement. Les mesures couvrent la génération SQL. La latence réseau, l’Edge Function, la charge de production et le temps perçu dans l’application restent à qualifier. La comparaison de la composition exige la même date civile, car certaines règles existantes de rotation varient selon le jour. [Banc de mesure](../../../supabase/qa/catalogue_v22_benchmark_local.sql)

| Environnement | Référence médiane / p95 / max. | Optimisations seules médiane / p95 / max. | V2.2 active médiane / p95 / max. |
|---|---:|---:|---:|
| Maison | 14,52 / 15,52 / 15,80 s | 13,41 / 16,24 / 17,52 s | 13,63 / 14,26 / 14,42 s |
| Box | 5,70 / 6,41 / 6,43 s | 4,91 / 5,74 / 5,81 s | 5,30 / 5,78 / 5,79 s |
| Salle | 5,18 / 5,89 / 6,14 s | 4,53 / 5,00 / 5,06 s | 4,69 / 4,86 / 4,88 s |
| Extérieur | 4,56 / 5,47 / 5,56 s | 4,16 / 4,55 / 4,64 s | 4,17 / 4,54 / 4,65 s |

La comparaison appariée du 8 décembre donne 120 plans `READY` et aucun exercice incompatible avec le matériel. Les optimisations seules reproduisent à l’identique les exercices, leur ordre et leurs prescriptions dans les 40 comparaisons. Elles comportent un passage Maison à 17,52 s. Avec les profils actifs, les médianes, p95 et maxima observés diminuent dans les quatre environnements. La médiane baisse de 6 à 9 % selon l’environnement. La latence en usage réel reste à mesurer. [Mesures détaillées](v22-benchmark-result.json)

Les contrôles identifiés dans le diagnostic initial ont été réutilisés à quatre endroits. C2 matérialise la projection hebdomadaire une fois par candidat. C4 réutilise les exclusions par position et évalue ses contrôles stricts sur les seules stations concernées. Les directives de progression calculées par le coach servent à produire le résumé et les listes de préférences. Le pool partagé de réparation et le calcul groupé de progression présents en DEV ont été conservés. [Diagnostic initial](V22-PERFORMANCE.md)

| Fonction mesurée | Appels de référence | Appels avec V2.2 active |
|---|---:|---:|
| Compatibilité du matériel | 170 397 | 62 250 |
| Sécurité selon les zones | 155 872 | 47 785 |
| Cohérence hebdomadaire C2 | 41 660 | 11 300 |
| Pool de candidats C2 | 140 | 155 |
| Pool de réparation commun C4 | 45 | 60 |
| Adaptation des candidats aux blocs C4 | 345 | 345 |
| Directives de progression par exercice | 6 870 | 2 560 |

Les profils actifs modifient la composition ou certaines métadonnées de prescription dans quatre des huit scénarios. La séance Maison Full Body garde un mouvement de bas du corps et deux exercices de haut du corps. Le tirage du WOD de référence cède la place à une seconde poussée. La séance Salle Full Body conserve les mêmes mouvements et doses dans la série. Ce cas Maison reste à examiner lors de la validation de la variété du coach.

## Rejouer la recette

Utiliser une copie PostgreSQL locale du catalogue et des fonctions DEV à la révision indiquée, avec des tables utilisateur vides. Les scripts de recette vérifient le nom `ugerod_v22_fixture` ou un suffixe de ce nom, ainsi que l’accès par socket Unix. Les migrations vérifient les empreintes des fonctions de référence. Le chargement vérifie les deux effectifs et l’empreinte des associations historiques.

1. Mesurer la copie de référence avec `psql -XqAt -v reps=4 -v anchor_date=2026-12-08 -f supabase/qa/catalogue_v22_benchmark_local.sql`. Rejouer les variantes le même jour entre elles.
2. Sur une copie identique, appliquer les scripts SQL d’optimisation et mesurer avec la même commande. Les scripts portent les dates `20261207215631` et `20261208012500`.
3. Installer les trois scripts de profils, consommateurs et substitutions sur une copie de la version optimisée, puis charger la proposition avec `python3 scripts/build-catalogue-muscle-profiles-v22.py`. Appliquer le SQL produit dans une transaction. Ajouter `-v active_profiles=true` à la commande du benchmark pour simuler l’activation uniquement dans la transaction du test.
4. Exécuter les scripts `catalogue_v22_profiles_local.sql`, `catalogue_v22_history_local.sql`, `catalogue_v22_selection_local.sql` et `catalogue_v22_rollback_local.sql` sur la copie qualifiée.

Le retour arrière désactive la date d’effet et restaure les 19 définitions sauvegardées dont les empreintes correspondent au lot. Il conserve les identifiants, les observations et les relations historiques. Les profils chargés restent disponibles pour une future qualification. L’option `--migration` du compilateur produit le SQL de chargement inactif pour la revue. [Script de retour arrière](../../../supabase/qualification/catalogue_v22_rollback.sql)

## Décision de recette

**NO GO pour l’activation et le déploiement.** Le lot a été développé et testé sur une base isolée. La vérification finale de Supabase DEV en lecture seule retrouve 360 exercices, 42 routines et 778 associations historiques avec l’empreinte canonique `b29b128fcc20c54b02daf6ab805e141c`. L’activation V2.2, l’activation V2.3 et le déploiement utilisateur restent en attente.

| Réserve | Conséquence |
|---|---|
| Latence p95 et bout en bout | Le gain perçu et l’absence de régression à l’activation restent à confirmer. |
| EX555 · J-Hook corde | Confirmer l’appui des pieds et la charge du haut du corps pour valider la proposition. |
| EX574 · Tirage de traîneau | Confirmer s’il s’agit d’un tirage à la corde bras après bras ou d’un déplacement avec le traîneau. |
| Variété du Full Body à la Maison | Examiner le changement de composition sur les scénarios avec un équipement minimal avant de généraliser la nouvelle exposition. |
