# Anomalies résiduelles et limites du contrat

## Résultats à reproduire

| Cas | Observation |
| --- | --- |
| `V2-CON-073` | L’utilisateur pédale sans utiliser les poignées mobiles et précise qu’il s’agit d’un vélo à ventilateur. Les deux moteurs proposent `EX503` en contexte Conditioning. La fiche décrit un effort bras-jambes et demande de pousser et tirer avec les bras. La négation limite un rôle biomécanique, tandis que le filtre actuel reconnaît surtout l’exclusion d’un matériel. Ce cas donne quatre occurrences incompatibles dans le rejeu des contextes, pour un seul cas source. |
| `V2-AMB-035` | Une alternative oppose serrer un ballon entre les genoux et se déplacer latéralement en le portant. La Vague 2 choisit « Adduction de hanche avec ballon », alors que la Vague 1 laisse le nom vide. |
| `I-AMB-018` | Le choix « rapprocher les omoplates ou pousser la poitrine loin des bras » passe d’une abstention à « Rétraction des omoplates » sur le corpus consulté. |
| `V2-PHY-009` | « Inversion de cheville » reconnaît une action, mais omet la dissociation des orteils et l’alternance décrite. |
| `V2-PHY-030` | « Éversion de cheville » omet l’opposition du pied et la tenue isométrique. |
| `V2-PHY-086` à `V2-PHY-088` | Les noms générés reconnaissent la rétraction cervicale et omettent le soulèvement de la tête. |

Sur le jeu historique, 13 verdicts de nom passent d’omis à correct, six d’omis à erroné et un verdict de zone d’omis à erroné. Sur le jeu consulté, huit noms deviennent corrects et sept verdicts deviennent erronés, dont une abstention perdue. Sur le jeu indépendant, les verdicts de nom restent identiques pour les cas correctement identifiés, et sept nouveaux noms sont erronés. Les [changements par cas](resultats/indep-c/comparatif.csv) conservent les verdicts de référence, y compris les gains de zone. Les diagnostics ci-dessus expliquent des exemples sans réannoter le corpus.

## Formulaire et persistance

| Limite | Effet observé sur le jeu indépendant | Évolution à arbitrer |
| --- | --- | --- |
| Un seul ID de matériel et référentiel fermé | 104 cas incluent un objet annoté hors référentiel et 6 plusieurs identifiants. Le détail de l’accessoire peut rester dans les consignes. | Liste facultative d’accessoires avec rôle et possibilité de mention libre. Séparer matériel actif et appui. |
| Latéralité simple | 19 cas de latéralité mixte sont partiels dans le formulaire. Le côté droit ou gauche peut être présent dans le texte sans champ dédié. | Conservation facultative du côté, du segment concerné et de la succession. |
| Zone large | 127 zones attendues sont omises et 106 verdicts de zone sont erronés. La granularité du formulaire ne permet pas de restituer tous les segments que la description distingue. | Conserver la zone actuelle pour l’éditeur et examiner un attribut descriptif distinct du filtre sport. |
| Mesure séparée de la modalité biomécanique | Les 31 propositions de mesure comprennent 23 réponses correctes. La mesure `temps`, `distance` ou `répétitions` n’encode pas à elle seule une contraction isométrique ou une phase excentrique. | Examiner des attributs de modalité sans les déduire d’une prescription existante. |
| Appuis, posture et rôle du matériel | Le corpus a été annoté pour le formulaire existant. Il ne contient pas d’oracle exhaustif pour chaque attribut transitoire, et la part d’erreur imputable à chacun n’est pas mesurable avec ce jeu. | Évaluer les attributs séparément sur un corpus annoté pour ces dimensions avant de décider de leur persistance. |

Les chiffres de reconnaissance et les limites de représentation ont des dénominateurs différents. Des cas peuvent cumuler plusieurs limites du formulaire. Les seuls attributs détaillés introduits en Vague 2 sont transitoires, avec provenance, côté ou position inconnus lorsqu’ils ne sont pas établis. Les entrées, données existantes et consignes de l’utilisateur sont conservées dans leurs champs actuels.

## Reprise du backlog

- **#52.** Priorité aux alternatives disjointes, aux négations portant sur le geste ou l’usage d’un accessoire, et à la restitution d’un indice partiel quand une caractéristique distinctive est manquante. Les cas révélés ici sont admissibles comme tests de régression après ce premier passage. Une modification inspirée de leurs résultats demande un autre corpus vierge pour mesurer la généralisation.
- **#48.** Consigner les limites de représentation des équipements et des rôles dans les variantes existantes du catalogue. Identifier une famille de gestes n’implique aucune création de fiche catalogue.
- **#58.** Évaluer une représentation partagée des oppositions, séquences, segments actifs et appuis. Son usage en reconnaissance décrit l’exercice exprimé par l’utilisateur, sans diagnostic ni prescription.
- **#55.** Conserver les mesures de coût et de précision comme critères pour une éventuelle recherche assistée. Les scores du prototype de cette vague ne justifient pas de transmettre des saisies ni d’introduire un modèle dans l’application.
