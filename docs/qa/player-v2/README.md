# Player UGEROD V2 · Cadrage technique et recette DEV

Le Player est exécuté par `SessionFocusedCore` et `EnvironmentSessionCore` depuis `/workout/session`. Le second conserve les blocs spécialisés et les séances issues du Composer. Les deux utilisent le même en-tête, les mêmes couleurs et le résolveur d’illustrations qualifiées. Le WOD conserve `WodProtocolPlayerV3`. Les routines conservent leur Player et leur stockage par compte. La clôture passe par `completion-v3` et le RPC de sauvegarde existant.

La mission écrite et les tickets #3, #38, #43, #44, #48, #52, #55, #57, #68, #77 et #78 ont servi de référence. Le fichier `UGEROD_Player_V2_Plan_de_cadrage.md` v1.45 est absent du checkout et des sources accessibles. La conformité exacte aux décisions D001 à D085 et aux maquettes reste à confirmer. Les signatures installées sont celles disponibles dans Mes routines et l’AMRAP décrit dans la mission. Les autres formes graphiques restent à vérifier avec le document.

## Lecture des contrats

| Domaine | Autorité utilisée | Qualification |
| --- | --- | --- |
| Progression et reprise | Blocs validés et curseurs des renderers, checkpoint existant selon l’éligibilité | Reprendre par l’identifiant de séance. Ouvrir puis fermer Ma séance sans avancer le curseur. |
| Prescriptions et média | Prescriptions et statuts existants, résolution par identifiant de catalogue | Respect du total, du par côté, de la charge, de l’assistance et des temps. Les médias absents libèrent l’espace. Les miniatures restent fixes. |
| WOD | Chronos, tours, étapes, événements et positions de `WodProtocolPlayerV3` | La vue est un état local d’affichage. Les actions de validation continuent d’utiliser l’unité du protocole. |
| Pauses de consultation | Maintien Skill ordinaire avec pause manuelle existante | La description doit être ouverte pendant un maintien. Après cinq secondes de consultation, le chrono est mis en pause via son état existant. La reprise reste explicite. |
| Interruption système | Politiques et points de reprise existants | Vérifier sur téléphone le verrouillage, la mise en arrière-plan, les interruptions audio et le retour. Les chronos WOD, Tabata, cardio, routines et les tests chronométrés gardent leurs propres règles. |
| Cardio Salle et Extérieur | Durée du bloc produite par le contrat cardio, phases existantes, mesures saisies par le sportif | Le raccord manquant de la cible cardio a été réparé sur la base de `gym_build_cardio_block_v2` vérifié en lecture seule. L’allure moyenne de course requiert un temps écoulé et une distance positive saisie. |
| Sauvegarde et analyse | `complete_workout_session_v2` et son délégataire V3, puis analyses existantes | Le client affiche « Séance enregistrée » sur confirmation de sauvegarde. Une défaillance d’analyse autorise l’ouverture du débrief existant. La clôture serveur distingue succès, retour idempotent et retour incohérent. |

## Matrice par écran

Les résultats navigateur utilisent Chromium sur l’application Expo avec un compte fictif et des réponses API isolées. Les résultats Node couvrent les calculs, les contrats et les états de reprise à partir des cas versionnés. Les deux thèmes sont contrôlés, avec des largeurs entre 320 et 768 px.

| Écran | Lieu et origine couverts | Mécanique et état vérifiés | Preuve |
| --- | --- | --- | --- |
| E02 Unlock | Maison, Box, Salle, Extérieur, reprise de séance chargée par identifiant | En-tête, progression, mouvement connu, nom long, zone média absente ou chargement en échec | `qa-player-web/session.cjs` et `qa-composer-player-progress.cjs` |
| E03 Warm-up | Maison/Box et blocs Composer compatibles | Trois tours historiques, ordre des mouvements et doses du contrat de préparation | `qa-session-quick-evolutions.cjs` et `qa-composer-player-progress.cjs` |
| E04 Tabata | Maison et Box depuis le Player, runtime spécialisé contrôlé par les tests Node | 20 s / 10 s, huit tours, phase effort et récupération, mouvement actif et aperçu suivant, pause et reprise, arrêt anticipé | `qa-player-web/guided.cjs` et `qa-composer-tabata-runtime.cjs` |
| E05 Skill répétitions | Salle au Player, séries libres Composer | Quantités exactes, unités, série confirmée, actuals partiels, distance, assistance et côtés selon le contrat | `qa-prescription-execution.cjs` et `qa-composer-player-progress.cjs` |
| E06 Skill chronométré | Salle au Player | Maintien et repos par côté, compteurs alignés, assistance non présaisie, consultation prolongée, reprise explicite | `qa-player-web/guided.cjs` |
| E07 Renforcement | Salle, bloc spécialisé | Séries, charge saisie, annulation préservée par les cases existantes, repos et série à suivre | `qa-player-web/strength.cjs` et `qa-prescription-display.cjs` |
| E08 Superset et Circuit | Salle, blocs spécialisés et WOD Circuit | Séries et tours, miniatures, résultat et repos du circuit. La qualification de l’enchaînement réel par paire des Supersets historiques reste suivie dans #44. | `qa-player-web/strength.cjs` et `qa-player-web/wod.cjs` |
| E10 WOD mouvement | Maison, Box, Salle | AMRAP, For Time, Circuit. Mouvement, description et validation à l’unité du protocole. | `qa-player-web/wod.cjs` |
| E11 WOD liste | Maison, Box, Salle | Miniatures et retour entre vues. Temps, tours et reprise conservés, sans pause de consultation pour les WOD continus. | `qa-player-web/wod.cjs` |
| E12 Mécaniques chronométrées | Les quatre lieux selon l’éligibilité des blocs | Cap, intervalles, maintiens, transitions, pause, résultat complet ou partiel. Les variantes spécialisées restent qualifiées par leurs contrats existants. | `qa-wod-protocol-audit.cjs`, `qa-mechanic-duration-player.cjs`, `qa-wod-hold-timer.cjs` |
| E13 Mécaniques progressives | Maison au Player et cas synthétiques multi-formats | Étape et résultat partiel, valeurs exactes, échec et résultat transmis. Contrats Ladder, Couplet, Pyramid et Progressive Interval. | `qa-player-web/completion.cjs`, `qa-wod-protocol-audit.cjs`, `qa-composer-wod-runtime.cjs` |
| E14 Cardio et Extérieur | Salle et Extérieur, blocs spécialisés | Continu, intervalles, mixte, reprise, absence de mesure et distances saisies, allure de course, cardio avant renforcement | `qa-player-web/cardio.cjs`, `qa-composer-outdoor.cjs`, `qa-ticket70-outdoor.cjs` |
| E15 Routines | Mes routines | Séries, Circuit, HIIT et Tabata. Profil privé, repos par côté, mise de côté, reprise, abandon et enregistrement isolé. | `qa-routine-web/player.cjs` |
| E17 Récupération | Salle, WOD Circuit et Tabata Maison/Box | Série ou exercice suivant, temps existant, mise en pause et récupération automatique selon la mécanique | `qa-player-web/guided.cjs`, `qa-player-web/strength.cjs`, `qa-player-web/wod.cjs` |
| E18 Transitions | Extérieur et transitions de protocole | Prochain bloc visible quand une transition exécutable existe, passage explicite et progression. | `qa-player-web/strength.cjs` et `qa-player-web/cardio.cjs` |
| E19 Description | Maison, Box, Salle, Extérieur | Consignes accessibles avec et sans média, maintien Skill mis en pause uniquement après consultation explicite, WOD continu inchangé | `qa-player-web/guided.cjs`, `qa-player-web/wod.cjs`, `qa-exercise-names.cjs` |
| E20 Ma séance | Quatre lieux | Raccord du nouvel en-tête, prescriptions, compteurs et garde du remplacement/changement. Signature compacte dans le sélecteur. | `qa-player-web/session.cjs` et `qa-session-overview.cjs` |
| E25 Fin de séance | Salle et Maison au Player | Deux questions non présélectionnées. Réalisé partiel, questions conditionnelles, double clic, réponse de sauvegarde perdue, échec d’analyse et débrief. | `qa-player-web/completion.cjs` et `qa-player-presentation.cjs` |

## Matrice par origine et risque

| Origine ou scénario | Preuve disponible | Recette restante |
| --- | --- | --- |
| Aujourd’hui | Routes réelles du Player dans Chromium avec séances déjà générées fictives pour les quatre lieux. Contrôles de préparation et de visibilité du WOD. | Génération et clôture réelles de bout en bout avec un compte de recette DEV. |
| Ma semaine | Transport de l’identifiant exact, rechargement et protection des séances engagées dans les contrôles Composer. | Ouvrir une séance planifiée puis rejouer son checkpoint en environnement authentifié. |
| Composer | Matrices de prescriptions, curseur, garde et occurrences contrôlés par les scripts versionnés. Rechargement d’un For Time Box avec le même tour validé et chrono toujours en pause dans Chromium. | Enchaîner la création, la compilation et le Player sur chaque contexte éligible. |
| Modèles et programmes personnels | Tests de modèles et brouillons, conservation des doses, révisions et erreurs. | Démarrer depuis un modèle et un programme sur DEV et valider le réalisé de bout en bout. |
| Swap, Undo et adaptation | Tests des options, garde des instances réalisées, persistance, changement de format, reprise et résultat partiel. | Rejouer les protections en Web authentifié et les cas spécialisés ouverts dans #77. |
| Réalisations complètes, partielles et non réalisées | États et calculs de score dans les 15 familles WOD. Actuals et charges des séries, repos, refus, cas de clôture et simulation des retours RPC. | Comparer historique, journal d’occurrences et progression dans le flux réel côté DEV. |
| Accessibilité | Contraste des textes et actions partagés, comptage accessible, libellés, vue sélectionnée, réduction des animations et absence de défilement horizontal imprévu. | VoiceOver, TalkBack, grandes tailles de texte et conditions d’effort sur matériel physique. |

## Résultats techniques

- 47 scripts Node du workflow et 3 contrôles complémentaires sur l’hydratation du Player Composer, la durée des mécaniques et l’échauffement.
- 26 scénarios Chromium sur l’export local. Quatre parcours de socle, deux Tabata, un maintien Skill, trois parcours de renforcement, une transition, quatre WOD dont la reprise Composer, quatre cardios, trois fins de séance et quatre routines. Les chronos, scores et données transmis ont été vérifiés avec des fixtures isolées.
- Exports Expo Web, iOS et Android réussis. Les deux exports mobiles comprennent le bundle Hermes et les ressources. La recette iPhone et Android physique reste à faire, notamment les interruptions système et les lecteurs d’écran.

## Captures

Captures Chromium sur l’export local avec des données fictives.

| Parcours | Captures |
| --- | --- |
| Player guidé | [Tabata en effort, sombre](captures/tabata-effort-dark.png) · [Tabata en récupération, clair](captures/tabata-recuperation-light.png) · [Maintien Skill, 320 px](captures/skill-maintien-clair-320.png) |
| WOD | [AMRAP en vue mouvement, sombre](captures/wod-amrap-mouvement-dark.png) · [For Time en vue liste, clair](captures/wod-for_time-liste-light.png) |
| Cardio et routines | [Allure d’une course extérieure, clair](captures/cardio-exterieur-allure-clair.png) · [Routine Tabata, sombre](captures/routine-tabata.png) |
| Fin de séance | [Difficulté, sombre](captures/fin-question-1-dark.png) · [État physique, clair](captures/fin-question-2-light.png) · [Confirmation de sauvegarde, sombre](captures/fin-enregistree-dark.png) |

## Rejouer les contrôles

Le workflow Web DEV est déclenché par la branche `ux-navigation-coach-v1`. Il vérifie la suite Node, exporte le Web Expo et publie sur GitHub Pages. `scripts/qa-routine-web/server.cjs` sert un export Web local sur le port 3000. Les tests ciblés se trouvent dans `scripts/qa-player-web` et `scripts/qa-routine-web/player.cjs`. Les scénarios interceptent les appels backend. `UGEROD_QA_PLAYWRIGHT` permet d’indiquer le module Playwright installé. Pour vérifier le déploiement, `UGEROD_QA_ORIGIN` indique l’URL complète du Web DEV avec le `/` final et `UGEROD_QA_AUTH_KEY` le nom de la clé de stockage de session générée par le client Supabase. `UGEROD_QA_ARTIFACTS` indique le dossier des captures.

## Livraisons

| Lot | Commit | Workflow Web DEV |
| --- | --- | --- |
| Socle graphique | [99e773e](https://github.com/ugosansh6/ucoach-mobile/commit/99e773e64c488ed5de8ed5d35f796442047fcb8f) | [51644270958](https://github.com/ugosansh6/ucoach-mobile/actions/runs/51644270958) |
| Players guidés | [ab9dc25](https://github.com/ugosansh6/ucoach-mobile/commit/ab9dc25eb9b6bf700f98032f77dec9f000f29e55) | [51645481713](https://github.com/ugosansh6/ucoach-mobile/actions/runs/51645481713) |
| WOD | [eee368c](https://github.com/ugosansh6/ucoach-mobile/commit/eee368c1788d9538d67721eef24e756da7336357) | [51646244633](https://github.com/ugosansh6/ucoach-mobile/actions/runs/51646244633) |
| Autres Players | [ffd17e3](https://github.com/ugosansh6/ucoach-mobile/commit/ffd17e3a5da5a224046efa0325e83b076496265a) | [51787357455](https://github.com/ugosansh6/ucoach-mobile/actions/runs/51787357455) |
| Fin de séance | [a756030](https://github.com/ugosansh6/ucoach-mobile/commit/a7560302e8d039fdf3def791c264207c704882f5) | [51787943976](https://github.com/ugosansh6/ucoach-mobile/actions/runs/51787943976) |

Les preuves finales et la recette utilisateur sont suivies dans [#38](https://github.com/ugosansh6/ucoach-mobile/issues/38). Le Player est accessible par les parcours habituels sur le [Web DEV](https://ugosansh6.github.io/ucoach-mobile/).
