# #48 — Arbitrages complémentaires validés avant P5 (28/11/2026)

Accord produit « Ok ça me va » sur les propositions précédentes. Ce document consigne les cibles, non une activation générale. Conserver les volumes historiques, les familles de capacité, le contrat C2/C3/C4 et les intervalles fixes. Aucun recalcul rétroactif. Les modifications de producteurs sont conditionnées aux tests de transport, estimation et Player.

| IDs | Décision validée | Mise en œuvre |
|---|---|---|
| EX583 | Barreaux ou traversées | Comptage total manuel routines + programme personnel existant |
| EXW011 | 1 cycle = Y + T + W | Comptage total manuel routines |
| EX432 | Pas ou mètres, selon prescription | Comptage pas et distance manuels ; direction séparée à raccorder |
| EXW026 | Pas ou durée, changement de bras indépendant | Comptage pas et temps manuels ; guidage du bras avec pas à raccorder |
| EX159 | Maintien ou dynamique | Choix manuel déjà possible, génération à qualifier |
| EX161, EX163, EX519, EX520 | Maintien par côté/jambe | Choix manuel déjà possible ; producteur automatique à tester, pas de doublement historique |
| EX153, EX517, EX518, EXW008 | Alterné ou successif | Choix manuel déjà possible ; générateur à qualifier |
| EX166 | Alterné total | Mode manuel disponible ; prescription automatique à tester |
| EX481 | Une jambe par série, alternance | Modalité manuelle disponible ; producteur à qualifier comme EX474 |
| GYM008, GYM021 | Bilatéral existant, variante alternée distincte | Pas de mutation de l'ID existant ; variante à définir |
| EXW028 | Une jambe ou deux distinctes | Variantes à qualifier |
| GYM013 | Bilatéral | Conserver fiche et dose |
| EX040 | Rack asymétrique, reps totales | Conserver fiche et dose |
| EX551 | Maintien total | Conserver fiche et dose |
| EX426 | Côté de hanche et sens indépendants | Guidage explicite (5 par hanche et sens = 20 rotations si cette dose choisie), à raccorder |
| EXW034, EXW039 | Les deux sens | Guidage directionnel à raccorder |
| EXW035 | Avant/arrière | Guidage directionnel à raccorder |
| EXW032 | Reps totales | Producteur à qualifier sans doublement |
| EXW037 | Conserver actuel | Validation technique du geste avant changement |

Coach : ne pas diviser une alternance impaire pour créer des références identiques ; kiné strictement manuelle ; capacités distinctes par membre et composition intelligente des routines restent au backlog. Les exemples de quantités ne sont pas des doses automatiques.

Première intégration : migration DEV 20261128151845_ticket48_routine_specialized_counts, nouveaux comptages totaux en séries/circuit, ID et unité explicitement autorisés ; reprise existante, réutilisation de skillExecutionUnits, aucun comptage converti en reps ou mètres. Un seul côté compté ou un comptage combiné à un sens n'est pas encore pris en charge. La projection reps=1 sert exclusivement à la validation de structure héritée, pas au stockage ni à la performance. JS 10 parcours PASS et SQL avant/après 5 sauvegardes. Reste à qualifier les producteurs/variantes et le sens ; aucune activation automatique globale, aucun changement STAGING/PROD. P5 non démarré.


## Activation ciblée 1 — 20261128152312

C2 WARMUP uniquement : EX166, EX518, EXW008 ajoutent le mode alternating à la dose totale existante ; EXW032 convertit les bornes par côté en bornes totales physiques ×2 sans augmenter le travail. Aucune modification du WOD/intervalle fixe ni des autres contextes. EX481 programme personnel V1 : même règle que EX474, maintien total et alternance entre séries, sans changement de dose, charge, repos ou durée. Pas de modification des métadonnées ni des références historiques. Avant migration : 192 comparaisons C2/C3 sur 12 IDs, 4 contextes, 2 densités, 2 intentions ; 16 changements attendus, volume et travail C3 identiques, 176 JSON C2 identiques ; 4 doses EX481 invariantes. 40 contrôles C2, 8 vraies compilations warmup HOME/BOX et 4 parcours EX481 preview/save/compile PASS avant/après. Fixtures rollback. Reste activation autres producteurs, durée par côté des mobilités (attention à l'unité de référence et aux plafonds warmup), variantes distinctes, directions et combinaison de comptage avec côté. P5 non démarré, pas de clôture.


## Activation ciblée 2 — 20261128153440

Contexte explicite composer_mobility_v1, WARMUP générique uniquement, aperçu et compilateurs indoor/outdoor appellent le même C2. EX161/EX163 : maintien court de préparation 10 s par côté (20 s physiques, choix de calibrage équivalent à l'estimation générique moyenne précédente, pas une prescription thérapeutique). EX519/EX520 : partage de la durée physique préexistante bornée (16 s -> 8 s/côté par défaut, 20 -> 10 s/côté si densité élevée), sans minimum par côté qui doublerait le travail ; arrondi inférieur si impair. Le solveur et le JSON persisté transportent durée par côté, successive, suivi time pour cette prescription uniquement ; les métadonnées catalogue et les modèles authored restent inchangés. Aucun repos latéral inventé. 60 contrôles C2 (six IDs, cinq mécaniques, deux densités), comparaison exacte des sorties hors contexte avec et sans flag, C3 double une seule fois ; quatre mouvements × 3 tours = 261 s estimées (travail+transition) à densité 50, dans 5 min, pas une garantie de durée de toutes compositions. 16 vrais parcours HOME/BOX/OUTDOOR preview/save/compile avec Tabata inchangé, avant/après migration, fixtures rollback. Aujourd'hui/Unlock, programmes personnels et autres producteurs non activés par prudence : contrats et players à qualifier. EX159 choix statique/dynamique toujours manuel. Pas de modification historique ou catalogue, pas de P5 ni STAGING/PROD.


## Activation ciblée 3 — 20261129003241 (Step-up)

Migration DEV `ticket48_approved_stepup_alternating_wod` versionnée à l'identique, commit fbc575d9894646710ec3b7ede4749a887f5c2a03. EX153/EX517 : mode alternating sur les répétitions totales existantes, uniquement AMRAP/FOR_TIME/CIRCUIT. C2/C3 : 528 comparaisons avant/après et contrôle postmigration (36 différences de mode autorisées, 492 JSON inchangés, coûts identiques). Six parcours Composer BOX preview/save/compile avant et après, prescription persistée et JSON généré conformes ; script `supabase/qa/ticket48_stepup_wod_transport_rollback.sql`, commit 1c925ca9ccf09efbaf0bcdf3a591c866633bbef8. Six tests JS runtime, 9/10 reps totales, aucune confirmation de côté artificielle ni doublement. Autres mécaniques, IDs, catalogue et historiques inchangés. SECURITY INVOKER, STABLE, search_path et ACL inchangés. Autres producteurs, notamment Aujourd'hui, et iPhone restent à qualifier. P5 non démarré.

## Variantes curls et compression — qualification candidate (29/11)

Script `supabase/qa/ticket48_variant_candidates_rollback.sql`, commit aff51ba2df1028299ad0104ef6dc06c1b931159c. Quatre IDs candidats libres : EX586 Curl biceps alterné, EX587 Curl marteau alterné, EX588 Compression assise alternée, EX589 Compression assise deux jambes. GYM008/GYM021/EXW028 historiques conservés. Deux haltères, charge par haltère (per_implement), référence de capacité indépendante. EX587 ne recopie pas l'association grand dorsal primaire de GYM021 ; biceps et zones du bras existantes, qualification anatomique définitive dans le lot dédié. Les répétitions alternées candidates sont comptées au total, sans division artificielle des nombres impairs. Exemple C2 5 reps en salle = 5 flexions totales, pas 5 par bras ; ce choix de comptage/dose générique est un candidat de recette et non un nouvel arbitrage sportif validé. Compression simultanée : une levée de deux jambes = une rep. Aucun transfert de charge ni référence de performance.

48 doses candidates C2/C3, 90 doses parents identiques, lignes historiques intactes. Ambiguïtés SQL des fixtures corrigées. Le parcours Composer a révélé la perte du load_scope en l'absence de load_kg ; correction candidate ciblée sur les deux futurs IDs dans week_compile_composer_day_j_v1, préserve la portée par haltère sans créer de charge. Quatre parcours preview/save/compile GYM et HOME avec JSON de séance et prescription stockée conformes : PASS après correction. Tout le lot variantes (catalogue, fonctions, fixtures) est exécuté sous transaction annulée ; 356 exercices persistants confirmés, aucun nouvel ID durable. Advisor de sécurité signale le caractère SECURITY DEFINER accessible à authenticated du compilateur historique : à examiner séparément, aucune modification durable de ses ACL ni de son autorité. Reste à qualifier portée sportive par bras/total, sélection/compatibilité matériel, cohérence intra-séance et swaps, autres producteurs, historique/capacité chargée et Player, référentiel bilingue et recherche avant migration définitive. P5 et intelligence routines #52 non démarrés.


## Compatibilité maximale — contrat transversal (29/11/2026)

Arbitrage produit : tous les exercices actuels et futurs doivent être compatibles avec le maximum de mécaniques sportivement pertinentes. L'identité et la modalité d'exécution sont indépendantes de la mécanique ; une restriction technique provisoire n'est pas une règle sportive. Voir #48 commentaire 7248394466. Les producteurs partagent le contrat C2/C3/C4 et le Player ; pas de modification de l'éligibilité matérielle, anatomique ou de sécurité sans qualification.

### Audit catalogue complet (niveau filtre C4)
`supabase/qa/ticket48_catalogue_mechanic_matrix.sql` (7f1628d) : 356 exercices × 21 contrats actifs = 7476 profils. AMRAP/CHIPPER/CIRCUIT/EMOM/EVERY_X_MINUTES/FOR_TIME/HIIT/ODD_EVEN : 356 profils compatibles chacun ; 13 contrats restants : 298 compatibles chacun, 58 non suivis en répétitions refusés. COUPLET/DECK/LADDER/PYRAMID/REP_TARGET/PROGRESSIVE_INTERVAL : exigence reps du contrat. SETS_REPS (5 variantes incluses) : le contrat ne requiert pas reps mais le filtre C4 les impose ; à qualifier avec maintiens, distance, estimation, sélection et Player avant correction. Ces profils ne prouvent pas l'éligibilité finale des exercices dans une séance (matériel, rôle, sécurité, abonnement, volume, contexte) ; Tabata et overlays ne sont pas dans les 21 contrats de composition. Ne pas supprimer leurs critères arbitrairement.

### Première généralisation active
Migration DEV `20261129005740_ticket48_transverse_alternating_modality` (08e2bcc835936e0f3db7e2a2fe40184fa27f95b3). Remplace deux conditions mécaniques par une règle unique de modalité déjà arbitrée sur EX153/EX517/EX166/EX518/EXW008 : lorsque C2 produit des reps totales, annoter alternating indépendamment de la mécanique. Liste d'identités revues, pas d'inférence de movement_side. Ne modifie aucune quantité, charge, type, éligibilité ni temps fixe. Straddle et mobilité contextuelle inchangés. Cette liste n'est pas un modèle de restriction par mécanique ; étendre le contrat aux autres modalités après qualification sportive individuelle, sans créer de moteur parallèle.

QA avant migration en rollback : `ticket48_transverse_alternating_c2_rollback.sql` (53ff2fb) : 6764 combinaisons C2 = 356 exercices × 19 clés de mécanique/bloc, contexte synthétique MAINTAIN ; 86 annotations uniquement, 6678 JSON strictement identiques, C3 identique sur les 86. `ticket48_transverse_wod_authority_rollback.sql` (7c72ca0) et `ticket48_transverse_wod_transport_rollback.sql` (38f64dc) : EX153, 20 options Premium du Composer BOX, READY avant/après, statut/paramètres/temps/rejets identiques, alternance présente dans aperçu, compilation, prescription persistée et JSON de séance. Première fixture multi-séances même compte rejetée OTHER_SESSION_ACTIVE ; corrigée avec comptes synthétiques distincts, protection conservée. `ticket48_transverse_wod_live_transport_rollback.sql` (d0b5926) : 20/20 après migration. Définition live hash 817a89935f6eae9cede48e998eeebda8, STABLE SECURITY INVOKER, ACL et search_path identiques, 356 exercices persistants.

UI : WodProtocolPlayerV3 (2a121fc) affiche la modalité explicite indépendamment du dosage dans aperçu, mouvement courant, liste, progressions et DECK ; masque le rappel pendant récupération. Composer (4424aa0) conserve l'indication sur progression/DECK/HIIT sans substituer une dose reps à l'intervalle de travail. 60 comparaisons d'affichage (30 Player/30 Composer), 60 comparaisons JS des résultats complets/partiels pour 15 familles × 2 doses (9/10) × 2 états : quantités/résultats identiques, aucune confirmation latérale artificielle. Assertions ajoutées à la QA CI existante (2d1ada9). Recette synthétique, pas iPhone. Build final à confirmer. Les références chargées, alternances impaires et comparaison par membre restent soumises aux dispositions précédentes.

### Suite P4
Qualification des autres producteurs (Aujourd'hui/Unlock, swaps, programmes personnels, modèles, routines et Tabata), des autres modalités (successive, single_side, alternate_sets, direction et compte+latéralité), de la restriction SETS_REPS, des variantes candidates EX586–589 (non activées ; QA précédente dépendait du hash pré-généralisation et doit être rebasée). Élargir la matrice aux parcours réels et contrôles de résultats/capacités, pas seulement au filtre. Aucun changement de catalogue, historique, STAGING/PROD. P5 et intelligence des routines #52 non démarrés.
