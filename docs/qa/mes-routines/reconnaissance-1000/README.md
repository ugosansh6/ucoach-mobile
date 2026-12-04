# Recette de reconnaissance des exercices personnels — #52

**1 000 nouvelles saisies exécutées, 17 000 appels au moteur de production et aucune exception.** La mesure principale utilise les entrées réellement disponibles à l’écran sur DEV. Elle identifie correctement le mouvement dans **437 cas sur 900 déterminables (48,56 %)**. Le résultat comprend la conservation d’un titre déjà valide. Parmi les 437 noms corrects, 376 proviennent du texte saisi et 61 d’un nom proposé par le moteur.

La difficulté principale est la description libre. Dans les **319 descriptions de gestes sans titre**, le moteur n’a généré aucun nom fonctionnel attendu et n’a émis aucune suggestion acceptée sur les 103 cas permettant une suggestion. Les textes restent disponibles pour l’édition manuelle. Quatre suggestions du contexte principal sont incompatibles avec la saisie ou la variante demandée.

[Protocole et reproductibilité](METHODE.md) · [Liste priorisée et plan d’amélioration](ANOMALIES.md) · [Ticket #52](https://github.com/ugosansh6/ucoach-mobile/issues/52)

## Bilan de la fiche en contexte principal

| Résultat | Saisies | Part des 1 000 |
| --- | ---: | ---: |
| Directement utilisable selon la grille | 90 | 9,00 % |
| À corriger | 554 | 55,40 % |
| À compléter | 277 | 27,70 % |
| À clarifier | 79 | 7,90 % |

Parmi les 100 saisies ambiguës, le moteur s’abstient de proposer une identité dans 99 cas. Dans 79 cas, il s’abstient également de fournir des informations erronées sur les autres champs. Vingt et une de ces saisies exigent une correction, dont une à cause d’une suggestion incompatible. Les informations inconnues laissées vides sont comptabilisées comme des abstentions justifiées. Le lot comporte **1 039 omissions sur 3 904 valeurs attendues (26,61 %)** et **686 valeurs erronées sur 2 938 proposées et évaluables (23,35 %)**, dont 58 sur des champs jugés indéterminables.

## Reconnaissance par champ

| Champ | Justes / attendues représentables | Omises | Erronées | Couverture |
| --- | ---: | ---: | ---: | ---: |
| Nom du mouvement | 437 / 900 | 0 | 463 | 48,56 % |
| Catégorie | 890 / 902 | 12 | 4 | 98,67 % |
| Zone corporelle | 358 / 932 | 432 | 149 | 38,41 % |
| Matériel | 146 / 292 | 136 | 45 | 50,00 % |
| Latéralité | 103 / 421 | 310 | 17 | 24,47 % |
| Mode de mesure | 308 / 457 | 149 | 8 | 67,40 % |

La catégorie est fournie correctement par le contexte dans 856 cas et par une indication explicite dans 34. Pour une mesure explicitement exprimée, 256 des 287 cas ont la bonne unité, soit 89,20 %. La fiche porte le mode de mesure. Le corpus annote aussi les modalités dynamique, isométrique, excentrique et assistée, qui n’ont pas de champ dédié dans la sortie du moteur.

Sur les 131 cas de matériel non représentable intégralement, 117 mentionnent du matériel hors référentiel et 14 plusieurs identifiants. Dix réponses rendent une partie des informations. Le comparatif avec toutes les références DEV corrige un seul cas (`AMB-019`) en reconnaissant « sans matériel » comme `E00`. L’extraction du référentiel a confirmé 360 fiches sportives, 42 fiches dédiées et 53 matériels. La vue de l’écran expose 52 matériels et omet `E00`.

## Résultats par catégorie et présence au catalogue

| Catégorie | Saisies | Noms justes | Directement utilisables | À corriger | Suggestions acceptées / éligibles |
| --- | ---: | ---: | ---: | ---: | ---: |
| Kiné | 400 | 194 / 400 · 48,50 % | 34 | 216 | 2 / 27 |
| Mobilité | 200 | 97 / 200 · 48,50 % | 35 | 117 | 35 / 103 |
| Abdos et gainage | 150 | 71 / 150 · 47,33 % | 14 | 104 | 23 / 77 |
| Conditioning | 150 | 75 / 150 · 50,00 % | 7 | 96 | 27 / 85 |
| Ambigus et hors sujet | 100 | — | 0 | 21 | 0 / 0 |

Pour les variantes annotées absentes du catalogue, **284 noms sont valides sur 593 (47,89 %)** et 47 fiches sont directement utilisables. Treize suggestions ont été émises dans ce groupe, dont trois incompatibles et dix hors de la liste qualifiée. Pour les variantes référencées, **153 noms sur 307 sont valides (49,84 %)**. Les 87 suggestions affichées dans ce groupe sont acceptées.

### Focus Kiné

Les 400 saisies couvrent 144 variantes en neuf zones, avec et sans matériel. Les 144 titres exacts conservent une identité fonctionnelle et les 144 descriptions libres ne produisent aucun nom fonctionnel attendu. La couverture des zones est de **187/400**, celle du matériel de **60/132**, celle de la latéralité de **24/119** et celle du mode de mesure de **122/170**. Les suggestions acceptées proviennent du rapprochement avec une fiche du catalogue. Ce contrôle concerne la création assistée et n’évalue ni compatibilité clinique ni recommandation thérapeutique.

| Région Kiné | Saisies | Noms justes | Directement utilisables |
| --- | ---: | ---: | ---: |
| Pied, orteils et cheville | 45 | 24 | 7 |
| Mollet et tendon d’Achille | 43 | 22 | 5 |
| Genou, quadriceps et ischios | 45 | 20 | 1 |
| Hanche, adducteurs et fessiers | 44 | 19 | 9 |
| Bassin, lombaires et thorax | 42 | 21 | 4 |
| Cervicales et mâchoire | 45 | 25 | 0 |
| Épaule, scapula et coiffe | 45 | 21 | 4 |
| Coude, avant-bras, poignet et main | 45 | 22 | 4 |
| Équilibre et proprioception | 46 | 20 | 0 |

## Suggestions, styles de saisie et temps de traitement

Sur le contexte principal, la précision stricte est de **87/101 (86,14 %)**, avec quatre incompatibilités avérées et dix suggestions dont l’équivalence n’a pas été qualifiée. La couverture atteint **87/292 (29,79 %)**. Dans les 16 couples catégorie × format, la précision stricte est de **392/500 (78,40 %)** et la couverture de **392/1 506 (26,03 %)**. Vingt-huit incompatibilités sont observées dans ces 16 000 passages, répétitions d’un même cas comprises. Aucune suggestion ne viole la matrice officielle d’éligibilité au format ou à la catégorie. Le défaut observé concerne la correspondance avec le geste demandé au sein des candidats autorisés.

Les 33 titres comportant une faute restent compréhensibles selon la grille. Six reçoivent un nom normalisé et 27 conservent une orthographe proche du titre original. Parmi les 11 saisies avec faute pour lesquelles une suggestion était possible, six en reçoivent une acceptable. Les abréviations obtiennent 20 noms justes sur 32. Les saisies bilingues avec description, familières et avec contexte parasite obtiennent chacune 0 sur 33 selon le critère de nom fonctionnel. La difficulté élevée obtient 33 noms justes sur 418 saisies déterminables, contre 294/372 en intermédiaire et 110/110 en facile. Les ventilations par matériel, zone, style, format, présence et difficulté sont détaillées dans les indicateurs.

La médiane d’un appel principal est de **4,883 ms**, le p95 de **5,839 ms** et le maximum de **25,610 ms** sur Node 24, à partir de l’extrait DEV local. La campagne se situe entre **09:07:58 et 09:09:22 UTC** le 4 décembre 2026. La mesure porte sur le traitement JavaScript. Le réseau, le chargement du catalogue dans l’application et la confirmation de la fiche sur appareil ne sont pas mesurés.

## Livrables

- [1 000 entrées](corpus.jsonl) et [1 000 attendus figés](attendus.jsonl).
- [Instantané du catalogue DEV](catalogue-dev.json.gz), [export SQL en lecture seule](export-catalogue.sql) et [empreintes de contrôle](figement.json).
- [Script de recette](../../../../scripts/qa-routine-recognition-1000.cjs) et [script de figement](../../../../scripts/qa-routine-recognition-freeze.cjs).
- [Résultats détaillés JSON](resultats.json), [CSV](resultats.csv) et [indicateurs ventilés](indicateurs.json).
- [Anomalies, exemples et recommandations](ANOMALIES.md).

Le jeu est synthétique. Les jugements de synonymie et de présence au catalogue sont des annotations de recette. Les scores décrivent ce corpus et dépendent de son mélange de titres et de descriptions. La campagne est limitée à la recette en lecture seule. Le ticket reste ouvert.
