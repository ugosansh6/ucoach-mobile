# MATÉRIEL — Inventaire, charges, prescriptions et ouverture V23

**Décisions produit consolidées le 14/12/2026 — cadrage, pas de GO de mise en production.**
Ce README prime sur les dispositions antérieures contradictoires du cadrage et des CSV (notamment L5 et les flags). Le snapshot initial reste conservé pour la traçabilité.

## Documents
- [Cadrage original](UGEROD_Cadrage_materiel_charges_prescriptions_Codex.md)
- [Synthèse](matrice-synthese.csv), [Audit charges (171 IDs)](matrice-audit-charges.csv), [Hors premier lot (272 IDs)](matrice-hors-premier-lot.csv), [Recette (26 cas)](matrice-recette.csv) : exports textuels des quatre onglets du classeur UGEROD_Matrice_charges_443_exercices.xlsx fourni dans la conversation. Le fichier XLSX original conserve la présentation et les fonctionnalités Excel ; les CSV préservent les valeurs extraites, avec un index technique ajouté à l'extraction. Ne pas traiter les exemples de poids comme des prescriptions. 
- [Qualification V23](../../audits/catalogue-2026-12-06/V23-QUALIFICATION.md) et [stabilisation V23](../../audits/catalogue-2026-12-06/V23-STABILISATION.md), PR #60 : reprendre les preuves, portes d'activation, migrations de qualification et retours arrière déjà définis. 

## Décisions postérieures au cadrage original
1. Cible : 443 exercices sportifs éligibles à la sélection manuelle et coach, dont EX601–EX683 (83 V23 aujourd'hui fermés). Accord produit sur cette cible, pas de bascule immédiate en production. Réutiliser les autorités V23 ; qualifier les 83, y compris les 31 hors premier lot charges, puis ouvrir les deux flags après preuve des parcours, rôles, exigences matériel, sécurité, performance, et recette physique. Ne pas rendre chaque mouvement admissible à tous les lieux/blocs. Les 47 fiches du catalogue de routines (42 dans la vue manuelle) restent indépendantes ; pas d'activation implicite des 5 routines supplémentaires.
2. Interface commune Maison, Box, Salle, Extérieur. Filtre au niveau de chaque matériel, catégories vides masquées, exception volontaire pour les équipements inhabituels ; une fois ajouté, matériel conservé dans le lieu concerné. Inventaires/quantités/charges isolés par lieu et compte ; même modèle de données et configurations facultatives pour les quatre lieux. Pas d'obligation de renseigner la totalité d'une salle.
3. Trois modes pour poids : inconnus, charges individuelles et plage min/max/palier de disponibilité (exceptions pour plages irrégulières). Distinguer une paire de poids fixes d'un équipement réglable. Pas de plafond produit arbitraire. Barres : 15/20 kg ou poids libre, stock de disques et quantités, combinaisons symétriques réalisables ; aucune saisie obligatoire d'une charge maximale ni d'un palier théorique. Conserver les données legacy sans inventer des disques. Une limite physique connue du matériel ou la capacité sportive confirmée reste distincte.
4. UX validée sur le principe : fond uni clair/sombre sans welcome-default.jpg ; catégories illustrées (Poids & résistance, Structures & supports, Machines de musculation, Cardio, Matériel fonctionnel, Mobilité & accessoires ; affectations à qualifier). Accords dépliables dans le même écran, tuiles neutres, contour kaki = matériel de l'inventaire, point orange = sélection de séance (Aujourd'hui et Ma semaine). Languette latérale fixe droite avec doubles chevrons et compteur ; panneau coulissant superposé inventaire, catalogue conservé derrière, retour exact au scroll/recherche/catégories ouvertes ; panneaux de charges sans nouvelle page. Images par catégorie uniquement, pas de pictogrammes individuels. Approfondir les maquettes, états clairs/sombres et accessibilité avant intégration.
5. Conserver sélection quotidienne mémorisée, distinction profil/séance, choix auteur Ma semaine, règles de compatibilité et données historiques. Un seul contrat de prescription, aucune charge numérique inventée ; distinction charge disponible, capacité, prescrit et réalisé, unités/portée/assistance. Préserver Ticket 48 et voies C2/C3/C4.
6. L5 est désormais un lot d'activation complète des 83 (et non seulement 52 candidats charges), en coordination avec #48 et PR #60, sans activer les routines. Les décisions produit du présent README remplacent le NO GO fonctionnel antérieur sur la cible mais pas les exigences de recette et GO technique/publication.

## Répartition et jalons
- ChatGPT/Product Council : définition métier, qualification proposée par ID, maquettes de la page et des panneaux, choix de conventions, dossier et critères de recette, revue indépendante des changements et synthèse des preuves.
- Ugo/PO : arbitrages sur les conventions ambiguës, validation des maquettes, recette iPhone, approbation de publication.
- Codex : inspecter HEAD et travaux concurrents ; cartographier autorités et parcours, actualiser la matrice, proposer plan technique et séquence de migrations, puis implémenter par lots testables après GO. Auditer puis traiter les 56 écarts actifs, préserver et tester 63 contrats actifs, qualifier 83 V23, inventaire commun quatre lieux, intégration UI, Player, reprise, swap, historique. Réutiliser les fonctions existantes et preuves, pas de deuxième moteur ni nouvelle branche distante sans accord. Pas de modifications du moteur multizone en parallèle. Respecter RLS, migrations réversibles, non-régression et tests avant promotion.
- Séquence : contrat L0 et audit L1/L2 ; maquettes en parallèle sans code concurrent ; L3 inventaire, L4 UI/intégration, L5 activation coordonnée avec #48 (ordre à affiner selon dépendances) ; L6 recette par lot puis bout en bout.
- Contrôler que les 443 lignes ont un statut explicite par ID, et les 83 peuvent être sélectionnées quand compatibles, sans modifier les routines ; préserver la séparation historique/snapshots. Tester les quatre lieux, saisies inconnues, charges 15/20/perso, 150/200 kg synthétiques, paires, résistances, assistance, matériel absent, limites de capacité, suivi réel, dates et reprise. Aucun déploiement sans approbation explicite.

## Dépendances
#48 catalogue / latéralité et visuels ; #42 autorité commune Composer ; #57 prescriptions ; #38 non-régression ; #52 routines (non-régression) ; #55 vision coach différée ; #29 préparation et Composer. Ne pas recréer ou clôturer leurs périmètres. 


## Validation des panneaux — 14/12/2026

[Spécification UX des configurations validées par Ugo](UX-CONFIGURATION-VALIDEE.md). Les huit composants et conventions sont validés sur le principe. La maquette intégrée clair/sombre et la restitution Player restent à finaliser ; pas de GO de mise en production.

## Candidat de correction en environnement isolé

Le lot réconcilie le multizone avec Préparation V2 et qualifie l’agrégation des charges et les paliers réels. Les 56 historiques ont une décision individuelle. Les 83 V23 ont un contrat préparé avec les deux sélections fermées. [Rapport et migrations candidates](LOT-CORRECTIFS-ISOLES.md) · [Matrice actualisée](matrice-qualification-443.csv)
