# Extension du catalogue UGEROD, recette du 6 décembre 2026

La phase V2 est documentée dans le [bilan du 7 décembre](BILAN-V2.md), l’[audit anatomique](ANATOMIE-V2.md), le [cahier iPhone](RECETTE-IPHONE.md) et la [revue préalable des requêtes SQL](SQL-REVUE.md).

Les résultats de la qualification suivante, menée sous transaction annulée sur DEV avec les trois groupes anatomiques, sont consignés dans le [rapport GO / NO GO](RECETTE.md). Le document ci-dessous conserve le rapprochement initial et la recette de correspondance des personnages.

Le rapprochement porte sur les 112 lignes du classeur validé. DEV compte 360 exercices, 42 mouvements dans Mes routines, 53 entrées de matériel et les groupes M01 à M16. La cible de 470 exercices figurant dans l’audit était indicative. Les recouvrements et les variantes précisent désormais le périmètre à publier. [Cahier des charges](../UGEROD_2026-12-06_PROMPT_EXTENSION_CATALOGUE.md) · [Classeur original](../UGEROD_Audit_Extension_Catalogue_2026-12-06.xlsx) · [Contrôle DEV en lecture seule](../../../supabase/qa/catalogue_extension_20261206_preflight_readonly.sql)

Le chantier est rattaché à **#48**. Le volet routines s’appuie sur **#52**, la recette sur iPhone se rattache à **#38**, et les évolutions générales du coach restent suivies dans **#55**. Le travail de la fiche a commencé depuis `c10408a`. La copie isolée a été reportée sur `70ee5a8`, la tête observée de `ux-navigation-coach-v1`, pour préserver les modifications de recherche Skill/WOD du Composer. [#48](https://github.com/ugosansh6/ucoach-mobile/issues/48) · [#52](https://github.com/ugosansh6/ucoach-mobile/issues/52) · [#38](https://github.com/ugosansh6/ucoach-mobile/issues/38) · [#55](https://github.com/ugosansh6/ucoach-mobile/issues/55)

## Rapprochement des lignes

| Priorité | Créations candidates | Variantes à qualifier | Réutilisations / enrichissements | Bloqués au rapprochement | Total |
| --- | ---: | ---: | ---: | ---: | ---: |
| P1 | 5 | 31 | 2 | 6 | 44 |
| P2 | 11 | 38 | 14 | 5 | 68 |
| Total | 16 | 69 | 16 | 11 | 112 |

La colonne `reference` indique soit une entrée observée dans DEV, soit le slug d’une autre ligne du classeur. Une variante reste une relation à confirmer selon le matériel, l’exécution et le suivi. L’orientation de chaque ligne, son motif et l’arbitrage du classeur figurent dans le rapprochement. [112 décisions détaillées](rapprochement.csv)

- **Leg Curl assis, ligne 35.** La série montre une véritable machine assise. `GYM014` désigne un Leg Curl générique et sa fiche DEV ne précise pas la configuration. Confirmer l’appareil utilisé en Salle avant de choisir entre compléter `GYM014` et créer une variante distincte.
- **Planche latérale sur les genoux, ligne 14.** `EX098` décrit la position jambes fléchies. `RTN_BENT_KNEE_SIDE_PLANK` couvre déjà cette régression dans Mes routines avec le même visuel. Conserver ces identités. Une prescription autonome dans le coach nécessite un objectif de progression et un historique distincts.
- **Copenhagen, ligne 13.** Les images montrent l’appui du pied à levier long. La routine `RTN_COPENHAGEN_SHORT` utilise le genou en appui. Qualifier la variante à levier long et les adducteurs en gardant la routine existante.
- **Planche et Good Morning.** `EX095` suit un gainage chronométré et `EX572` appartient à la progression gymnastique. `EX401` et `EXW017` ont deux parcours au poids du corps déjà en usage. La ligne 105 ajoute une version à la barre avec processus de suivi de charge.

## Visuels et choix du mannequin

Les 206 WebP candidats ont été téléchargés à la révision `2786aefa4b36a08faeca8114e0d1eb0af3ef6732`, décodés et contrôlés. Ils représentent 5 772 678 octets au total. L’empreinte Git du fichier source `exercises.json` concorde avec le cahier des charges. La notice amont déclare les illustrations sous CC0 1.0, compatible avec l’usage commercial et sans attribution imposée. L’origine, la révision et les empreintes des fichiers sont conservées pour la traçabilité. [Relevé des 206 visuels](medias.csv) · [Notice CC0 à la révision vérifiée](https://github.com/hitmanrepo/open-exercise-illustrations/blob/2786aefa4b36a08faeca8114e0d1eb0af3ef6732/LICENSE)

Les 351 URL utilisées par le registre historique et les 206 images candidates représentent 536 fichiers distincts. Le personnage a été contrôlé visuellement sur chaque fichier. Tous ces visuels vérifiés montrent le mannequin masculin. Les deux images des élévations latérales à la poulie (ligne 36) utilisent successivement la main droite et la main gauche alors que la poulie reste du même côté. La série est écartée. La marche du crabe (56), le rowing poitrine en appui (30) et le lancer poitrine medball (60) ont des contrôles spécifiques de mouvement, de latéralité ou de cadrage encore ouverts. Les nouvelles séries à produire utiliseront le personnage féminin officiel. [Relevé et avis par image](medias.csv) · [Registre du personnage historique](../../../src/utils/exerciseArtworkCharacters.json)

Le manifeste associe explicitement `male` ou `female` à l’URL précise de chaque image approuvée. La fiche suit la pose réellement affichée. Une illustration indisponible ou absente donne le mannequin féminin. Tant qu’un visuel charge ou que son personnage reste à identifier, la fiche garde la liste des muscles et diffère la silhouette. Un remplacement d’URL doit s’accompagner de sa métadonnée vérifiée. Le choix n’utilise aucun renseignement du compte. [Résolution du personnage de l’image](../../../src/utils/exerciseArtworkCharacter.js)

La fiche complète du catalogue réemploie le composant 3D commun et son repli 2D du même personnage. Les vues compactes des parcours qui utilisaient déjà la carte 2D continuent de la rendre, en appliquant la même correspondance. Les deux GLB sont ceux du chantier 3D, à 658 328 octets pour le modèle masculin et 980 000 pour le féminin. La persistance des profils d’illustration est versionnée dans le registre du code. [Fiche mutualisée](../../../src/components/exercises/ExerciseDetail.js) · [Modèles et licences MakeHuman et Three.js](../../../assets/body-map/README.md)

## Matériel, muscles et coach

L’application dispose d’un contrat matériel à réutiliser. Dans `exercise_equipment_requirements_v2`, un `option_group` exige l’ensemble des éléments nécessaires. Plusieurs groupes représentent des alternatives complètes, avec quantité minimale et accessoires optionnels distincts. Garder `exercise_equipment` pour les consommateurs historiques. Les essais doivent vérifier l’admissibilité côté moteur et sélecteur. Par exemple, la barre basse sécurisée et l’appui surélevé sont requis ensemble pour la ligne 2. La ligne 98 utilise deux supports adaptés. La ligne 85 requiert, en plus de la kettlebell, un banc permettant l’appui montré. Un `E08` ne garantit pas une position déclinée ou une surélévation, `E38` ne garantit pas le reverse Pec Deck et `E52` couvre l’ancrage haut. [Contrat matériel existant](../../../supabase/migrations/20260811014509_a4_equipment_semantics_v2.sql)

Le moteur DEV distingue une exigence de quantité de la sémantique de charge. `EX541` exige deux haltères, mais son référentiel ne spécifie pas de charge par haltère et le test accepte deux charges différentes. `EX061` déclare une paire de même charge avec `load_scope=per_implement` et `symmetric_load=true`. Pour le Step-up (101) et le Front Rack Carry (99), tester sur le même principe la paire, le poids par haltère et la durée ou les répétitions par côté si cette exécution est confirmée. Pour la Trap Bar (31), le précédent `EX487` indique une charge totale, barre comprise. [Préflight matériel et bandes](../../../supabase/qa/catalogue_extension_20261206_preflight_readonly.sql)

Le référentiel matériel doit qualifier la machine assistée tractions/dips, la Trap Bar et ses disques, le Landmine et ses poignées, le GHD, la barre EZ et le pupitre, le Wrist Roller, les deux machines à squat, le Stair Climber et l’elliptique. Qualifier aussi les prises parallèles, la barre basse, les capacités et sécurités des bancs, l’appui stable, le glissement au sol, les disques de prise en pince, la cible du lancer, la hauteur, la tenue et la disponibilité des ancrages d’élastique. Les profils de bande résistive et assistante sont gérés séparément.

La taxonomie validée par l’audit demande trois nouveaux groupes de surface. Le masque actuel stocke l’ID de zone sur quatre bits et la couverture sur quatre bits. La palette du moteur de rendu couvre le neutre et 13 groupes. Seize groupes visibles et le neutre nécessitent 17 valeurs. Avec le chantier 3D existant, prévoir un format versionné qui encode la zone et la couverture dans des canaux distincts, puis valider les avant-bras, adducteurs et tibiaux antérieurs sur les deux atlas et sur les deux replis. Les codes M01 à M16 et les associations historiques gardent leur sens. Les zones de sécurité `forearm_wrist_hand`, `hip_glute_groin` et `calf_shin` renseignent des régions et ne remplacent pas une association musculaire. Vérifier la préhension sur `EX583` à `EX585`, les portés, les mouvements de hanche et de cheville. Distinguer travail, stabilisation et étirement. [Shader et sélection du masque](../../../src/components/body/mannequin/viewer/surface.js) · [Précédent catalogue pour la préhension](../../../supabase/migrations/20261125153358_catalogue_calisthenics_four_movements_v1.sql)

Le classeur laisse les scores numériques à calibrer pour les 112 lignes. Les 67 analogues extraits de DEV donnent des références traçables. Un poids de sélection élevé et l’éligibilité WOD ou Tabata d’un analogue ne s’appliquent pas automatiquement à sa progression. Les écarts de prescription observés cadrent les premiers cas à instruire. [Valeurs des analogues DEV](analogues-dev.csv)

| Cas | Contrat observé en DEV | Recette proposée |
| --- | --- | --- |
| Pompes pieds surélevés ou en déficit (3, 98) | `EX009` suit des répétitions. Son poids de sélection est 10. | `reps_standard` candidat, série bilatérale, appui obligatoire qualifié. Mesurer la difficulté, la stabilité et le coût de transition avant l’éligibilité coach. |
| Chaise (5) et gainage sur les genoux (14) | `EX095` et `EX098` utilisent `isometric` et `time`. | Chronomètre de maintien pour la chaise. Conserver la régression existante de `EX098`. Vérifier le temps par côté et le temps total pour les maintiens unilatéraux. |
| Tirage australien (1, 2) | `EX504` est en `reps_standard` avec équipement obligatoire, transition 4 et poids 7. | Garder les répétitions comme base. Comparer les coûts de mise en place de la barre basse et de l’appui, puis qualifier la progression pieds surélevés. |
| Trap Bar (31) et Step-up haltères (101) | `EX487` suit répétitions et charge. `EX153` suit les répétitions de la version sans charge. | Vérifier le format chargé déjà utilisé et préciser la charge totale de la Trap Bar ou la charge par haltère ainsi que le comptage par jambe du Step-up. |
| Tractions et dips assistés (26, 27) | Les charges libres et leurs unités sont modélisées. `EX067` donne un analogue d’assistance élastique. | Valider une progression où davantage de contrepoids rend le mouvement plus facile. Tester l’enregistrement, la progression inverse et les substitutions entre assistance différente. |
| Hanches 90/90, cardio et pliométrie (52 à 65) | `EX422` est un Warm-up actif en répétitions. `EX512` suit temps et distance. `EX419` a un impact de 4. | Orienter le maintien vers la récupération, autoriser uniquement les métriques effectivement mesurées par la machine, tester les filtres de niveau et d’impact des sauts. |

## Lots et portes de recette

1. **Lecture, rapprochement et visuels.** Le classeur a été déposé et contrôlé. Les 112 décisions et 206 relevés sont reproductibles. Le rapprochement DEV ne détecte aucun orphelin parmi les liens musculaires, matériels, options de matériel, zones, variantes ou profils élastiques.
2. **Correspondance illustration et 3D.** La règle est câblée dans la fiche Web et native. Les scènes, matériaux, maillages et contours du chantier 3D préexistant sont réutilisés. La recette iPhone des deux modèles et l’adaptation des trois nouvelles zones restent des points de validation.
3. **Référentiels et P1.** Calibrer les lignes sur les analogues, qualifier les équipements et traiter les séries à corriger. Lorsque les valeurs de référence seront validées, allouer les IDs selon la convention, préparer une migration par lot avec contrôle préalable des identités et des collisions, et vérifier qu’une seconde exécution produit le même état. Pour le retour arrière, restaurer les champs enrichis à partir du relevé initial, puis désactiver la prescription des nouveaux exercices déjà référencés par des séances. Préserver les IDs et historiques.
4. **Activation P1 puis P2.** Recetter en DEV les quatre lieux, la disponibilité du matériel et les substitutions, Today, Ma semaine, séance libre, Mes modèles, Routines, Player et Skill. Vérifier reps par côté, isométrie, assistance, bandes, données cardio, progression et durée totale. Examiner le lot P1 avant P2. Faire valider la recette par Ugo avant la publication.

Le script produit un dossier de recette local et déterministe avec les textes et mapping proposés du classeur, les décisions et les médias épinglés. Il requiert Python 3.10+ et `openpyxl`. Les chiffres proposés restent étiquetés comme tels. [Script de préparation](../../../scripts/prepare-catalogue-extension.py)

```sh
python scripts/prepare-catalogue-extension.py
python scripts/prepare-catalogue-extension.py --sortie /tmp/ugerod-catalogue-recette.json
```

## Preuves de recette

Les 15 contrôles SQL de matériel et de bandes passent en lecture seule sur DEV. Ils couvrent les exigences simultanées, les alternatives et les quantités, puis la progression et l’allègement avec une bande résistive ou assistante. Ils portent sur les exercices analogues déjà présents. La machine assistée reste à qualifier. [Requête de recette](../../../supabase/qa/catalogue_extension_20261206_preflight_readonly.sql)

Les 38 scripts de la CI Web et le nouveau contrôle du Composer passent sur `70ee5a8` avec le lot local. La recette de sélection a été recadrée sur les seules fonctions qu’elle teste, après l’ajout de fonctions asynchrones au même fichier. Aucun changement de comportement Composer n’est inclus dans le lot catalogue.

L’export Expo SDK 54 a été compilé pour le Web et iOS. Dans Chromium, avec rendu logiciel SwiftShader et viewport mobile de 390 × 844, la vraie fiche du catalogue a chargé les trois profils attendus. Les essais couvrent la présence de la 3D par défaut, le glissement, le zoom, le recentrage, le changement de couleur sans nouveau chargement, l’échec WebGL, le repli 2D et la relance. La galerie a aussi été testée avec un échec réseau sur la pose d’arrivée de la pompe, puis une nouvelle tentative réussie. Un visuel chargé sans métadonnée a conservé la liste des muscles seule. [Planche des trois cas](recette-mannequins.webp)

| Cas | Personnage | Triangles dessinés | Temps jusqu’au premier rendu 3D, Chromium |
| --- | --- | ---: | ---: |
| Pompes avec illustration historique | Masculin | 27 490 | 766–925 ms |
| Portrait féminin de test issu du POC | Féminin | 39 114 | 531–640 ms |
| L-Sit groupé au sol sans illustration | Féminin | 39 114 | 296–330 ms |

Ces valeurs correspondent à deux passages par cas sur ordinateur avec des données de test. Elles ne permettent pas de comparer les performances des modèles. Les conditions de rotation et de zoom natifs sur iPhone restent à mesurer. La preuve féminine utilise un portrait de recette et aucune nouvelle illustration de mouvement n’est publiée. Les trois cas ont aussi été manipulés à partir de l’archive de démonstration extraite, avec un serveur à l’adresse de boucle locale uniquement.

DEV reste à 360 exercices. Aucune migration d’import, activation dans le coach ou publication n’a été exécutée à ce stade.
