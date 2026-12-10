# CAT48 — Récupération du backend DEV et qualification du contrat FLOW-04
10 décembre 2026. Reprise autorisée par le PO pendant indisponibilité de Codex. Aucune publication, aucune ouverture V2.3. Ce rapport et le commit de récupération ne remplacent pas les cinq commits locaux de Codex ni ses preuves client.
## 1. Récupération exacte
Parent : b5e5aff302686226f1b2c7231ec60c90b05b3479, branche distante ux-navigation-coach-v1 inchangée. Commit de récupération hors branche : eb39f0d657399f2b2ecbbe14299e71f666707ab4.
Les cinq fichiers SQL sont les textes exacts de statements[1] du registre DEV, sans réécriture ni rejeu :
| Version | Nom | MD5 du texte du registre |
|---|---|---|
| 20261210102845 | ticket48_routine_movement_instructions | 338d68733d37c6b4180a604baa7dfea9 |
| 20261210102857 | ticket48_flow01_runtime_environment_inventory | 9e5acb1d2f001f98c0766c94bba05b80 |
| 20261210102908 | ticket48_flow02_declared_catalogue_venues | dac8a5adf72221edf659775bd382f380 |
| 20261210102921 | ticket48_flow02_runtime_physical_constraints | 8885052d3380a60aa548d1343291f4b3 |
| 20261210114045 | ticket48_routine_timed_instructions_wording | fd20f00397041dd528ff2e6e3a4d1440 |

Les deux index.ts sont les sources exactes récupérées des fonctions déployées : coach-handler v21, generate-workout v18, JWT vérifié. Les sept fichiers ont été relus et comparés caractère pour caractère. Aucun fichier client et aucune recette de Codex n'ont été reconstitués. Les timestamps SQL sont ceux du registre appliqué et non les timestamps des fichiers locaux préparés. Lors de la convergence, rapprocher les noms, contenus et empreintes des fichiers locaux avant de fusionner ; ne pas créer de doublon de migration, ne pas rejouer le lot.

## 2. Contrat réel des relations
Source des 22 relations : supabase/qualification/catalogue-v23.json sur la branche habituelle ; arbitrage PO validé, consigné dans #48, commentaire 7584781371. Le dossier local CAT48-ARBITRAGES-RELATIONS.md n'est pas accessible ; comparaison finale nécessaire. Table existante public.exercise_variants : 356 lignes, FK des deux côtés vers public.exercises, clé (exercise_id,target_exercise_id,variant_type). Les substitutions sont lues sous le type equivalent, les autres sous progression/regression. relation_axis, constraint_relief, stimulus_similarity, priority, is_preferred et coach_note existent mais une note textuelle ne garantit pas une condition d'exécution. Aucun score, priorité, seuil sportif ou nouveau type adopté.
Les 22 sources sportives existent, sont fermées au Coach et ont usable_for vide pendant fermeture. 21 cibles sont des sports éligibles Coach ; une cible n'existe que dans les routines. Aucune des 22 relations n'est enregistrée, dans les deux sens. Aucun nouveau membre de skill_path constaté sur les 22 sources. Le contrat de bloc cible reste un garde-fou, pas une justification de modification des rôles historiques.

## 3. Matrice d'arbitrage et préqualification
« Sondé » signifie uniquement insertion transactionnelle de la relation dans le schéma existant et contrôle des portes, pas un swap complet réussi. « Réservé » signifie ne pas intégrer automatiquement dans la table sans résoudre la condition existante ou démontrer la faisabilité. Aucun lien inverse inféré.

| Source → cible | Décision PO | Suite technique |
|---|---|---|
| EX601 → EX062 | Substitution favorable | Sondé equivalent ; vérifier matériel, dose et bloc en recette |
| EX602 → EX062 | Régression conditionnelle | Réservé : inclinaison/assistance TRX doit réduire la difficulté réelle |
| EX603 → EX009 | Régression favorable | Sondé regression ; pas d'équivalence de performances |
| EX604 → EX071 | Substitution favorable | Sondé equivalent ; vérifier prise disponible et capacité |
| EX606 → EX420 | Régression conditionnelle | Réservé : Knee Flexion vs Hinge historique, pas d'équivalence stricte |
| EX609 → EX153 | Substitution conditionnelle | Réservé : contrôle de descente et cible WOD seule ; source proposée STRENGTH |
| EX613 → RTN_COPENHAGEN_SHORT | Régression conditionnelle | Réservé : FK incompatible (routine), ne pas dupliquer ni contourner la séparation |
| EX614 → EX087 | Préparation/apprentissage | Réservé : reps vs time, hors régression automatique |
| EX615 → EX515 | Substitution favorable | Sondé equivalent ; pas de conversion élastique/kg |
| EX624 → EX071 | Progression favorable | Sondé progression ; vérifier assistance, capacité et dosage |
| EX625 → EX472 | Progression favorable | Réservé : source proposée STRENGTH, cible Skill/WOD et patterns divergents ; ne pas changer les rôles pour passer la recette |
| EX628 → EX131 | Substitution favorable | Sondé equivalent ; unilatéral et appui, recalcul dose |
| EX633 → GYM014 | Substitution favorable | Sondé equivalent ; machines distinctes, pas de transfert de charge |
| EX641 → EX009 | Régression conditionnelle | Réservé : perte du stimulus explosif |
| EX659 → EX131 | Substitution favorable | Sondé equivalent ; charge propre au matériel |
| EX670 → EX009 | Régression favorable | Sondé regression ; respecter réserve média éventuelle |
| EX673 → EX153 | Régression favorable | Réservé : cible WOD seule, source proposée STRENGTH, ne pas élargir automatiquement |
| EX675 → EX420 | Régression conditionnelle | Réservé : Knee Flexion vs Hinge historique et stimulus distinct |
| EX679 → EX141 | Substitution favorable | Réservé : cible Core/WOD/Warm-up, source proposée STRENGTH ; dose et contrat à qualifier |
| EX680 → EX513 | Substitution conditionnelle | Réservé : stabilité et anti-rotation, latéralité et dose |
| EX682 → GYM012 | Substitution conditionnelle (requalifiée) | Réservé : unilatéral/bilatéral, charge et intention |
| EX683 → EX033 | Progression favorable | Sondé progression, y compris contrôle W5 sans preuve de capacité |

10 relations sur 13 favorables ont une cible sport et au moins un bloc compatible avec le périmètre proposé ; trois favorables restent réservées pour incompatibilité du contrat de bloc. Les sept conditionnelles et les deux requalifications restent réservées. Une condition métier ne se résout pas en augmentant un score de similitude.

## 4. Recette DEV transactionnelle du 10/12
Voir supabase/qa/ticket48_flow04_relation_probe_rollback.sql. Fixture UUID sans compte créé, aucune séance. Dix relations insérées uniquement dans une transaction annulée avec les défauts de schéma existants à des fins de test, aucune adoption de ces scores pour la production. Assertions : 356→366 lignes ; gates 360 sportifs manuels, 360 Coach, 42 routines manuelles inchangés ; W5 sur EX683 retrouve EX033, mais ne priorise pas la progression faute de preuve. Ce résultat montre que W5 peut déjà lire une relation depuis une fiche fermée et qu'un gate de sélection n'est pas à lui seul un gate de tous les lecteurs du graphe. Après ROLLBACK : 356 lignes et empreinte d7947461a650389db2daf6898b942254 identique. Aucune mutation durable, aucune ouverture.

Les consommateurs actuels lisent notamment equivalent dans les swaps, regression/progression dans les swaps et les parcours Skill, ainsi que dans W5 et les biais C2/PI. Le texte coach_note n'est pas une validation des conditions. Il reste à qualifier les consommateurs actifs de bout en bout, le respect du bloc/lieu/équipement et dose et la restitution avant/après, sous le gate de qualification approprié. Aucune relation ajoutée durablement, aucun nouveau seuil ou doctrine, pas de décision de clôture.

## 5. Prochaine action
Récupérer le lot client et les tests exacts de Codex. Conserver ce commit hors branche comme preuve et base de récupération, à rapprocher du lot original ; aucun push prématuré sur ux-navigation-coach-v1. Finaliser les relations sans contourner les protections, puis recette authentifiée Web/iPhone. Les deux illustrations sont traitées séparément sur décision PO. Ne pas engager #55, STAGING ou PROD.
