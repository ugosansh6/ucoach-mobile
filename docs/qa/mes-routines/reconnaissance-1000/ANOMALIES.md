# Anomalies et améliorations proposées — #52

Les occurrences ci-dessous concernent le contexte principal, sauf indication contraire. Une même saisie peut déclencher plusieurs anomalies. P1 désigne une suggestion incompatible potentiellement sélectionnable. P2 désigne une valeur fausse ou une identité fonctionnelle à corriger. P3 désigne une information manquante ou une limite du formulaire.

## P1 — Suggestions incompatibles

| Cas | Saisie ou geste attendu | Observé |
| --- | --- | --- |
| `AMB-043` | « Surtout pas une planche latérale. L'autre exercice du tapis. » | Suggestion `EX098`, planche latérale explicitement exclue. |
| `PHY-0100` | Extension du genou assis avec lest de cheville | Suggestion `RTN_SEATED_KNEE_EXTENSION`, fiche générique sans le lest demandé. |
| `COR-0634`, `COR-0636` | Dead bug immobile avec pression main-genou | Suggestion `EX081`, Dead Bug dynamique avec extension des membres. |

Les quatre écarts appartiennent à trois scénarios distincts. Les 16 contextes produisent 28 occurrences incompatibles, dont plusieurs répétitions de ces cas. Le produit peut conserver une correspondance lexicale lorsque la négation n’est pas identifiée en début de phrase ou lorsque la variante se distingue par le matériel ou le type d’effort.

## P2 — Identité et valeurs renseignées

| Anomalie | Fréquence | Exemple |
| --- | ---: | --- |
| Description reprise comme nom | 385 | `COR-0620` décrit des cercles, avant-bras sur Swiss ball. L’intitulé reste la phrase de saisie au lieu d’un nom fonctionnel. |
| Autre formulation non normalisée | 78 | `COR-0673` renvoie « C’est mon truc plank shoulder taps ». Le geste est une planche haute avec touchers d’épaule. |
| Matériel explicitement exclu | 26 sur 33 négations valides | `PHY-0332` et `CON-0836` déclarent « sans haltère ». La réponse remplit `E03` (haltères). |
| Matériel renseigné sans preuve suffisante | 16 | `AMB-078` laisse les appuis et le geste incertains. La réponse renseigne une chaise. Parmi les 16 figurent des cas où un support peut être inféré depuis la fiche officielle. |
| Deux matériels confondus | 3 | `CON-0899` déclare une marche sur tapis de course, `E27`. La réponse indique un tapis de sol, `E01`. |
| Latéralité erronée | 17 | `COR-0720` décrit l’essuie-glace avec déplacement d’un côté puis de l’autre. La réponse propose unilatéral au lieu d’alterné. |
| Mode de mesure erroné | 8 | `AMB-071` mélange maintien et mouvements rapides. Le moteur renseigne une durée. |
| Suggestion hors liste qualifiée | 10 | `CON-0777` précise un Mountain climber croisé. La suggestion est le Mountain Climber standard `EX149`. La correspondance n’est pas créditée par la grille. |

Dans `personalRoutineExerciseAnalysis.js`, la normalisation lexicale retire le « s » terminal avant l’analyse des signaux. Elle transforme notamment « sans » en « san » alors que le filtre matériel cherche « sans ». Le chemin de repli du nom reprend la première phrase quand il ne reconnaît ni alias à score suffisant ni paraphrase prise en charge. La détection du côté repère « un côté » sans reconnaître systématiquement la séquence complète « d’un côté puis de l’autre ». Ces chemins correspondent aux exemples ci-dessus. Des variantes de sens opposé comme les rotations internes et externes ont été incluses dans le corpus. Les résultats distinguent les omissions prudentes des remplacements incompatibles avérés.

## P3 — Informations manquantes ou difficiles à représenter

| Anomalie | Fréquence | Exemple |
| --- | ---: | --- |
| Zone non détectée | 432 | `PHY-0333`, glissement tendineux des doigts. Champ Haut du corps vide. |
| Côté non détecté | 310 | `CON-0837`, corde à sauter pieds joints. Bilatéral absent. |
| Suggestion compatible omise | 205 | `CON-0837`, Single Under `EX156` éligible. |
| Mode de mesure non détecté | 149 | `COR-0673`, touchers d’épaule, fiche de référence en répétitions. |
| Zone erronée | 149 | `COR-0720`, geste d’abdos dont la description mentionne les jambes. La réponse privilégie le bas du corps. |
| Matériel non détecté | 136 | `PHY-0392`, toucher alterné d’une marche. `E21` absent. |
| Matériel sans référence | 117 | `COR-0619`, Swiss ball. Les attributs peuvent être explicités en texte libre. |
| Plusieurs IDs pour un seul champ | 14 | `CON-0859`, medball et cible murale. |
| Catégorie manquante ou erronée | 12 manquantes, 4 erronées | `AMB-094`, « core dump sur l'ordi » interprété comme catégorie Gainage. |

Une partie des omissions découle du lexique et des limites du référentiel. La vue de matériel n’expose pas « Aucun ». La zone ne distingue pas la main de l’épaule, ni les cervicales du haut du corps. La latéralité ne conserve pas le côté spécifique. Le mode de mesure ne représente pas une contraction excentrique ou une assistance. La recette évalue séparément ces limites du modèle.

## Ordre proposé pour les améliorations

1. **Empêcher les propositions incompatibles.** Préserver les mots de négation, distinguer la portée (« pas une planche latérale », « sans haltère »), contrôler les unités et les qualificatifs qui changent le geste. Demander une précision avant de proposer une fiche si la direction, l’appui, la charge ou la variante se contredisent. Critère de recette immédiat : rejouer les quatre cas P1 et les 33 négations valides.
2. **Produire un nom fonctionnel à partir de la description.** Identifier l’articulation ou l’action principale, la position et le geste distinctif. Utiliser une nomenclature et des synonymes révisés par région pour Kiné et Mobilité. Conserver une saisie descriptive modifiable en cas de doute. Mesurer en priorité les 319 descriptions et les variantes absentes du catalogue.
3. **Améliorer les champs les plus souvent omis.** Ajouter du vocabulaire de zones et d’appuis, traiter les séquences bi- et unilatérales selon leur sens et distinguer un matériel d’un support de position. Raccorder `E00` à la vue utilisée par l’écran. Vérifier la concordance entre libellés, absence d’objet et mode de mesure.
4. **Définir les évolutions du modèle.** Évaluer séparément l’intérêt de représenter les accessoires multiples, les objets libres et la modalité biomécanique, puis conserver une compatibilité avec les fiches historiques.
5. **Comparer chaque évolution sur un jeu indépendant.** Garder ces 1 000 cas intacts, compléter par de nouvelles paraphrases et faire relire les cas proches par une seconde personne. Suivre la précision et la couverture simultanément, avec des seuils discutés après la recette utilisateur.

Ces actions sont des propositions de travail. Cette campagne n’a modifié que les livrables de recette.
