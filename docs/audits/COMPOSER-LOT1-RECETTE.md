# Ma semaine · recette du lot 1

La version de référence est `908aee4160b9467b8d08e1cc13095faef01a547d`. La reprise conserve les cinq commits du candidat `980301a0805b0b94043c4345a37debc57334b2f4`. Le commit local `a62476b` sauvegarde le raccord des séries libres. Le commit `e157f85` complète le contrôle de durée et l’historique partiel. [Livraison Web de référence](https://github.com/ugosansh6/ucoach-mobile/actions/runs/48665445095) · [Suivi du lot 1](https://github.com/ugosansh6/ucoach-mobile/issues/42)

## Convergence DEV et état de publication

| Version dans Git et Supabase DEV | Objet | Empreinte du SQL dans le registre |
| --- | --- | --- |
| `20261212171401` | Séries libres | `cf73108c925600bd24df5cdd5e3fa251` |
| `20261212175231` | Verrou RPC fermé | `8f0c2dd50549eab47cdb228ad10ea3ed` |
| `20261212180308` | Swap / Undo | `865cd822a5bf15cabd3420f8fe8a530e` |

Chaque version figure une fois dans le registre. Le SQL Swap / Undo a conservé le SHA-256 `c318f3c95a8d37596afc9f6404c6429aa1d0fa793d03b8e4bb570cc035291395` depuis la qualification et l’audit. Les changements de noms de fichiers ont aligné Git sur les versions enregistrées. Vingt-six définitions et métadonnées ont été comparées à la sauvegarde préalable. Les écarts d’empreintes correspondent aux remplacements prévus. Les propriétaires, ACL, identifiants PostgreSQL et chemins de recherche concordent avec la sauvegarde.

`COMPOSER_FREE_SELECTION_ENABLED=false` côté app. L’autorité serveur protégée, propriété de `postgres`, renvoie `false`. Sept fonctions vérifient la version du brouillon avant de traiter une prescription, un enregistrement ou une compilation libre. Le parcours de sauvegarde avec modèle utilise la révision protégée. Neuf entrées authentifiées refusent le contrat sur la copie isolée et six refus ont été confirmés en DEV en transaction de lecture seule. La qualification des futurs parcours actifs utilise uniquement le verrou ouvert à l’intérieur de la transaction locale ensuite annulée.

La table d’historique conserve sa RLS. La colonne `free_series_snapshot` est un `jsonb` nullable sans permission de lecture ou d’écriture pour les clients. Les aides internes de Swap / Undo restent privées. Aucun compte de fixture du lot, aucune station libre et aucun snapshot rempli n’ont été détectés en DEV après installation.

Le catalogue DEV compte 443 exercices sportifs visibles et 360 accessibles à chacune des voies de sélection. Les 83 nouveaux exercices sont fermés aux deux voies. Les 47 routines sont consultables, dont 42 disponibles à la sélection. Les cinq nouvelles routines sont fermées. Les 356 relations du #48 conservent leur empreinte `04246302f69b540df88dfc1545d90bde`. La version Web publiée reste `908aee4`. L’activation serveur, la bascule de l’app et la publication attendent le GO final.

## Contrats exercés

| Parcours | Correction ou acquis rejoué | Preuve |
| --- | --- | --- |
| Composition libre | Le brouillon versionné conserve les identifiants et l’ordre. Le moteur réutilise la prescription C2, les unités C3 et la faisabilité C4. Le dépassement du budget est informatif pour la composition manuelle. | 18 scénarios Maison, Box et Salle avec dix mouvements. Deux listes de douze mouvements conservées intégralement, un échauffement de dix mouvements et une proposition automatique dont l’estimation tient dans le temps prévu. [#42](https://github.com/ugosansh6/ucoach-mobile/issues/42) · [#57](https://github.com/ugosansh6/ucoach-mobile/issues/57) |
| Du brouillon au Jour J | Les prescriptions, y compris les séries et repos saisis, et la durée de bloc concordent entre l’aperçu et le Jour J. Une deuxième compilation renvoie la séance déjà matérialisée. | Comparaison JSON des 180 prescriptions sur les 18 scénarios. [#46](https://github.com/ugosansh6/ucoach-mobile/issues/46) |
| Remplacer et annuler | Les points d’entrée de remplacement partagent la dose prévisualisée. Le bloc recalcule ses avis et sa durée. Les deux représentations de la durée dans le bloc sont synchronisées. | Six scénarios Skill et Strength sur Maison, Box et Salle. Parcours A → B → C → B → A, restaurations exactes, confirmation obsolète refusée et prescriptions voisines identiques. [#45](https://github.com/ugosansh6/ucoach-mobile/issues/45) |
| Player | Le contrat séquentiel existant exécute Skill et Strength libres. Une saisie non validée, un chrono en pause et un résultat protègent la station actuelle. Une future station de renforcement peut être remplacée sous les garde-fous existants. | Un remplacement futur et son annulation conservent le chrono et la saisie courants. Après reprise, le résultat de dix répétitions est enregistré dans l’historique et la cible de douze est préservée. La séance terminée est protégée. Le comptage `EXW026` conserve les deux côtés prescrits et refuse une troisième unité. [#3](https://github.com/ugosansh6/ucoach-mobile/issues/3) |
| Extérieur | La sélection et le Jour J transmettent le lieu, la surface, la course autorisée, la fiabilité des distances et le matériel. Skill réutilise le producteur Street Workout. | Trois scénarios parcourent aperçu, sauvegarde et Jour J. La proposition automatique Street Workout respecte les mouvements déjà réservés. La course est refusée en sélection libre et le protocole applique l’interdiction du terrain. [#29](https://github.com/ugosansh6/ucoach-mobile/issues/29) |
| Modèles | Réutilisation du stockage et de l’import existants. Le contrat, l’ordre, le mode de sélection et les doses restent attachés au modèle. | Maison Skill, Box Skill et Salle Strength. Trois modèles sont chacun réutilisés pour deux dates distinctes, avec 60 prescriptions identiques aux aperçus. [#49](https://github.com/ugosansh6/ucoach-mobile/issues/49) |
| Historique indisponible | L’éditeur utilise le catalogue chargé pour ouvrir la sélection manuelle et conserver les choix explicites. | Exécution du gestionnaire réel `goToExercises` sur quatre réponses simulées. Historique indisponible, réponse périmée, catalogue indisponible et parcours historique. [#42](https://github.com/ugosansh6/ucoach-mobile/issues/42) |

Le formulaire conserve le périmètre de saisie validé par le moteur, avec séries, répétitions, maintien et repos selon le mouvement. Une distance ou un comptage déjà prescrit garde son unité et sa portée. Un comptage dont le contrat C3 ne fournit pas l’estimation utile déclenche un refus explicite. La présentation de l’assistance accepte la valeur `0 kg`.

## Rejouer la qualification

Le script SQL s’exécute avec `psql -X -v ON_ERROR_STOP=1` sur une copie de qualification post-#48, sans compte dans `auth.users`, via un socket Unix. Il installe les trois migrations dans la même transaction, réinitialise transactionnellement les séquences de la copie, crée les profils synthétiques, exerce les autorités puis annule la transaction. La détection d’une connexion réseau ou d’un compte préexistant interrompt la recette avant installation. Les six cycles de remplacement et d’annulation utilisent le rôle `authenticated`. [Recette SQL](../../supabase/qa/composer_free_selection_post_cat48_e2e_rollback.sql)

Sept suites de non-régression passent avant et après sur la copie isolée. Elles couvrent WOD et Tabata historiques, les producteurs Extérieur, le Player Skill guidé, les checkpoints par côté et deux parcours d’Aujourd’hui avec une séance issue du générateur réel. Le parcours d’Aujourd’hui vérifie la clôture et son idempotence. Les routines et l’édition des modèles sont également couvertes par les suites JavaScript.

La recette JavaScript comprend les 38 scripts de la publication Pages et cinq suites ciblées. Les contrôles du parcours « Tes mouvements » exécutent le gestionnaire qui reçoit les réponses réseau. L’export Expo SDK 54 s’amorce sur la route `/ucoach-mobile/` dans Chromium à 1 280 × 800 et 390 × 844. Les deux vues affichent la connexion DEV sans erreur JavaScript. Le parcours authentifié et l’iPhone physique exigent la recette décrite ci-dessous.

## Temps mesurés sur la copie PostgreSQL 17.6

| Opération | Observations | Médiane | p95 au rang supérieur | Maximum |
| --- | ---: | ---: | ---: | ---: |
| Aperçu de dix mouvements | 18 | 116,05 ms | 138,2 ms | 138,2 ms |
| Sauvegarde du brouillon | 18 | 0,25 ms | 0,9 ms | 0,9 ms |
| Compilation Jour J | 18 | 129,7 ms | 154,3 ms | 154,3 ms |
| Swap et Undo des séries libres | 6 | 1 457,9 ms | 1 856,8 ms | 1 856,8 ms |
| Aperçu, sauvegarde et Jour J Extérieur | 3 | 48,4 ms | 50,5 ms | 50,5 ms |

Le scénario Swap enchaîne les appels de disponibilité, deux remplacements, deux annulations et les contrôles d’identité. Le cas Salle Strength rejoue aussi la reprise à partir des données persistées et la clôture partielle. L’appel de proposition automatique a duré 458,6 ms sur la présélection Maison de dix mouvements. Il retient six mouvements pour 2 680 secondes estimées sur un budget de 2 700 secondes.

La même recette WOD historique, qui inclut deux séances, la sélection d’une alternative, des refus, la mutation et l’annulation, passe dans les deux versions. Après un passage écarté pour l’échauffement, cinq mesures par version alternent avant et après. La médiane passe de 7 900 ms (7 735 à 8 118 ms) à 8 004 ms (7 804 à 8 251 ms). La hausse observée est de 104 ms sur ce scénario et les plages se recouvrent. L’échantillon est trop petit pour conclure à un effet sur la latence perçue. Le chargement du catalogue, le réseau et la reprise sur appareil relèvent de la recette Web authentifiée et physique.

## Retour arrière

Le retour arrière Swap / Undo conserve Séries libres et le verrou RPC. Il vérifie les empreintes exactes et restaure les huit définitions de l’état intermédiaire. Les snapshots sont conservés. Une séance libre générée ou en cours bloque cette restauration. La recette isolée vérifie les huit empreintes originales, les sept gardes du serveur et la conservation d’un snapshot synthétique. Un retour arrière permanent passe par une migration versionnée après contrôle de l’état réel. [Script de retour arrière Swap / Undo](../../supabase/qa/composer_free_lot1_swap_only_rollback.sql)

## Recette iPhone pour Ugo

Utiliser un build de recette et un compte dédié reliés à une copie de qualification où le lot 1 est ouvert pour le test. La version Web publique reste sur le contrat historique jusqu’au GO final.

| Où | Parcours | Résultat attendu |
| --- | --- | --- |
| Maison | Dans Ma semaine, composer un Skill libre avec 10 mouvements, modifier leurs séries et leur ordre, voir l’aperçu, sauvegarder et ouvrir au Jour J. | Mêmes mouvements, même ordre, mêmes doses. La durée peut dépasser la cible avec un avis et la validation reste disponible. |
| Box | Avant de démarrer, chercher une alternative, la remplacer, en choisir une deuxième, puis utiliser Annuler deux fois. | La dose visible correspond au remplacement. Les deux annulations restituent les doses précédentes, sans modifier les autres mouvements. |
| Salle | En renforcement, démarrer une série, mettre le chrono en pause, saisir une charge ou une assistance de 0 kg, fermer puis rouvrir l’app. Essayer de remplacer le mouvement courant puis une station future compatible. | Le chrono et la saisie reprennent. La station commencée est protégée. Une station future compatible peut être remplacée puis rétablie. Le résultat partiel figure dans l’historique à la clôture. |
| Extérieur | En parc, essayer le Skill Street Workout avec barres, puis une séance au poids du corps en interdisant la course. | Les mouvements proposés correspondent au lieu et au matériel. Le parcours sans course exclut ce protocole et aucun résultat de distance n’est fabriqué. |
| Modèles | Réutiliser un modèle deux jours différents. Ouvrir un brouillon sur un build configuré pour simuler un échec d’historique et un catalogue disponible. | Deux séances distinctes reprennent l’ordre et les doses. L’éditeur conserve les mouvements déjà choisis et ouvre la sélection manuelle. |

Vérifier la lisibilité de l’alternative et de sa dose dans les deux thèmes, ainsi que l’interruption réelle de l’app. Détailler dans [#38](https://github.com/ugosansh6/ucoach-mobile/issues/38) le lieu, le mouvement, la version de l’app et l’étape quand un écart est reproduit.


## GO PO — activation DEV du 13 décembre 2026

Le bilan ci-dessus décrit la qualification avant ouverture. Sur GO explicite d’Ugo pour tester sur l’application habituelle, la migration `20261213183901_composer_free_lot1_enable_dev.sql` ouvre exclusivement le verrou serveur privé en DEV, sans écriture métier et en conservant ses permissions. Le flag de l’app est activé pour les nouveaux brouillons, les anciens contrats restent versionnés. La suite `qa-composer-free-selection.cjs` est ajoutée à la CI Pages et vérifie aussi le comportement des deux valeurs explicites du flag. Contrôles DEV après migration : 360 exercices sélectionnables par voie, zéro ouverture V2.3, 356 relations, zéro séance libre générée/en cours au moment du contrôle. La recette iPhone et Web authentifiée restent dues ; cette note ne préjuge pas du résultat CI/de publication. Aucun GO STAGING, PROD, #55 ou clôture de ticket.
