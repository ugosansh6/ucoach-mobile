# Cahier de recette iPhone

## Socle Web connecté, sélections V2.3 fermées

Sur iPhone physique, ouvre UGEROD dans Safari et connecte-toi. [Application Web](https://ugosansh6.github.io/ucoach-mobile/)

| À vérifier | Parcours et résultat attendu |
| --- | --- |
| Consultation et disponibilité | Dans la bibliothèque, ouvre Leg Curl assis et Step-up haltères. Les fiches s’ouvrent avec le mannequin féminin. Dans **Créer ma séance**, vérifie que ces fiches restent indisponibles à l’ajout. Les fiches historiques et les favoris restent accessibles. |
| Mannequins et médias | Ouvre les pompes classiques, l’exercice L-Sit groupé au sol et l’une des fiches sans visuel. Vérifie que le personnage suit l’image affichée. Fais pivoter, pince pour zoomer puis réinitialise. Bascule entre clair et sombre et rouvre rapidement une autre fiche. Si la 3D échoue, vérifie le même personnage en 2D. |
| Inventaires | Déclare des quantités distinctes à la Maison et en Salle. Prépare une séance Salle avec un haltère et vérifie qu’un mouvement qui en exige deux reste exclu. Ajoute le second haltère au lieu Salle et relis la prescription. |
| Séance historique | Depuis **Ma semaine** ou **Aujourd’hui**, ouvre une séance déjà prévue, fais un remplacement disponible, annule-le et retrouve le mouvement initial. Lance la séance, ferme puis rouvre l’app et reprends au même point. Valide une série et retrouve le résultat dans l’historique. |
| Temps de génération | Pour un même lieu, note intention, durée, inventaire et récupération. Chronomètre du tap de lancement à l’aperçu affiché. Note séparément le premier chargement et les suivants. |

## Aperçu isolé pour les exercices encore fermés

Ouvre l’aperçu privé UGEROD depuis le même compte Codex. L’écran utilise les composants de fiche, de Player et de silhouette de la branche de qualification. Les prescriptions sont des exemples synthétiques. Le résultat apparaît à l’écran, sans sauvegarde dans l’historique ni connexion à Supabase. Lien à ouvrir depuis ce fil tant que l’environnement de recette est disponible.

| Essai | Parcours et résultat attendu |
| --- | --- |
| Renforcement à domicile | **Pompes pieds surélevés** → fiche → **Essayer dans le Player**. Deux séries de 6. Vérifie que le support stable fait partie des consignes et que la fiche est distincte des pompes classiques. |
| Élastique | **Extension triceps élastique**. Vérifie l’ancrage haut et la saisie des répétitions. La résistance de la bande ne s’affiche pas en kg. |
| Machine assistée | **Tractions assistées machine**. Saisis 60 puis 50 dans **Poids d’assistance (kg)**. Vérifie les deux résultats avec ce libellé. Sur les **Dips assistés machine**, 0 est une valeur saisissable. |
| Répétitions unilatérales | **Step-up haltères**. Trois séries de 6 par côté. Six unités à confirmer dans le Player. Le résultat d’exécution affiche 36 répétitions de travail. |
| Maintien unilatéral | **Copenhagen Plank à levier long**. Lance et mets en pause le chrono. Termine 30 s à gauche puis à droite, trois fois. Après les six validations, le résultat affiche 180 s de travail. |
| Cardio | **Marche inclinée sur tapis**. Valide la durée avec la distance vide, puis recommence et saisis la distance affichée par la machine. Elle doit apparaître seulement lorsque renseignée. |
| Illustration masculine | **Pompes classiques**. Vérifie le mannequin masculin. Fais glisser dans les deux sens, zoome au pincement puis utilise **Réinitialiser la caméra**. |
| Illustration féminine | **L-Sit groupé au sol**. Vérifie le mannequin féminin après le chargement du média. Passe ensuite à la fiche des pompes. Le mannequin doit suivre chaque illustration chargée. |
| Absence d’illustration | **Tibialis Raise au mur**. Le mannequin féminin s’affiche avec le tibial antérieur à l’avant de la jambe. |
| Trois nouvelles zones | **Atlas des 16 zones**. Compare avant-bras, adducteurs et tibial antérieur sur chaque mannequin. Bascule en secondaire pour le cyan, puis dans le repli 2D. Refais le contrôle en thème clair et sombre. |
| Halo | Dans l’atlas, sélectionne **Fessiers**, **Adducteurs**, puis **Pectoraux** sur le mannequin féminin. Vérifie le halo autour des vêtements et la netteté des zones exposées. Utilise **Vérifier le repli 2D** et compare les deux personnages. |

Sur iPhone physique, contrôle la fluidité de la rotation et du pincement, la récupération après mise en arrière-plan, les bords des vêtements et le retour à la bonne silhouette après un échec 3D. Si tu observes un écart, indique le scénario, le thème et le modèle d’iPhone. La recette de l’historique, du stockage de l’assistance et des parcours coach reste à faire dans un environnement isolé complet.

## Reproduction du build

```bash
bash poc/catalogue-recette-iphone/build.sh /tmp/ugerod-recette-iphone
python poc/catalogue-recette-iphone/serve.py /tmp/ugerod-recette-iphone
```

Le script crée une route temporaire pendant l’export Expo et l’enlève ensuite. Le serveur lit le seul export Web de recette. [Composant de recette](../../../poc/catalogue-recette-iphone/Preview.js) · [Recette Chromium en format iPhone](../../../poc/catalogue-recette-iphone/qa.cjs)
