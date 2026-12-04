# Fiabilisation de la reconnaissance des exercices personnels — #52

Sur les 1 000 saisies historiques, le taux d’identification passe de **48,56 % à 62,00 %**. Les deux critères bloquants sont satisfaits. Le moteur renseigne **zéro matériel explicitement exclu** sur les 33 négations validées et émet **zéro suggestion incompatible** dans les 16 000 passages catégorie × format. Il conserve 91 suggestions acceptées dans les contextes principaux.

Le gain sur le nom fonctionnel reste limité. Le rejeu obtient **42/319** descriptions libres nommées selon la grille. Le premier passage sur les 500 nouveaux cas obtient **1/160**. Le résultat de ce jeu doit être lu séparément pour juger la généralisation.

## Périmètre et méthode

- Moteur initial `69d94f8`, livré ici à `53e8bd2`. Le corpus, les attendus et les résultats initiaux de la [campagne des 1 000](../reconnaissance-1000/README.md) sont conservés.
- L’export DEV complet en lecture seule a les mêmes valeurs que l’instantané figé. Il contient 360 fiches sportives, 42 fiches dédiées, 53 matériels, 248 liens matériel et 57 associations de dos. La vue `equipment_catalog_v2` contient toujours 52 lignes. La création personnelle récupère `E00` par ID dans la table existante si la vue le laisse de côté. Aucun changement de données, de SQL ni de contrat de prescription.
- Les appels utilisent les fonctions de production et le transport local alimenté par l’extrait DEV. L’analyse se déroule sur Node 24, sans latence réseau. Le rejeu historique couvre 17 000 appels, dont 1 000 relectures avec les 53 références et 16 000 couples saisie × contexte. Les deux traitements sur 500 cas couvrent chacun 8 500 appels. Aucune exception observée.
- Le texte original est conservé. Lorsqu’une latéralité mixte, un côté explicite ou un accessoire hors référentiel ne tient pas dans les champs actuels, le texte peut renseigner les consignes personnelles encore vides. Les consignes saisies par l’utilisateur restent prioritaires.
- Le catalogue reste la source des aliases et IDs. La normalisation grammaticale conserve la portée des négations. La grammaire propose un nom lors d’une convergence de signaux. Le rapprochement officiel contrôle en plus la variante et l’éligibilité au format. Une hypothèse insuffisante ne crée ni lien officiel ni prescription.

## Comparatif historique

Les dénominateurs sont ceux des [attendus figés](../reconnaissance-1000/attendus.jsonl). Les taux des champs indiquent la part correctement reconnue parmi les informations attendues et représentables.

| Mesure | Avant | Après | Cible |
| --- | ---: | ---: | ---: |
| Identification du mouvement | 437/900 · 48,56 % | 558/900 · 62,00 % | 80 % |
| Description libre avec nom fonctionnel | 0/319 · 0 % | 42/319 · 13,17 % | 60 % |
| Zone de travail | 358/932 · 38,41 % | 581/932 · 62,34 % | 85 % |
| Matériel | 146/292 · 50,00 % | 259/292 · 88,70 % | 90 % |
| Latéralité | 103/421 · 24,47 % | 262/421 · 62,23 % | 80 % |
| Mode de mesure | 308/457 · 67,40 % | 341/457 · 74,62 % | — |
| Catégorie | 890/902 · 98,67 % | 902/902 · 100 % | — |
| Fiche directement utilisable | 90/1 000 · 9,00 % | 228/1 000 · 22,80 % | 60 % |
| Fiche à corriger | 554/1 000 · 55,40 % | 447/1 000 · 44,70 % | — |
| Précision des suggestions, contexte principal | 87/101 · 86,14 % | 91/91 · 100 % | 98 % |
| Couverture des suggestions, contexte principal | 87/292 · 29,79 % | 91/292 · 31,16 % | — |
| Suggestions incompatibles, principaux / 16 contextes | 4 / 28 | 0 / 0 | 0 |
| Matériel exclu proposé | 26/33 | 0/33 | 0 |
| Abstention sur les mouvements ambigus | 99/100 | 100/100 | — |
| Temps d’analyse médian / p95 | 4,883 / 5,839 ms | 0,244 / 0,647 ms | — |

Parmi les 558 noms corrects, **420** reprennent un titre de la saisie et **138** sont proposés par le moteur, contre respectivement 376 et 61 avant modification. Les 42 noms issus des descriptions libres sont tous proposés par le moteur. Aucun nom auparavant correct n’est perdu sur cette grille. Les transitions du même cas indiquent 235 zones gagnées et 12 perdues, 121 matériels gagnés et 8 perdus, 166 côtés gagnés et 7 perdus, 38 unités gagnées et 5 perdues. La précision des côtés proposés passe de 85,83 % à 90,03 %. La précision du mode de mesure proposé recule de 97,47 % à 96,33 %, avec 13 erreurs contre 8. Les erreurs tous champs confondus passent de 686/2 938 à 207/3 113. Les omissions passent de 1 039/3 904 à 870/3 904.

Les 16 couples catégorie × format produisent 396 suggestions acceptées sur 396 affichées et une couverture de 396/1 506 (26,29 %), contre 392/1 506 (26,03 %) avant modification. Sur les variantes annotées absentes du catalogue, le score de nom passe de 284/593 à 350/593. Sur les variantes référencées, il passe de 153/307 à 208/307. Les 33 titres comportant une faute restent interprétables selon la grille de proximité orthographique, qui accepte aussi un titre intelligible conservé tel quel.

### Résultats par catégorie et focus Kiné

| Groupe | Noms justes avant | Noms justes après | Fiches utilisables après | Suggestions acceptées / éligibles |
| --- | ---: | ---: | ---: | ---: |
| Kiné | 194/400 | 245/400 | 106 | 2/27 |
| Mobilité | 97/200 | 118/200 | 55 | 34/103 |
| Abdos et gainage | 71/150 | 96/150 | 41 | 29/77 |
| Conditioning | 75/150 | 99/150 | 26 | 26/85 |
| Ambigus et hors sujet | 99/100 abstentions | 100/100 abstentions | 0 | 0/0 |

Pour la Kiné, la couverture atteint 301/400 pour la zone, 119/132 pour le matériel, 72/119 pour la latéralité et 143/170 pour le mode de mesure. Le catalogue ne fournit pas une granularité anatomique homogène pour la main, les doigts, le cou et les objets de la vie courante. L’identification concerne le geste décrit. Elle ne pose aucun diagnostic et ne propose aucune rééducation.

## Les 500 nouvelles saisies

Le jeu compte **160 variantes** et ne contient aucune saisie normalisée identique aux 1 100 anciennes. Les quotas sont 200 Kiné, 100 Mobilité, 75 Abdos et gainage, 75 Conditioning et 50 ambigus. Corpus et attendus ont été figés dans `ab99ede`, avant le premier passage sur `3b728fc`. Référentiel et code sont distincts du corpus. L’unique description libre réussie reprend le scénario d’adduction avec ballon du cahier des charges dans une nouvelle formulation. Elle fournit donc peu de preuve sur des gestes hors des scénarios déjà prévus.

| Indicateur | Premier passage indépendant | Contrôle du même jeu devenu consulté |
| --- | ---: | ---: |
| Noms justes | 249/450 · 55,33 % | 250/450 · 55,56 % |
| Descriptions libres | 1/160 · 0,63 % | 1/160 · 0,63 % |
| Kiné | 110/200 · 55,00 % | 110/200 · 55,00 % |
| Fiches directement utilisables | 90/500 · 18,00 % | 89/500 · 17,80 % |
| Abstention de nom sur cas ambigus | 49/50 | 50/50 |
| Suggestions officielles, contexte principal | 0 acceptée, 1 non qualifiée, 22 éligibles | 0 émise, 22 éligibles |
| Suggestions sur les 16 contextes | 8 occurrences non qualifiées | 0 émise |

La première lecture humaine a confirmé que la fiche Air Bike standard ne couvrait pas la variante bras seuls, et que la fiche d’extension thoracique générique omettait l’objet décrit. Un cas de cheville exprimait deux directions opposées mais recevait un nom. Les corrections portent sur ces classes de signaux et la portée des indices d’appui. Le premier résultat et ses attendus restent intacts. Le contrôle final sur ce même jeu est un rejeu consulté. Une nouvelle campagne indépendante devra mesurer la généralisation avant toute extension du périmètre d’automatisation.

## Recherche sémantique locale

Le témoin qui désactive uniquement la grammaire conserve les contrôles de compatibilité et le lexique amélioré. Il obtient **508/900 noms** et **82 suggestions acceptées**, contre **558/900** et **91** avec la grammaire et le rapprochement structuré. Les descriptions libres restent à **0/319** dans le témoin. La médiane locale du témoin est de l’ordre de 0,21 ms. Le cache prépare les alias et caractéristiques une fois pour chaque tableau de 402 fiches. Le coût inclut une construction initiale et le maximum observé sur le rejeu complet est de 41,091 ms.

Un index par familles et caractéristiques permet déjà de vérifier les variantes et de conserver l’abstention. Une recherche vectorielle locale pourrait retrouver davantage de paraphrases, mais elle nécessiterait un modèle, un référentiel qualifié ou un stockage d’embeddings, une validation des oppositions de sens et des essais de poids et latence sur iOS et Android. Les résultats du jeu indépendant ne justifient pas de déployer un modèle sans validation du gain de précision. Aucun modèle, réseau, abonnement ou package supplémentaire n’a été intégré. [Réserves et suite proposée](RESIDUELS.md).

## Reproductibilité et preuves

```bash
revision=53e8bd2661f0ccbb24666538ec86101ab0771484
preuves=docs/qa/mes-routines/reconnaissance-amelioration
node scripts/qa-routine-recognition-1000.cjs --revision "$revision" --output "$preuves/rejeu"
node scripts/qa-routine-recognition-1000.cjs --revision "$revision" --primary-only --lexical-only --output /tmp/ugerod-lexical
node scripts/qa-routine-recognition-1000.cjs --revision "$revision" --corpus "$preuves/independant" --output "$preuves/independant-controle"
node scripts/qa-routine-recognition-compare.cjs /tmp/ugerod-lexical/resultats.json
```

- [Comparatif complet et transitions documentées](comparatif.json), ventilé par champ, catégorie, région, matériel, type de saisie, difficulté, présence et format.
- Rejeu final historique : [JSON](rejeu/resultats.json) · [CSV](rejeu/resultats.csv) · [indicateurs](rejeu/indicateurs.json).
- Jeu indépendant figé : [corpus](independant/corpus.jsonl) · [attendus](independant/attendus.jsonl) · [empreintes](independant/figement.json).
- Premier passage : [JSON](independant/resultats.json) · [CSV](independant/resultats.csv). Rejeu consulté : [JSON](independant-controle/resultats.json) · [CSV](independant-controle/resultats.csv).
- Tests JavaScript ciblés et suite du workflow. Recette Chromium avec API simulée pour la création manuelle et assistée, le nom à renseigner, la bibliothèque et les quatre formats Routines. Les essais physiques sur iPhone restent à réaliser.
