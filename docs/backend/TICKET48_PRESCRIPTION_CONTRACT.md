# #48 — Contrat de prescription et latéralité (L3)

## Statut au 28/11/2026

GO responsable produit pour passer au lot Prescriptions, après le lot Traduction.
Source de qualification : UGEROD_Referentiel_bilingue_V6_decisions_et_tests(2).xlsx, onglet Décisions 68 alertes, lignes 5–72 ; propositions à valider avant modification du catalogue. 356 exercices.
Base de travail : db463ff50fa4c4ed36ea636741d8752108ff4b2d. Ce document est un contrat cible et un plan de migration, pas un changement du moteur actif.
Coordination : #33 durée, #38 E2E, #40 Composer/UI, #42 autorité commune, #52 routines indépendantes.

## Contrat cible

- Identité du mouvement (ID, variante, latéralité anatomique, sens, matériel) distincte de la prescription effectivement produite. Le nom FR/EN n'est jamais une source de dosage.
- Unité : reps, secondes, mètres, comptage spécialisé (barreaux, traversées, cycles) ; quantité et séries/tours restent celles du producteur autorisé.
- Portée explicite de la dose : total ou per_side pour l'unité effective, indépendamment de movement_side. Une portée manquante sur un ancien snapshot reste inconnue : préserver le comportement historique, ne pas l'enrichir par inférence.
- Mode d'exécution cible, distinct de la portée : simultané/bilatéral, alterné dans une série, successif gauche/droite dans une série, alternance entre séries/passages, côté unique imposé, direction/sens. Les noms techniques définitifs de ces champs restent à valider avec les producteurs existants ; ne pas créer un deuxième contrat concurrent.
- Pour une dose explicitement per_side avec deux côtés : volume total = 2 × quantité, une seule multiplication. Si alterné, une seule série continue ; si successif, deux unités de travail distinctes. Ne jamais déduire le mode d'exécution de per_side seul.
- Pour un côté imposé ou une alternance entre séries : une quantité par unité prévue ; pas de deuxième côté automatique. Respecter les routines personnelles/kiné, sans symétrie imposée.
- Repos entre côtés uniquement s'il est prescrit ; repos entre séries après la dernière unité de la série. Transitions et temps actif séparés. Pas d'ajout de temps inventé ; vérifier la cohérence du dernier repos entre estimation et Player.
- Les créneaux fixes (Tabata, EMOM, HIIT) conservent leur durée et leurs règles. Répartition explicite des côtés, faisabilité, pas d'allongement automatique. Un changement par passage doit être lié au passage du même mouvement et à la reprise.
- Historique : quantités, IDs, prescriptions, métrique réelle et snapshots non réécrits. Enregistrement de chaque unité réellement réalisée et reprise idempotente ; une paire non terminée n'est pas une série complète.
- Présentation : mention par côté/bras/jambe/au total seulement si portée connue ; variante et portée distinctes. Aucune conversion total/per_side à quantité égale.

## Matrice V6 — 68 alertes, décisions de traitement

Inventaire exhaustif par groupe (sans réécrire les propositions individuelles du V6) :
| Groupe | IDs | Traitement |
|---|---|---|
| A — 2 métadonnées | EX_C03, EX_L02 | Qualifier le côté réel à partir de la fiche ; conserver unité/dose. Audit consommateurs avant UPDATE. |
| B — 13 alternances | EX045, EX081, EX101, EX134, EX149, EX150, EX460, EX461, EX462, EX465, EX511, EXW036, EXW040 | Correction de classification proposée, jamais de conversion automatique du comptage ; EX511 temps total, EXW036 conserve per_side existant. |
| C — 7 travail successif/bras | EX122, EX125, EX127, EX128, EX131, EX160, EX162 | Distinguer travail d'un bras et alternance ; nouvelles prescriptions explicites seulement ; EX160/162 proposition routine. |
| D — 5 maintiens | EX159, EX161, EX163, EX519, EX520 | EX159 temps total pour maintien ; EX161/163/519/520 proposition temps par côté en routine, pas de conversion historique reps→temps. |
| E — 8 comptages/variantes | EX040, EX153, EX166, EX517, EX518, EXW008, GYM008, GYM021 | Séparer variante asymétrique, simultanée, alternée ou successive ; pas d'inférence de charge ni de doublement. |
| F — 16 alternances reps_unilateral | EX422, EX425, EX428, EX433, EX434, EX442, EX443, EX539, EXW014, EXW016, EXW018, EXW019, EXW020, EXW023, EXW025, EXW031 | Conserver per_side déjà produit par C2 ; qualifier l'alternance ; jamais basculer au total à quantité égale. |
| G — 7 directions/sens | EX426, EX432, EXW026, EXW032, EXW034, EXW035, EXW039 | Côté anatomique distinct du sens/du pas ; pas de doublement du sens en plus du côté. |
| H — 3 exceptions | EX474, EX481, EX536 | EX474 une jambe par série ; EX481 à clarifier ; EX536 jeté en fente total. |
| I — 3 unités | EX318, EX583, EXW011 | EX318 temps total continu ; EX583 barreaux/traversées ; EXW011 cycle Y-T-W proposé, historique à qualifier. |
| J — 4 consignes | EX551, EXW028, EXW037, GYM013 | Garder variante historique et lever ambiguïté technique avant changement. |

Les 68 propositions ne sont pas déclarées validées individuellement. Aucun changement de métadonnée ni de prescription historique dans ce jalon. Les 12 variantes éditoriales non résolues restent distinctes.

## Cartographie technique et premier candidat P2

- C2 : reps_semantics produit à partir de prescription_type ; ne pas basculer en masse les champs catalogue.
- C3 c3_unit_estimate : reps_total tient déjà compte de per_side ; les durées et distances par côté ne sont pas intégrées dans l'effort actif. Préserver duration_seconds/distance_meters comme valeur unitaire car les finaliseurs les réutilisent pour recompiler la dose. Candidat limité à estimated_active_work_seconds.
- Composer week_composer_manual_unit_v1 : retirer simultanément son doublement historique de durée lors de l'intégration C3. week_composer_manual_series_preview_v1 : condition de recalcul et transport de la portée distance à contrôler, repos/transitions à tester. week_composer_manual_wod_v1 consomme le helper.
- Programmes week_personal_program_prescription_v1 : infère les côtés via movement_side, applique greatest(work,n*2) pour maintien ; ne pas transformer une exception en per_side. Vérifier auteurs, choix explicite, charge et temps.
- C4 : c3_simulate_candidate_wod_raw, c4_apply_ladder_athlete_guard_v1, c4_candidate_workload_projection_pre_deck_adaptive_v1, c4_finalize_candidate_extended, c4_finalize_chipper_candidate_m4/m41, c4_finalize_deck_candidate_v1, c4_finalize_rep_target_candidate_m41 consomment les estimations. Les finaliseurs qui rescalent les reps à partir de reps_total sont à vérifier pour éviter une deuxième multiplication. Ne pas déclarer la non-régression globale sur les seules fixtures unitaires.
- c4_prescription_text : suffixe reps uniquement, temps/distance à raccorder. Composer formatComposerDose, workoutService, WodProtocolPlayerV3 et Player environment/focused/arena à vérifier ensemble.
- Tabata : ugerod_apply_tabata_side_cues_v1 dérive le changement du movement_side actuel ; vérifier passage par mouvement et reprise avant modification de classification.
- Skill : skillExecutionUnits gère déjà reps/duration per_side en deux unités left/right ; ne couvre pas distance_semantics ni le mode alterné explicite. Ne pas modifier le runtime indépendamment de l'estimation.
- Routines : routineContract et RoutinePresentation séparés ; portée et reprise à ajouter dans #52 sans effet moteur sport.
- Observations : build_capability_observation_inputs_pre_block_filter, w2_enrich_completion_payload_v1, w4_level_metric_from_log_pre_nor004_tracking_v1 à vérifier avec les métriques par côté et totales.

### Preuve DEV de qualification

Les deux fonctions candidates sont des copies pg_temp, jamais un remplacement public. Fixture SQL dédiée : supabase/qa/ticket48_side_estimates_candidate.sql. Six cas explicites : reps total/per_side 15/30s inchangés ; temps total 30s inchangé, per_side C3 30→60s et Composer 60→60s ; distance total 10s inchangé, per_side C3/Composer 10→20s. 2 136 fixtures synthétiques (356 IDs × 3 unités × total explicite/portée absente) : JSON complet C3 et Composer identique à l'existant. Aucun UPDATE, aucune migration, aucune prescription live changée. Ces fixtures ne prouvent pas l'éligibilité des unités ni la compatibilité des mécaniques, ni une durée de séance entière.

### Conditions avant intégration

1. Vérifier finaliseurs C4 et matrice des mécaniques (y compris volume fixe et chronométré) : éviter un rescaling du volume total pris pour dose unitaire.
2. Tester producteur → estimation → aperçu → confirmation → compilation jour J → Player → résultats → historique, avec cas par côté explicites, alternance, une jambe par série, reprise et interruption. Repos/transitions et cap chrono inchangés.
3. Déployer ensemble correction C3 et neutralisation du doublement Composer, puis transport/affichage/exécution distance et temps ; ne jamais livrer une augmentation de dose par modification isolée du Player.
4. Appliquer par lots les corrections catalogue validées et versionnées. Tests #33/#38/#40/#42. Routines #52 séparées. Recette iPhone/WEB 4 lieux, clair/sombre et acceptation utilisateur.


## P2 — Rep Target, correction DEV ciblée (28/11/2026)

- Reproduction via c4_finalize_candidate : Pistol EX043 6 reps/côté en entrée, pompes EX009 10 reps totales, budget 20 min. Sortie initiale : 80 reps/côté + 90 reps, total annoncé 170, volume physique 250 ; Chipper convertit déjà vers total. Le finaliseur Rep Target alloue des répétitions physiques totales, pas une dose unitaire par côté.
- Migration DEV 20261128133424_ticket48_rep_target_physical_totals : c4_finalize_rep_target_candidate_m41 écrit reps_semantics=total et execution_target_reps aligné sur l'allocation (champ reps aligné s'il existe) ; week_composer_manual_wod_v1 agrège reps_total au lieu de reps_each pour Rep Target. Une ancienne composition sans édition reste strictement inchangée. En édition explicite d'une ancienne dose per_side, la portée et la quantité restent celles choisies, le total physique est recalculé. Aucun UPDATE des séances ou du catalogue ; mêmes signatures, droits et SECURITY INVOKER.
- Avant activation, test dans sous-transaction annulée : 126 appels du finaliseur public (14 mécaniques × 3 portées × 3 budgets), 117 hors Rep Target JSON identiques ; 9 Rep Target c4_final identique (allocation et durée), cibles individuelles = projection physique = objectif annoncé ; tests édition, ancien non édité, cible préexistante. Les deux définitions publiques d'origine vérifiées après rollback. Fixtures sans contexte utilisateur : pas de certification de sélection/éligibilité ni d'E2E.
- Après activation, QA supabase/qa/ticket48_rep_target_physical_totals.sql : 9 cas + édition nouvelle/legacy + repli historique + cibles préexistantes PASS. Exemple DEV public : 80 total + 90 total = 170, projection 170, effort prévu 425s. Pas d'augmentation de charge par rapport au volume calculé. Aucun changement de STAGING/PROD.
- Reste : DECK (finaliseur initial calcule coût par rep physique, projection multiplie par côté ; vérifier matérialisation effective des cartes et runtime), progressions LADDER/PYRAMID/COUPLET/PROGRESSIVE_INTERVAL (cohérence overlay et cibles), maintien/distance C3/Composer candidat non activé, repos/transitions, transport, autres lots. Ne pas extrapoler les 117 comparaisons à une preuve d'exécution ou de faisabilité sportive.


## P2 — Deck et progressions, correction DEV ciblée (28/11/2026)

- Le finaliseur Deck calcule déjà un coût par répétition physique ; les cartes matérialisées, plafonds par couleur et Player/outcome utilisent leur valeur brute. La projection multipliait pourtant par deux pour une portée per_side héritée de C2. Décision : une carte reste une quantité totale ; normaliser uniquement per_side en total sur les nouvelles finalisations Deck, ne pas modifier la valeur des cartes, le tirage ni les anciennes séances. Les prescriptions sans portée restent inchangées.
- Ladder/Couplet/Pyramide/Progressive Interval : le coût par rep physique était appliqué au nombre par côté sans multiplier par deux. Corriger le facteur dans les trois calculs du finaliseur étendu. Préserver la dose par étape ; ne pas augmenter le nombre d'étapes. Le garde Ladder existant multiplie déjà correctement ; aucun ajout de multiplication dans ce garde.
- Migration DEV 20261128133845_ticket48_deck_progressive_side_accounting, signatures/SECURITY INVOKER conservés. Préactivation : sous-transaction annulée, 135 fixtures (15 mécaniques × 3 portées × 3 budgets), 120 résultats JSON strictement identiques, 36 vérifications de progression, tirages Deck matérialisés avec somme des cartes égale à la projection, ancien DDL restauré. Postactivation : 45 cas ciblés (5 mécaniques × 3 portées × 3 budgets) PASS, dont 36 progressions ; Deck comparé aux tirages matérialisés. Aucun changement de catalogue, données ou séances. Pas de STAGING/PROD.
- Limites : fixtures sans contexte utilisateur ni compilation Jour J ; pas d'E2E appareil. Pas de modification des Players ; le suivi effectif des répétitions par côté dans wodProtocolOutcome reste à auditer et la cohérence des prédictions recalibrées sur profil reste à contrôler. Les doses maintien/distance C3/Composer restent candidates. Aucun arbitrage des 68 lignes appliqué.


## P2 — Maintiens et distances par côté, estimation DEV (28/11/2026)

- Migration 20261128134257_ticket48_duration_distance_side_estimates : cinq fonctions existantes modifiées, aucun nouveau producteur de prescription. C3 double uniquement l'effort actif quand la portée de l'unité vaut explicitement per_side, conserve la quantité unitaire et ajoute duration_seconds_total/distance_meters_total uniquement pour ces cas. C3 raw et finaliseur C4 v15 agrègent les totaux physiques lorsqu'ils existent. Le doublement historique dans week_composer_manual_unit_v1 est retiré simultanément. Pas de changement du calcul des répétitions. Les anciennes prescriptions sans portée ne sont pas enrichies par ce lot.
- Aperçu de série Composer : reconnait distance_semantics per_side, transporte la distance et sa portée, ajoute les repos entre côtés uniquement lorsqu'ils sont prescrits (un par paire). Exemple synthétique EX098 : 3 × 30s/côté = 180s actifs + 9s transitions estimées + 60s repos entre séries + 15s repos entre côtés = 264s. EX302 : 3 × 20m/côté = 120m, 60s actifs à la vitesse de référence, + 18s transitions + 60s repos + 15s entre côtés = 153s. Ce sont des fixtures, pas une recommandation sportive.
- Préactivation en sous-transaction annulée : 2136 fixtures C3/Composer total ou portée absente, résultats JSON strictement identiques ; 60 simulations/finalisations synthétiques (5 mécaniques × 2 unités × 2 portées × 3 budgets), 3 doses explicites, 2 aperçus. Postactivation : script supabase/qa/ticket48_duration_distance_side_estimates.sql exécuté PASS (65 cas). La matrice vérifie effort unitaire et cohérence des multiples physiques C4 sur les quatre mécaniques classiques lorsqu'OK ; ne prouve pas l'éligibilité des mouvements ni le parcours avec profil réel.
- Au relevé avant migration, aucune ligne workout_session_exercises avec duration_semantics/distance_semantics=per_side ni rest_between_sides_seconds en champ direct ; ne pas en déduire absence de snapshots imbriqués. Aucun UPDATE des données. Signatures et droits à vérifier après migration. Pas de STAGING/PROD.
- Reste P3 : transport complet de la portée jusqu'au Jour J (notamment warm-up/Outdoor), suffixes d'affichage, distance par côté non reconnue dans skillExecutionUnits ni dans limite de lignes de composer_player_progress_save_v1. Ne pas activer de nouvelles prescriptions distance par côté dans le catalogue avant ces raccords ; maintenir le Player existant et ses checkpoints. Dernier repos de série entre deux mouvements, transitions et capture de performances WOD à auditer. Maintien Skill déjà exécuté en deux unités quand la portée est explicite. Tests réels iPhone/WEB encore requis.


## P2 — C2, curriculum Skill et premier lot catalogue (28/11/2026)

- Source relue : UGEROD_Referentiel_bilingue_V6_decisions_et_tests(2).xlsx, Décisions 68 alertes A4:G72 ; toutes les lignes portent À valider, et les conditions individuelles sont respectées. 13 métadonnées sûres appliquées : EX_C03 Bilateral, EX045/081/101/134/149/150/460/461/462/465/511 et EXW040 Alternating. Les 55 autres ne sont pas déclarées corrigées. Les métadonnées d'EX_L02, EXW036 et des charges unilatérales ne sont pas changées car les programmes personnels déduisent actuellement la portée de movement_side. Ne pas doubler ou diviser les doses existantes par reclassification. Les 16 cas F conservent le volume per_side, leur mode alterné reste à raccorder. EX474 conserve l'intention une jambe par série ; son producteur programme personnel nécessite un correctif dédié avant activation (P2/P3/P4 selon le consommateur).
- C2 : 18 exercices de types time/time_hold à suivi time sans reps ni distance recevaient le fallback en reps. Convertir exclusivement cette valeur de repli en durée via la règle existante du curriculum (2s par rep nominale au milieu de l'ancienne plage, bornes 10–30s). Références matures time continuent de prendre priorité. Pas de nouvelle portée per_side, pas de réécriture de snapshots ni changement prescription_type/tracking_modes. Cas EX521 (reps_standard mais time-only) hors correctif car capability_family_from_tracking déduit reps de son type, qualification séparée requise. Décision de réutiliser le fallback existant pour tous les types time/time_hold concernés, dont 5 alertes V6 (EX511/474/519/520/551) ; aucune activation des doses de routine par côté.
- Curriculum Skill : intégrer le facteur 2 et repos entre côtés uniquement quand duration_semantics est explicitement per_side, dans les calculs de fit/réduction/restauration du temps. Pas de changement du budget ou de la logique de reps. Pas de modification Player.
- Migration DEV 20261128134828_ticket48_p2_time_only_skill_fit_catalogue. Préactivation en sous-transaction rollback : 2136 C2 (356 IDs × 3 mécaniques × 2 densités, UUID synthétique sans référence de performance), 2028 JSON identiques, 108 conversions temps conformes ; 13 comparaisons programmes personnels + cues Tabata identiques ; 45 cas fit Skill (30 total/absent inchangés, 15 explicites vérifiés), restauration du catalogue complet et des définitions vérifiée. Après migration : QA versionnée exécutée, 166 cas ciblés (108 + 13 + 45) PASS. Aucun test de références matures, E2E ou iPhone déclaré. Seules 13 lignes catalogue et 2 fonctions modifiées, aucun UPDATE des séances/utilisateurs ; STAGING/PROD inchangés.
- P2 reste ouvert sur les arbitrages du référentiel non appliqués, notamment EX_L02/EXW036, EX474 programme et EX521 unité/famille. Les décisions nécessitant nouveau mode de comptage ou exécution alternée/successive restent à sécuriser avant toute activation ; P3 n'a pas démarré. Ne pas déclarer P2 complet sur les seuls calculs du moteur.


## P2 — Dernières métadonnées et exceptions (28/11/2026)

- V6 exact relu A4:G72. Migration DEV 20261128135348_ticket48_p2_side_metadata_and_exceptions. 9 nouvelles corrections anatomiques : EX_L02, EX122/125/127/128/131, EX160/162 deviennent Unilateral, EXW036 devient Alternating. Total cumulé 22 corrections de latéralité. Les consignes actuelles justifient un bras/une jambe ou alternance ; les 9 exercices sont inéligibles Tabata et n'ont pas été rendus éligibles. Aucune modification de la charge, du comptage C2, des rôles et du matériel. La fonction de prescription des programmes V1 conserve explicitement les anciennes portées pour ces IDs (total pour les 8 reclassements unilatéraux, per_side pour EXW036). Les anciennes valeurs restent les valeurs par défaut ; pas d'activation de nouveau mode par bras/temps dans les séances.
- EX474 : règle explicite du V6, une jambe par série ; le producteur programme personnel donne duration_semantics=total, execution_side_mode=alternate_sets et texte explicite. Quantité par série inchangée, pas de série ajoutée pour nombre impair, demande explicite per_side=true refusée. Le champ execution_side_mode est un contrat backend proposé, son exploitation par le Player et sa reprise restent P3 ; ne pas prétendre affichage automatique du côté déjà actif. Aucune session/log/référence/modèle EX474 existant lors du contrôle.
- EX521 (hors 68 alertes, découvert en audit C2) : prescription_type time, tracking_modes inchangé [time], famille time au lieu de reps. Aucune session/log/référence/modèle existant contrôlé avant activation. Le fallback chronométrique de la migration précédente s'applique ; pas de nouvelle dose par côté.
- Avant activation, DDL et UPDATE candidats annulés en sous-transaction : 2136 C2 (2130 JSON strictement identiques, 6 EX521 corrigés), 30 programmes (29 JSON identiques, exception EX474), 17 portées alternées C2, 4 cas nombre pair/impair et refus du doublement EX474. Catalogue et fonction restaurés et vérifiés. Après activation, QA versionnée exécutée : 41 contrôles ciblés (6+9+17+5+4), dont EX318 total temps, EX536 total reps, EX583 compte barreaux/traversées existant. Aucun UPDATE de séance, modèle ou référence de performance, aucun frontend. Pas de STAGING/PROD.
- P2 : les décisions conservatoires sur les autres lignes V6 ne constituent pas une activation des nouvelles modalités. Voir matrice de disposition dédiée à la clôture technique ; P3/P4/P5 conservent leurs propres critères. Les 29 références de capacité DEV interrogées ne comportent aucune référence mature selon le contrat actuel ; recette contexte mature réel non possible à ce stade.


## P2 — Disposition finale technique et recette cumulative

Voir [TICKET48_P2_V6_DISPOSITIONS.md](TICKET48_P2_V6_DISPOSITIONS.md) : 68 IDs exacts, 23 modifications DEV, 19 comportements conservés et vérifiés, 26 dispositions conservatoires, sans activer de nouvelle modalité tant que sa condition P3/P4/validation n'est pas satisfaite. EX521 hors V6 corrigé. Les 19 time-only ont désormais une dose C2 chronométrique.

QA synthétique mature/stale : 24 cas (EX474/511/521 time et EX422 reps × 2 états de fraîcheur × 3 intentions), copies temporaires des vraies fonctions C2 et contexte de maturité, table temporaire uniquement. Référence mature de 40s ou 20 reps prioritaire selon fraction d'intention existante ; référence obsolète revient au fallback. Aucun résultat de performance artificiel dans les tables utilisateur. Aucune référence mature réelle parmi les 29 références DEV interrogées, donc recette réelle à faire lorsque disponible.

Recette cumulative SQL postmigration relancée : Rep Target 9 + contrôles manuels/legacy/cibles ; Deck/progressions 45 ; temps/distance 65 ; C2/Skill/catalogue 172 (114+13+45, script actualisé suite EX521) ; exceptions 41 ; maturité synthétique 24. Tous PASS. Comptages de fixtures, pas une mesure de couverture exhaustive. P2 socle de calcul et disposition de chaque alerte terminés, conditions non satisfaites conservées explicitement. Pas de développement P3 ni clôture #48 ; E2E, données matures réelles, modes, directions, variantes/routines et capture Player restent conditionnels.
