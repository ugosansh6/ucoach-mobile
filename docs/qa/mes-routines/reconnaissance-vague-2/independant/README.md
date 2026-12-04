# Corpus indépendant de la vague 2

Cette campagne du [ticket #52](https://github.com/ugosansh6/ucoach-mobile/issues/52) contient 500 saisies synthétiques. Les 450 saisies de mouvements décrivent 125 variantes fonctionnelles. Les 50 saisies indécidables ont été rédigées séparément. Chaque description a été écrite individuellement. Les formulations comprennent notamment des objets du quotidien, des appuis trompeurs, des gestes successifs ou opposés, de l’anglais, des mélanges de langues, des abréviations, des fautes et des négations locales.

| Groupe | Saisies | Variantes |
| --- | ---: | ---: |
| Kiné | 200 | 50 |
| Mobilité | 100 | 25 |
| Abdos et gainage | 75 | 25 |
| Conditioning | 75 | 25 |
| Ambigus et hors sujet | 50 | |
| Total | 500 | 125 |

## Provenance et indépendance

Un sous-agent dédié a rédigé et relu le corpus avant son évaluation, pendant qu’un autre agent développait la vague 2. Les documents consultés sont le cadrage du ticket, la [méthode de recette historique](../../reconnaissance-1000/METHODE.md), les entrées et annotations des campagnes précédentes et les noms et attributs de l’[export DEV en lecture seule](../../reconnaissance-1000/catalogue-dev.json.gz). L’auteur du corpus n’a consulté ni le code du moteur de la vague 2 ni ses sorties. Le même assistant a rédigé et vérifié les attendus. La revue des équivalences et des absences reste éditoriale.

Le [figement](figement.json) horodate les entrées et leurs attendus et conserve les empreintes des sources et de la matrice. L’équipe chargée de la mesure renseigne les révisions des moteurs séparément après ce figement et avant le premier passage. À partir du premier passage, toute correction du moteur à partir de ces résultats transforme ce jeu en corpus consulté.

La publication comprend des cas d’identification de mouvements et de variantes. Les textes décrivent des gestes et des appuis. Les mesures explicites renseignent le mode de suivi attendu. Les textes et les annotations n’évaluent aucune prescription thérapeutique.

## Lire les annotations

- `kind = description libre` désigne un texte sans titre explicite. `features` indique les difficultés identifiées avant mesure. `novelty` distingue les variantes déjà présentes dans le catalogue ou les campagnes précédentes des combinaisons éditorialement nouvelles. L’attribut de nouveauté caractérise la provenance du corpus et ne certifie pas le contenu des règles développées en parallèle.
- `presence` décrit la vérification éditoriale du geste exact sur l’export DEV figé. Une combinaison d’appuis, d’amplitude, de résistance ou d’actions peut rendre une fiche voisine inadaptée. `suggestions.acceptable` liste les équivalences retenues. `suggestions.incompatible` désigne les fiches identifiées comme contraires aux attributs décisifs. `suggestions.nearby` garde des rapprochements examinés et non qualifiés.
- `fields` détaille la provenance d’une information. Une table utilisée comme support stable peut correspondre à `E20`. Une serviette ordinaire est distincte de `E51`, qui désigne le matériel de suspension dans l’export. Un objet générique ambigu comme un ballon ou un matériel ayant plusieurs composantes peut rendre le champ équipement partiellement représentable. `effort` décrit la modalité biomécanique indépendamment du mode de suivi.
- `requiresAbstention` demande de conserver la saisie sans inférer une identité ni émettre une suggestion. Une zone, une mesure ou un matériau explicitement mentionnés peuvent rester renseignés.

Les variantes servent à couvrir plusieurs familles de gestes et les saisies d’une même variante sont liées. Une mesure par cas donne le poids prévu à chaque formulation. Une mesure par variante peut également quantifier la diversité fonctionnelle reconnue. Les taux décrivent les saisies synthétiques et leur répartition fixée dans ce corpus.

## Vérifier le figement

```bash
node docs/qa/mes-routines/reconnaissance-vague-2/independant/figer.cjs --verify
```

Le contrôle reproduit les lignes depuis [mouvements.txt](mouvements.txt) et [ambigus.txt](ambigus.txt), vérifie les quotas, les identifiants, les paires de fautes, le seuil de descriptions libres et les listes de matériel et d’éligibilité. Il utilise la normalisation historique qui neutralise la casse, les accents et la ponctuation. Les 500 entrées sont comparées aux 1 600 entrées des trois campagnes précédentes et entre elles. Le contrôle porte sur l’égalité normalisée des saisies. Des descriptions différentes d’un même geste restent volontairement présentes.
