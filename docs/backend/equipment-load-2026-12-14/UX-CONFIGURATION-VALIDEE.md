# UX — Mon matériel : validation des panneaux de configuration

Ticket #68 — Validation produit du 14/12/2026 : Ugo confirme les raisonnements et propositions de configuration des équipements (« on valide tout »). Ce document consolide le périmètre validé ; il ne constitue pas un GO de déploiement. La maquette intégrée de Mon matériel et les états Player restent à finaliser. Les valeurs d'exemple ne constituent pas des prescriptions ni des limites.

## 1. Parcours commun aux quatre lieux

- Même page et composants Maison/Box/Salle/Extérieur ; données propres à chaque utilisateur et lieu. Catalogue filtré par équipement, masquer catégories vides, accès exceptionnel aux équipements inhabituels ; conserver un équipement exceptionnel sélectionné dans son lieu.
- Six catégories illustrées : Poids & résistance, Structures & supports, Machines de musculation, Cardio, Matériel fonctionnel, Mobilité & accessoires. Affiner les affectations d'après les identifiants réels ; ne pas créer de doublons. Images par catégorie uniquement.
- Fond uni sans ancien wallpaper ; surfaces neutres. Deux colonnes dans Mon matériel pour rendre les caractéristiques lisibles ; trois colonnes compactes dans Aujourd'hui. Contour kaki = présent dans l'inventaire ; point orange = retenu pour la séance. Ne pas faire reposer les états uniquement sur la couleur (accessibilité).
- Catégories dépliables dans le même écran, plusieurs ouvertes. Tuile neutre avec nom et, si renseigné, résumé concis de la configuration ; contrôle distinct pour modifier ses caractéristiques. Languette fixe à droite avec doubles chevrons et nombre de matériels sélectionnés ; compteur en types distincts, pas en nombre d'objets (proposition de précision cohérente avec l'existant).
- Panneau latéral : relire l'ensemble de l'inventaire. Panneau inférieur (bottom sheet) : configurer un équipement. Ne pas naviguer vers une page ni déplier un formulaire dans le flux. Retour exact au scroll, à la recherche, aux catégories ouvertes et à la sélection en cours. Valider les caractéristiques actualise le résumé ; fermeture sans validation restaure les données précédentes. Préserver la sauvegarde du profil ; distinguer validation du panneau et persistance effective. Définir les comportements sélection initiale/annulation, désélection, changement de lieu avec brouillon, clavier et retour natif sans perte dans la recette.

## 2. Huit composants réutilisables

| Composant | Données et fonctionnement |
|---|---|
| Disponibilité simple | Tapis, anneaux, barre de traction, rameur, etc. Pas de champ de charge arbitraire. |
| Quantité | Supports, box, steps, accessoires nécessitant plusieurs objets ; entier positif. |
| Charges fixes | Liste de poids unitaires et quantités ; ajout, édition, retrait d'une ligne, décimales en français. Haltères, kettlebells, Medball, Slam Ball, sandbags, gilets fixes. |
| Charges réglables et gammes | Min/max/palier et quantité par objet ou par poids selon le mode. Distinguer objets réglables et collection de poids fixes ; exceptions de paliers, charges non uniformes, configurations mixtes fixes + réglables. Autoriser inconnue. |
| Barres et disques | Une ou plusieurs barres de 15 kg, 20 kg ou poids personnalisé, disques par poids et quantité totale, ajout de poids atypiques ; mutualiser uniquement des stocks compatibles. Barre olympique, Trap Bar, barre EZ chargeable ; barre à charge fixe = charge fixe. |
| Résistances | Élastiques longs et mini-bands, chacun avec ses résistances disponibles légère/moyenne/forte (ou inconnues). Plusieurs types simultanés possibles ; distinguer résistance et assistance. Ne pas déduire une conversion kg de la couleur du fabricant. |
| Assistance | Tractions/dips assistés : assistance affichée, plage et paliers facultatifs ; plus d'assistance signifie moins d'effort. Ne pas assimiler à une charge externe ni à une résistance élastique. |
| Charge ajoutée | Traîneaux, certaines machines à disques : stock compatible et charge ajoutée ; poids à vide facultatif distinct. |

Toutes les précisions de charge sont facultatives, même en Maison ; un utilisateur peut sélectionner le matériel sans en connaître les poids. Ne pas exiger l'inventaire complet d'une salle.

## 3. Règles des familles

### Haltères / kettlebells
Deux modes détaillés : charges individuelles et plage de charges. Lien « Je ne connais pas les charges ». Nombre d'objets par poids ou nombre d'objets réglables selon mode, pas de confusion entre les deux. Permettre inventaire mixte et exceptions. Exemple résumé : 5 · 10 · 15 kg / 3 paires. Une paire requise par exercice doit être disponible à la même charge ; une unité de 10 et une de 15 ne forment pas une paire symétrique. Ne pas imposer une paire à un exercice à un seul objet.

### Barres / disques
Panneau : MES BARRES (15 kg / 20 kg / autre, plusieurs barres possibles), MES DISQUES (poids / quantité totale tous côtés confondus). Calcul de combinaisons réelles symétriques à partir du stock, pas de charge maximale obligatoire ni de plafond arbitraire ; capacité sportive et limite physique connue séparées. Aperçu de charge totale réalisable avec stock compatible, pas une prescription. Stock inconnu possible. Ne pas inventer des disques à partir des anciennes données min/max/palier. Préciser compatibilité et gestion des stocks partagés dans le contrat technique.

### Machines / poulies / Smith
Choix charges non renseignées ou configurer les charges (min/max/palier si connu). Machine à pile : valeur affichée sur la pile ; poulie double : nombre de piles utilisées et convention par pile, sans supposer un rapport mécanique. Machine à disques : disques disponibles compatibles ; Smith : poids effectif de la barre si connu et disques disponibles. Conserver la distinction entre poids affiché, ajouté, effectif et total ; ne pas transférer automatiquement une performance entre machines ou conventions. Assistance machine traitée séparément ; 0 kg d'assistance est une valeur réelle, pas inconnue.

### Élastiques
Sélecteur Long / Mini-band dans le panneau, choix multiples de résistances par type ; possibilité de type et/ou résistance inconnus. La simulation précédente montrait un seul état commun ; l'implémentation doit mémoriser les types séparément afin de ne pas perdre de données. Le moteur qualifie type compatible et usage (résistance ou assistance) par exercice, pas une conversion de force inventée.

### Sandbags, gilets, ballons, traîneau
Même composant poids et quantité pour charges fixes ; mode réglable pour sandbag/gilet si applicable. Medball et Slam Ball restent distincts selon usage autorisé. Traîneau : poids à vide facultatif, réutilisation des disques compatibles ; Player précise le poids ajouté et la distance, avec contexte de surface si disponible. Ne pas comparer des performances sur traîneaux/surfaces différents sans justification.

## 4. Contrat et critères de recette

- Le frontend ne prescrit aucune charge sportive de lui-même. Les caractéristiques alimentent la disponibilité ; capacité confirmée, prescrit et réalisé restent distincts.
- Préserver charge inconnue vs 0 applicable, précision décimale, portée de charge (par objet, totale, ajoutée, affichée, assistance), nombre d'objets et latéralité. Ne jamais doubler la charge unitaire ni modifier le volume silencieusement.
- Aperçu et Player doivent reprendre le contrat autorisé, saisie du réel et historique existant ; pas de réécriture rétroactive. Les modalités précises d'affichage Player seront traitées au prochain jalon UX.
- Tester profil quatre lieux, inventaire mixte et migration legacy, recherche/accordéons, accès panneau latéral et bottom sheet, validation/annulation, clavier, focus, accessibilité et clair/sombre, équipement inconnu, erreurs réseau et reprise sans perte de brouillon. Inclure les fixtures du classeur, tests de paires, paliers irréguliers, disques partagés, 15/20 kg et 150/200 kg, bande assistance vs résistance, machines assistées, choix Ma semaine et génération Aujourd'hui multizone.
- Les maquettes en conversation sont des illustrations interactives partielles, pas des composants RN validés ni une recette physique. La page intégrée clair/sombre (catalogue + panneau latéral), l'affichage Player et la qualification technique des conventions restent ouverts. Aucun déploiement. 

## 5. Handoff

Codex peut reprendre L0/L1/L2/L3/L5 en respectant les jalons d'audit et de validation du ticket ; tenir compte de cette validation des panneaux dans L4. Ne pas lancer deux intégrations concurrentes. Vérifier la synchronisation du moteur multizone finalisé annoncé par Ugo ; au moment de ce document, HEAD GitHub consulté 017a1052 ne contenait pas encore le commit de finalisation. Aucun changement de code ou données dans cette livraison documentaire.
