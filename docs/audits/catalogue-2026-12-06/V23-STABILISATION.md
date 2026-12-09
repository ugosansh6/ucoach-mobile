# UGEROD V2.3 — Stabilisation avant activation

**Recette isolée du 9 décembre 2026. NO GO maintenu pour l’activation et la publication.** Les données et arbitrages du dossier de qualification restent ceux revus à `e3a9689`. La comparaison utilise cette révision et les contrôles Full Body livrés avec la V2.2. [Qualification V2.3](V23-QUALIFICATION.md) · [Stabilisation V2.2](V22-STABILISATION.md) · [PR #60 en brouillon](https://github.com/ugosansh6/ucoach-mobile/pull/60)

## Génération et sélection

Le format de renforcement en Salle utilise `STRENGTH` du classement C2 au contrôle final C4. La réparation reprend le même pool. Le compilateur conserve les mouvements issus du rééquilibrage Full Body lorsqu’ils passent la validation finale de matériel, de sécurité, de cohérence et de durée. Le chemin WOD historique reste disponible comme repli lorsque le pool de renforcement ne permet pas de produire un plan admissible. [Routage et contrôle Salle](../../../supabase/qualification/20261209092000_catalogue_v23_series_salle.sql)

La recette classe 996 couples exercice–contexte–rôle, avec 83 fiches sportives, quatre environnements et trois rôles par environnement. Les traces Salle donnent le rang, les exercices retenus par C2, les modifications pendant la compilation, les motifs de réparation disponibles et le résultat du contrôle final. Le journal de recette conserve la composition des séances effectivement rendues. [Recette de sélection](../../../supabase/qa/catalogue_v23_stabilisation_locale.sql)

| Contexte | Ce qu’observe le banc |
| --- | --- |
| Salle, bas du corps | Reverse Nordic `EX607`, Step-Down `EX609` et mollets unilatéraux sur marche `EX611` figurent dans les séances rendues. Le Leg Curl glissé `EX608` est retenu avec les accessoires et le sol adaptés. Il est écarté lorsque la surface manque. |
| Salle, haut du corps | Le tirage bras tendus `EX630` et le curl biceps incliné `EX653` figurent dans les séances rendues. |
| Salle, Full Body | Les tractions australiennes `EX601`, le Step-Down `EX609` et les mollets unilatéraux `EX611` coexistent avec les exercices historiques. L’indice d’écart haut/bas est de 0 dans le scénario ciblé. |
| Maison et Box | Les propositions de renforcement sont classées sous `STRENGTH`. Les WOD de référence ne les appellent pas. La traction en prise neutre `EX604` est de difficulté Avancé et sort du filtre intermédiaire des scénarios exécutés. Des propositions d’échauffement franchissent les vérifications de contexte et de matériel puis sont départagées par le moteur de préparation. |
| Extérieur | Les scénarios de conditionnement conservent leurs rôles et exigences de terrain. Le référentiel écarte 19 candidats ouverts dans le scénario testé. Les nouveaux renforts restent absents des WOD. |

En niveau Avancé avec prises compatibles, la traction neutre entre dans le classement Skill générique. Elle se classe 14e en Maison, 13e en Box et 12e en Extérieur. La liste dédiée au street workout utilise une autorisation supplémentaire et ne contient pas cette fiche. Aucun exercice V2.3 n’a été sélectionné dans les plans finaux Maison, Box et Extérieur de ces essais.

Le comparatif Salle avec routage identique sépare l’effet des nouvelles fiches de celui du changement de pool. L’ouverture des variantes conserve les mêmes répartitions par famille dans le scénario poulie et le même nombre de répétitions de famille dans le Full Body. Dans le scénario jambes, le nombre de familles répétées dans un bloc de six exercices passe d’une à deux. Le Step-Down rejoint les fentes et le Reverse Nordic rejoint le squat par famille, avec des patterns distincts. La composition couvre davantage le bas du corps. Ces échantillons ciblés ne démontrent pas une neutralité générale sur toutes les familles et tous les profils.

## Cardio et assistance

Les trois nouveaux appareils ont réussi les 27 cas du planificateur existant. Marche inclinée `EX644`, Stair Climber `EX645` et vélo elliptique `EX646` reçoivent chacun 300, 600 ou 900 secondes en récupération faible, normale ou élevée. Le chrono suit la durée du bloc. La distance et les autres mesures restent à saisir selon leur disponibilité. Le tapis doit proposer une inclinaison réglable et les appareils sont exclus du WOD. Une séance Salle équilibrée avec elliptique est également compilée jusqu’au plan final. [Contrat cardio](../../../supabase/qualification/20261209092500_catalogue_v23_cardio_continu.sql)

Les tractions et les dips assistés ont chacun été joués sur trois séances synthétiques de 3 × 5. Le Player enregistre le contrepoids par série. Le checkpoint restaure la valeur, la clôture conserve les séries, l’historique garde la charge externe vide, W1 qualifie l’observation et W4 reconnaît la baisse de l’assistance à performance comparable. Le solveur reprend 50 kg après la seconde observation et 0 kg après la troisième. La première observation demeure sans recommandation chiffrée. Les séries irrégulières ou un repos écourté ne fondent pas de référence comparable. La mesure utilise la valeur confirmée par l’utilisateur, sans supposer les pas de réglage de la machine. [Contrat d’assistance](../../../supabase/qualification/20261209093000_catalogue_v23_assistance.sql) · [Recette de persistance](../../../supabase/qa/catalogue_v23_stabilisation_parcours_local.sql)

## Visibilité, équipement et retour arrière

La bibliothèque, la sélection manuelle et la génération automatique ont chacune leur autorité. Les listes de l’application et les sélecteurs serveur utilisent les vues correspondantes. Les fiches déjà référencées sont relues par ID. L’onglet Favoris peut ainsi afficher une fiche retirée de la bibliothèque générale. Les cinq routines restent dans leur propre catalogue. [Vues de catalogue](../../../supabase/qualification/20261209091000_catalogue_v23_autorites.sql) · [Sélecteurs serveur](../../../supabase/qualification/20261209093500_catalogue_v23_equipement.sql)

Le test de retour arrière a successivement ouvert la bibliothèque seule, le manuel seul et le coach seul. La fermeture a restauré la visibilité de 360 exercices et 42 routines historiques. La fiche de test, son favori et les résultats sauvegardés sont restés consultables. Le sélecteur exclut l’écarté `EX647` lorsqu’un seul haltère est déclaré en Salle, puis l’accepte avec deux haltères et le banc requis. La quantité en Salle reste distincte de celle de la Box. [Recette des autorités et des quantités](../../../supabase/qa/catalogue_v23_stabilisation_parcours_local.sql)

Les scripts sont dans `supabase/qualification`. L’exécuteur vérifie le nom de la base locale et la connexion par socket Unix. Il isole aussi l’état des séquences dans la transaction avant d’exécuter les parcours. Après `ROLLBACK`, les 27 empreintes et compteurs contrôlés concordent, y compris les séquences, les préréglages, les fonctions et la politique. Le test du préréglage conserve exactement les deux matériels du compte de recette. Le filtre de retrait ne trouve donc aucune ligne à supprimer. [Exécuteur de recette](../../../scripts/qa-catalogue-v23.py) · [SQL intégral du préréglage](../../../supabase/qualification/20261209093500_catalogue_v23_equipement.sql)

Après autorisation, l’ordre prévu est l’installation des trois autorités, puis la vérification des consommateurs avec le catalogue fermé. Le repli de la version qualifiée garde les filtres même lorsque les nouvelles vues ne sont pas encore reconnues par l’API. Les anciens clients qui énumèrent directement la table doivent être pris en compte avant un import persistant. L’ouverture se fait ensuite indépendamment pour chaque usage validé. Pour revenir en arrière, refermer les trois autorités des fiches du lot et celles des cinq routines. Conserver les lignes, les identifiants, les historiques et les favoris. La fermeture garde les rôles du catalogue historique et le moteur antérieur continue de produire ses séances.

## Reproduction du banc

Les essais utilisent la fixture synthétique V2.2 résolue sur PostgreSQL 17 et les définitions de référence du Player et des sélecteurs. Sur une fixture réduite, `--runtime-definitions` permet de fournir ces seules définitions à l’intérieur de la transaction de recette. Les profils, le matériel, les graines et la date d’ancrage sont identiques dans chaque paire. Les passes d’amorçage sont exclues des mesures. [Scénarios ciblés](../../../supabase/qa/catalogue_v23_stabilisation_bench_local.sql)

```bash
python scripts/qa-catalogue-v23.py --socket /CHEMIN/SOCKET_LOCAL --port 35422 --mode stabilization-qa
python scripts/qa-catalogue-v23.py --socket /CHEMIN/SOCKET_LOCAL --port 35422 --mode candidate --anchor 2026-12-09 --reps 5
python scripts/qa-catalogue-v23.py --socket /CHEMIN/SOCKET_LOCAL --port 35422 --mode stabilized --anchor 2026-12-09 --reps 5
```

Ajouter `--targeted` aux deux commandes de mesure pour rejouer les cas avec variantes. Le mode `stabilized-control --targeted` conserve le nouveau routage avec les nouveaux exercices fermés. Il isole l’effet du catalogue de celui du routage.

## Mesures et non-régression

| Échantillon PostgreSQL | Tentatives | Médiane | p95 | Maximum |
| --- | ---: | ---: | ---: | ---: |
| `e3a9689`, première mesure générale | 80 | 1,70 s | 4,03 s | 4,14 s |
| `e3a9689`, mesure générale répétée | 80 | 1,82 s | 3,91 s | 4,31 s |
| V2.3 stabilisée, mesure générale | 80 | 1,68 s | 4,15 s | 4,74 s |
| `e3a9689`, Salle ciblée | 20 | 1,48 s | 3,83 s | 3,98 s |
| V2.3 stabilisée, Salle ciblée | 20 | 0,77 s | 1,17 s | 1,20 s |

La mesure générale produit 80 plans valides dans chaque phase et 15 plans avec des variantes après correction. La médiane s’améliore. Le p95 final dépasse les deux mesures de référence de 0,11 à 0,23 s. Le maximum dépasse les références de 0,44 à 0,60 s. Les temps longs viennent des cas Maison. Dans le banc ciblé, les cinq séances avec elliptique échouent à compiler à la référence et aboutissent après correction. Les 20 séances ciblées en Salle utilisent au moins un exercice V2.3. Les 35 plans de la dernière mesure générale évalués par le contrôle Full Body couvrent tous le haut et le bas du corps. [Résultats détaillés](v23-stabilisation-result.json)

La recette V2.3 initiale et les contrôles V2.2 d’admissibilité, de substitutions, de composition manuelle, de diversité, de suivi W1–W4 et de retour arrière ont été rejoués. Les 38 scripts Web du workflow de publication et l’export Expo Web ont réussi localement. Les mesures de ce rapport portent sur la génération PostgreSQL et excluent le réseau, le chargement mobile et l’exécution sur iPhone.

## Conditions de validation

Le p95 général et le maximum restent à confirmer avant l’activation. Les résultats Salle sont favorables. L’ouverture du coach aux variantes mérite une vérification complémentaire dans les parcours Maison, Box et Extérieur où les plans générés sont restés historiques. La revue des deux illustrations restantes relève du Product Council et du Product Owner. La recette iPhone physique relève du Product Owner. Les scénarios à vérifier portent sur trois séances Salle, un contrepoids saisi à 0 kg après reprise du Player, la déclaration de deux haltères, ainsi que l’accès à une fiche favorite après retrait du catalogue. Le contrôle Web et les essais PostgreSQL apportent des preuves complémentaires.

**État de livraison** · Développé et éprouvé sur une base isolée. L’intégration durable, l’activation du catalogue et la publication restent au jalon du GO explicite.
