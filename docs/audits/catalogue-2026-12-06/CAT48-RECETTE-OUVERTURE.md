# #48 · Conditions d’ouverture du catalogue

DEV expose 443 fiches sportives et 47 routines. La cartographie V2.2 est active et EX555 conserve son profil historique. La sélection manuelle et celle du Coach sont ouvertes aux 360 sports historiques. Le sélecteur de routines conserve ses 42 fiches historiques. Les sélections V2.3 restent en **NO GO**. La publication Web du socle suit les conditions de recette et de retour arrière ci-dessous.

## Convergence Git et DEV

Le travail local `8f704b1`, `266c36e`, `bb9d3b8`, `990bf1c`, `1092eae` est conservé. Le lot part de `b5e5aff` avec sa documentation Coach. Il reprend le raccord client de `266c36e`, les preuves de qualification et les sources backend finales de `7cda3bb`. Les essais intermédiaires du Product Council restent consultables dans leur chaîne de commits. [Sources de récupération](https://github.com/ugosansh6/ucoach-mobile/commit/7cda3bbccacc17cfdfd076de0a40f9543a337314) · [Manifeste des empreintes](CAT48-DEV-CONVERGENCE.json)

| Version préparée | Version enregistrée dans DEV | Objet |
| --- | --- | --- |
| `20261210003843` | `20261210102845` | Huit consignes de routines |
| `20261210004400` | `20261210102857` | Inventaire par lieu |
| `20261210014523` | `20261210102908` | Lieux déclarés |
| `20261210014650` | `20261210102921` | Contraintes physiques |
| — | `20261210114045` | Textes des deux maintiens |
| — | `20261210160443` | Protection des remplacements réservés |
| — | `20261210171426` | Calcul de la durée par côté en Salle |

Git utilise les sept versions du registre DEV, avec les mêmes contenus. Les sources de `coach-handler` v21 et `generate-workout` v18 concordent avec celles déployées, JWT activé. Le raccord Builder transmet toujours le lieu connu au résolveur d’inventaire. Dans le Player en séries, le libellé affiche la portée explicite de la prescription pour les répétitions, le temps et la distance. La confirmation et les quantités enregistrées utilisent le même contrat d’exécution.

## FLOW-02 · Faisabilité physique

Les parcours qui utilisaient le filtre historique acceptaient à tort EX624, EX625, EX631, EX633, EX645, EX652 et EX682 à la Maison. Le filtre partagé lit désormais les lieux déclarés pour les fiches V2.3. Les 332 couples fiche V2.3 et lieu concordent et les 1 440 couples historiques gardent le comportement antérieur, ainsi que le lieu `UNKNOWN`. Les 353 tests de groupe matériel passent, dont 106 acceptations et 247 refus. Le compilateur Jour J refuse les sept fiches à la Maison même avec le bon matériel. En Maison et en Extérieur, une fiche en consultation seule est refusée pour une nouvelle compilation. Une séance déjà créée revient avec le même identifiant et le statut `ALREADY_READY`. [Matrice matériel et lieux](../../../supabase/qa/ticket48_catalogue_flow02_readonly.sql)

| Condition déclarée indisponible | Fiches vérifiées | Parcours contrôlé |
| --- | --- | --- |
| Mur | EX605, EX612 | Remplacement Musculation en Salle |
| Sauts | EX637, EX638 | Remplacement WOD et Skill en Box |
| Espace de déplacement | EX639, EX642, EX671 | Remplacement WOD et Skill en Box |
| Hauteur libre | EX658, EX681 | Remplacement Musculation en Salle |

Le test exécute le handler Edge avec un transport simulé et vérifie que la déclaration est enregistrée pour la séance courante avant la recherche de candidats. Les RPC réels, sur PostgreSQL isolé, écartent les neuf exercices de l’aperçu et refusent leur confirmation forcée sans modifier la séance ni l’historique des remplacements. Sans déclaration, cette exclusion disparaît. EX605 et EX681 deviennent sélectionnables dans ces scénarios. Les sept autres gardent les refus propres à leur contexte. Le test structurel refuse de garder un exercice qui exige de l’espace dans un WOD réduit ou lors d’un changement de format. Il conserve le snapshot à l’identique. Le chemin SQL de sécurité d’une séance engagée remonte l’absence de substitut et conserve l’échauffement terminé. [Recette SQL FLOW-02](../../../supabase/qa/ticket48_catalogue_flow02_local.sql) · [Recette Edge](../../../scripts/qa-ticket48-flow01-edge.cjs)

Le contrôle des lieux et du matériel intervient dès Jour J. Le parcours de préparation actuel ne collecte pas de déclaration pour le mur, les sauts, l’espace ou la hauteur. Ces quatre conditions tirent leur valeur de l’action de remplacement dans la séance. Le choix technique a été de conserver ce périmètre et le comportement existant lorsqu’une condition est inconnue. Le bouton d’adaptation à la fatigue suit son contrat propre et réutilise les candidats filtrés en Maison et en Box. Les deux cas du slider restent couverts par la déclaration de surface existante.

## FLOW-03 · Prescription, exécution et apprentissage

La campagne V2.3 rejouée avec les correctifs valide 27 combinaisons de cardio continu sur les trois appareils, à 5, 10 et 15 minutes, pour les trois états de récupération. La campagne C2 de référence préserve 240 prescriptions et signale neuf cas cardio sur l’ancienne route. Les 27 essais du parcours Salle stabilisé couvrent le routage dédié. Les tests de maintien et de répétitions par côté retrouvent respectivement 180 secondes de travail et 36 répétitions réelles pour les séries de référence. Les six passages de tractions et dips assistés couvrent 60, 50 et 0 kg, le checkpoint, l’historique, W1 et W4. Les deux machines proposent ensuite 50 puis 0 kg d’assistance et la charge externe reste vide. La recette isolée reproduit les portes indépendantes de consultation, de sélection manuelle et du Coach. Elle vérifie la conservation des favoris et historiques lorsque la sélection est refermée. [Recette V2.3](../../../supabase/qa/catalogue_v23_stabilisation_locale.sql)

Les contrôles Player rejoués couvrent séries unilatérales, répétitions physiques et agrégées, chronomètre par côté, distance par côté, résultats partiels, charge par haltère et reprise. Le test Web du Step-up confirme 36 répétitions pour trois séries de six par côté. Le test de marche inclinée accepte une durée seule et enregistre la distance quand elle est renseignée. Les tests isolés ne qualifient pas encore les prescriptions finales de chacun des 83 sports et des cinq nouvelles routines sur une séance exécutée depuis l’application.

## FLOW-04 · Données lues et relations sportives

L’examen des consommateurs confirme l’utilisation des familles, patterns et de la complexité dans les filtres et classements C2/C4, de la fatigue et de l’impact dans la simulation et les contrôles C3/C4, du coût de transition dans l’estimation de durée et du score cardio dans le bloc cardio Salle. La latéralité et `tracking_modes` alimentent la prescription et l’estimation du travail. La requête sur ces consommateurs ne trouve aucune lecture directe de `stability_requirement`, `mobility_requirement`, `starting_position` ni `energy_system` dans le moteur inspecté.

Les 356 relations historiques sont intactes. Les 22 propositions restent absentes d’`exercise_variants`. Dix remplacements demandés explicitement passent en Salle sous transaction annulée. Les douze réserves disposent d’une protection directionnelle en Gym Strength, Non-WOD et WOD. La preuve DEV couvre 36 refus, dix contrôles de matériel et de récupération et seize swaps historiques. Undo et le choix indépendant gardent leur fonctionnement. Les cas EX628, EX659 et EX673 restent en réserve. Le passage de huit répétitions par côté à cinq au total ramènerait le travail de seize à cinq répétitions par série. [Dossier des 22 relations](CAT48-ARBITRAGES-RELATIONS.md) · [Protection active](CAT48-FLOW04-DEPLOYED-RESULTS.json)

La durée en Salle des trois cas ciblés (Step-Down, Copenhagen Plank, Pallof Press) utilise désormais le calcul C3 pour le travail V2.3 explicitement prescrit par côté. La recette confirme 360 estimations et six scénarios historiques identiques, ainsi que 22 scénarios Composer conformes. Trois progressions assistées restent hors ouverture automatique. Dans le sondage W5, deux performances de la source peuvent établir une préférence pour la cible stricte avant tout résultat sur celle-ci. Les 36 comparaisons de pools Coach concernent un profil avancé synthétique avec sélections V2.3 fermées. [Durée et Composer](CAT48-SIDE-TIMING-DEPLOYED-RESULTS.json) · [Maîtrise des sources assistées](CAT48-COACH-SOURCE-MASTERY-RESULTS.json) · [Pools du Coach](CAT48-COACH-CLOSED-POOL-RESULTS.json)

## FLOW-05 · Recette des parcours

Les parcours couverts comprennent la fiche, le choix du mannequin, le Builder, la reprise de séance Salle, les contrats Player et les générations dans les quatre lieux. En copie isolée, la campagne V2.3 contrôle 996 résultats de sélection. Quatre scénarios Salle sélectionnent des nouveautés. La recette navigateur emploie la fiche et le Player de l’application avec des données synthétiques. Le parcours authentifié complet et les gestes sur iPhone physique restent à confirmer. [Bibliothèque](CAT48-BIBLIOTHEQUE.md) · [Inventaire et reprise](CAT48-FLOW-01.md) · [Cahier iPhone](RECETTE-IPHONE.md)

La convergence a passé les 38 contrôles du workflow Pages, la recette des deux handlers Edge et l’export Expo Web. Le test Chromium en format iPhone a vérifié la rotation, le pincement, le recentrage, les deux replis et les cas des médias absents ou en erreur. Il a confirmé 36 répétitions pour trois séries de six par côté, 180 secondes réparties entre six maintiens alternés, l’assistance à 60, 50 et 0 kg et le cardio avec distance facultative. Le raccord de génération Salle et Extérieur transmet les quantités du lieu et conserve la reprise de l’identifiant existant. En erreur du résolveur contextuel, la génération s’arrête avant l’appel Edge. [Scénarios navigateur](../../../poc/mannequins-v21/qa-catalogue-v23.cjs) · [Contrôle Edge](../../../scripts/qa-ticket48-flow01-edge.cjs)

Les campagnes V2.2 rejouées après les correctifs conservent le ciblage Dos, les échanges en Salle, en échauffement et en WOD, la prescription manuelle, les observations W1–W4 et l’équilibre Full Body. La paire déclarée en Salle est reconnue. Le lot B refuse le scénario avec un seul haltère en Salle alors que deux sont déclarés à la Maison. Deux passages sous le rôle authentifié compilent une séance, échangent EX153 avec EX051 puis restaurent EX153, avant et après démarrage du WOD. Après démarrage, le checkpoint du Player est identique après ces deux opérations. [Recette de sélection V2.2](../../../supabase/qa/catalogue_v22_selection_local.sql) · [Recette du lot B](../../../supabase/qa/ticket48_flow01_runtime_environment_inventory_rollback.sql) · [Recette Swap/Undo](../../../supabase/qa/ticket48_confirm_selected_swap_candidate_rollback.sql)

### Mesures de génération

La comparaison alternée sur copie des correctifs FLOW-02 conserve les sélections, prescriptions et contrôles. Les variantes EX601, EX607, EX609, EX611, EX630, EX646 et EX653 figurent dans les plans Salle de cette copie. En DEV, les 24 plans historiques avant/après les quatre premières migrations puis les six plans Salle du contrôle final concordent. Les mesures portent sur PostgreSQL. [Mesures et protocole](CAT48-PERFORMANCE.md)

## Publication et retour arrière

1. **DEV**. Les sept migrations sont déjà appliquées. Le rapprochement vérifie les empreintes, les sources Edge, les accès au catalogue et l’intégrité du graphe.
2. **Web**. Le push sur `ux-navigation-coach-v1` déclenche le workflow Pages. Avant le push, vérifier les tests, l’export Expo et l’ascendance de `b5e5aff`. Après le push, vérifier le résultat du workflow et la version de l’application servie.
3. **Retour Web**. La version précédente est `b5e5aff` et son artefact Pages est identifié ci-dessous. En cas de régression du client, préparer un commit qui restaure les fichiers client depuis cette version et repasser par le workflow Pages après validation. Conserver les migrations et preuves dans Git. Si la régression est propre au backend, utiliser les procédures versionnées et les définitions capturées en DEV, en ciblant la fonction en cause après validation. [Publication de référence](https://github.com/ugosansh6/ucoach-mobile/actions/runs/48535253609) · [Retour de la protection Swap](../../../supabase/qa/ticket48_flow04_unqualified_swap_pairs_guard_manual_rollback.sql) · [Retour du calcul de durée](../../../supabase/qa/ticket48_v23_gym_side_scoped_timing_manual_rollback.sql)
4. **Activation**. Après autorisation explicite, ouvrir un premier lot de fiches en sélection manuelle à partir de parcours validés sur un appareil, puis qualifier exactement ces fiches pour le Coach sur copie isolée. Conserver la porte Coach fermée jusqu’à son propre GO. Réserver les liens sportifs à une décision distincte. Un retour à la consultation seule utilise les portes existantes et conserve les identifiants, favoris, historiques et prescriptions sauvegardées.

## Critères restants

| Réserve | Effet et prochaine preuve | Responsable |
| --- | --- | --- |
| Relations sportives | Confirmer les conditions et le dosage des douze liens réservés. Valider à part l’autorisation des dix swaps explicites et la capacité effective pour les trois progressions automatiques. | Product Council et Product Owner |
| EX633, EX673 et EX670 | EX633 et EX673 utilisent le mannequin féminin par défaut en l’absence de visuel. EX670 présente uniquement le départ. Valider les futures illustrations et leur métadonnée de personnage. | Product Council et Product Owner |
| EXW037 | L’échauffement Outdoor peut inclure ce mouvement avec une compatibilité non renseignée dans le filtre inspecté. L’écart est présent dans la référence historique. | Développement |
| Parcours connecté | Valider une séance historique aujourd’hui et depuis Ma semaine, ses quantités par lieu, le remplacement et l’annulation, la reprise et la sauvegarde du résultat. Chronométrer la génération côté application avec des entrées identiques. | Product Owner |
| iPhone physique | Vérifier le déroulement du Player, les chronomètres, les interactions 3D et les fiches sur l’appareil avec la version de recette. | Product Owner |

**Décision proposée · NO GO pour la sélection V2.3.** Le ticket #48 reste ouvert pour la recette utilisateur et les arbitrages. La consultation des 490 fiches relève du socle Web.
