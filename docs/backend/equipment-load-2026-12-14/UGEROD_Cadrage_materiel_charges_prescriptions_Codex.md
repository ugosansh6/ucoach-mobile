# UGEROD — Cadrage fonctionnel « Matériel, charges et prescription »

**14 décembre 2026 — Proposition à valider avant développement.**

Branche de référence : `ux-navigation-coach-v1`, commit consulté `e3cb7eb8c4ce09c0c0200af785dc4e3b7048efd7`.
Ce document est un contrat fonctionnel de travail, pas une migration ni un ordre de déploiement. La matrice associée `UGEROD_Matrice_charges_443_exercices.xlsx` est le relevé exercice par exercice. Aucune modification du dépôt, du schéma ou des données n'a été effectuée dans ce cadrage.

## 1. Objectif et périmètre

Donner au moteur une représentation exploitable du matériel réellement disponible, interpréter correctement la charge de chaque mouvement, puis restituer la prescription et la performance sans ambiguïté. Réutiliser les acquis existants (inventaire, compatibilité, capacités observées, progression, latéralité, durée, sécurité). Ne pas créer un deuxième moteur de prescription ni faire calculer une charge sportive par le frontend.

Périmètre : Profil > Mon matériel, Aujourd'hui > Préparation, Ma semaine, création et finalisation d'une séance, aperçu, Skill, WOD, renforcement/Salle, Extérieur, remplacement, reprise, saisie du réel, historique/progression. Les routines indépendantes et les exercices sans charge font l'objet de non-régression, pas d'ajout obligatoire d'une charge. Les chantiers multizones et catalogue V23 restent indépendants.

## 2. État de départ constaté

Lecture du référentiel public de production au 14/12/2026, sans données personnelles et sans écriture.

| Groupe | Coach actif | Non activé | Total |
|---|---:|---:|---:|
| Sémantique numérique présente | 51 | 33 | 84 |
| Contrat élastique présent | 12 | 0 | 12 |
| Autres candidats à qualifier | 56 | 19 | 75 |
| Hors premier lot détecté | 241 | 31 | 272 |
| Total | 360 | 83 | 443 |

Les 83 non activés ont aussi `manual_selectable=false` dans ce snapshot. Ne pas les activer implicitement. Les 56 actifs ont `load` dans `tracking_modes` mais aucune ligne `exercise_load_semantics`. Ils ne constituent pas une preuve de bug global : la Salle peut disposer de routes et mécanismes de suivi différents. Les 52 candidats non activés incluent 33 sémantiques numériques déjà déclarées, 3 suivis `load` sans sémantique, 2 assistances machine et d'autres candidats à qualifier. EX667 porte une sémantique numérique, mais son suivi est `time` seul. Les 272 autres n'ont pas déclenché le filtre initial ; ce n'est pas une validation éditoriale définitive de leur absence de charge.

### 2.1 Sources techniques à préserver

- `public.user_equipment_inventory` : `equipment_id`, `inventory_mode` (`non_load`, `load_unknown`, `fixed_load`, `adjustable_load`), `quantity`, `load_kg`, `min_load_kg`, `max_load_kg`, `increment_kg`, `resistance_label`, `active`, `notes`.
- `public.user_environment_equipment_presets` : utilisateur, environnement, ID matériel, quantité. Les charges ne sont pas détaillées dans cette table.
- `public.exercise_equipment_requirements_v2` : `option_group`, `equipment_id`, `min_quantity`, `is_optional`. Au moins un groupe d'exigences compatible ; ne jamais aplatir les alternatives en une obligation cumulative.
- `public.exercise_load_semantics` : `load_scope`, `expected_implement_count`, `symmetric_load`, par exercice et équipement. Portées existantes `per_implement`, `single_implement`, `total_external`. La portée de la charge est indépendante de la portée des répétitions et de la latéralité.
- `public.exercise_band_resistance_profiles` : `assistance` ou `resistance`.
- `public.resolve_user_equipment_inventory` (surcharge environnement) : HOME/UNKNOWN résout l'inventaire détaillé ; BOX/GYM/OUTDOOR renvoient quantité et `load_unknown`.
- `public.exercise_equipment_compatible`, `public.c4_resolve_numeric_load`, `public.c2_solver_prescription`, `public.c2_solver_prescription_pre_band_resistance_v1`, `public.c2_band_resistance_prescription_v1`, `public.program_coach_next_inventory_load_step_v1` : vérifier et étendre les autorités existantes, ne pas dupliquer. Le résolveur numérique exige une capacité répétable confirmée et une charge de l'inventaire confirmée compatible ; l'ancien format frontier a un repli historique. La fonction de progression cherche un prochain palier réel dans le plafond de référence. Ne pas appeler ce plafond un 1RM.
- `catalogue_v23.assistance_prescription` est appelée par le wrapper C2 quand le suivi inclut `assistance` ; préserver cette voie et la qualifier à part.
- Salle : `gym_compile_strength_candidate_item_v1`, `gym_compile_strength_runtime_v2`, `gym_exercise_progress_snapshot_v1`, `gym_normalize_set_actuals_v1`, `gym_enrich_completion_payload_v1` et leurs dépendances. L'existence d'un suivi par série ne garantit pas une prescription numérique résolue.
- Composer : `week_composer_prescription_preview_v1` transporte `load_kg`, `load_scope`, `prescription_json` ; vérifier création, compilation jour J, replanification et swap. `docs/backend/TICKET48_PRESCRIPTION_CONTRACT.md` décrit le contrat de portée/latéralité ; les anciens snapshots ne doivent pas être réinterprétés.
- Frontend : `app/profile/equipment.js` (formulaires actuels et listes d'IDs codées en dur), `src/services/equipmentService.js`, `src/workout/PreparationCheckinV4.js`, `src/workout/WeekComposerV7.js`, `src/services/workoutGenerationService.js`, `src/services/workoutService.js`, `src/components/workout/WodProtocolPlayerV3.js`, `app/workout/session-focused-core.js`, `app/workout/session-arena-core.js`, helpers de présentation et routes d'environnement. Cartographier les producteurs et consommateurs réels, y compris les routes déléguées ; ne pas supposer que le nom de fichier indique la seule autorité.

### 2.2 Vérifications de lecture seule réalisées

Fixtures JSON synthétiques injectées dans les fonctions, aucune séance créée, aucun historique modifié :

| Cas | Résultat observé |
|---|---|
| EX487, barre 15 kg, plage existante 15–250 kg, palier 2,5 kg, capacité confirmée synthétique 200 kg | 200 kg, total_external, confirmé |
| EX487, barre 20 kg, plage 20–250 kg, capacité 150 kg | 150 kg total, confirmé |
| EX308, deux haltères 10 kg + banc, capacité 12 kg par haltère | 10 kg par haltère, total 20 kg |
| EX308, un haltère 10 kg et un 15 kg + banc | Incompatible, aucune charge numérique confirmée |
| EX531, barre + rack, capacité synthétique 100 kg | Compatible en matériel ; aucune charge confirmée par le résolveur commun (sémantique absente) |
| EX487, matériel confirmé, capacité non confirmée | Aucun poids numérique confirmé |

Ces essais prouvent le comportement ciblé du résolveur/compatibilité, pas une recette de tous les producteurs ni du Player. 150/200 kg sont des valeurs de test, pas des recommandations sportives.

## 3. Contrat cible : distinguer quatre informations

1. **Disponibilité matérielle** : équipement et environnement, quantité, caractéristiques réelles, provenance/qualité connue ou inconnue.
2. **Charge réalisable** : poids sélectionnable physiquement pour la combinaison de matériel requise. Une liste de disques permet de la calculer ; elle ne constitue pas un plafond sportif. Une disponibilité inconnue ne veut pas dire poids illimité ni 0 kg.
3. **Capacité sportive** : historique de l'utilisateur sur le mouvement et le contexte matériel compatible ; règle de capacité répétable et garde-fous existants. Ne pas déduire une capacité sportive d'un inventaire ni d'un sexe. Ne pas transférer automatiquement une performance entre exercices, variantes, machines ou conventions incompatibles.
4. **Prescription puis observation** : dose (répétitions/temps/distance), portée, charge, type charge/assistance/résistance, équipement réellement utilisé ; réel saisi/confirmé distinct du prescrit.

La qualité de données doit être explicite. Une charge inconnue doit rester inconnue ; ne jamais inventer un poids ou compléter une case vide par 0. Une charge explicitement réalisée à 0 kg (par ex. disques ajoutés sur une machine autorisée) est distincte d'une donnée absente. La barre à vide a une masse réelle ; ce n'est pas une charge nulle.

## 4. Données à demander à l'utilisateur : par type d'équipement

| Famille | Informations minimales | Précisions optionnelles / calcul |
|---|---|---|
| Haltères / kettlebells / medball / slam ball / sandbag / gilet lesté | Type fixe ou réglable selon objet, poids unitaire, quantité par poids, ou poids inconnu | Pour réglable, plages/paliers si uniformes ou liste réelle de positions ; ne pas inventer les trous d'une gamme |
| Barres olympiques / EZ chargeables / Trap Bar | Barre(s) réelle(s), poids à vide modifiable (15, 20 kg ou personnalisé), quantité, disques compatibles disponibles par poids et quantité si connus | Calcul exact des charges réalisables, barre comprise, avec montage équilibré ; stock commun ou séparé. Pas de champ obligatoire « charge totale maximale » ni plafond produit 100/150/200 kg. Ne pas calculer le poids vide d'après le sexe de l'utilisateur. |
| Barre droite/EZ à charge fixe | Poids total de chaque barre, quantité | Ne pas demander de disques ou paliers fictifs |
| Disques utilisés directement (pinces, etc.) | Poids par disque, nombre | Distinguer d'un disque monté sur barre ; éviter double comptage du stock |
| Élastiques / mini-bandes | Disponibilité ; type si pertinent ; niveau léger/moyen/fort et quantité si connue | Pas de conversion arbitraire en kg. Les niveaux ne sont pas des kg constants. L'assistance a un sens de progression inverse de la résistance. |
| Poulies / machines à pile / machines guidées | Disponibilité, type de charge, convention, quantité si utile ; facultativement liste/paliers disponibles | Charge affichée sur la machine/pile, par pile si deux indépendantes ; machine précise si nécessaire pour comparer les performances. Pas de conversion universelle des ratios mécaniques. |
| Machine assistée | Disponibilité, niveaux d'assistance si connus | Suivi Assistance en kg, séparé du lest/charge externe ; plus d'assistance peut faciliter l'exercice. |
| Traîneau | Disponibilité, poids à vide si connu, disques compatibles et quantité si connus | Convention proposée : disques ajoutés, masse à vide séparée ; tenir compte de la surface et du matériel. Ne pas assimiler à un deadlift ni à une résistance universelle. |
| Supports / box / step / banc / accessoires | Disponibilité ; quantité si une exigence l'utilise | Hauteur/position/type seulement si nécessaire à l'éligibilité ; ne pas rendre ces paramètres obligatoires sans usage moteur démontré. |
| Cardio / mobilité / poids du corps | Disponibilité du matériel si requise | Temps, distance, calories, inclinaison ou niveau si déjà pris en charge ; ne pas introduire artificiellement un champ kg. |

### 4.1 Barre et disques : comportement attendu

Exemple d'inventaire Maison : barre 15 kg, deux disques de 20 kg, deux de 10 kg, deux de 2,5 kg. Le moteur peut déduire 80 kg avec tout le stock et 60 kg (20 + 2,5 kg de chaque côté), mais pas 65 kg (25 kg par côté non réalisables). Il ne doit pas interpoler tous les paliers entre 15 et 80. Autre exemple : stock réellement capable d'atteindre 200 kg + capacité confirmée adéquate => le système doit pouvoir accepter 200 kg, sans plafond UX arbitraire. Ces exemples ne sont pas des prescriptions personnelles.

Si deux barres partagent des disques, ne pas compter deux fois le stock ; les couples de charges réalisables dépendent de la barre choisie. Les quantités doivent être entières positives, les masses décimales positives (une barre seule est une combinaison valide), pas de charge totale négative, ni d'inférence de capacité mécanique du matériel. Les contraintes de sécurité pertinentes (compatibilité, limites réelles connues du matériel, support nécessaire, règles de douleur/fatigue et capacité sportive) restent applicables.

Le modèle actuel `min/max/increment` ne représente pas exactement un stock de disques irrégulier. Codex doit proposer l'extension ou l'adaptateur le plus simple qui conserve les inventaires existants. Représenter les valeurs discrètes réellement réalisables ou une plage régulière vérifiée ; ne jamais convertir silencieusement une gamme irrégulière en plage dense. Les anciennes plages restent utilisables selon leur convention existante, avec provenance historique ; migration non destructive, pas de disque fictif généré. L'inventaire de disques peut rester non renseigné et le moteur utilisera son repli sûr.

### 4.2 Environnements

- Maison : inventaire détaillé utile, car l'utilisateur maîtrise généralement ce qu'il possède.
- Box, Salle, Extérieur : conserver le filtre du lieu et une disponibilité simple par défaut. Autoriser la précision des charges, résistances et quantités **si l'utilisateur le souhaite**. Pas de questionnaire exhaustif sur la salle de sport.
- Les données d'un lieu ne doivent pas écraser celles d'un autre. Le matériel inhabituel peut être ajouté via « Afficher les autres équipements », puis reste visible dans l'inventaire de ce lieu. Distinguer filtre éditorial et règles d'éligibilité/sécurité du moteur ; l'ajout manuel ne doit pas contourner ces règles.
- En absence d'inventaire numérique confirmé, ne pas inventer une prescription. Auditer les routes qui se fondent déjà sur l'historique et proposer une règle cohérente de choix/confirmation utilisateur. Un poids habituel ou suggéré d'après l'historique doit être identifiable et validé par le contrat ; il n'est pas automatiquement une charge disponible dans le lieu.
- Historique comparé à exercice, portée et contexte compatibles. L'identification d'une machine précise (facultative) peut éviter de comparer deux poulies de ratios différents ; ne pas obliger à cataloguer toute une salle. La gestion de plusieurs lieux physiques au sein d'un même environnement est une option à arbitrer, pas une fonctionnalité à créer implicitement.

## 5. Contrat par exercice

La matrice Excel comporte 443 lignes de mouvements : 171 audités en priorité (119 actifs + 52 non activés), et 272 hors premier lot. Les colonnes de constat sont issues du référentiel ; les colonnes Famille cible, Affichage et Action sont des propositions de cadrage, pas des corrections déjà validées. Le champ Player/E2E reste à tester. Les 56 actifs avec suivi load sans sémantique sont en L1. Les 51 contrats numériques et 12 contrats élastiques actifs sont en L2. Les 52 non activés sont en L5. Les 272 autres sont des cas de non-régression et contrôle des variantes.

Pour chaque ID, Codex doit livrer : état actuel, exigences par groupe, modalité suivie, portée physique de charge, nombre d'objets, symétrie, type de charge/assistance/résistance, données d'inventaire nécessaires, route(s) productrices, résultat solveur avec cas synthétique, libellé et unité dans chaque Player concerné, enregistrement du réel et capacité apprise, décision, tests et preuve. Si les données du mouvement ne permettent pas de décider, marquer à arbitrer ; ne pas inférer depuis son nom uniquement.

Exemples prioritaires :

| ID | Mouvement | Situation | Cible à qualifier |
|---|---|---|---|
| EX487 | Deadlift barre | total_external déjà déclaré | Poids total barre comprise, barre/disques réels |
| EX531 | Back squat | suivi load, pas de sémantique | Barre comprise + rack obligatoire ; ajouter contrat après preuve de route |
| GYM001 | Développé couché barre | suivi load/rpe, pas de sémantique | Total barre comprise, banc et sécurité |
| EX308 | DB Bench Press | per_implement, 2, symétrique | 2 × X kg ; total physique 2X, sans doubler à cause des reps par côté |
| EX541 | Fente bulgare DB | load, pas de sémantique | 2 haltères si variante confirmée ; un groupe de support valide ; dose par jambe si prescrite |
| EX576 | Farmer carry kettlebells | load + distance, 2 objets requis ; pas de sémantique | 2 × X kg + distance/temps ; vérifier symétrie |
| EX509 / 510 / 577 | Sandbag | suivi load, pas de sémantique | Poids de l'objet, portée selon dose ; config poids fixe |
| EX516 | Marche lestée | suivi load, pas de sémantique | Poids du lest ajouté + distance/temps ; pas poids corporel + lest par défaut |
| EX507 / 508 / 574 | Traîneau | suivi load, pas de sémantique | Convention masse ajoutée proposée, contexte surface/traîneau |
| EX067 | Traction avec élastique | assistance déclarée | Niveau d'assistance, pas kg de charge externe |
| EX135 | Band Pull-Apart | resistance déclarée | Niveau de résistance, sens de progression correct |
| GYM012 | Presse à cuisses | suivi load/rpe, pas de sémantique | Kg selon convention machine ; distinguer charge affichée et ajoutée, masse du chariot si pertinente |
| GYM026–028 | Smith | suivi load/rpe, pas de sémantique | Convention machine ; barre guidée/contrebalancée distincte d'une barre libre |
| EX624/625 | Traction/dips assistés machine | suivi assistance ; non activés | Audit voie assistance existante ; ne pas activer automatiquement |
| EX652 | Élévations Y poulie | suivi load, deux colonnes/poignées ; non activé | Qualifier par pile ou total, ne pas multiplier arbitrairement |
| EX632/650/665 | Landmine / T-Bar | total_external déjà déclaré ; non activés | Convention de charge à préciser ; pas de changement historique implicite |
| EX667 | Maintien disques en pince | per_implement, 2 ; suivi time seul ; non activé | Qualifier contrat temps+charge, conserver dose |
| EX530 | Extension lombaire | load, support banc lombaire, pas de sémantique | Clarifier variante sans lest / option chargée et matériel |
| EX611 | Mollet unilatéral sur marche | haltère optionnel ; non activé | Ne pas rendre la charge obligatoire ni transformer la variante sans lest |
| EX675 | GHD | machine de support, reps ; non activé | Pas de kg par défaut si mouvement au poids du corps |

## 6. Matérialisation UX : conception cible à valider

### 6.1 Mon matériel — Profil

Fond uni en Dark et White, supprimer l'ancien `welcome-default.jpg` de cette page et les anciens aplats kaki codés en dur ; reprendre les composants/tokens actuels. Titre Bebas Neue. Filtre Maison / Box / Salle / Extérieur sous forme d'onglets. Recherche et catégories illustrées (une image par catégorie, pas d'icône/image par équipement), dépliables dans la même page, plusieurs ouvertes. Familles proposées : Poids & résistance, Structures & supports, Machines de musculation, Cardio, Matériel fonctionnel, Mobilité & accessoires. Masquer les familles vides pour le lieu ; option pour les équipements atypiques. Valider le classement des IDs existants et nouveaux, sans modifier leurs identités techniques.

Grille de cartes neutres, contour kaki si enregistré au profil ; pas de gros aplat vert. Cartes sélectionnées avec résumé utile (2 × 10 kg, 5–25 kg · pas 2,5 kg, 15 kg + disques, léger/moyen/fort, quantité, charge non renseignée). La sélection et la configuration doivent être distinctes : une action claire pour ajouter/retirer, une action ou zone dédiée pour éditer les caractéristiques sans retirer par erreur. Les variantes d'interaction restent à arbitrer sur maquette mobile.

Languette latérale fixe droite, deux chevrons et compteur de matériel sélectionné pour le lieu actif. Ouvre un vrai panneau coulissant superposé qui récapitule et permet d'éditer l'inventaire. Fermer par chevrons inversés et moyen accessible. Catalogue maintenu monté, position de défilement, recherche, catégories ouvertes et brouillon inchangés. Panneau scrollable indépendamment ; respecter safe areas et ne pas masquer les cartes/actions essentielles. Enregistrer les changements avec l'autorité existante ; état enregistré/non enregistré explicite, erreurs/reprises, aucune perte de saisie. Ne pas proposer une nouvelle page de catégorie.

Panneaux de configuration superposés : disponibilité simple (pas de formulaire), quantité, poids fixes (liste poids × quantité), poids réglables (plage ou positions), barre + disques (barres à vide / stock), élastiques (niveaux), machines/assistance (type/convention/niveaux facultatifs). Ne pas rendre un champ obligatoire s'il n'est pas nécessaire. Possibilité « Je ne connais pas les charges ». Préserver les données existantes et l'ancien mode inconnu.

### 6.2 Aujourd'hui / Ma semaine

Le contour kaki signifie « enregistré/disponible dans mon inventaire ». Le point orange signifie « retenu pour cette séance ». Les deux peuvent se cumuler. État accessible non fondé uniquement sur la couleur (rôle, état, libellé). Le bloc replié reprend les cartes retenues, identiques à la grille dépliée, avec détails de charge. La mémorisation de la dernière sélection par lieu reste intacte ; la disponibilité et l'autorisation de séance sont distinctes. Ne jamais modifier l'inventaire permanent depuis une sélection de séance sans action dédiée.

Pour un équipement à plusieurs poids, l'utilisateur sélectionne en principe le matériel disponible, le moteur choisit une charge réalisable. Option à arbitrer : limiter temporairement les poids réellement disponibles ce jour-là sans modifier le profil. Ne pas transformer la préparation en questionnaire sur chaque charge. La sélection planifiée Ma semaine reste prioritaire et les préférences persistantes ne doivent pas l'écraser.

### 6.3 Aperçu / Player / historique

Exemples illustratifs, pas une prescription sportive :

| Cas | Présentation cible |
|---|---|
| Barre | 3 × 5 reps · 100 kg au total · repos prescrit |
| Deux haltères | 3 × 10 reps · 2 × 12 kg (12 kg/haltère) |
| Un haltère | 3 × 8 reps/côté si prescrit · 1 haltère de 10 kg |
| Porté | 30 m · 2 × 16 kg ; ou temps selon contrat |
| Machine | 3 × 10 reps · 45 kg affichés, convention stable |
| Assistance machine | 3 × 8 reps · Assistance 30 kg |
| Élastique | Élastique moyen ; « assistance » si concerné |
| Poids non déterminé | « Charge à choisir » ou formulation cohérente existante ; ne pas afficher 0 kg ni une suggestion comme confirmée |
| Poids du corps | Dose sans champ charge inutile |

Le Player doit distinguer prescrit et réalisé. En Salle : conserver le suivi des séries (reps, charge, RPE si applicable), permettre de saisir/corriger les charges réelles. En Skill/WOD/Extérieur : charge lisible au niveau du mouvement ; collecte du réel adaptée à la mécanique (ne pas imposer une saisie à chaque rep). Préserver séries/tours, temps, repos, latéralité, reprise, modifications/swap et historique. La charge finale doit être transportée par le contrat commun, jamais déduite d'un label ou recalculée par le frontend.

Si une paire d'haltères de 12 kg est utilisée, afficher la quantité et le poids unitaire, conserver la portée per_implement, le total externe seulement si utile. La répétition alternée ou par côté ne change pas le nombre d'objets. Les statistiques de volume doivent utiliser la convention et les quantités réelles, sans double multiplication ; préserver le contrat Ticket 48. Les anciennes séances ne sont jamais réécrites. Pour une convention inconnue, conserver inconnue ; ne pas convertir rétroactivement les kg/haltère en kg totaux ni les valeurs affichées en force mécanique réelle.

## 7. Chantiers proposés et ordre

| Lot | Besoin | Conditions de sortie |
|---|---|---|
| L0 — Contrat commun | Qualification des portées, types de charge, granularité par exercice, inventaire/capacité/réel. Arbitrages barre, poulie, Smith, Landmine, traîneau, assistance. | Dictionnaire documenté, règles approuvées, aucune sémantique concurrente |
| L1 — Écarts moteur actifs | 56 exercices load sans sémantique ; commencer par barre/haltères/KB, puis poids fixes manquants et machines. | Chaque ID qualifié, route réelle prouvée, correction ciblée si nécessaire, tests |
| L2 — Contrats existants | 51 numériques + 12 élastiques actifs, compatibilité, dose et suivi. | Vérifications synthétiques + E2E, aucun changement non justifié |
| L3 — Inventaire par lieu | Barres/disques réels, poids discrets et réglables, quantités, résistances, autres équipements ; précision facultative Box/Salle/Outdoor. | Rétrocompatibilité, données inconnues sûres, RLS, migration testée en environnement isolé |
| L4 — UX | Catalogue illustré dépliable, panneau inventaire latéral, sous-panneaux de configuration, contour kaki / point orange, Player cohérent. | Maquettes approuvées, clair/sombre, mobile, reprise sans perte de scroll ni de saisie |
| L5 — Catalogue non activé | 52 candidats ; qualification des métadonnées et cas particuliers. | Aucune modification des flags sans décision produit séparée |
| L6 — Recette / livraison | Matrice complète, régressions et essais réels multi-environnement ; dossier de mise en production. | Preuves, contrôles et plan de retour arrière ; approbation explicite avant déploiement |

L0 avant tout changement. L1/L2 peuvent avancer en audit parallèle. L3 dépend du contrat ; L4 peut être maquetté en parallèle, mais le branchement ne doit pas figer une sémantique non validée. Les lots ne doivent pas écraser le travail en cours sur le moteur multizone ni les chantiers de catalogue. Prioriser les corrections isolées et testables, pas une réécriture globale.

## 8. Recette et garde-fous

Voir feuille Recette (26 cas, 6 fixtures exécutées, 20 à tester). Ajouter un test par ID et route réellement applicable ; cas positifs/négatifs, matériel absent, paire inégale, plage irrégulière, barres 15/20/personnalisées, >150 et 200 kg synthétiques, données non confirmées, historique incompatible, plusieurs environnements, douleur/fatigue, unité et latéralité, séries/WOD/carry/assistance, swap/reprise, sauvegarde et progression. Tester les valeurs décimales en français et la quantité entière. Ne pas modifier les anciennes prescriptions ni les anciennes observations.

Recette complète : inventaire → sélection séance → génération → aperçu → confirmation → Player → résultats → historique → prochaine prescription. Pour les mécaniques de durée fixe, aucune augmentation de durée/dose non voulue. Maintenir les contraintes du moteur et la logique de récupération, les exclusions de sécurité, l'anti-double génération, la compatibilité des supports. Vérifier accès propriétaire et isolation par compte/lieu. Tests du rendu sur iPhone et Web, deux thèmes, accessibilité et clavier. Aucune attestation de réussite sans preuve.

## 9. Requête reproductible (lecture seule)

Cette requête produit la matrice de départ des 443 exercices (snapshot à rafraîchir avant implémentation). Les candidats sont définis par les exigences de matériel (y compris optionnelles), une sémantique déclarée ou les suivis load/assistance. Le tri est volontairement large : une machine de support ou un exercice de mobilité avec élastique peut être hors charge numérique. Les routines indépendantes hors `public.exercises` ne sont pas comptées ici.

```sql
WITH req AS (
  SELECT r.exercise_id,
         string_agg(r.option_group::text || ':' || r.equipment_id || 'x' ||
                    r.min_quantity::text || CASE WHEN r.is_optional THEN '?' ELSE '' END,
                    ';' ORDER BY r.option_group, r.equipment_id) AS requirements,
         bool_or(e.category IN ('Poids libre','Machine','Lest','Résistance')
                 OR e.id IN ('E24','E86','E85','E94','E96')) AS candidate
  FROM public.exercise_equipment_requirements_v2 r
  JOIN public.equipment e ON e.id=r.equipment_id
  GROUP BY r.exercise_id
), sem AS (
  SELECT exercise_id,
         string_agg(equipment_id || ':' || load_scope || ':' ||
                    expected_implement_count || ':' ||
                    CASE WHEN symmetric_load THEN 'S' ELSE 'N' END,
                    ',' ORDER BY equipment_id) AS semantics
  FROM public.exercise_load_semantics GROUP BY exercise_id
), bands AS (
  SELECT exercise_id, semantics FROM public.exercise_band_resistance_profiles
)
SELECT x.id, coalesce(x.display_name,x.name) AS name,
       x.coach_selectable, x.manual_selectable, x.tracking_modes,
       req.requirements, sem.semantics, bands.semantics AS band,
       (coalesce(req.candidate,false) OR sem.exercise_id IS NOT NULL
          OR bands.exercise_id IS NOT NULL
          OR coalesce(x.tracking_modes,'{}') && ARRAY['load','assistance']) AS audit_candidate
FROM public.exercises x
LEFT JOIN req ON req.exercise_id=x.id
LEFT JOIN sem ON sem.exercise_id=x.id
LEFT JOIN bands ON bands.exercise_id=x.id
WHERE x.library_visible
ORDER BY x.id;
```

## 10. Consigne de reprise à Codex — à transmettre après validation produit

> Tu interviens sur UGEROD, dépôt `ugosansh6/ucoach-mobile`, branche existante `ux-navigation-coach-v1`. Reprendre le présent cadrage et la matrice Excel. Vérifier le HEAD et le statut des travaux parallèles avant toute modification. Commencer par un audit read-only des producteurs/consommateurs et proposer un plan de lots chiffré, des conventions par équipement, une matrice par ID mise à jour et les arbitrages restants. Ne pas implémenter ni migrer en production sans GO distinct. Préserver les IDs/flags, règles de compatibilité, capacités répétables, historique, contrat Ticket 48, durée, sécurité, sélection de séance et préparation V2. Pas de plafond produit arbitraire pour les barres, poids à vide libre, stock de disques exact si connu ; pas de prescription numérique inventée. Pas d'activation de mouvements catalogue non ouverts. Distinguer la preuve du résolveur, la preuve de génération et la preuve du Player. Après validation, développer par lots testables dans une cible isolée ; fournir tests, migrations rétrocompatibles, non-régression et plan de retour arrière. Ne pas modifier les autres chantiers ni créer une nouvelle branche distante sans accord.

## 11. Arbitrages restant à valider

- Barre : inventaire exact des disques proposé en remplacement de la saisie obligatoire max/palier ; conserver une modalité simple « disques non renseignés » et les plages héritées. Confirmer le niveau de détail des disques et du stock partagé.
- Charges par lieu : facultatives dans Box/Salle/Extérieur ; préciser si plusieurs salles physiques doivent être distinguées à terme. Ne pas rendre cette extension bloquante pour l'UX.
- Conventions machines/poulies/Smith/Landmine/traîneau : arrêter les libellés, unités et portées avant modification de métadonnées ; conserver les conventions historiques quand elles sont déjà utilisées, ou versionner si elles changent.
- Panneaux : choisir une action dédiée de configuration versus clic principal, et comportement de sauvegarde (préserver celui existant tant qu'un nouveau n'est pas validé).
- Périmètre V23 : auditer les 83 mouvements non sélectionnables sans activer leur disponibilité. Reprendre le référentiel effectif au moment du GO.
- Progression : aucune nouvelle politique sportive ni hausse automatique de charge sans preuve et validation. Le chantier d'alignement ne doit pas être prétexte à remplacer le moteur existant.