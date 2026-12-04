# Exercices personnels dans Mes routines

[Périmètre et état du chantier](https://github.com/ugosansh6/ucoach-mobile/issues/52) · [Bibliothèque privée](https://github.com/ugosansh6/ucoach-mobile/issues/52#issuecomment-7395544065) · [Saisie assistée](https://github.com/ugosansh6/ucoach-mobile/issues/52#issuecomment-7395865718)

## Socle observé

Le lot démarre sur `ux-navigation-coach-v1` à `05155e7`. Le projet Supabase DEV `ugoach` (`fjjhzzwupjhcasoyerym`) contient 360 fiches dans `exercises`, 42 dans `routine_catalogue_exercises`, quatre routines enregistrées et aucune réalisation. Les quatre routines passent le validateur SQL v9. Les dernières migrations Routines concernent la latéralité en intervalles, la capacité Tabata et les valeurs communes de Circuit et Séries. La [CI du socle](https://github.com/ugosansh6/ucoach-mobile/actions/runs/47221339808) a réussi.

Le catalogue dédié a ses propres favoris avec clé étrangère. Les favoris sportifs partagés restent consultables depuis Routines. Les brouillons sportifs `user_session_draft_items` pointent vers `exercises`. Les occurrences `workout_session_exercises` appartiennent aux séances sportives. Les routines utilisent des prescriptions JSONB, les réalisations quotidiennes utilisent la clé compte/routine/date et la reprise conserve le snapshot local de la routine.

## Tables, droits et prescription

- `user_personal_exercises` conserve le nom, les catégories de routine, le mode de suivi, la latéralité, la zone, la référence facultative à `equipment`, les consignes et le texte source. Seul le nom est obligatoire. Une fiche explicitement Kiné porte cette seule catégorie, conformément au contrat du catalogue dédié. Une fiche sans catégorie est utilisable dans chaque catégorie. Un champ `scope` réserve l’extension future, avec `ROUTINE` comme seule valeur autorisée.
- L’API accepte les écritures authentifiées sur les seuls champs éditables. La RLS isole par compte et périmètre. L’archivage reprend `archived_at`, en lecture pour l’intégrité des références historiques. L’accès Mes exercices liste les fiches actives. Les favoris officiels restent dans leurs tables actuelles.
- Une occurrence personnelle contient `exercise_id: null`, le nom et un instantané `personal_exercise` avec l’identifiant privé, les catégories, le type d’effort, la latéralité et les consignes affichées. Le trigger vérifie le propriétaire, le périmètre et les données de l’instantané lors de l’écriture de la routine. Une occurrence déjà enregistrée autorise la reprise de son instantané lors d’une édition ou d’une copie après modification ou archivage de la fiche. Si une autre session a modifié la fiche avant le premier enregistrement d’une occurrence, la sélection doit être rafraîchie.
- Le validateur v10 vérifie l’instantané et délègue à v9 une projection sans la clé ajoutée. Le contrôle `routine_set_recovery_valid` conserve l’alignement exact avec la prescription persistée. Les quantités, tours et repos restent attachés à la routine. Les formats existants et les routines en texte libre suivent le contrat historique. Le Player conserve son exécution en place, avec une prescription de côté explicite pour l’unilatéral et un intervalle chronométré pour un mouvement compatible.
- Les deux catalogues restent les entrées de la sélection officielle et des suggestions Coach. Les prescriptions et identifiants sportifs, leurs favoris, les brouillons de Ma semaine, les réalisations et les autorités C1–C4 conservent leurs chemins existants.

## Vérification et reprise

`node scripts/qa-personal-routine-exercises.cjs` vérifie le contrat JavaScript, la conservation de l’instantané, les anciens exercices en texte libre et la reprise. La recette SQL `supabase/tests/qa_routine_personal_exercises_rollback.sql` couvre les quatre formats, l’accès d’un second compte et le refus des références hors périmètre, la modification et l’archivage. Exécuter uniquement sur une base isolée ou DEV identifié. Le script s’exécute sous transaction avec deux comptes synthétiques et `ROLLBACK`.

Le lot 01 est validé localement sur PostgreSQL embarqué avec les migrations Routines du dépôt, un espace Auth synthétique et une routine déjà enregistrée avant la migration. Ce contrôle complète le rejeu sur DEV.

Migration `20261204000744_ticket52_personal_routine_exercises` appliquée à DEV. La recette SQL sous rollback passe avec deux comptes. Après vérification, RLS active, accès anonyme refusé, contrainte v10 validée, quatre routines conservées, aucune fixture persistée et catalogue 360 + 42. L’analyse sécurité Supabase ne signale aucun avis ciblant les objets du lot.

## Création manuelle

Depuis l’étape 04, « Exercice personnel » ouvre le formulaire. Le compte courant est vérifié à l’écriture, avec le même UUID si l’enregistrement est retenté. La création ajoute l’occurrence au brouillon selon les règles de catégorie, de format et la capacité Tabata. Si la fiche ne peut pas être ajoutée dans ce contexte, elle peut être enregistrée dans Mes exercices. Le formulaire retrouve les zones et le matériel du référentiel existant. L’étape 05 demande une unité quand le type d’effort est absent et le format ne fournit pas déjà le temps d’effort.

Recette sur export Expo dans Chromium, clair 390 px et sombre 320 px, avec réponses Supabase simulées. Le parcours vérifie l’annulation sans écriture, le refus du nom vide, la conservation de la saisie après erreur, l’identifiant stable au nouvel essai, la création avec un nom seul, la configuration de l’unité et l’enregistrement du brouillon devenu routine.

## Mes exercices

La bibliothèque de l’étape 04 offre un accès « Mes exercices » avec recherche, sélection, modification et archivage. Les deux vues partagent la sélection provisoire et son contrôle de capacité. Une fiche archivée sort de la recherche. Une sélection déjà enregistrée garde ses informations et sa prescription. La mise à jour compare `updated_at` pour protéger une édition réalisée entre-temps depuis un autre appareil.

Recette sur Chromium à 390 px avec API simulée. La recherche sans accents retrouve une fiche, la modification et l’archivage se répercutent dans la bibliothèque, une nouvelle routine mélange fiche officielle et exercice personnel, et l’ancienne conserve son nom et ses répétitions.

## Player Routines

Le Player rend les consignes contenues dans l’occurrence. Le passage entre un format libre et un format à intervalles conserve le choix précédemment configuré. Les distances restent proposées en Séries et Circuit. Un mouvement unilatéral demande une prescription de côté à l’étape 05. HIIT peut partager un intervalle selon le contrat existant, Tabata conserve ses huit cycles par bloc et ses huit positions au maximum. Le comptage alterné par côté conserve sa quantité physique.

Les tests JavaScript contrôlent les quatre formats avec exercices personnels et officiels, les budgets de temps, le repos, les transitions, les unités, les côtés, l’interruption et la reprise. La suite du workflow Web et l’export Expo passent localement. Chromium avec API simulée a exécuté les quatre Players, dont reprise après rechargement et validation de la réalisation pour Séries, distance et retour au tour suivant pour Circuit, partage gauche/droite pour HIIT et changement de cycle pour Tabata. Les abandons ne créent aucune réalisation.

## Création assistée

La première page ouvre l’analyse d’un texte libre et laisse le formulaire manuel directement accessible. La page « TON EXERCICE » montre le texte original, le nom modifiable, les traits interprétés, le contexte et les informations absentes. Le formulaire de création sert aussi à modifier le résultat avant confirmation. Les valeurs déjà saisies restent prioritaires. Si le catalogue ne répond pas, le parcours peut continuer avec les éléments du texte. La sélection volontaire d’une suggestion officielle passe par la fiche commune et les contrôles du sélecteur. La confirmation personnelle enregistre le texte original sur la fiche et ajoute l’occurrence au brouillon.

Le parcours a été exécuté dans Chromium à 320 et 390 px, en clair et sombre, sur un export Expo avec API simulée. La variante debout avec élastique ne reprend pas une fiche allongée. La correction du nom et de l’effort, les consignes déjà saisies et le texte source sont sauvegardés. La fiche de la suggestion officielle est consultable et sélectionnable. La création personnelle fonctionne également lorsque cette suggestion est visible. [Corpus, résultats et captures](../qa/mes-routines/exercices-personnels/README.md).

La reconnaissance sépare le texte linguistique, les termes utilisés pour le rapprochement et les contraintes de la variante. Elle écarte les matériels explicitement exclus et vérifie la catégorie, le format et les caractéristiques exprimées avant toute suggestion officielle. Une description incertaine garde son texte original et peut laisser le nom à renseigner. Un côté précis, une modalité mixte ou un accessoire hors référentiel peuvent être repris dans les consignes si l’utilisateur n’en a pas déjà saisi. La création personnelle relit `E00` dans le référentiel existant si la vue ne le fournit pas. [Mesures, ablation de la grammaire et résultats indépendants](../qa/mes-routines/reconnaissance-amelioration/README.md).

Le 4 décembre 2026, le Product Owner a autorisé la Vague 2 sur DEV avec ses limites de reconnaissance. La recette indépendante mesure 18 mouvements identifiés sur 450 et 0 intitulé accepté sur 428 descriptions libres. La compréhension avancée des descriptions libres est reportée au chantier IA Premium #55. Le ticket #52 reste ouvert pour la recette fonctionnelle sur iPhone. [Rapport Vague 2 et anomalies résiduelles](../qa/mes-routines/reconnaissance-vague-2/README.md).

## Bilan de reprise DEV

| Lot | Commit |
| --- | --- |
| 01 Stockage privé et RLS | `b0cf2f2` et migration `20261204000744` |
| 02 Création manuelle | `08d501c` |
| 03 Bibliothèque personnelle | `71f85df` |
| 04 Compatibilité Player | `984da2e` |
| 05 Corpus et attendus | `8713523` |
| 06 Analyse déterministe | `aeed495` |
| 07 Restitution et confirmation | `f99c43f`, réintégré après `015d20f` |
| 08 Stabilisation | Commit de recette référencé dans [le #52](https://github.com/ugosansh6/ucoach-mobile/issues/52) |

Les commits de finalisation `578c75b`, `f2c90b2`, `d2c38d9`, `8f76621`, `b83118f` et `015d20f` sont présents dans l’historique. La suite comprend leurs contrôles de navigation et d’engagement. Chromium vérifie aussi le passage par le récapitulatif, la programmation d’un jour, le retour aux exercices et la conservation de l’engagement local.

La recette SQL du lot 01 a réussi sur DEV sous rollback. La version renforcée de ce script a réussi sur PostgreSQL isolé. Lors du rejeu final DEV, la persistance du catalogue dans les quatre formats a passé et le contrôle de l’empreinte sportive a relu 360 lignes. La campagne distante a été suspendue à la demande du PO. Le [script exact refusé](../../supabase/tests/qa_routine_catalogue_isolation_rollback.sql), avec ses deux suppressions de favoris de test encadrées par rollback, reste en attente de revue.

Les exports Expo Web et iOS, les suites JavaScript du workflow et les tests Chromium sont distincts de la [recette sur iPhone DEV](../qa/mes-routines/exercices-personnels/README.md#recette-authentifiée-sur-iphone-dev). Celle-ci exige un appareil physique et deux comptes DEV pour vérifier le cloisonnement depuis l’interface.
