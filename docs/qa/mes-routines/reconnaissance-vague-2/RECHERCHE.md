# Classement lexical et embeddings locaux

## Méthodes comparées

- **A · Vague 1.** Services publiés à `1783cf1`, avec suggestions de production.
- **B · Lexical enrichi.** Service sans grammaire de mouvements et classement expérimental BM25. Le prototype compare aussi les termes et abréviations, TF-IDF et les trigrammes. Il indexe titres, alias, consignes, descriptions et caractéristiques du catalogue.
- **C · Vague 2.** Service intégrant la reconnaissance structurée avec les filtres de production.
- **D · Vecteurs bruts.** Cosinus entre embeddings. La liste est limitée aux fiches éligibles dans la catégorie et le format du cas. Chaque saisie reçoit un premier résultat pour mesurer les risques d’une suggestion forcée.
- **E · Hybride.** Suggestions de C, puis rapprochement lexical et vectoriel pour les abstentions. Le prototype impose un accord entre les méthodes de recherche et applique les critères de compatibilité disponibles, comprenant matériel, contexte, latéralité et contraintes détectées. Une contrainte de geste omise par l’analyse reste susceptible de passer.

La similarité sert au classement. La précision des suggestions mesure la part des propositions compatibles parmi celles effectivement émises. La couverture mesure la part des cas avec équivalent disponible pour lesquels la proposition est compatible. Le rang du premier candidat compatible est mesuré dans le classement, même lorsque ce premier candidat n’est pas montré. Un candidat « non qualifié » n’est pas annoté comme équivalent ni comme explicitement incompatible. Pour D, la bonne identification est approchée par une fiche officielle connue comme équivalente. Ce prototype ne compose pas de nom hors catalogue.

## Résultats indépendants

| Méthode | Identification | Description libre | Précision suggestion | Couverture | Premier compatible dans les 5 premiers | Incompatibles |
| --- | --- | --- | --- | --- | --- | --- |
| A | 18/450 | 0/428 | 1/2 | 1/76 | 1/76 | 1 |
| B | 36/450 | 18/428 | 30/82 | 30/76 | 57/76 | 21 |
| C | 18/450 | 0/428 | 1/2 | 1/76 | 1/76 | 1 |
| D | 40/450 | 22/428 | 40/500 | 40/76 | 53/76 | 108 |
| E | 18/450 | 0/428 | 5/6 | 5/76 | 52/76 | 1 |

Le rang réciproque moyen sur les 76 cas compatibles est de 0,013 (A/C), 0,632 (B), 0,611 (D) et 0,586 (E). Tous obtiennent 0/374 identifications sur les variantes non référencées. Les 31 propositions B et les 352 propositions D non qualifiées restent séparées des incompatibilités avérées. Sur l’historique, E améliore la couverture de 91/292 à 102/292, mais sa précision descend de 91/91 à 102/109, avec une incompatibilité avérée et six propositions non qualifiées. TF-IDF retrouve dans ses cinq premiers 275/292 équivalents historiques contre 272/292 pour BM25 et 234/292 pour les trigrammes. Sur l’indépendant, ces résultats sont 57/76, 57/76 et 50/76. Le classement peut améliorer la recherche de candidats à examiner, mais les méthodes testées ici n’atteignent pas la précision de publication en suggestion automatique. [Historique](resultats/recherche-historique/retrieval-summary.json) · [Consulté](resultats/recherche-consulte/retrieval-summary.json) · [Indépendant](resultats/recherche-indep/retrieval-summary.json)

### Modèle, coût et portabilité

Le modèle multilingue **E5-small** est autorisé par la licence MIT du modèle d’origine, épinglé à `614241f622f53c4eeff9890bdc4f31cfecc418b3`. Le prototype emploie la conversion ONNX Xenova épinglée à `761b726dd34fb83930e26aab4e9ac3899aa1fa78`. Sa fiche ne déclare pas de licence distincte. Avant une redistribution commerciale, vérifier la provenance de cette conversion et joindre les avis applicables ou convertir la version amont directement. LaBSE (Apache 2.0) et BGE-M3 (MIT) ont été examinés sur leurs fiches publiques. Aucun score n’est attribué à ces deux modèles, non exécutés dans cette campagne. [E5-small](https://huggingface.co/intfloat/multilingual-e5-small) · [Conversion ONNX](https://huggingface.co/Xenova/multilingual-e5-small/tree/761b726dd34fb83930e26aab4e9ac3899aa1fa78) · [LaBSE](https://huggingface.co/sentence-transformers/LaBSE) · [BGE-M3](https://huggingface.co/BAAI/bge-m3)

| Mesure locale CPU | 1 500 saisies de développement | 500 saisies indépendantes |
| --- | --- | --- |
| Initialisation session | 1 693 ms | 2 895 ms |
| Construction des 402 vecteurs | 5 680 ms | 9 948 ms |
| Requête unitaire p50 / p95 | 4,30 / 7,18 ms | 10,25 / 53,95 ms |
| Inférence amortie par saisie | 5,28 ms | 9,52 ms |
| Pic mémoire RSS du processus | 558 536 Kio | 549 416 Kio |

Le fichier modèle pèse 118 308 185 octets, le tokenizer 17 082 730 octets et l’index Float32 (402 × 384) 617 472 octets. L’exécution utilise ONNX Runtime CPU 1.22.1 et Tokenizers 0.21.4 avec deux threads ONNX. Les mesures indépendantes se sont déroulées pendant d’autres tâches locales et donnent un ordre de grandeur sous charge. Aucun de ces chronométrages ne vaut recette sur téléphone. Une intégration React Native devrait mesurer mémoire, taille, disponibilité et durée d’initialisation dans des builds iOS et Android, ainsi que l’impact d’un module natif dans Expo et la parité Web. Elle devrait aussi gérer la version du tokenizer et l’invalidation de l’index à chaque changement de référentiel. Le prototype n’ajoute aucune dépendance à l’application.

## Reproduction

Le [script ONNX](../../../../scripts/qa-movement-retrieval/local_embeddings.py) prend les fichiers locaux. Le modèle `onnx/model.onnx` doit correspondre au SHA-256 `f80102d3f2a1229f387d3c81909990d8945513e347b0eab049f7de3c6f98c193` et `tokenizer.json` au SHA-256 `0b44a9d7b51c3c62626640cda0e2c2f70fdacdc25bbbd68038369d14ebdf4c39`. Ni les poids ni les matrices d’embeddings ne sont nécessaires aux parcours habituels de l’application.

```bash
qa=docs/qa/mes-routines
frozen="$qa/reconnaissance-vague-2/independant"
results="$qa/reconnaissance-vague-2/resultats"

python scripts/qa-movement-retrieval/local_embeddings.py \
  --model /chemin/model.onnx --tokenizer /chemin/tokenizer.json \
  --catalogue "$qa/reconnaissance-1000/catalogue-dev.json.gz" \
  --names src/constants/exerciseNamesV6.json --corpus "$frozen/corpus.jsonl" \
  --output /tmp/ugerod-vague2-embeddings.json

node scripts/qa-routine-recognition-1000.cjs --revision 68189cb \
  --primary-only --lexical-only --corpus "$frozen" --output /tmp/ugerod-vague2-lexical

node scripts/qa-movement-retrieval/retrieval.cjs \
  "$frozen/corpus.jsonl" "$frozen/attendus.jsonl" "$frozen/eligibilite.json" \
  "$results/indep-a/resultats.json" /tmp/ugerod-vague2-lexical/resultats.json \
  "$results/indep-c/resultats.json" /tmp/ugerod-vague2-embeddings.json /tmp/ugerod-vague2-comparaison
```
