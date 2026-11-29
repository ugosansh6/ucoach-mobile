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
