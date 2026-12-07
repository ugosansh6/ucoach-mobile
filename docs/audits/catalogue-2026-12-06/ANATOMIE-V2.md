# Référentiel musculaire V2

Décision produit du 7 décembre 2026. La qualification concerne les deux mannequins et leurs replis sur la branche de travail. Supabase DEV conserve le référentiel actif.

| ID | Libellé | Emplacement |
| --- | --- | --- |
| M01 | Pectoraux | Poitrine |
| M02 | Grands dorsaux | Flancs postérieurs du dos |
| M03 | Épaules | Faisceaux antérieur, moyen et postérieur des deltoïdes |
| M04 | Biceps | Face antérieure du bras |
| M05 | Triceps | Face postérieure du bras |
| M06 | Quadriceps | Face antérieure de la cuisse |
| M07 | Ischio-jambiers | Face postérieure de la cuisse |
| M08 | Fessiers | Groupe glutéal |
| M09 | Mollets | Soléaire et gastrocnémien |
| M10 | Abdominaux | Partie centrale du tronc |
| M11 | Obliques | Flancs du tronc |
| M12 | Lombaires | Bas du dos le long du rachis |
| M13 | Haut du dos — trapèzes et rhomboïdes | Région scapulaire médiale et partie supérieure du dos |
| M14 | Psoas / fléchisseurs de hanche | Entrée profonde au niveau de la hanche |
| M15 | Mobilité globale | Entrée fonctionnelle, hors mannequin |
| M16 | Cardiovasculaire | Entrée systémique, hors mannequin |
| M17 | Avant-bras | Avant-bras, dont muscles de préhension |
| M18 | Adducteurs | Face médiale de la cuisse |
| M19 | Tibial antérieur | Face antérieure et latérale du tibia |

M13 couvre la rétraction et la stabilisation scapulaires, toujours séparées du grand dorsal. La carte existante indique la région du haut du dos. Les rhomboïdes sont profonds et leur contribution est représentée par ce groupe. M14 peut signaler une flexion de hanche significative, par exemple dans le L-Sit, ou la cible d’un étirement. Distinguer ces usages avant tout calcul de fatigue. [Références anatomiques du haut du corps](https://openstax.org/books/anatomy-and-physiology-2e/pages/11-5-muscles-of-the-pectoral-girdle-and-upper-limbs) · [Membre inférieur](https://openstax.org/books/anatomy-and-physiology-2e/pages/11-6-appendicular-muscles-of-the-pelvic-girdle-and-lower-limbs)

## Relevé du catalogue

Le tableau couvre 360 exercices sportifs, 42 fiches de routines et 112 lignes du classeur. Il présente l’existant, les propositions, la nature de la sollicitation, la confiance et les points à valider. Les fiches de routines sont dans un référentiel dédié. Leurs cibles proposées n’ont pas été introduites dans le calcul de fatigue. Le lot SQL pilote contient 12 corrections sur des exercices sportifs. Les étirements et automassages tels que EX423, EX519 et EX520 restent des cibles visuelles à traiter après vérification des consommateurs de fatigue. [Audit des 514 lignes](audit-anatomique-v2.csv) · [Revue des écritures](SQL-REVUE.md)

## Compatibilité du moteur et de l’affichage

| Consommateur | Impact à qualifier |
| --- | --- |
| `c2_candidate_pool_v2` et simulateurs C2 | Les associations et priorités entrent dans le ciblage. Ajouter M13 ou M18 au premier plan peut changer le classement. |
| `c3_unit_estimate` | La fonction remonte les groupes principaux dans l’estimation. Les durées par côté sont doublées pour le temps total de travail. |
| `c4_candidate_quality_gate_v2`, `c4_wod_primary_muscle_concentration_v1`, `c4_apply_skill_path_v2`, `c4_warmup_candidate_for_target_v1` | Les changements de groupes peuvent modifier le ciblage, les substitutions et l’équilibre préparatoire. |
| `w3_longitudinal_exposure_shadow_v1`, `w4_performance_context_v1` et `progression_session_learning_snapshot_v1` | Un recouvrement de groupes principaux sert de signal de proximité. W4 teste `local_fatigue_eligible` sur le groupe. Une cible d’étirement ne doit donc pas être intégrée à la fatigue sur la seule foi de son ID. |
| Catalogue et Composer | Les zones de dos restent M02, M12 et M13. Le Composer garde ses zones d’intention et ses règles de composition. Le cyan change la légende de la carte, sans modifier la sélection du coach. |
| Atlas 3D et cartes de repli | L’atlas 3D utilise un canal de 8 bits pour l’ID et un second pour la couverture. Les codes 17 à 19 sont lus par le shader et le raycasting. Les trois entrées non dessinées restent dans le texte. |

Les contraintes de DEV permettent les identifiants M17 à M19. Les associations existantes vérifient les références et l’unicité du couple exercice–groupe. Le champ `priority` accepte `primary` et `secondary`. La nature de la sollicitation est documentée séparément tant que son transport vers le coach n’est pas qualifié.

## Couleurs et vêtements

La palette commune aux cartes d’exercice utilise l’orange `#FF6B19` et le cyan `#29B6E9`. Les halos sont calculés sur la géométrie des vêtements et gardent les matériaux opaques. Le short peut signaler les quadriceps, ischio-jambiers, fessiers ou adducteurs. La brassière peut signaler les pectoraux et une partie du grand dorsal ou du haut du dos. La peau découverte garde sa carte anatomique. La 2D projette cet effet sur les vues de face et de dos. Les matériaux et géométries d’origine gardent leurs empreintes. [Masculin et 16 zones](planche-v2-male.webp) · [Féminin et 16 zones](planche-v2-female.webp) · [Sept scénarios de halo](halo-v2.webp)
