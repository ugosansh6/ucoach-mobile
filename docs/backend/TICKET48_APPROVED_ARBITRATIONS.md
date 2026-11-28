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
