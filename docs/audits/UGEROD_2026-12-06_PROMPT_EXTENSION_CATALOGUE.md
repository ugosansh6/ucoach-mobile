# UGEROD — Extension du catalogue d’exercices (audit validé le 6 décembre 2026)

## Mission et source de vérité

Réaliser le chantier fonctionnel validé par Ugo : enrichir la bibliothèque UGEROD sans dégrader le coach intelligent, le Player ni la qualité visuelle. Le périmètre est celui du classeur original **UGEROD_Audit_Extension_Catalogue_2026-12-06.xlsx**, à déposer dans `docs/audits/UGEROD_Audit_Extension_Catalogue_2026-12-06.xlsx` (dépôt du fichier binaire encore à effectuer). SHA-256 du fichier original : `0b02728cf83ed2cc5d45e6463362356a2e55d1c0f10a5f8ce6133308f44cf3f9`. Si le classeur manque, récupérer le fichier original fourni par Ugo ; ne pas reconstituer ou inventer ses lignes. Bloquer les écritures catalogue tant que le classeur n’est pas accessible.

Onglets : Synthèse, Fiches exercices, Mapping technique, Sources et médias, Points de validation. Baseline audit : 360 entrées DEV, 112 candidats (110 créations recommandées + 2 arbitrages), 206 références WebP. Cible indicative : 470 entrées hors arbitrages et sous réserve du delta réel depuis l’audit. Source médias : https://github.com/hitmanrepo/open-exercise-illustrations/blob/main/exercises.json (blob SHA audité : 4c0476c83c37e35323fee8510a1e059808cc7b13 ; licence CC0-1.0 déclarée, vérifier les droits et la version des fichiers). Ne pas importer les autres exercices source sans validation produit.

## 1. Analyse préalable et organisation

- Lire les instructions du dépôt, le backlog GitHub, les migrations, le référentiel et l'état actuel du chantier 3D. Contrôler branche, commits locaux/distants, modifications en cours et environnement Supabase ciblé. Relever les tickets existants et consolider sans doublons.
- Vérifier le delta actuel sur les noms techniques, noms affichés, descriptions, matériel, associations, médias, variantes et parcours Skill. Refaire le rapprochement avec les 112 lignes ; conserver les IDs et historiques existants. Un exercice déjà ajouté depuis l'audit doit être enrichi si nécessaire et non recréé.
- Présenter un plan par lots et un tableau des écarts : création / enrichissement / variante / bloqué, avec motif et décompte. Aucun changement de production non validé, aucune migration destructrice, aucune écriture tant que le fichier ou les dépendances requises manquent.
- Isoler le chantier des travaux 3D actifs ; ne pas créer de branche concurrente ou de composant parallèle sans nécessité. Tester d'abord dans l'environnement de développement prévu et utiliser les conventions de migration/version du projet.

## 2. Référentiels matériel et musculaire

Reprendre les IDs existants ; créer les nouveaux IDs selon la convention réelle après vérification. Vérifier machine assistée tractions/dips, Trap Bar, Landmine, GHD, barre EZ, pupitre biceps, Wrist Roller, Belt Squat, Pendulum Squat, Stair Climber, elliptique, barre basse et appuis stables, surface glissante, plaques, supports, capacités des bancs (plat/incliné/décliné), poignées et ancrages d'élastique. Distinguer équipement obligatoire, alternatives et capacités ; ne pas confondre AND et OR, ni supposer qu'un matériel disponible possède tous ses accessoires.

Ajouter les groupes validés avant-bras, adducteurs, tibiaux antérieurs à la taxonomie et aux cartes musculaires 2D et 3D masculine/féminine. Préserver M01–M16 et leurs significations, y compris les groupes hors rendu anatomique. Ne pas attribuer arbitrairement un ID existant aux nouveaux muscles. Vérifier les associations du catalogue historique pertinentes, notamment grip/suspensions/portés, travail latéral des jambes et chevilles. Corriger les erreurs anatomiques du catalogue externe (ex. Copenhagen Plank : adducteurs ; Tibialis Raise : flexion dorsale). Distinguer muscle sollicité, stabilisateur et zone étirée ; ne pas assimiler mobilité à fatigue locale.

## 3. Fiches et intégration des 112 candidats

Prendre les lignes du classeur comme périmètre validé ; respecter les textes français et le tutoiement, la terminologie d'affichage UGEROD, descriptions courtes et instructions numérotées. Contrôler la conformité à l'exécution illustrée. Renseigner description, instructions, tips, nom interne stable, display_name, exercise_type, difficulty, technical_complexity, movement_pattern, exercise_family, body_region, training_focus, starting_position, movement_side, home_friendly, equipment_requirement, notes, image_path et les autres champs réellement requis.

Arbitrages obligatoires :
- seated-leg-curl : vérifier GYM014 Machine Leg Curl. Enrichir l'entrée existante si elle couvre déjà la version assise ; créer une variante distincte si machine et exécution différentes justifient un suivi propre.
- knee-side-plank : EX098 Side Plank prévoit déjà les genoux fléchis. Créer une régression autonome uniquement si le moteur peut la prescrire et suivre ses performances séparément ; sinon enrichir l'existant.

Contrôler les homonymes Bodyweight Good Morning et Planche, sans fusionner des usages ou exercices distincts ni perdre les historiques.

Créer/compléter les relations exercise_muscles, exercise_equipment, exercise_body_zones, exercise_tags, exercise_variants, exercise_constraints et exercise_band_resistance_profiles selon les schémas et conventions actuels. Respecter les axes de progression/régression/substitution et les contraintes de matériel, niveau et impact. Ne pas mettre automatiquement une variante spécialisée au même poids de sélection que les mouvements de base.

## 4. Illustrations et mannequins 3D — exigence non négociable

Vérifier individuellement les 206 références source : fichier accessible et décodable, licence, cadrage, mouvement, équipement, positions start/mid/end/hold, latéralité, cohérence du personnage et direction artistique. Utiliser le pipeline média existant (stockage, cache, format, manifest, attribution). Conserver toutes les illustrations masculines et féminines existantes validées ; ne pas écraser les assets générés spécifiquement pour UGEROD. Les images du dépôt source déjà disponibles sont à réutiliser si conformes. Les nouveaux visuels à produire pour les exercices encore non illustrés doivent utiliser le mannequin féminin officiel.

La carte musculaire est sélectionnée **en fonction du personnage de l'illustration affichée, jamais selon le sexe ou les préférences du compte utilisateur** :

| Illustration | Carte 3D prioritaire | Repli 2D |
|---|---|---|
| Masculine | Mannequin masculin | Silhouette masculine |
| Féminine | Mannequin féminin | Silhouette féminine |
| Aucune illustration | Mannequin féminin | Silhouette féminine |

- Identifier visuellement le personnage réel de chaque série d'images existante et nouvellement importée. Ne pas supposer que tout le dépôt source est masculin. Ne pas déduire le profil depuis le nom du fichier, le nom de l'exercice ou le compte.
- Réutiliser la métadonnée explicite et persistante déjà prévue dans le chantier 3D ; si absente, proposer un champ/enum cohérent avec l'architecture (ex. male/female). Migrer et renseigner les médias historiques aussi. Cas ambigu/mixte : signaler, résoudre ou harmoniser la série avant activation ; pas d'affectation silencieuse. Si image indisponible au rendu, appliquer le comportement sans illustration ; si modèle 3D indisponible, repli 2D du même profil lorsque possible, jamais bascule silencieuse vers un modèle 3D de l'autre profil.
- Garder un seul composant de visualisation, deux modèles, une taxonomie musculaire commune et mêmes règles de coloration primaire/secondaire, rotation, zoom, interaction, thèmes, accessibilité et repli. Adapter anatomiquement les trois nouveaux groupes sur les deux modèles, sans dégrader les zones existantes. 3D par défaut. Vêtements opaques, sans lignes musculaires traversant le tissu ; respecter les solutions visuelles validées pour les muscles recouverts.
- Contrôler le changement d'exercice, le cache et le chargement : aucun mannequin résiduel du précédent exercice. La métadonnée suit l'illustration quand elle est remplacée. Ne pas mettre en production un chantier dépendant du mannequin féminin tant que ce dernier et son repli cohérent ne sont pas validés. Ne pas redévelopper les modèles en parallèle du chantier 3D en cours.

## 5. Coach intelligent : prescriptions et sélection

Utiliser le mapping du classeur comme proposition et non comme données moteur certifiées. Calibrer d'après les règles existantes et exercices analogues les scores fatigue/cardio/impact/stabilité/mobilité, energy_system, selection_weight, transition_cost, usable_for, prescription_type, tracking_modes, warmup_eligible, warmup_role/intensity/only, wod_role et tabata_eligible. Documenter les décisions, conserver les valeurs admises, éviter les valeurs par défaut arbitraires. N'activer un mouvement dans le moteur que si ses prescriptions et son suivi sont compatibles.

- Machines assistées : augmentation du contrepoids = diminution de la difficulté. Définir la sémantique de charge assistante dans le suivi, la progression et les substitutions ; ne jamais appliquer une progression de charge classique. Contrôler aussi les bandes assistantes vs résistantes, l'ancrage et le profil de résistance ; ne pas convertir arbitrairement les bandes en kilogrammes.
- Latéralité : vérifier chaque mouvement (notamment kickback élastique, rowing poitrine en appui, élévations à la poulie, Pallof et Woodchop). Nombre de répétitions par côté, temps par côté, alternance, total et durée réelle cohérents.
- Mobilité active : Warm-up adapté. Étirements statiques/auto-massages : routine/récupération selon les possibilités actuelles, pas de WOD arbitraire. Skill : uniquement dans les progressions effectivement pertinentes. Isométriques : chronomètre adapté. Cardio : temps/distance/calories uniquement si mesure réellement disponible. Pliométrie : impact, niveau et fatigue correctement filtrés.
- Respecter les formats Maison, Box, Salle, Extérieur, le choix du lieu et du matériel, le renforcement seul explicitement autorisé, les séances libres/manuelles et les règles de composition existantes. Préserver les parcours Skill et éviter les doublons de mouvement dans une séance. Pas de modification générale du moteur en dehors des besoins démontrés.

## 6. Recette et critères d'acceptation

Créer une migration/version catalogue idempotente et traçable, avec stratégie de retour arrière non destructive et contrôles de cohérence. Pas d'activation globale anticipée. Tester :
- rapprochement des 112 lignes, unicité IDs, absence d'orphelins, comptage des créations/enrichissements/variantes/exclusions, médias par exercice, associations et droits ;
- chaque fiche française, sélection et substitution avec matériel disponible/indisponible, restriction et niveau, progression et historique ;
- générateur Maison/Box/Salle/Extérieur, Today, Ma semaine, création manuelle, Mes modèles, routines si disponibles, Player et progression, blocs et durées ;
- charges classiques et assistantes, bandes, isométrie/timer, reps par côté, cardio, éligibilité warm-up/Skill/WOD/renforcement ;
- cas masculin, féminin, sans image, remplacement d'illustration, navigation rapide, échec 3D/repli 2D, colorations sur les trois groupes nouveaux pour les deux silhouettes, thèmes et performance mobile/iPhone ;
- non-régression des exercices, médias, séances, profils et historiques existants.

## 7. Livrables

Mettre à jour le ticket/backlog unique et la documentation ; joindre le rapport de rapprochement final ligne par ligne, le mapping technique final et ses justifications, le bilan médias (profil visuel vérifié, droits, liens, images rejetées), les migrations/scripts et tests, les résultats de recette, les écarts et dépendances 3D, la volumétrie réelle et les actions restantes. Fournir des preuves visuelles des trois cas de sélection de silhouette. Ne pas déclarer la recette ou l'intégration terminée sans preuve. Soumettre les arbitrages et la recette à Ugo avant publication en production.
