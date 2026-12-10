# #48 · Recette de la bibliothèque

Contrôle du 10 décembre 2026 sur `ux-navigation-coach-v1` à `12737f7` et sur le projet Supabase DEV `ugoach`. Les observations DEV proviennent de requêtes en lecture seule. La recette Web emploie la fiche réelle et un jeu de données isolé.

| Périmètre | Fiches | Associations de muscles | Illustration masculine | Illustration féminine | Sans illustration |
| --- | ---: | ---: | ---: | ---: | ---: |
| Sports historiques | 360 | 1 147 | 177 | 54 | 129 |
| Sports V2.3 | 83 | 250 | 81 | 0 | 2 |
| Routines | 47 | 116 | 29 | 8 | 10 |
| Total | 490 | 1 513 | 287 | 62 | 141 |

Chaque fiche a au moins une association musculaire. Les 443 sports ont un nom français et anglais dans les fichiers de présentation, y compris les 175 anciens dont `display_name` est vide en base. Les 47 routines possèdent leurs deux libellés. EX555 garde son profil historique et ses associations visibles M02 principal et M04 secondaire.

Les 619 positions exploitent 583 URL distinctes. Les 583 fichiers ont été téléchargés et décodés intégralement, avec 581 contenus distincts par empreinte SHA-256. Chaque position possède une métadonnée de personnage. Aucune fiche n’associe les deux personnages et aucun contenu identique ne porte deux personnages divergents. Le filtre `positions = 0` de l’inventaire donne les 141 fiches sans visuel. Le test de téléchargement vérifie le transport et l’intégrité du fichier. La validation graphique et sportive des gestes repose sur les revues existantes et les cas rejoués en recette. [Inventaire par fiche](cat48-inventaire-bibliotheque.csv)

## Cas EX633 et EX673

| Fiche | Vérification | Illustration attendue |
| --- | --- | --- |
| EX633 · Leg Curl assis | M07 principal. La machine et les consignes décrivent une flexion du genou assise. Le visuel historique du Leg Curl allongé ne correspond pas au mouvement. | Départ et arrivée sur une machine assise avec maintien des cuisses et rouleau au bas des mollets. |
| EX673 · Step-up haltères | M06 et M08 principaux, M10 secondaire. Deux haltères de même charge et un support stable. Le Player restitue le volume par côté. | Départ avec les deux haltères, puis arrivée sur un support stable avec la même jambe d’appui. |

Ces deux fiches affichent le mannequin féminin par défaut. La recette Chromium en viewport iPhone couvre également une illustration masculine, une féminine, le passage à une image en erreur, le repli 2D masculin en sombre et féminin en clair, la rotation, le zoom et le recentrage. Le test règle le Step-up à trois séries de six répétitions par côté et vérifie le total de 36. Les images manquantes V2.3 restent à traiter par le Product Council et le Product Owner. [Scénarios Web](../../../poc/mannequins-v21/qa-catalogue-v23.cjs)

Le manifeste utilisé par l’application confirme zéro position pour EX633 et EX673. EX670, Pompes en déficit, contient uniquement la position de départ masculine. La position basse reste à faire valider. [Manifeste client](../../../src/constants/exerciseCatalogueV23.json)

## Consignes des routines historiques

Huit routines PHYSIO historiques ont reçu leurs consignes de geste en DEV. Les étapes reprennent le matériel déjà renseigné. Les sources servent à décrire le mouvement et les durées restent celles de la prescription d’origine.

| Fiches | Sections consultées |
| --- | --- |
| `RTN_ANKLE_PUMPS`, `RTN_HEEL_SLIDE`, `RTN_QUAD_SET` | AAOS OrthoInfo, *Ankle Pumps*, *Bed-Supported Knee Bends* et *Quadriceps Sets*. [Guide AAOS](https://orthoinfo.aaos.org/en/recovery/total-knee-replacement-exercise-guide/) |
| `RTN_SEATED_KNEE_EXTENSION` | AAOS OrthoInfo, exercice 7, *Leg Extensions*. [Knee Conditioning Program](https://orthoinfo.aaos.org/globalassets/pdfs/2017-rehab_knee.pdf) |
| `RTN_SHOULDER_PENDULUM` | AAOS OrthoInfo, *Pendulum*. [Guide AAOS](https://orthoinfo.aaos.org/en/recovery/rotator-cuff-and-shoulder-conditioning-program/) |
| `RTN_SIDE_LYING_HIP_ABDUCTION` | AAOS OrthoInfo, *Hip Abduction*. [Guide AAOS](https://orthoinfo.aaos.org/en/recovery/hip-conditioning-program/) |
| `RTN_SUPPORTED_CALF_RAISE` | NHS, *Calf raises*. [Guide NHS](https://www.nhs.uk/live-well/exercise/strength-exercises/) |
| `RTN_SUPPORTED_SINGLE_LEG_BALANCE` | NHS, *One-leg stand*. [Guide NHS](https://www.nhs.uk/live-well/exercise/balance-exercises/) |

Sur la copie PostgreSQL 17 isolée de 42 routines, le SQL modifie précisément huit lignes dans `instructions`, puis zéro au deuxième passage. L’empreinte des 42 lignes est `582a638b9cb4500e1f88075c8ff4170f` avant la recette et après `ROLLBACK`. Les deux consignes finales de `RTN_QUAD_SET` et `RTN_SUPPORTED_SINGLE_LEG_BALANCE` demandent de maintenir le geste pendant la durée indiquée. Ces textes approuvés ont été vérifiés en DEV. [Migration des huit consignes](../../../supabase/migrations/20261210102845_ticket48_routine_movement_instructions.sql) · [Retouche des deux maintiens](../../../supabase/migrations/20261210114045_ticket48_routine_timed_instructions_wording.sql) · [Recette SQL](../../../supabase/qa/ticket48_routine_movement_instructions_rollback.sql)
