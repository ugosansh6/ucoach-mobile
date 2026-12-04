# Reconnaissance des exercices personnels — Vague 2

La recette indépendante n’a pas montré de gain de généralisation. La candidate a correctement identifié 18 mouvements sur 450, comme la Vague 1. Les deux versions laissent les 428 descriptions libres sans intitulé accepté par les attendus figés. Une suggestion incompatible a été confirmée dans les deux versions. Le premier bilan à `82179e3` avait donc suspendu la publication DEV.

Le 4 décembre 2026, le Product Owner a autorisé la publication sur DEV de cette version avec les [limites documentées](LIMITES.md). Le [ticket #52](https://github.com/ugosansh6/ucoach-mobile/issues/52) suit les preuves de publication et la recette fonctionnelle sur iPhone. La compréhension avancée des descriptions libres est reportée au [chantier IA Premium #55](https://github.com/ugosansh6/ucoach-mobile/issues/55).

## Point de reprise et lots

| Lots | Travaux et état |
| --- | --- |
| 1 · Audit | `bd0f266`. Cartographie, corpus et volumes vérifiés avant modifications. [Audit](ARCHITECTURE.md) |
| 2–4 et 6 · Concepts, structure, noms et anatomie | `13a3277`, `d2f76e8`, `127d019`, `68189cb`. Concepts FR/EN, distinction du segment actif et de l’appui, comparaison des interprétations, restitution des indices et conservation des titres. Les familles et entrées d’alias existantes restent la base. La reconnaissance des variantes multi-actions et la généralisation anatomique restent partielles. |
| 5 et 7 · Classement et embeddings | `79f4153`. BM25, TF-IDF, n-grammes, ONNX local et hybride comparés. Les classifieurs expérimentaux restent hors application. [Détails](RECHERCHE.md) |
| 8 · Incertitudes et contrat | Les indices partiels, alternatives et provenances structurées sont disponibles dans l’analyse. Deux erreurs d’abstention nouvelles sur les cas consultés et indépendants justifient de travailler les alternatives explicites. Le contrat de données est inchangé. [Contrat et limites](LIMITES.md) |
| 9 · Non-régression sur 1 500 saisies | 24 000 contextes et 1 500 appels supplémentaires avec les 53 matériels. Résultats et changements individuels conservés en JSON et CSV. |
| 10 · Corpus indépendant | `146e7b8`. Agent distinct, corpus et deux versions figés avant le premier passage. 8 000 contextes et 500 appels supplémentaires par version. [Protocole](PROTOCOLE.md) |
| 11–12 · Recette et publication | 38 scripts Web, export Expo et parcours Chromium réussis localement. `ebb2f67` inscrit les tests de décomposition dans le workflow. La publication DEV suit la CI complète après l’arbitrage du Product Owner. |

Au moment de la reprise, la branche suivie était encore à `1783cf1` et le checkout avait quatre commits d’avance, de `bd0f266` à `127d019`. Aucun fichier suivi n’était modifié. Les travaux non versionnés retrouvés concernaient le prototype ONNX et la rédaction du nouveau corpus. L’essai partiel à `d2f76e8` avait identifié 553/900 mouvements. Le correctif déjà présent à la reprise a rétabli les cinq identifications perdues, et les vérifications ont continué à partir de ce correctif. Aucun résultat antérieur n’a été écrasé.

## Résultats principaux

Sur les jeux de développement, la colonne Vague 1 réutilise les résultats archivés en révision `53e8bd2`. `git diff 53e8bd2 1783cf1 -- src app` est vide. Le jeu consulté est comparé à son **rejeu** en Vague 1, à 250/450 identifications. Son premier passage indépendant à 249/450 reste archivé séparément.

| Indicateur | Historique V1 → V2 | Consulté V1 → V2 | Indépendant V1 → V2 |
| --- | --- | --- | --- |
| Identification | 558/900 → 571/900 | 250/450 → 258/450 | 18/450 → 18/450 |
| Descriptions libres | 42/319 → 46/319 | 1/160 → 1/160 | 0/428 → 0/428 |
| Kiné | 245/400 → 256/400 | 110/200 → 114/200 | 4/200 → 4/200 |
| Variante absente du catalogue | 350/593 → 362/593 | 236/428 → 244/428 | 0/374 → 0/374 |
| Fiche directement utilisable | 228/1 000 → 231/1 000 | 89/500 → 93/500 | 1/500 → 1/500 |
| Précision des intitulés renseignés | 558/572 → 571/591 | 250/266 → 258/280 | 18/88 → 18/95 |
| Suggestions officielles correctes / affichées | 91/91 → 91/91 | 0/0 → 0/0 | 1/2 → 1/2 |
| Suggestions officielles correctes / éligibles | 91/292 → 91/292 | 0/22 → 0/22 | 1/76 → 1/76 |
| Cas ambigus sans nom ni suggestion officielle | 100/100 → 100/100 | 50/50 → 49/50 | 49/50 → 48/50 |

Sur les 326 combinaisons annotées comme inédites, le résultat est de 0/326 pour les deux versions. Sur les 450 mouvements indépendants, 17/450 noms corrects reprennent le titre fourni et 1/450 correspond à la résolution de l’abréviation `V2-MOB-020` vers une fiche existante. Aucun nom fonctionnel généré à partir d’une description libre n’a été accepté. Les attendus comparent les intitulés à des variantes et des synonymes déclarés à l’avance. Un intitulé qui reconnaît une famille mais omet une contrainte distinctive reste incorrect dans ce score.

Sur l’historique, la zone progresse de 581/932 à 582/932. Matériel, latéralité et mode de mesure restent à 259/292, 262/421 et 341/457. La précision des suggestions est au-dessus de 98 % sur ce jeu. Les objectifs historiques d’identification, de nom à partir du texte libre, de zone, de latéralité, de matériel et de fiche directement utilisable restent hors d’atteinte. Le seuil exploratoire de 30 % n’est pas atteint sur le jeu indépendant.

Les 24 000 contextes des deux jeux de développement ont donné zéro suggestion incompatible, zéro suggestion hors catégorie ou format et zéro exception. Le matériel explicitement exclu n’a été renseigné dans aucun contexte pour les 33 cas historiques, 16 consultés et 3 indépendants annotés avec un matériel exclu. Sur le jeu indépendant, les deux versions ont reproduit une seule suggestion incompatible, dans quatre contextes. [Anomalies et écarts individuels](LIMITES.md)

Les mesures séquentielles sur le corpus historique, sur la même machine AMD EPYC avec Node 24, donnent p50 **0,252 → 0,320 ms** et p95 **0,788 → 0,751 ms**. Ces durées concernent le service, sans rendu ni réseau. [Journal de mesure](resultats/latence.log)

## Données et preuves

| Campagne | Résultats de production | Écarts et résultats A–E |
| --- | --- | --- |
| Historique | [Indicateurs](resultats/historique/indicateurs.json) · [JSON](resultats/historique/resultats.json) · [CSV](resultats/historique/resultats.csv) | [Écarts](resultats/historique/comparatif.csv) · [A–E](resultats/recherche-historique/retrieval-summary.json) |
| Consulté | [Indicateurs](resultats/consulte/indicateurs.json) · [JSON](resultats/consulte/resultats.json) · [CSV](resultats/consulte/resultats.csv) | [Écarts](resultats/consulte/comparatif.csv) · [A–E](resultats/recherche-consulte/retrieval-summary.json) |
| Indépendant | V1 [JSON](resultats/indep-a/resultats.json) · [CSV](resultats/indep-a/resultats.csv) et V2 [JSON](resultats/indep-c/resultats.json) · [CSV](resultats/indep-c/resultats.csv) | [Écarts](resultats/indep-c/comparatif.csv) · [A–E](resultats/recherche-indep/retrieval-summary.json) |

Les fichiers `indicateurs.json` ventilent par catégorie, région corporelle, difficulté, type de saisie et présence au catalogue. Chaque dossier `recherche-*` contient aussi les propositions et le classement par cas en JSONL et CSV. Les seuls appels réseau de développement liés à l’expérimentation concernent le téléchargement de fichiers publics du modèle et la vérification en lecture seule du catalogue DEV. L’inférence s’est déroulée localement sur des données de recette.

La [suite locale](web/ci-local.log) rejoue les 38 scripts du workflow. L’export Expo et Chromium ont été exécutés avec un serveur de fixtures. Les parcours vérifiés couvrent l’assistance à l’ajout ([log](web/assisted.log)), la création manuelle ([log](web/manual.log)), la recherche et l’archivage en bibliothèque avec historique ([log](web/library.log)). Le Player a enregistré la reprise et la fin en Séries, et vérifié l’abandon sans réalisation dans Circuit, HIIT et Tabata. [Journal Player](web/player.log)

Les captures à 320 et 390 px montrent l’éditeur [sombre](web/manual-dark.png) et [clair](web/manual-light.png) et l’aide du catalogue [sombre](web/suggestion-dark.png) et [claire](web/suggestion-light.png). Les tests Chromium utilisent des comptes simulés. Une validation physique iPhone ou Android reste distincte.
