# V2.2 — Stabilisation du 8 décembre 2026

Point de départ `7406d86` sur `qualification/catalogue-20261206`. Recette PostgreSQL isolée avec des profils synthétiques. Le NO GO d’activation et de publication reste en vigueur. [PR #60](https://github.com/ugosansh6/ucoach-mobile/pull/60)

## Équilibre Full Body Maison

Le scénario suivi est une séance de 30 min, niveau débutant, sans matériel. Le classement C2 du Reverse Snow Angel EX406 est identique avec ou sans les nouveaux profils. Il est 59ᵉ sur le pool de réparation, avec un score de 60,20, et le sol suffit pour l’exécuter.

Les nouveaux profils modifient l’exposition utilisée dans le calcul C3. EX314 passe d’une exposition primaire sur les fessiers à une cible cardio fonctionnelle et EX318 expose désormais les abdominaux et le groupe profond M14. Le résultat C4 avant réparation change. La réparation régionale initiale remet des exercices de haut et de bas du corps. Une poussée verticale et une poussée horizontale satisfont son contrôle de patterns distincts. La restauration de la seule lecture C3 historique sur le banc, avec les profils actifs dans les autres services, rétablit le tirage.

La comparaison C2 lit désormais les expositions locales. Les cibles fonctionnelles M15 et M16 passent par leurs circuits habituels. La réparation C4 préfère une famille de mouvement différente lorsque la couverture régionale reste équivalente et que les garde-fous de durée, de qualité, de sécurité, de matériel et de protocole passent. Le seuil de qualité existant s’applique également à la comparaison avec le candidat que le coach envisage de modifier. Le choix du Skill, du Tabata et les séances explicitement spécialisées gardent leurs contrats.

Le WOD du cas reproduit passe de EX404 / EX452 / EX006 à **EX406 Reverse Snow Angel / EX404 Glute Bridge March / EX006 Pompe genoux**. La couverture haut/bas est identique après réparation et le fit WOD passe de 94,50 à 98,25. La recette vérifie que la traction à la barre EX070 reste inéligible dans le cas sans matériel. Dans la séance Maison avec barre, celle-ci peut être choisie. Une séance courte conserve une combinaison squat, conditionnement et poussée lorsque celle-ci satisfait le contexte.

## Performance Maison

Le premier profilage attribue 11,55 s à trois appels au solveur C2 sur une génération de 13,91 s. Le test contrôlé sans compilation JIT retourne le même plan complet. L’option appliquée aux deux énumérateurs C2 à pool borné conserve le réglage côté appelant. Le second énumérateur apparaît notamment quand le coach réutilise le temps disponible dans le cas Maison avec barre. L’optimisation JIT seule conserve les 18 résultats complets de la matrice.

Le cas Maison avec barre révèle aussi des appels répétés avec les mêmes arguments vers le pool de réparation de 100 candidats. Le solveur C4 réutilise désormais le pool calculé par le premier candidat qui en a besoin, pendant sa propre exécution. Sur la matrice Maison, la réutilisation fait passer les appels au pool de réparation de 57 à 30, et les appels C2 de 126 à 99. Les 18 plans et prescriptions sont identiques avec et sans réutilisation. Les appels qui changent la taille du pool, l’intention ou la composition gardent leur calcul. Les données de réparation restent internes au solveur.

### Banc local

Les six profils couvrent 25 à 55 min, trois niveaux, le délestage, les inventaires vide, haltères et combinaison barre/élastique, la restriction genou et une semaine avec 65 points de force réalisés. Les trois semences sont appariées entre les phases. Les statistiques à chaud portent sur 12 générations, deux par scénario. [Script du benchmark](../../../supabase/qa/catalogue_v22_benchmark_local.sql)

| Phase Maison | Médiane | p95 | Maximum |
|---|---:|---:|---:|
| V2.2 au commit 7406d86 | 13,81 s | 19,09 s | 19,18 s |
| JIT limité aux énumérateurs C2 | 2,32 s | 4,09 s | 4,10 s |
| Correction Full Body et profils actualisés | 2,51 s | 4,37 s | 4,56 s |
| V2.2 stabilisée, avec réutilisation C4 | 2,36 s | 3,96 s | 4,11 s |

Une deuxième matrice Maison rejoue les six scénarios avec les plafonds de difficulté et les huit candidats du chemin Edge Maison. Elle couvre douze plans `READY`. Le test transversal vérifie Maison, Box, Salle et deux formats de course Extérieur. Les 46 générations du lot final sont prêtes et compatibles avec les inventaires et restrictions testés. Les cinq recettes SQL et les 38 contrôles JavaScript locaux réussissent. [Mesures et contrôles](v22-stabilisation-result.json)

## Exercices réservés

| Exercice | Décision et preuve |
|---|---|
| EX574 · Tirage de traîneau | Le Council confirme le tirage manuel bras après bras, avec appuis au sol. M02, M13 et M17 sont les cibles et expositions principales. M04 et M10 restent secondaires. La prescription en distance suit le déplacement du traîneau et la compatibilité requiert toujours le matériel E24. |
| EX555 · J-Hook corde | La fiche et le moteur conservent les associations et la cible historiques. Un test compare les deux lectures dans les deux sens. La confirmation d’exécution reste ouverte uniquement pour ce mouvement. |

Le fichier du Council contient toujours 402 propositions et 1 253 associations. 401 profils entrent dans la lecture V2.2 après activation simulée, dont les 42 routines. [Référentiel versionné](v22-profils-musculaires-proposes.csv)

## Mesure bout en bout préparée

Utiliser une instance Supabase de recette avec profils synthétiques dédiés et tables utilisateur isolées. Les réglages de qualification sont `UGEROD_QUALIFICATION_TIMING=local` pour la fonction Edge et `PGRST_SERVER_TIMING_ENABLED=true` pour PostgREST sur cette instance. Le chemin Maison renvoie alors des durées pour le traitement Edge, l’appel de génération et la transaction PostgREST. [Documentation PostgREST sur Server-Timing](https://docs.postgrest.org/en/v13/references/observability.html#server-timing-header)

Préparer un fichier JSON local avec `endpoint` pointant sur `http://127.0.0.1:54321/functions/v1/coach-handler`, la clé publique locale dans `apiKey` et les cas dans `cases`. Chaque entrée contient `label`, `accessToken` d’un compte synthétique sans séance ouverte et `body` avec les paramètres de l’application. Rejouer les mêmes profils, objectifs, inventaires et dates avant/après, avec un compte distinct par mesure.

```sh
node scripts/qa-catalogue-home-latency.mjs /tmp/ugerod-home-recette.json
```

Le collecteur donne le temps HTTP côté client, la réception du corps, le coût de décodage et les durées serveur. La différence entre l’arrivée des en-têtes et le traitement Edge représente le transport et la passerelle ensemble. Le collecteur écarte les reprises de séance et signale les mesures incomplètes. Le test du collecteur et des en-têtes a été exécuté avec un serveur simulé local. Le lancement du stack Supabase complet est bloqué par l’accès au socket Docker. La latence réelle Edge/réseau/client et le temps de rendu dans l’application restent à mesurer.

## Reprise V2.3

Le Product Council a fixé le périmètre à 83 exercices sportifs, 5 routines, 16 réutilisations et 8 exclusions. La cible de 490 inclut les deux référentiels. Le dernier arbitrage porte sur huit images masculines, deux positions pour chacun des quatre exercices concernés. Il remplace les anciennes demandes de production figurant dans le ticket.

Les huit PNG aux emplacements attendus sont présents sur la branche de publication depuis le commit `47f1f33`, dans les dossiers `chest-supported-dumbbell-row`, `cable-lateral-raise`, `crab-walk` et `medicine-ball-chest-pass`. Le dossier final et le prompt détaillé restent nécessaires pour vérifier leur correspondance avec le lot approuvé, les rattacher aux bons exercices et reprendre les calibrations prêtes.

Les migrations V2.2 restent dans `supabase/qualification/`. Pour reprendre la recette V2.2, installer les migrations de qualification V2.2 dans l’ordre des dates sur une copie neuve de la référence, régénérer le chargement depuis le CSV révisé et tester l’activation dans la transaction du banc. Le retour arrière restaure les 20 fonctions sauvegardées et désactive la date d’effet. [Retour arrière V2.2](../../../supabase/qualification/catalogue_v22_rollback.sql) · [Suivi #48](https://github.com/ugosansh6/ucoach-mobile/issues/48)
