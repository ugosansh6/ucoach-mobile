# Qualification de l’extension du catalogue UGEROD

## Décision proposée

**NO GO pour l’activation ou la publication du catalogue.** La recette a confirmé le fonctionnement du choix de mannequin, de la cartographie étendue et d’un parcours pilote en DEV. Le lot complet n’a pas encore de prescriptions qualifiées et de séries médias validées pour chaque exercice. L’intégration proposée s’arrête à la revue du Product Owner.

## Base de comparaison et état réel

| Périmètre | État observé |
| --- | --- |
| Catalogue DEV | 360 exercices, 42 mouvements dans Mes routines, 53 matériels et M01 à M16. Les empreintes des trois référentiels sont identiques avant et après recette. Aucun des comptes ou journaux synthétiques ne subsiste. La dernière migration appliquée reste `20261205110709`. |
| Périmètre du classeur | 112 candidats. 16 créations candidates, 69 variantes, 16 réutilisations ou enrichissements et 11 lignes bloquées au rapprochement. Ces nombres indiquent des orientations de travail et ne fixent pas la volumétrie de livraison. |
| Code du catalogue | Modification locale isolée de `ux-navigation-coach-v1`. La branche distante déclenche la publication Pages à chaque push. |
| Web DEV observé | Le déploiement `dc71c4e` a réussi. Le correctif CI distant `6a468c9` isole les fonctions synchrones du test de sélection du Composer. |
| « Ma semaine » | `COMPOSER_FREE_SELECTION_ENABLED=false` sur la tête vérifiée. Le mode versionné reste en qualification. Le pilote catalogue utilise les contrats actifs. |
| Données et application utilisateur | Aucune migration permanente, activation en DEV ou publication du lot. Aucun changement de STAGING ou PROD. |

Le classeur original a été vérifié avec son SHA-256 `0b02728cf83ed2cc5d45e6463362356a2e55d1c0f10a5f8ce6133308f44cf3f9`. Les dénominations, positions et équipements ont été rapprochés ligne par ligne et les identifiants historiques sont conservés. [Classeur](../UGEROD_Audit_Extension_Catalogue_2026-12-06.xlsx) · [112 décisions](rapprochement.csv) · [Publication DEV observée](https://github.com/ugosansh6/ucoach-mobile/actions/runs/47679642051) · [Interrupteur « Ma semaine »](../../../src/utils/composerFreeSelection.js)

## Référentiels et contenu des fiches

La proposition de migration a été créée avec Supabase CLI puis placée dans `supabase/qualification`. Sous transaction annulée, le référentiel passe de 53 à 67 matériels et de 16 à 19 groupes. Le double passage teste l’idempotence. Les collisions de nom et d’identifiant arrêtent l’opération. [Référentiels préparés](../../../supabase/qualification/20261206180156_catalogue_extension_referentiels_v1.sql) · [Associations historiques préparées](../../../supabase/qualification/20261206180658_catalogue_extension_associations_v1.sql)

- **Matériel.** E53 à E66 couvrent la machine assistée, la Trap Bar et ses disques, le Landmine, le GHD, la barre EZ, le pupitre, le Wrist Roller, le Belt Squat, le Pendulum Squat, le Stair Climber, l’elliptique, l’ancrage bas et le mur d’appui. Les capacités des bancs, le support Nordic, la barre basse, les poignées, le sol glissant, la prise en pince et les hauteurs d’ancrage intermédiaires restent à qualifier. Les conditions du pilote distinguent banc **ou** box pour les pompes, élastique **et** ancrage haut et deux haltères égaux avec une box pour le step-up. Le mur d’appui E65 est distinct de la cible E49.
- **Anatomie.** M17 désigne les avant-bras, M18 les adducteurs et M19 les tibiaux antérieurs. Les propositions historiques ajoutent la préhension à `EX301`, `EX583`, `EX584` et `EX585` et remplacent l’association principale quadriceps d’`GYM025` par les adducteurs. Le cas synthétique de dorsiflexion (ligne 12) vérifie M19 avec une éligibilité automatique vide. `EX421` et `EX423` restent à relire avec la distinction étirement / sollicitation locale. Les étirements ne déclenchent pas de nouvelles associations musculaires par défaut. Les anciens codes M01 à M16 conservent leur sens.
- **Arbitrages.** Le Knee Side Plank est couvert par `EX098` et par `RTN_BENT_KNEE_SIDE_PLANK`. La configuration assise ou allongée de la machine `GYM014` reste à confirmer. Le nom « Planche » continue à désigner deux parcours différents avec `EX095` et `EX572`.

Le dossier individuel conserve les titres, descriptions, consignes et conseils français du classeur ainsi que les propositions de prescription, suivi, familles, patterns et tags. Les quatre fiches pilotes vérifient les contrats et la cohérence FR/EN en conditions de test. La validation éditoriale finale de l’ensemble et les poids sportifs individuels restent ouverts. [Générateur du dossier individuel](../../../scripts/prepare-catalogue-extension.py) · [Analogues DEV](analogues-dev.csv)

## Prescriptions et sélection

### Qualification C2 sur les 112 lignes

Le générateur dérive les fixtures du classeur sans placer les exercices dans les blocs automatiques. Parmi les 112 lignes, 101 ont été évaluées dans deux contextes sans historique de capacité et 11 ont été écartées du test numérique faute de prescription, de latéralité ou d’unité déterminée. Les 202 observations correspondent aux unités et doses remontées par C2. Parmi les 101 lignes testées, 89 ont la forme de dose attendue et 12 présentent un écart. Cela mesure le contrat générique de prescription. La validation des poids de sélection, de l’impact, du stimulus et des seuils de progression se fait avant tout référencement automatique. [Sorties par candidat](qualification-c2.csv) · [Script SQL de la matrice](../../../supabase/qa/catalogue_extension_20261206_c2.sql.in)

Onze maintiens unilatéraux n’ont pas produit de durée par côté dans la matrice générique. Il s’agit des lignes 13, 14, 40 et 44 à 46, puis 48 à 52. Le parcours Routines et les identifiants déjà qualifiés gardent leurs propres contrats. Le cas 63, marche inclinée, donne une durée et laisse la distance vide alors que les deux modes sont proposés dans le classeur. Il faut rattacher la distance à une mesure valide ou qualifier une fiche en temps seul. Deux modalités de machine assistée restent en attente d’une sémantique de contrepoids distincte des bandes. [Justifications ligne par ligne](rapprochement.csv)

### Pilote et matrice des environnements

Le pilote porte sur les lignes 3, 5, 21 et 101. Il a fait passer les filtres matériels négatifs dans les quatre environnements, les alternatives et la quantité ou symétrie des haltères. C2 a prescrit 5 à 8 répétitions totales pour les pompes, 30 à 40 secondes pour la chaise dans le contexte normal, une bande forte pour une progression de la résistance et 8 à 12 répétitions par côté au step-up sans charge automatique en l’absence de capacité établie. Les scores empruntés aux analogues sont limités à ces fixtures transactionnelles. [Pilote SQL](../../../supabase/qa/catalogue_extension_20261206_pilote_rollback.sql)

Le pilote a traversé l’aperçu, la sauvegarde, la compilation Jour J, le démarrage, la sauvegarde et la relecture du checkpoint puis la complétion officielle du Player. Une compilation répétée a retrouvé la même séance et une révision obsolète du checkpoint a été refusée. L’historique a conservé le maintien de 25 secondes, une occurrence ignorée et le détail du step-up à 8 kg avec six répétitions de chaque côté. Le champ agrégé du step-up contient six répétitions alors que le détail représente douze gestes. Il faut vérifier que les écrans de progression et de statistiques indiquent la portée appropriée avant activation. La recette simule l’exécution dans DEV et ne remplace pas un essai du Player sur appareil. [Pilote SQL](../../../supabase/qa/catalogue_extension_20261206_pilote_rollback.sql) · [Affichage de la progression](../../../src/services/progressionService.js)

| Environnement | Profil et intention testés | Budget demandé | Contrat obtenu avant et avec le pilote |
| --- | --- | ---: | --- |
| Maison | Débutant, forme générale, récupération normale, aucun matériel | 30 min | `READY`, 26 min dans les blocs mesurés, zéro matériel incompatible détecté |
| Box | Intermédiaire, conditionnement, récupération normale, box, kettlebell et corde ondulatoire | 45 min | `READY`, 39 min dans les blocs mesurés, zéro matériel incompatible ni recouvrement Skill/WOD |
| Salle | Avancé, force bas du corps, récupération normale, matériel de salle | 60 min | `READY`, séance `GYM_STRENGTH` avec bloc de force |
| Extérieur | Intermédiaire, conditionnement sur route, récupération basse | 25 min | `READY`, `OUTDOOR_CONDITIONING`, bloc de conditionnement présent |

Ce contrôle compare des scénarios représentatifs avec et sans le pilote. Les temps détaillés du helper C4 sont remontés pour Maison et Box. La matrice ne confirme pas une mise en génération des 112 exercices ni la sélection de chaque candidate dans tous les parcours. [Comparaison C4 SQL](../../../supabase/qa/catalogue_extension_20261206_generation_rollback.sql)

## Illustrations, anatomie et recette visuelle

Les 206 WebP candidats ont été contrôlés à une révision épinglée et restent traçables par empreinte. Les 351 URL du registre historique ont également été vérifiées. La série 36 reste rejetée, car le bras change entre les poses. Le manque de preuve sur le mouvement des lignes 30, 56 et 60 empêche de valider leur série. Le portrait féminin sert uniquement à la recette de correspondance. Les nouvelles séries de mouvement sont à produire avec le mannequin féminin officiel. [Relevé des médias](medias.csv) · [Planche de correspondance](recette-mannequins.webp)

Les deux GLB de 658 328 et 980 000 octets conservent leur topologie et leur empreinte. Les masques RGB stockent l’ID dans le rouge et la couverture dans le vert. Le shader réutilise la même palette, et les texels historiques gardent le même ID et la même couverture. Les deux masques d’exécution pèsent 35 040 et 35 314 octets, soit 25 781 octets de plus au total. La texture RG8 de 1 024 × 1 024 utilise 2 Mio dans la visionneuse active, contre 1 Mio auparavant. Les vêtements conservent leur matériau opaque. Les limites des adducteurs suivent la face interne de la cuisse, et les tibiaux antérieurs longent la face antérieure et latérale du tibia. [Anatomie du membre supérieur](https://openstax.org/books/anatomy-and-physiology-2e/pages/11-5-muscles-of-the-pectoral-girdle-and-upper-limbs) · [Anatomie du membre inférieur](https://openstax.org/books/anatomy-and-physiology-2e/pages/11-6-appendicular-muscles-of-the-pelvic-girdle-and-lower-limbs) · [Cartes et sources des modèles](../../../assets/body-map/README.md) · [Planche M17 à M19](recette-nouvelles-zones.webp)

Le clic a identifié M17, M18 et M19 sur les deux modèles dans chaque thème, et la rotation n’a déclenché aucune sélection. La fiche Expo Web a ensuite été rejouée avec illustration masculine, portrait féminin de test, absence d’image et image sans métadonnée. Elle a vérifié couleurs, rotation, zoom, recentrage, repli 2D du même personnage après échec WebGL, disparition du mannequin précédent lors d’un changement de pose et retour après nouvel essai. Les replis des deux mannequins utilisent le même composant. La carte d’intention du Composer reste celle du produit actuel.

Les 38 scripts de la CI Web ont passé localement, ainsi que les trois suites complémentaires de composition et de silhouette. L’export Expo a réussi pour le Web et iOS. Dans le dernier passage Chromium en rendu logiciel, les premières images ont été rendues après 1 446 ms, 674 ms et 376 ms pour les trois cas. Les scènes affichent toujours 27 490 triangles pour le mannequin masculin et 39 114 pour le féminin. Ces temps sont des mesures locales avec données de test. La fluidité, la lisibilité, la reprise et la consommation WebView sur un iPhone physique restent à contrôler. Les parcours statistiques, Aujourd’hui et Mes modèles n’ont pas fait l’objet d’une recette utilisateur complète avec les 112 candidats.

## Mise en circulation et retour arrière

Le catalogue actuel lit directement `public.exercises` et ce référentiel ne porte pas de statut de publication. Insérer des exercices dans cette table avant la recette peut donc les exposer à la recherche ou aux consommateurs SQL existants. La qualification a eu lieu dans des transactions annulées. Les migrations proposées restent hors du répertoire que le CLI applique automatiquement. L’import permanent doit attendre la qualification de chaque lot et une stratégie de visibilité vérifiée sur l’ensemble des points d’entrée. [Lectures du catalogue](../../../src/services/exerciseService.js)

1. Refaire le préflight en DEV avant allocation des identifiants, vérifier les doublons, les alias, le matériel et les associations. Versionner le lot validé, ses médias épinglés et le relevé des champs qu’il enrichit.
2. Recetter l’import et sa seconde exécution dans une transaction. Vérifier la visibilité utilisateur, la sélection automatique, les quatre lieux et les lectures par identifiant avant toute activation. Un exercice sous revue conserve son identité sans entrer dans les listes de choix ou du coach.
3. En cas d’arrêt avant intégration, annuler la transaction. Après une éventuelle ouverture, conserver les identifiants et les séances. Retirer les exercices concernés des sélecteurs et du coach par le mécanisme de visibilité qualifié, puis restaurer les seules métadonnées éditoriales modifiées à partir du relevé de départ. Conserver les liens historiques et appliquer séparément les corrections d’association inverses vérifiées. Ne pas supprimer un exercice déjà cité par le Player ou les statistiques.
4. Faire valider les arbitrages, les scores, les illustrations et la recette physique sur iPhone par Ugo. Relancer les contrôles CI sur la révision retenue avant de pousser sur la branche de déploiement. Garder la version actuellement publiée tant que le GO utilisateur est absent.

Le suivi de la tâche reste dans #48, avec les dépendances routines dans #52 et la recette mobile dans #38. [#48](https://github.com/ugosansh6/ucoach-mobile/issues/48) · [#52](https://github.com/ugosansh6/ucoach-mobile/issues/52) · [#38](https://github.com/ugosansh6/ucoach-mobile/issues/38)
