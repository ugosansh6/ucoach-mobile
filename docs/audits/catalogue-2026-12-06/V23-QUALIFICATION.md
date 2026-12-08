# V2.3 — Qualification isolée du catalogue

Base de comparaison `a805217039394c1ddd5bd6e80da4fee41a814748`. La recette part de la V2.2 stabilisée le 8 décembre 2026. La PR #60 reste en brouillon sur `qualification/catalogue-20261206`. L’audit d’intelligence sportive #55 suit son propre périmètre. [Stabilisation V2.2](V22-STABILISATION.md) · [PR #60](https://github.com/ugosansh6/ucoach-mobile/pull/60) · [Issue #48](https://github.com/ugosansh6/ucoach-mobile/issues/48)

## Catalogue et décisions

| État | Exercices sportifs | Routines | Total |
|---|---:|---:|---:|
| DEV observé en lecture seule | 360 | 42 | 402 |
| Ajouts dans la transaction de recette | 83 | 5 | 88 |
| Catalogue obtenu pendant la transaction | 443 | 47 | 490 |

Le dossier canonique rattache les 112 propositions aux IDs de la recette, aux textes, aux scores, aux équipements, aux profils musculaires et aux décisions de média. L’attribution technique `EX601` à `EX683` et les cinq clés `RTN_…` ont été contrôlées contre les collisions. Les références sources restent distinctes des clés de catalogue. Les 16 réutilisations gardent leurs IDs. Les huit exclusions sont le développé décliné, le Meadows Row, le Seal Row, la scaption, le curl EZ debout, le Belt Squat, le Pendulum Squat et le Wrist Roller. [Dossier canonique](../../../supabase/qualification/catalogue-v23.json) · [Compilateur](../../../scripts/build-catalogue-v23.py)

Le Leg Curl assis reçoit la clé `EX633`. Le `GYM014` allongé conserve l’historique, le matériel et les médias. Le curl au pupitre et l’extension triceps allongée acceptent une barre droite ou EZ compatible. Les deux haltères du Step-up ont une charge par unité. Le catalogue des routines reçoit une entrée de famille Auto-massage, avec un suivi en durée, ainsi que quatre mouvements de mobilité. Les cinq fiches disposent de leurs propres profils de routine, sans score sportif.

Les 664 scores proposés ont été repris à l’identique. Les 76 analogues correspondent champ par champ à la référence PostgreSQL. Les trois patterns approuvés sont présents dans la recette et conservent leurs familles de calcul existantes. Les relations proposées figurent dans le dossier. Une relation devient une substitution automatique uniquement après qualification de son stimulus, de sa dose et de son matériel.

## Matériel et muscles

Le test présente 12 références du dossier et 33 déclarations de capacité ou d’accessoire au moteur d’inventaire existant. Les conditions peuvent donc être vérifiées sans ajouter d’équipement à un inventaire historique. L’exécution utilise ET au sein d’une option et OU entre options. Les quantités par groupe et la symétrie des haltères sont contrôlées. Les conditions de montage ou d’utilisation figurent dans les consignes. Leur déclaration reste à vérifier dans les sélecteurs réels de chaque environnement.

Les 88 profils enrichis utilisent les rôles et les politiques de la V2.2. Les cibles sélectionnables sont explicites, en particulier M17 pour le maintien en pince, M18 pour le Copenhagen Plank et M19 pour le Tibialis Raise. M15 et M16 servent au ciblage fonctionnel. L’activation de l’épaule à l’élastique conserve M03 comme repère régional. Les étirements et l’auto-massage restent sans charge locale de renforcement. Les exclusions liées aux zones déclarées réutilisent les exclusions existantes, avec une union prudente des zones liées et des analogues. Cette couverture provisoire peut écarter des mouvements supplémentaires.

## Illustrations

161 poses sont raccordées au résolveur existant. Les 153 poses candidates CC0 proviennent de la révision `2786aefa`. Les huit PNG de `47f1f33` sont repris octet pour octet et totalisent 12 477 392 octets. Le catalogue charge les médias d’une fiche à partir des URLs épinglées. Le personnage est déclaré par pose. Une illustration masculine chargée appelle le mannequin masculin. Une illustration féminine chargée, une fiche sans média ou un média en échec utilisent le mannequin féminin, y compris si le rendu 3D bascule en 2D. [Licence de la source](https://github.com/hitmanrepo/open-exercise-illustrations/blob/2786aefa4b36a08faeca8114e0d1eb0af3ef6732/LICENSE) · [Résolveur](../../../src/utils/exerciseArtwork.js)

| Source | Démonstration | Décision |
|---|---|---|
| 30, 36, 56, 60 | Rowing à un bras, élévations à la poulie, marche du crabe, lancer poitrine | Départ et arrivée masculins approuvés. Les neuf poses sources correspondantes sont écartées. |
| 16 et 65 | Dragon Flag et elliptique | Une position représentative par fiche. |
| 35 et 101 | Leg Curl assis et Step-up à deux haltères | Fiches en recette sans illustration. Le rouleau du Leg Curl et les deux haltères du Step-up demandent une preuve visuelle lisible. |
| 77 et 79 | Curl pupitre et extension triceps allongée | Poses maintenues dans le cadre de l’arbitrage sur les barres droites et EZ. |
| 98 | Pompes en déficit | Départ conservé. La photo basse ne montre pas clairement le déficit demandé. |

## Visibilité, reproductibilité et retour arrière

`scripts/qa-catalogue-v23.py` accepte uniquement le nom de la base synthétique V2.2 et une socket Unix locale. Le script applique la projection par insertion et les adaptations de durée exclusivement dans un `BEGIN`, vérifie les collisions et la référence, puis exécute `ROLLBACK`. Toute sortie sur erreur ferme la connexion avec la transaction ouverte. Les preuves comparent les empreintes des catalogues, des liens, des options, des fonctions de dose, de la politique ainsi que les compteurs d’utilisateurs, de sessions, de résultats et de favoris. [SQL de projection complet](../../../supabase/qualification/20261208190000_catalogue_v23.sql) · [Exécuteur](../../../scripts/qa-catalogue-v23.py)

La bibliothèque et le sélecteur manuel sont testés avec deux vues temporaires distinctes. Les portes du coach utilisent ses règles existantes. La simulation ouvre les 46 candidats après recette et les quatre échauffements, et garde les 27 cas à réserve spécifique et les six fiches manuelles hors des listes automatiques. Les routines restent dans leur table. Les listes de l’application lisent toujours le catalogue de leur environnement. Avant tout import persistant, les listes et sélecteurs doivent consommer le mécanisme de visibilité retenu, et la lecture de détail par ID doit rester disponible pour les historiques. Ainsi le retour arrière après publication pourra retirer une fiche des listes et du coach tout en conservant ses références.

```bash
python scripts/build-catalogue-v23.py DOSSIER_COUNCIL --check
python scripts/qa-catalogue-v23.py --socket /CHEMIN/SOCKET_LOCAL --port 35422
python scripts/qa-catalogue-v23.py --socket /CHEMIN/SOCKET_LOCAL --port 35422 --mode baseline --reps 4
python scripts/qa-catalogue-v23.py --socket /CHEMIN/SOCKET_LOCAL --port 35422 --mode closed --reps 4
python scripts/qa-catalogue-v23.py --socket /CHEMIN/SOCKET_LOCAL --port 35422 --mode candidate --reps 4
```

Le banc utilise PostgreSQL 17 et les fonctions de la fixture cataloguée dans le rapport V2.2. La référence et les deux simulations utilisent les mêmes 16 contextes et les mêmes graines. Une passe d’amorçage précède quatre passes mesurées. [Scénarios supplémentaires](../../../supabase/qa/catalogue_v23_bench_cases_local.sql)

## Résultats de la qualification

La recette PostgreSQL a vérifié 98 options de matériel complètes et 15 cas ciblés, dont une poulie double avec deux poignées, une presse incompatible avec le travail sur une jambe et des haltères de poids inégal. Les 27 réserves et les six entrées manuelles restent hors du coach. Le rollback restaure les empreintes des données et des fonctions du banc.

Sur 249 prescriptions C2, 240 ont la structure attendue et neuf correspondent aux trois appareils cardio sur trois profils. La correction existante de durée par côté a été reprise dans la transaction. C3 confirme 180 secondes de travail pour le Copenhagen Plank, 36 répétitions pour le Step-up et 36 répétitions totales pour trois séries de 12 fentes alternées. Les durées et répétitions historiques sont conservées. [Doses exactes et résultats consommateurs](v23-recette-result.json)

Le bloc cardio Salle sélectionne le bon appareil avec son équipement déclaré. L’essai explicite renvoie 300, 600 et 900 s en mode continu lorsque la récupération est basse. En récupération normale, cette voie préfère les intervalles. La voie C2 générique renvoie encore 16 s pour ces appareils. Les trois fiches restent réservées, avec les mesures complémentaires facultatives.

Le coach renvoie 240 plans `READY`, dont 48 passes d’amorçage, avec zéro incompatibilité de matériel ou de zone détectée. La composition et les prescriptions des 80 plans de chaque simulation restent identiques à la référence. Dans ce banc, aucune nouvelle fiche n’atteint un plan automatique. Le test ciblé isole une raison vérifiable. La Trap Bar `EX629` entre dans le pool `STRENGTH` en Salle, avec 5–8 répétitions. La route de génération utilisée par le compilateur de Salle puise en amont dans `WOD`, où cette fiche doit rester exclue. Les fréquences de familles identiques ne valident donc pas la neutralité d’un catalogue effectivement élargi.

### Temps SQL locaux

Les valeurs sont en secondes. Chaque colonne donne la médiane, le p95 et le maximum des passes mesurées. Les mesures Edge, réseau et iPhone restent à effectuer.

| Environnement | Passes par état | V2.2 de référence | V2.3 fermée | V2.3 avec candidats autorisés en recette |
|---|---:|---|---|---|
| Maison | 28 | 2,81 / 4,04 / 4,65 | 2,87 / 4,09 / 4,17 | 3,01 / 4,31 / 4,44 |
| Box | 12 | 1,41 / 2,68 / 2,91 | 1,52 / 2,89 / 2,92 | 1,61 / 2,95 / 2,96 |
| Salle | 12 | 0,82 / 1,86 / 1,87 | 0,79 / 1,79 / 1,81 | 0,90 / 1,93 / 1,98 |
| Extérieur | 12 | 0,59 / 0,63 / 0,63 | 0,59 / 0,64 / 0,64 | 0,62 / 0,75 / 0,76 |

En Maison, la simulation avec candidats coûte environ 0,20 s de plus à la médiane et 0,28 s au p95, avec des plans identiques. Le comptage global relève 2 180 appels supplémentaires au contrôle du matériel sur les 80 plans. Les appels à la cohérence hebdomadaire, au pool C2 V2 et à la réparation C4 gardent le même total. Ce banc conserve le gain principal de la stabilisation V2.2 et laisse ouverte la qualification de l’écart de latence. [Mesures et comptages](v23-recette-result.json)

### Écarts à lever avant diffusion

| Criticité | Écart et effet utilisateur | Suite technique |
|---|---|---|
| Bloquante pour le coach | La génération Salle ne sélectionne aucun nouveau mouvement de renforcement exclusif dans ces scénarios. La diversité du catalogue ne se traduit pas encore dans les séances. | Vérifier le routage `STRENGTH` dans le format Salle et répéter la comparaison sur des plans contenant de vraies variantes. Préserver le périmètre des WOD. |
| Bloquante pour le coach | En récupération normale, la route Salle propose des intervalles pour les appareils qui demandent un travail continu. | Qualifier une autorisation propre au cardio Salle continu. La distance, l’inclinaison, la vitesse, les étages et la résistance restent facultatifs. |
| Bloquante pour le suivi | Le Player sait saisir un poids d’assistance. La comparaison historique de deux contrepoids à effort comparable reste à vérifier dans le stockage et la progression. | Rejouer 60 → 50 kg et 0 kg avec un profil synthétique persistant dans un environnement isolé complet. |
| Bloquante pour la diffusion | La visibilité est indépendante dans le banc transactionnel. Le client et les producteurs doivent appliquer ces portes avant un import persistant. | Vérifier bibliothèque, choix manuel, coach, lectures historiques et retour arrière sur un environnement applicatif isolé. |
| Réserve matériel et médias | Certains presets déclarent la présence du matériel sans quantité. Le Step-up exige deux haltères. Deux fiches n’ont pas de pose qualifiable. | Contrôler la saisie des quantités et confirmer les poses compatibles. Les fiches en recette restent consultables avec la silhouette féminine par défaut. |
| Réserve de recette | L’iPhone physique et la génération complète depuis le client ne sont pas mesurés. | Exécuter le cahier de recette et mesurer les chronos SQL, Edge et client sur la même génération. |

## Aperçu et recette iPhone

```bash
bash poc/mannequins-v21/build.sh /tmp/ugerod-v23-preview catalogue-v23
python poc/mannequins-v21/serve.py /tmp/ugerod-v23-preview
```

La route de recette affiche les fiches et les composants 3D et Player de la branche. Les associations de la transaction sont rejouées sur un backend simulé et les résultats du Player restent à l’écran. Le téléphone réel, le réseau client, le stockage d’historique et les parcours d’application complets restent des vérifications distinctes.

Les 39 suites JavaScript locales ont réussi. L’export Expo et la recette Chromium avec le viewport de l’iPhone 13 ont contrôlé les noms bilingues, les deux personnages, le repli 2D après perte WebGL, le changement de personnage lors d’une erreur de média, la rotation, le pincement, le recentrage et les quatre scénarios Player. Les huit PNG ont aussi été téléchargés et vérifiés séparément auprès de GitHub. [Tests Web reproductibles](../../../poc/mannequins-v21/qa-catalogue-v23.cjs) · [Mannequin masculin](v23-captures/v23-masculin.png) · [Mannequin féminin](v23-captures/v23-feminin.png) · [Repli féminin](v23-captures/v23-repli-feminin.png) · [Résultat Step-up](v23-captures/v23-step-up.png) · [Assistance](v23-captures/v23-assistance.png)

| Scénario | Contrôle demandé |
|---|---|
| Pompes pieds surélevés et extension triceps élastique | Ouvrir les fiches et repérer le support et l’ancrage requis. Dans le Player, les répétitions sont saisissables sans charge en kg pour l’élastique. |
| Step-up haltères et Copenhagen Plank | Confirmer successivement gauche et droite. Obtenir 36 répétitions pour 3 × 6 par côté et 180 secondes pour 3 × 30 s par côté. |
| Tractions et dips assistés | Confirmer par exemple 60 et 50 kg sur les deux séries de tractions. Saisir 0 kg sur les dips. Le résultat doit écrire « assistance ». |
| Marche inclinée | Valider 5 min et laisser la distance vide. Refaire une série avec la distance lue sur le tapis. |
| Élévations latérales, Floor Tuck L-Sit, Leg Curl assis | Observer trois fiches successives avec respectivement le personnage masculin, le personnage féminin et le personnage féminin par défaut. Essayer les deux thèmes, la rotation, le pincement et le recentrage. |
| Maintien de disques, Copenhagen Plank et Tibialis Raise | Vérifier les avant-bras, l’intérieur des cuisses et l’avant des jambes. Consulter l’aperçu en 2D si la 3D échoue. |

## Décision de recette

**GO pour la qualification isolée. NO GO pour l’activation et le déploiement.** Les portes de diffusion de l’application, la progression de l’assistance après sauvegarde, le cardio continu à disponibilité compatible, l’échantillon de sélection sportive et la recette iPhone physique conditionnent un GO ultérieur.
