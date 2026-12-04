# Méthode de la recette #52

## Référentiel et figement

- Branche `ux-navigation-coach-v1`, révision du moteur `69d94f80ef17ac7f9742224b77b9a42b60d2b4ee`.
- Supabase DEV `fjjhzzwupjhcasoyerym`. Requête sous transaction en lecture seule et comptage avant lancement. L’export complet sous `REPEATABLE READ` a été comparé aux lectures par lots. Les 402 fiches et les 53 références de matériel ont les mêmes valeurs dans les deux exports. L’archive contient les fiches officielles et leurs liens, la vue matériel et les associations utilisées par les services de lecture.
- La table `equipment` contient 53 références. La vue `equipment_catalog_v2` employée en création assistée en rend 52. La référence `E00` (« Aucun ») manque dans la vue. La mesure principale reproduit les 52 références de l’écran. Un rejeu des 1 000 entrées réintroduit la 53e pour mesurer son effet.
- 400 saisies Kiné, 200 Mobilité, 150 Abdos et gainage, 150 Conditioning et 100 à clarifier. Les 900 saisies de mouvements couvrent 319 variantes fonctionnelles rédigées dans [mouvements.txt](mouvements.txt). Les 100 autres sont rédigées individuellement dans [ambigus.txt](ambigus.txt). La graine `5210002026` régit le mélange, la répartition des styles supplémentaires et les fautes. Les titres, descriptions, registres et contextes ont été contrôlés contre les 100 anciennes entrées par comparaison normalisée (casse, accents et ponctuation). Zéro doublon.
- [Corpus](corpus.jsonl), [attendus](attendus.jsonl), [éligibilité](eligibilite.json) et [empreintes SHA-256](figement.json) ont été enregistrés dans le commit `fed91bb33e1baa3ee62771614c7b5c850a7149a3` avant tout appel au moteur sur ce corpus. Le script de figement utilise les listes éditoriales et la nomenclature du produit, sans charger l’analyseur. Les rapprochements officiels ont été annotés à partir des gestes, des appuis, des directions et des fiches DEV, notamment la revue des voisins nominatifs. Une absence correspond à la variante exacte annotée. Un mouvement voisin reste parfois présent au catalogue. Cette annotation est éditoriale et pourra être affinée par une seconde lecture indépendante.

## Exécution

La recette appelle `getRoutineCatalogue`, `getEquipmentCatalog` et `analyzePersonalRoutineExercise` dans les fichiers de production. Elle alimente le transport Supabase local avec la réponse DEV figée. L’agrégation, la normalisation, le classement, le choix des suggestions et les contrôles de contexte proviennent des fonctions de production. L’authentification, les latences réseau, le rendu et l’enregistrement de fiches ne sont pas inclus dans le chrono. Le corpus contient uniquement des saisies synthétiques de reconnaissance de gestes. Aucune prescription thérapeutique n’est évaluée.

Depuis le dépôt, avec les dépendances installées et le corpus figé présent.

```bash
node scripts/qa-routine-recognition-1000.cjs
```

Le script contrôle les empreintes des entrées, des attendus et des sources concernées avant de tourner. Il mesure les 1 000 cas dans leur contexte principal, rejoue l’ensemble dans les 16 couples catégorie × format sans redoubler le contexte principal dans les statistiques et répète les 1 000 cas principaux avec le référentiel matériel complet. Cela donne 17 000 appels réels. Le chrono est mesuré autour de chaque appel JavaScript avec `performance.now()`. Les temps incluent l’exécution locale du moteur et varient d’un hôte à l’autre.

Les [résultats JSON](resultats.json) incluent la sortie brute principale. Pour les relectures de contexte, les champs identiques sont factorisés et les suggestions référencent leur ID officiel. Les différences de champs, la mécanique, la catégorie, le statut de suggestion et les exceptions éventuelles sont enregistrés pour chaque appel. [Le CSV](resultats.csv) propose une ligne par saisie et [les indicateurs](indicateurs.json) contiennent les ventilations complètes, numérateurs et dénominateurs. Une saisie peut apparaître dans plusieurs ventilations matériel si son geste mobilise plusieurs objets.

## Convention de notation

| Indicateur | Dénominateur et règle |
| --- | --- |
| Reconnaissance du mouvement | Les 900 cas dont le mouvement est déterminable. Le nom proposé doit désigner ce geste avec les contraintes qui le distinguent. Les synonymes français et anglais figés, les accents, les mots grammaticaux et une légère faute sans changement de sens sont acceptés. Une description sans nom fonctionnel reste un écart de normalisation. |
| Couverture d’un champ | Valeurs justes sur les valeurs attendues et représentables. La provenance explicite, déduite, contextuelle ou inconnue est publiée. Une valeur de catégorie issue du contexte n’est créditée que lorsqu’un contexte suffit réellement. |
| Information erronée | Valeur proposée qui contredit l’attendu ou affirme un champ jugé indéterminable. Le taux principal rapporte ces erreurs aux valeurs proposées et évaluables. Un champ inconnu laissé vide est une abstention correcte. |
| Information attendue manquante | Valeur représentable attendue, mais omise, rapportée à toutes les valeurs attendues représentables. Les erreurs et les omissions sont comptées séparément. |
| Matériel partiel ou hors référentiel | Plusieurs objets pertinents peuvent être mentionnés. Le contrat porte un seul ID. Un ID correspondant à l’un des objets reste partiel. Les objets dépourvus de référence sont annotés et les limites sont comptées à part. |
| Type d’effort | Le corpus distingue dynamique, isométrique, excentrique et assisté. Le moteur renvoie uniquement un mode de mesure (répétitions, temps ou distance), qui est évalué. La modalité biomécanique elle-même n’a pas de champ à noter. |
| Fiche directement utilisable | Cas déterminable dont l’intitulé et les champs attendus sont corrects, avec une suggestion absente ou acceptable. Une fiche « à corriger » contient au moins une erreur ou une suggestion hors liste acceptée. Une fiche « à compléter » contient seulement des éléments attendus manquants ou partiellement représentables. Une saisie indécidable correctement traitée reste « à clarifier ». |
| Abstention justifiée | Cas ambigu avec texte conservé sans identité inférée ni suggestion officielle. L’abstention est entièrement calibrée si aucun autre champ ne contient une information erronée. |
| Précision et couverture des suggestions | La précision stricte est le nombre de recommandations validées rapporté aux recommandations affichées. Les IDs exclus de façon explicite ou contraires au contexte sont séparés des candidats hors liste dont l’équivalence n’a pas été qualifiée. La couverture se calcule sur les cas pour lesquels au moins une suggestion acceptable est autorisée dans le contexte évalué. |
| Robustesse aux fautes | Comparaison par paires entre un titre propre et sa perturbation légère pour le même mouvement, à partir de la graine figée. |
