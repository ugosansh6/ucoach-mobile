# Cartographie de départ — reconnaissance #52

L’état autopsié est le commit DEV 1783cf1. Les preuves existantes de la [vague 1](../reconnaissance-amelioration/README.md) et de la [recette initiale](../reconnaissance-1000/README.md) constituent les références. Supabase DEV confirme en lecture seule 360 exercices sportifs, 42 fiches dédiées, 53 matériels dans la table et 52 dans la vue.

| Responsabilité | Fonctionnement de départ | Limite observée |
| --- | --- | --- |
| Langue et matériel | routineExerciseLanguage distingue négations, termes d’indexation, matériel, positions et unités. | Les indices restent souvent à l’échelle de la phrase. Le genou peut être un appui ou l’articulation active. |
| Compréhension | routineMovementSemantics reconnaît des gestes avec quatre groupes de règles ordonnés. | Le premier groupe applicable peut cacher une meilleure interprétation. Les formulations hors du vocabulaire des règles laissent le nom vide. |
| Identité et catalogue | personalRoutineExerciseAnalysis priorise les alias FR/EN exacts, les termes en nombre égal et les fautes proches. | Les paraphrases longues échappent au classement. Les descriptions et consignes ne sont pas indexées pour la recherche. |
| Validation | La compatibilité des accessoires, directions, côtés, unités, positions, catégorie et format est évaluée séparément. | Les attributs des fiches anciennes ne sont pas aussi détaillés que les descriptions du geste. L’absence de preuve justifie une abstention. |
| Restitution | L’écran permet de compléter les champs et conserve le texte et les consignes saisies. | Le formulaire admet un seul ID de matériel, une zone large, trois latéralités et trois modes de mesure. Appuis, rôle du matériel, modalité et côté précis ne sont pas persistés séparément. |

Les 1 000 cas de référence présentent 328 noms omis et 14 propositions de nom erronées. Sur le rejeu consulté des 500 cas, on compte 184 omissions et 16 erreurs de nom. Dans le premier jeu, 107 des 125 erreurs de zone portent sur des zones déduites. Les réponses aux descriptions inédites sont d’abord limitées par l’interprétation du geste, puis par la distinction entre segment actif et support. Le rapprochement officiel reste prudent, avec 201 suggestions compatibles omises sur la recette historique et 22 sur le jeu consulté.

Le matériel n’est pas intégralement représentable dans 131 cas historiques et 133 cas consultés. Deux cas du jeu consulté décrivent aussi une latéralité mixte. Les chiffres proviennent des annotations d’origine. Les taux de reconnaissance sont conservés indépendamment des limites du formulaire.
