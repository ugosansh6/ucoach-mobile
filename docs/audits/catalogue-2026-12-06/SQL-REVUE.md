# Revue préalable des requêtes DEV

## Comparaison Box, Salle et Extérieur

Chaque requête répète huit contextes de génération à trois moments de la même transaction. Elle mesure les effets des corrections anatomiques puis de six variantes synthétiques de poussée horizontale. Elle utilise le projet DEV et des identifiants réservés à l’essai. Le SQL versionné inclut deux fichiers de préparation. [Requête de comparaison](../../../supabase/qa/catalogue_extension_20261207_selection_rollback.sql) · [Référentiel](../../../supabase/qualification/20261206180156_catalogue_extension_referentiels_v1.sql) · [Associations](../../../supabase/qualification/20261206180658_catalogue_extension_associations_v1.sql)

| Table | Effet attendu par transaction |
| --- | --- |
| `public.exercises` | 6 insertions synthétiques pour la comparaison. Les fiches historiques sont lues. |
| `public.exercise_muscles` | Sur 12 exercices existants, 15 insertions, 6 changements de priorité et 12 suppressions ciblées. Les 6 variantes ont ensemble 14 associations de test. |
| `public.muscles` | 3 groupes ajoutés et 7 libellés historiques corrigés. |
| `public.equipment` | 16 références ajoutées pour la durée de l’essai. |
| `public.exercise_equipment` | 4 liens synthétiques hérités du développé couché de référence. |
| `auth.users` et `public.profiles` | 1 compte et 1 profil synthétiques. L’essai s’arrête si l’identifiant ou l’adresse existe avant le début. |
| Tables et fonctions temporaires | Scénarios, plans, synthèses et fonction de restitution propres à la session SQL. |

Les suppressions retirent uniquement les **liens anatomiques erronés** pendant le calcul. Par exemple, conserver le grand dorsal sur le curl marteau ou les quadriceps sur la machine à adducteurs fausserait la comparaison. La requête vérifie les associations exactes relevées pour les 12 exercices avant tout remplacement. Le fichier contient les deux états pour chacun. Aucun exercice, compte utilisateur ou historique n’est supprimé.

La requête encadre les écritures avec `BEGIN` et `ROLLBACK`, avec délai de verrou, d’exécution et de transaction inactive. Les tables temporaires disparaissent à la fin de la transaction. En cas d’erreur, PostgreSQL invalide la transaction. Le contrôle en lecture seule compare les empreintes des quatre référentiels et vérifie l’absence des fixtures avant et après. [Contrôle complet des empreintes](../../../supabase/qa/catalogue_extension_20261207_empreintes_readonly.sql)

## Preuve disponible pour Maison

La transaction Maison a produit 24 plans avant la nouvelle consigne. Le contrôle en lecture seule, après son `ROLLBACK`, a retrouvé les valeurs identiques au relevé initial.

| Référentiel | Empreinte avant et après |
| --- | --- |
| Exercices · 360 | `edc5dbc4b14a8da392ff48487c53e929` |
| Matériel · 53 | `5fa6fe3bedadbce5cce9e1d2da0531ad` |
| Muscles · 16 | `c17558460fb32206c459e4c66ee821d3` |
| Associations · 778 | `32724fbd7d6a65ae0e894d90d00e6fc4` |

Les 42 routines sont toujours présentes. Le contrôle retrouve 0 exercice de test, 0 compte de test, 0 profil de test. La dernière migration enregistrée est `20261205110709`. La comparaison Box a demandé une confirmation automatique qui a expiré. Les essais suivants sont suspendus. [Résultats Maison détaillés](selection-v2-maison.json)

## Prescriptions

Le correctif prépare trois définitions de fonction et le test C2 crée 101 lignes synthétiques, toutes dans la transaction annulée. Les 101 candidats ont produit la forme attendue dans les deux contextes examinés. La lecture ultérieure a retrouvé 0 fixture et le registre des migrations identique. Un nouvel essai du correctif avec écritures serait soumis à la même revue préalable. [Définitions SQL](../../../supabase/qualification/20261207110542_catalogue_durees_par_cote_et_cardio.sql) · [Résultats C2](qualification-c2-v2.csv)
