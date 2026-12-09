# V2.2 — Consolidation fonctionnelle des 402 exercices

Ce deuxième passage complète la première revue (`b74257c`). Les 402 IDs ont été examinés par familles à partir des états DEV et de l'audit Codex, avec lecture ciblée de consignes pour les cas discriminants. **Il s'agit d'une proposition de cartographie sportive, pas d'une validation biomécanique indépendante de chaque mouvement sous tous ses angles ni d'une migration autorisée.**

```json
{
  "sports": 360,
  "routines": 42,
  "reviewedByFamily": 402,
  "changedSport": 310,
  "unchangedSport": 50,
  "changedCodex": 224,
  "oldAssociations": 778,
  "proposedAssociations": 1149,
  "proposedRoutineAssociations": 106,
  "dominanceChange": 100,
  "multiPrimaryBefore": 5,
  "multiPrimaryAfter": 166,
  "missingPrimaryBefore": 12,
  "missingPrimaryAfter": 0,
  "added": 452,
  "removed": 81,
  "reprioritized": 132,
  "states": {
    "CANDIDAT_TEST": 231,
    "RESERVE": 23,
    "CONSERVER_SOUS_RESERVE": 36,
    "QUALIFIER_SEMANTIQUE": 70,
    "ROUTINE_NON_INTEGREE": 42
  }
}
```

## Impacts structurels simulés hors DB
| Groupe | Principaux avant | Secondaires avant | Principaux proposés | Secondaires proposés | Routines ciblées |
|---|---:|---:|---:|---:|---:|
| M01 | 16 | 11 | 20 | 10 | 1 |
| M02 | 43 | 10 | 42 | 14 | 1 |
| M03 | 58 | 48 | 65 | 74 | 12 |
| M04 | 6 | 43 | 11 | 32 | 0 |
| M05 | 7 | 43 | 15 | 49 | 2 |
| M06 | 45 | 33 | 66 | 48 | 9 |
| M07 | 17 | 17 | 23 | 9 | 5 |
| M08 | 45 | 64 | 92 | 35 | 11 |
| M09 | 3 | 18 | 7 | 22 | 9 |
| M10 | 55 | 45 | 58 | 90 | 10 |
| M11 | 11 | 12 | 14 | 19 | 8 |
| M12 | 3 | 8 | 4 | 17 | 2 |
| M13 | 11 | 34 | 27 | 69 | 1 |
| M14 | 1 | 18 | 20 | 18 | 3 |
| M15 | 8 | 16 | 19 | 24 | 20 |
| M16 | 24 | 5 | 28 | 2 | 6 |
| M17 | 0 | 0 | 15 | 68 | 2 |
| M18 | 0 | 0 | 7 | 16 | 2 |
| M19 | 0 | 0 | 0 | 0 | 2 |

La variation du premier ID primaire est un signal de risque, **pas** une mesure de changement de la sélection réelle du coach. Le moteur actuel choisit le premier ID dans deux fonctions. Les cibles cardio et mobilité sont conservées comme informations fonctionnelles. Les associations multiples sont visuelles/anatomiques à ce stade. Une règle de fatigue et une éventuelle dominance moteur doivent être qualifiées avant d'adopter ces nouvelles valeurs.

## Points à confirmer
- EX045 — Cossack Squat : Cossack actif : jambe fléchie en charge, adducteurs travaillés et étirés ; nature mixte à distinguer du stretch passif.
- EX080 — Muscle-up transition : Transition muscle-up : passage tirage/poussée, prise ; dominance variable avec le type d'assistance.
- EX129 — DB Devil Press : Devil press : effort cyclique global, poussée au sol puis extension explosive et bras hauts. Conserver la cible cardio.
- EX135 — Band Pull-Apart : Pull-apart : ouverture horizontale et rétraction scapulaire ; exercice actif sous tension malgré type mobilité.
- EX428 — Squat latéral assisté : Transfert latéral léger : adducteurs ciblés, genou et hanche actifs ; préparation et non fente lourde.
- EX438 — Band External Rotation : Rotation externe ciblant la coiffe, non dessinée dans la taxonomie. Épaule indiquée comme zone régionale, pas comme deltoïde moteur.
- EX439 — Pompes scapulaires au mur : Protraction scapulaire : dentelé antérieur non dessiné dans les 16 groupes. M13 uniquement pour la phase de rétraction ; ne pas inventer un deltoïde principal.
- EX441 — Serratus Wall Slide : Serratus wall slide : dentelé antérieur hors taxonomie, participation du haut du dos à la rotation scapulaire.
- EX455 — Scapular Push-up genoux : Protraction scapulaire : dentelé antérieur non dessiné dans les 16 groupes. M13 uniquement pour la phase de rétraction ; ne pas inventer un deltoïde principal.
- EX518 — Préparation Step-up : Step-up facile de préparation ; ne pas assimiler à une série de renforcement.
- EX553 — Transition Muscle-up anneaux bas : Transition muscle-up : passage tirage/poussée, prise ; dominance variable avec le type d'assistance.
- EX554 — Ring Muscle-up assisté : Transition muscle-up : passage tirage/poussée, prise ; dominance variable avec le type d'assistance.
- EX555 — J-Hook corde : Drill J-hook : priorité technique verrouillage des pieds ; prise de corde. Charge du haut du corps à confirmer selon appui.
- EX556 — Rope Climb assisté : Montée corde : tirage et prise, poussée jambes selon verrouillage des pieds.
- EX557 — Rope Climb : Montée corde : tirage et prise, poussée jambes selon verrouillage des pieds.
- EX574 — Tirage de traîneau : Consigne DEV : tirer une corde par segments, puis se replacer. Hypothèse tirage de corde stationnaire ; à confirmer sur illustration, pas traction de traîneau à la ceinture.
- EX584 — Towel Hang – suspension à la serviette : Suspension : préhension principale ; participation du dos selon maintien actif/passif.
- EX585 — Dead Hang – suspension à la barre : Suspension : préhension principale ; participation du dos selon maintien actif/passif.
- EXW006 — Élévation bras à genoux : Reach à genoux sans charge, bras hauts et tronc verrouillé ; pas de triceps principal.
- EXW008 — Step-ups faciles : Step-up facile de préparation ; ne pas assimiler à une série de renforcement.
- EXW014 — Appuis poignets : Appui et transfert léger : poignet/avant-bras et épaule ; dose préparatoire.
- EXW015 — Pompes scapulaires à 4 pattes : Protraction scapulaire : dentelé antérieur non dessiné dans les 16 groupes. M13 uniquement pour la phase de rétraction ; ne pas inventer un deltoïde principal.
- EXW020 — Fentes latérales : Transfert latéral léger : adducteurs ciblés, genou et hanche actifs ; préparation et non fente lourde.

Les exercices de préparation, mobilité et automassage sont différenciés dans la colonne politique. Pour les exercices actifs de mobilité/contrôle, le niveau de charge dépend de la dose et du contexte ; ne pas exclure toute forme de renforcement au seul vu de la catégorie.

Les cibles des routines sont proposées à part. Aucune insertion dans public.exercises et aucun changement de l'historique.

## Prochaine qualification technique
1. Construire une source de cibles visuelles par exercice, distincte du signal de fatigue (sans dupliquer inutilement les référentiels). Déterminer si la relation actuelle peut être enrichie avec un rôle/nature et une vue de compatibilité ou si un contrat dédié est plus sûr.
2. Préparer la migration minimale M17/M18/M19 et l'intégration de cibles routines sous RLS. Reprendre le pilote versionné de 12 exercices uniquement après contrôle de la cohérence avec la proposition finale.
3. Vérifier les 11 fonctions SQL consommatrices et les appelants, notamment la dominance par premier ID, les chevauchements, le ciblage C2 et les historiques. Qualifier les comparaisons avant/après dans les quatre environnements sur des données de test isolées. Conserver les règles de composition manuelle.
4. Recette des fiches et routines sur les deux mannequins V2.1 livrés ; contrôler les deux thèmes, les erreurs, les groupes non dessinés et les données manquantes.

NO GO pour import durable, modifications de moteur et déploiement. Aucun SQL d'écriture. La PR #60 reste ouverte, le catalogue V2.3 reste désactivé.
