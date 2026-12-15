# Aujourd’hui · Génération multizone

## État de reprise

Référence moteur `26887ffaa353ec0ac458f98c1fdd294ef33fcdb5` sur `ux-navigation-coach-v1`. La copie locale inclut la Préparation V2 de `3a7199d` avec sa disposition éditoriale et ses confirmations de matériel et de gênes. Le moteur a été qualifié sur PostgreSQL 17 isolé, avec le catalogue de qualification, des profils synthétiques et les définitions relevées sur DEV en lecture seule. [Suivi GitHub #41](https://github.com/ugosansh6/ucoach-mobile/issues/41)

La connexion SQL managée à `ugerod-staging` renvoie `28P01` pour le rôle `postgres`, aussi bien sur une lecture que sur la consultation des versions de migrations. Le service de journaux répond et le projet est déclaré actif. Ces signaux ne permettent pas de préciser l’origine du rejet au-delà de l’authentification SQL. La copie isolée fournit la recette du moteur. La vérification Edge et WebGL sur staging reste à réaliser après rétablissement de son accès SQL.

**Recette DEV du 15 décembre 2026.** La migration `20261215084139` et les Edge Functions `coach-handler` v22, `environment-session-handler` v4 et `generate-workout` v19 sont actives dans `ugoach`. Le contexte multizone est restauré après les appels, y compris les refus et Plan B. Les anciens appels ont été rejoués dans les quatre lieux et la copie a retrouvé ses définitions et données après annulation. Le diagnostic de latence Maison est suivi séparément. [Ticket performance #69](https://github.com/ugosansh6/ucoach-mobile/issues/69)

## Comportement

- Préparation utilise un ensemble ordonné `Upper, Back, Lower, Core`. Le bouton de zone et la sélection du mannequin modifient la même préférence. Une sélection vide correspond à UGEROD choisit. Corps entier est un choix exclusif. L’ancien état local explicite Haut du corps + Jambes est reconnu comme deux zones.
- Chaque combinaison fournit des listes C2 par zone avec le matériel, les gênes, l’environnement et la difficulté réels. La fusion conserve le meilleur score existant de chaque exercice et diversifie la liste de candidats. C2, C3 et C4 gardent leurs prescriptions et leurs contrôles de faisabilité.
- La couverture attribue un exercice de travail distinct à chaque zone demandée selon les groupes anatomiques principaux du catalogue. Une même station ne peut pas valider deux zones à elle seule. La couverture exclut l’échauffement, le cardio et le Tabata abdominaux de signature. Les minutes par zone sont un indicateur de répartition du travail, indépendamment de la dose prescrite et de la charge physiologique.
- Le complément conserve le Skill déjà choisi, la mécanique du WOD et les protocoles nommés. Le moteur recompile les substitutions et reconstruit l’échauffement quand le WOD change. Salle réutilise le compilateur de renforcement et contrôle la séance recompilée. Extérieur conserve son protocole de conditionnement et la politique de terrain. En multizone, les formats implicites sont `GYM_STRENGTH` en Salle et `OUTDOOR_CONDITIONING_WOD` en Extérieur. Un format explicite passe par les contrôles de son environnement.
- Le contrôle final retourne `DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE` avec les zones manquantes si la compilation ne couvre pas la préférence. Le plan, les occurrences et l’éventuel remplacement précédent sont alors validés ou annulés dans la même transaction.
- Les RPC `d_generate_daily_multi_region_v1` et `generate_environment_daily_multi_region_v1` vérifient le propriétaire. L’ensemble est enregistré dans `planning_context_json.daily_preferred_regions` et dans les métadonnées du Player. L’ordre des touches ne déclenche pas de recalcul. La confirmation d’une substitution, son annulation, le changement de format et Plan B contrôlent la couverture restante. Une adaptation de sécurité peut réduire la couverture et retourne les zones devenues indisponibles.
- Les sessions de Ma semaine conservent leur chemin de compilation et leur instantané éditorial. Les appels historiques sans tableau gardent leurs points d’entrée. La génération automatique et les demandes monozones empruntent leurs politiques habituelles.

## Recette reproductible

Appliquer la [migration](../supabase/migrations/20261215084139_daily_multi_region_v1.sql) sur une copie de qualification. Les empreintes des fonctions remplacées sont contrôlées avant réécriture. La migration versionne les fonctions et leurs permissions. Les jeux de données de test s’exécutent sous transaction avec `ROLLBACK`.

```sh
psql "$UGEROD_QA_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/qa/daily_multi_region_primitives.sql
psql "$UGEROD_QA_DATABASE_URL" -v suite=mixed -f supabase/qa/daily_multi_region_rollback.sql
psql "$UGEROD_QA_DATABASE_URL" -v suite=constraints -f supabase/qa/daily_multi_region_rollback.sql
psql "$UGEROD_QA_DATABASE_URL" -f supabase/qa/daily_multi_region_lifecycle_rollback.sql
```

Pour isoler un environnement, passer par exemple `-v environments=HOME`. Pour comparer la latence des parcours historiques, lancer le même script avec `-v suite=scalar` sur la référence et `-v suite=transport` sur la version candidate. Les fixtures emploient les mêmes identifiants synthétiques, équipements, objectifs et dates pour un cas donné.

## Intégration et repli

1. Vérifier les empreintes des fonctions et exporter leurs définitions et permissions sur la cible de recette avant l’application du SQL. Installer la migration, puis qualifier les Edge Functions avec leurs clients authentifiés.
2. Contrôler dans l’application les deux thèmes, les interactions réelles du mannequin, le chargement du résultat et les reprises Player. Tester sur staging ou sur un environnement applicatif isolé équivalent, avec des comptes synthétiques.
3. En cas de retour arrière, restaurer d’abord le client et les Edge Functions précédents, puis réinstaller les définitions des fonctions historiques sauvegardées. Conserver les lignes de séance et leurs préférences pour la reprise. Les RPC multizones additives peuvent rester inactives après le retour des clients à leurs routes historiques.

La branche de référence déclenche une publication Web à chaque push. Les commits candidats restent locaux pendant la validation. [Workflow GitHub Pages](../.github/workflows/deploy-ugerod-web.yml)

## Mesure avant et après

Les 24 cas historiques couvrent UGEROD choisit, les quatre monozones et Corps entier dans chacun des quatre environnements. Chaque scénario a conservé les exercices de travail, leurs prescriptions et la durée planifiée. Les mesures vont de l’entrée de la RPC à la sauvegarde de la séance, sur le même PostgreSQL 17 isolé, sans trafic applicatif. Le p95 utilise le rang entier supérieur.

| Parcours historiques | Cas | Médiane | p95 | Maximum |
| --- | ---: | ---: | ---: | ---: |
| Référence `26887ff` | 24 | 2,776 s | 5,942 s | 6,637 s |
| Client candidat via le nouveau contrat | 24 | 2,770 s | 5,532 s | 5,579 s |

La médiane Salle est passée de 0,766 s à 0,855 s. Les médianes globales sont stables à l’échelle de cet échantillon. Le coût des nouveaux parcours multizones est mesuré séparément, puisqu’ils évaluent davantage de candidats et compilent une couverture explicite.

## Résultats multizones

Les 44 séances ont été produites et sauvegardées dans leurs transactions de recette. Chaque scénario a retrouvé l’ensemble demandé et des exercices de travail distincts dans la séance persistée. Les vérifications de matériel, de durée et de cohérence fonctionnelle C4 des blocs de travail hors leçon Skill ont réussi. [Matrice détaillée](audits/daily-multi-region/matrice.csv)

Les durées RPC ci-dessous proviennent de la campagne multizone sur deux clients de test concurrents. Le budget de séance et la latence de génération sont mesurés séparément.

| Environnement | Cas | Budget demandé | Minutes prévues | Médiane RPC | p95 RPC | Maximum RPC |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Maison | 11 | 45 min | 36 à 41 min | 14,428 s | 31,725 s | 31,725 s |
| Box | 11 | 45 min | 41 min | 8,253 s | 10,400 s | 10,400 s |
| Salle | 11 | 55 min | 55 min | 1,929 s | 3,095 s | 3,095 s |
| Extérieur | 11 | 55 min | 51 min | 3,499 s | 7,996 s | 7,996 s |

Le cas Maison avec les quatre zones a également pris 32,485 s lors d’une exécution seule sur la copie isolée. C’est la principale réserve de performance sur le nouveau parcours.

Huit scénarios complémentaires ont combiné des budgets de 20 à 90 minutes, des gênes déclarées et des inventaires réduits. Trois ont produit une séance conforme. Les cinq refus ont laissé le profil de test sans nouvelle séance. Le contrôle final vérifie également les gênes sur les exercices d’échauffement et de Skill.

La recette de cycle de vie a validé la reprise du même ensemble dans un ordre différent, le recalcul d’une séance non démarrée, le swap et son annulation, le démarrage du Player et l’ajustement de fatigue avec une station protégée. En Extérieur, le remplacement refusé a restauré la ligne précédente à l’identique. Le Plan B Maison a exécuté le moteur et conservé la séance en l’absence d’une alternative suffisamment différente. Les quatre cas historiques de Ma semaine ont validé leur sauvegarde, leur aperçu, la compilation Jour J et la reprise idempotente.

Les contrôles React du sélecteur et de son callback 3D ont été exécutés pour les deux mannequins et les deux thèmes, avec un hôte WebGL simulé. La vérification TypeScript des Edge Functions et les suites automatisées de reprise Player ont réussi. La qualification s’est terminée avec zéro profil synthétique et zéro séance dans la copie dédiée. La validation applicative doit couvrir le rendu WebGL, le toucher et la latence sur appareil.

## Exemples réellement sauvegardés

Extraits des prescriptions de travail. Les blocs de préparation, le cardio et le Tabata de signature restent visibles dans les séances complètes.

### Maison · Haut du corps + Dos

39 min planifiées sur un budget de 45 min.

- Hanging Knee Raise (EX482) · SKILL · 3 × 6 répétitions · 60 s de repos entre séries
- Good Morning Band (EX112) · WOD · 8 répétitions
- Band Row (EX321) · WOD · 8 répétitions
- Band Overhead Press (EX138) · WOD · 8 répétitions
- Pompe genoux (EX006) · WOD · 8 répétitions

### Box · Dos + Jambes + Abdos / gainage

41 min planifiées sur un budget de 45 min.

- Hanging Knee Raise (EX482) · SKILL · 3 × 6 répétitions · 60 s de repos entre séries
- Band Face Pull (EX322) · WOD · 8 répétitions
- Air Squat box (EX030) · WOD · 8 répétitions
- Ring Row (EX504) · WOD · 8 répétitions
- Box Step-up (EX153) · WOD · 8 répétitions

### Salle · Haut du corps + Dos + Jambes + Abdos / gainage

55 min planifiées sur un budget de 55 min.

- Cable Fly (GYM022) · STRENGTH · 7 répétitions
- Cable Overhead Triceps Extension (GYM023) · STRENGTH · 7 répétitions
- Cable Face Pull (GYM020) · STRENGTH · 7 répétitions
- Cable Crunch (EX527) · STRENGTH · 7 répétitions
- Band Wood Chop (EX416) · STRENGTH · 10 répétitions par côté
- Fente arrière alternée (EX051) · STRENGTH · 7 répétitions

### Extérieur · Haut du corps + Dos + Abdos / gainage

51 min planifiées sur un budget de 55 min.

- Heel Taps (EX319) · WOD · 8 répétitions
- Pompe genoux (EX006) · WOD · 8 répétitions
- Good Morning Band (EX112) · WOD · 8 répétitions
- Bicycle Crunch (EX316) · WOD · 8 répétitions
