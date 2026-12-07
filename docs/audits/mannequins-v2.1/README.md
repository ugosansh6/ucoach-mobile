# Recette des mannequins V2.1

Qualification du 7 décembre 2026 pour les deux mannequins du catalogue. Le comparatif prend pour référence le rendu de la [PR catalogue #60](https://github.com/ugosansh6/ucoach-mobile/pull/60) à `f4cf8d1`. La branche isolée `qualification/mannequins-v2.1` part de `2147e2f`, tête observée de `ux-navigation-coach-v1`.

## Planches issues de la visionneuse

| Preuve | Contenu |
| --- | --- |
| [Masculin](planche-male.webp) · [Féminin](planche-female.webp) | 16 groupes isolés par mannequin |
| [Avant et après](comparatif.webp) | Halo des fessiers, avant-bras face/dos, adducteurs face/trois quarts et lombaires. Caméra, pose et éclairage identiques |
| [Sollicitations en clair](sollicitations-clair.webp) · [Sollicitations en sombre](sollicitations-sombre.webp) | Six scénarios de recette par mannequin |
| [Halos du short et de la brassière](halos.webp) | Rôles isolés ou combinés et lecture de face, de dos, de profil et de trois quarts |

## Corrections graphiques

| Correction | Résultat et décision d’implémentation |
| --- | --- |
| Halo | Le shader applique le ton sur la lumière sortante du tissu. La luminance de la matière module toujours les plis et coutures. Les poids interpolés sont propres au short et à la brassière et se combinent progressivement. La projection 2D reprend le même effet. |
| M17 · Avant-bras | La zone remonte vers le coude et couvre les faces antérieure et postérieure. La main et la jonction du poignet restent neutres. |
| M18 · Adducteurs | La surface médiale s’élargit vers l’avant et s’affine vers le genou. Le halo du haut de cuisse s’éteint avant l’entrejambe. La frontière avec M06 a été déplacée sur cinq texels UV au maximum autour de M18. Le déplacement représente 5,2 % des texels de M06 sur le modèle masculin et 2,6 % sur le modèle féminin. M07 conserve son annotation. |
| M12 · Lombaires | Les deux bandes paravertébrales gagnent légèrement en largeur et s’affinent aux extrémités. Le centre du rachis reste neutre. |

Les listes, les cartes 3D et les replis 2D utilisent l’orange `#FF6B19` et le cyan `#29B6E9`. La palette générale, les proportions, les tenues et la coiffure suivent les assets existants. M13 se nomme **Haut du dos**. M14 à M16 restent informatifs. Les 16 annotations sont des cartes de surface par groupe et la précision de leurs frontières relève de la validation visuelle.

Les repères des trois retouches cutanées suivent les compartiments fléchisseur et extenseur de l’avant-bras, le compartiment médial de la cuisse et les muscles paravertébraux lombaires. [OpenStax · Membre supérieur](https://openstax.org/books/anatomy-and-physiology-2e/pages/11-5-muscles-of-the-pectoral-girdle-and-upper-limbs) · [Membre inférieur](https://openstax.org/books/anatomy-and-physiology-2e/pages/11-6-appendicular-muscles-of-the-pelvic-girdle-and-lower-limbs) · [Dos](https://openstax.org/books/anatomy-and-physiology-2e/pages/11-3-axial-muscles-of-the-head-neck-and-back)

## Correspondance avec l’illustration

La galerie communique la position affichée et son état de chargement à la fiche. La métadonnée explicite détermine le profil dans les deux rendus. L’absence ou l’échec d’une illustration affiche le profil féminin. Une image chargée sans métadonnée laisse la liste musculaire disponible pendant que le choix du mannequin reste indéterminé. Tout nouveau dépôt doit donc renseigner le personnage pour chaque position. Ce choix n’utilise aucune donnée du profil utilisateur.

Les tests vérifient 210 associations historiques et 351 URL uniques enregistrées. Les 48 fiches et routines UGEROD récemment raccordées utilisent 57 fichiers féminins décodés et comparés octet par octet à `2147e2f` (54 WebP, 2 PNG, 1 JPEG). La branche d’illustrations `773c9c6` est déjà incluse dans cette référence. Aucun dépôt plus récent n’apparaissait sur les branches vérifiées.

## Mesures Web

Cinq essais alternés par version et mannequin dans Chromium avec SwiftShader, fenêtre 390 × 420 px CSS et DPR 2. Les médianes de rotation portent sur 25 positions de caméra par essai, avec des zones orange et cyan actives. Les deux triangles supplémentaires au compteur Web correspondent au plan de l’ombre au sol.

| Indicateur | Masculin avant → V2.1 | Féminin avant → V2.1 |
| --- | ---: | ---: |
| GLB | 658 328 o → 658 328 o | 980 000 o → 980 000 o |
| Sommets GLB | 15 020 → 15 020 | 21 269 → 21 269 |
| Triangles GLB | 27 488 → 27 488 | 39 112 → 39 112 |
| Appels de dessin | 5 → 5 | 7 → 7 |
| HTML de mesure | 1 534 827 o → 1 537 374 o | 1 964 091 o → 1 965 526 o |
| Première image | 574 → 570 ms | 612 → 646 ms |
| Soumission CPU par image en rotation | 0,68 → 0,78 ms | 0,70 → 0,77 ms |
| Intervalle entre images en rotation | 54,9 → 45,8 ms | 50,7 → 55,6 ms |

La variante féminine présente un écart de +33 ms au premier rendu et de +4,9 ms en rotation dans cet essai logiciel. Les deux GLB ont conservé leurs empreintes. L’estimation de la fluidité réelle reste à vérifier sur iPhone.

## Recette et reprise

- Les 38 scripts de la chaîne GitHub Pages ont passé en local. Les exports complets Expo SDK 54 Web et iOS ont été produits sans la route de démonstration.
- La visionneuse Chromium a rendu les deux poses sous quatre angles, les 16 groupes séparément et les scénarios combinés dans les deux thèmes. Le raycasting des trois groupes ajoutés et la distinction clic/glissement passent pour les deux personnages. Un contrôle pixel à pixel donne le même vêtement en position neutre et avec M19 seul, dans les deux thèmes.
- L’aperçu a passé la multisélection, le glissement, le pincement, le recentrage, la pause et la reprise simulées, la bascule en repli 2D sur perte du contexte WebGL et les changements rapides entre fiches avec illustration masculine, féminine et absente. La position d’exercice mise en échec bascule sur le modèle féminin. Un contrôle WebKit WPE 26.5 sous Linux a chargé l’aperçu 3D au format iPhone et affiché le repli 2D.
- La validation physique iPhone couvre la rotation, le pincement, le retour après verrouillage et la fluidité. Elle reste à faire. La validation visuelle porte en priorité sur le halo du short et de la brassière, la limite M06/M18 et l’anatomie des avant-bras.

Pour lancer la recette locale, installer les dépendances dans le dossier du projet et exécuter les deux commandes ci-dessous. Ouvrir `/recette-catalogue` via le port 3000. L’atlas démarre sur le scénario Squat. Les boutons **Principal** et **Secondaire** choisissent le rôle, chaque zone bascule au toucher et **Effacer** permet de vérifier le tissu neutre. Les trois fiches de démonstration en bas de l’écran utilisent les mêmes composants que le catalogue, avec des associations synthétiques.

```bash
bash poc/mannequins-v21/build.sh /tmp/ugerod-mannequins-web
python3 poc/mannequins-v21/serve.py /tmp/ugerod-mannequins-web
```

## Données et livraison

| Lot | État |
| --- | --- |
| V2.1 · Mannequins | Développements et qualification isolés. L’intégration comprend les cartes, la galerie et les replis de la fiche existante. |
| V2.2 · Associations historiques | À traiter séparément, avec validation des nouvelles associations et des 778 associations préexistantes. |
| V2.3 · Catalogue et coach | Les 96 fiches de travail et les résultats de qualification restent conservés dans la PR #60. Les décisions d’activation restent ouvertes. |

La V2.1 peut être livrée avec les données actuelles. Le contrôle en lecture seule de Supabase DEV a retrouvé 360 exercices sportifs, 42 routines, 778 associations et 16 entrées musculaires. Empreinte de contrôle `32724fbd7d6a65ae0e894d90d00e6fc4`. L’atlas affiche les nouveaux groupes à partir de ses propres scénarios. Pour rendre M17 à M19 associables à des fiches, le futur lot de données devra ajouter trois lignes dans `public.muscles`, avec `semantic_type = 'local_muscle'` et `local_fatigue_eligible = true`, après contrôle d’unicité et de conformité des identifiants. Les associations devront être qualifiées séparément. Aucune migration n’a été appliquée.

**GO pour la recette visuelle privée. NO GO publication** jusqu’à la validation sur iPhone et l’accord explicite d’Ugo. Le futur retour arrière peut se faire par réversion du lot visuel sur la branche de publication. Les données du catalogue et l’historique ne dépendent pas de cette réversion.

[Sources des modèles et licences](../../../assets/body-map/README.md) · [Construction des planches](../../../scripts/make-body-map-boards.py) · [Mesures](../../../scripts/measure-body-map.cjs) · [Ticket #48](https://github.com/ugosansh6/ucoach-mobile/issues/48)
