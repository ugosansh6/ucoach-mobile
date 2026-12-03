# #52 — P1 / tranche 1 — catalogue de routines indépendant

GO produit 02/12/2026. Base DEV 360 exercices, matrice #52 commentaire 7317416270. Pas de modification Supabase, C2/C3/C4, progression, Swap, bibliothèque générale ni données historiques. La liste blanche frontend par ID est limitée au parcours Mes routines. Les filtres secondaires ne peuvent élargir cette liste. Les entrées libres et les anciennes routines restent inchangées. Les 87 entrées Kiné sont une présélection manuelle non médicale, aucune génération thérapeutique. Les 8 exercices Conditioning existants supplémentaires sont réutilisés exclusivement dans ce filtre ; les attributs sportifs, notamment warmup_only, sont conservés.

| Catégorie | IDs existants sélectionnés |
|---|---:|
| MOBILITY | 52 |
| CORE | 56 |
| PHYSIO | 87 |
| CONDITIONING | 58 |

Les nombres ne sont pas un objectif quantitatif. Les 33 entrées proposées dans l'audit d'enrichissement et les candidats supplémentaires ne sont pas créés dans cette tranche ; qualification des variantes, isolation dans les autorités sportives, prescriptions par contexte, matériel et vérification de non-régression nécessaires avant insertion. Aucun P2/P3, aucune modification du Player ni promesse de dose automatique. P5 physique/CI reste ouvert. Tests ajoutés au script qa-routines.cjs ; contrôle direct des IDs et comptes sur la baseline DEV effectué, suite Node/Expo et CI à confirmer.

## Tranches d’isolation et d’enrichissement

L’accord du 02/12/2026 couvre les quatre insertions ci-dessous en DEV. Le registre de migrations et le contenu du catalogue ont été relus après application.

| Migration DEV | Opération | Historique sélectionné | Fiches ajoutées | Total disponible |
|---|---|---:|---:|---:|
| `20261202141741_ticket52_routine_catalogue_isolation` | Tables dédiées, RLS, contrôle de catégorie à la sauvegarde, réservation de `RTN_` | 181 IDs distincts | 0 | 181 IDs distincts |
| `20261202152323_ticket52_routine_catalogue_mobility` | Étirements, contrôle actif et mobilisation des poignets, épaules, hanches, dos et chevilles | 52 | 18 | 70 |
| `20261202152326_ticket52_routine_catalogue_core` | Planches explicites, Bear statique, montées latérales, Copenhagen à levier court, planche à levier long et planche inversée | 56 | 9 | 65 |
| `20261202152329_ticket52_routine_catalogue_conditioning` | Mountain climber incliné, boxe dans le vide, talons-fesses, pieds rapides, fentes sautées, franchissement et marche rapide | 58 | 7 | 65 |
| `20261202152332_ticket52_routine_catalogue_physio` | Fiches manuelles simplifiées pour le genou, la cheville, la hanche, l’épaule et l’équilibre | 87 | 8 | 95 |

Le référentiel logique compte 402 identifiants distincts, dont 360 historiques. Le sélecteur de routines en propose 223 distincts. Les catégories partagent certains historiques. Les huit réutilisations Conditioning précédemment validées sont incluses dans les 58 historiques.

### Identité et éligibilité

- `exercises` reste la source des mouvements sportifs et des identifiants déjà utilisés dans les historiques. Le catalogue dédié contient une seule fiche par nouvel identifiant `RTN_` et peut la rattacher à plusieurs catégories de routines, à l’exception de Kiné, exclusivement manuelle et limitée à `PHYSIO`.
- `variant_of` référence le mouvement historique, lorsque pertinent. En gainage, le sélecteur place les variantes explicites de planche devant les entrées génériques, qui restent accessibles. Les identifiants et résultats enregistrés restent lisibles. Le Pallof Hold reste à qualifier comme prescription distincte du Pallof Press.
- Les autorités sportives continuent de lire leurs sources actuelles. La contrainte sur `exercises` protège cette séparation côté base. Les fonds de catalogue, bibliothèques et sélecteurs sportifs continuent d’utiliser leurs listes historiques.
- Une future promotion de mouvement doit garder son identifiant canonique `RTN_`. Une table d’autorisations par contexte pourra référencer la fiche canonique et fournir une projection dédiée à l’autorité Unlock, Tabata ou WOD concernée. L’autorisation sera explicite par mouvement et par contexte. Les entrées `PHYSIO` seront rejetées par cette frontière. La projection devra adapter les identifiants reçus par les consommateurs historiques (`exercises.id` est aujourd’hui un `varchar(10)`) et qualifier les attributs sportifs requis avant activation. Cette évolution demande une migration et une recette propres.
- Les favoris des entrées dédiées sont associés au compte et à la fiche sous RLS. Les favoris des exercices historiques continuent de provenir de la bibliothèque générale. La recherche, le matériel et les favoris s’appliquent après sélection de la catégorie.

### Prescriptions et Player

La première unité qualifiée est proposée pour les exercices dédiés. L’éditeur utilise les unités et la latéralité de la fiche pour présenter les choix. Une prescription peut par exemple demander des répétitions du côté gauche, un maintien successif des deux côtés ou une distance au cours d’un circuit. Les formats à intervalles gardent leur fenêtre fixe. Le Player exécute la dose et le côté sauvegardés, via le contrat et le checkpoint existants. La fiche décrit le mouvement et permet d’éclairer le choix de l’auteur. La routine enregistrée reste jouable à partir de son instantané.

Les limites existantes sur la charge, le tempo, les calories machine et le RPE demeurent. Le temps calculé en format libre couvre les efforts chronométrés et le repos défini. Il ne couvre pas l’exécution des répétitions, de la distance ni les transitions.

### Matrice de couverture

La [matrice de couverture DEV](TICKET52_ROUTINE_CATALOGUE_P1.tsv) recense les 223 identifiants. Les champs historiques, dont les indications de Warm-up, Tabata, impact ou matériel, décrivent les données observées et demandent leur contrat sportif pour être interprétés. Lorsque plusieurs catégories historiques sont indiquées, la catégorie principale sert à la lecture de la matrice. Une information d’espace ou d’impact non établie est marquée « À qualifier ». Un chemin de média historique ne vaut pas revue de licence. Aucun média n’a été importé pour les 42 fiches.

| Parcours de routine réalisable | Exemples représentatifs |
|---|---|
| Mobilité épaules | Bras croisé, étirement des pectoraux à la porte, glissés scapulaires au mur (`EX436`) |
| Mobilité hanches et chevilles | Décollement 90/90, figure 4 allongée, cercles contrôlés de cheville |
| Étirements du dos | Position de l’enfant, sphinx, extension thoracique assise |
| Obliques et stabilité du tronc | Montées latérales de bassin, planche latérale, Dead Bug (`EX081`), Pallof Press (`EX141`) |
| Gainage accessible et avancé | Planche latérale sur les genoux, Bear statique, planche à levier long et gainage Copenhagen |
| Cardio sans saut | Marche sur place (`EX442`), marche rapide, mountain climber incliné, franchissement de box |
| Cardio sans matériel | Marche rapide, boxe dans le vide, pieds rapides |
| Conditioning avec matériel | Franchissement sur box, kettlebell swing (`EX110`), rameur selon matériel disponible |
| Kiné manuelle | Extension du genou sur chaise, mouvement pendulaire de l’épaule, ajout en texte libre et sélection explicite d’un seul côté |

### Recette

- DEV après insertion. 360 anciennes lignes et 183 fonctions lectrices directes avec les mêmes empreintes qu’avant l’intervention. Parité des dix ensembles du filtre d’éligibilité et des dix ensembles C2. Zéro nouvel ID dans la table sportive, la source Extérieur ou les favoris sportifs. Zéro référence de matériel ou de variante orpheline.
- SQL DEV transactionnel. C3 et matrice de 13 680 comparaisons existantes, dont trois écarts historiques attendus. C4 et ACL, Aujourd’hui Maison, deux routages Salle, huit compilations Extérieur, Swap/Undo et sélection explicite, huit parcours de progression Player, favoris sportifs. Les fixtures sont annulées via `ROLLBACK`.
- `qa_routine_catalogue_persistence_rollback.sql` passé en DEV avec quatre fiches réelles. Deux comptes synthétiques, dosage enregistré, édition, copie, archivage, ajout idempotent aux favoris et refus Kiné hors catégorie. `qa_routine_v5_storage_rollback.sql` a rejoué les quatre formats historiques.
- `qa_routine_catalogue_isolation_rollback.sql` passé en PostgreSQL 17 local, dont le retrait d’un favori par son propriétaire et les refus d’écriture. La confirmation requise par le connecteur pour cette suite intégrale a expiré sur DEV. La recette mobile physique et la validation fonctionnelle restent suivies dans #38 et #52.

## Prescriptions contextuelles et composition manuelle — lots 0 à 3

### Contrats en vigueur

- Le parcours garde ses cinq étapes. La quatrième affiche des cartes repliées par défaut, un résumé calculé et deux actions de réordonnancement. La fiche et les consignes restent accessibles depuis une carte ouverte. Le sélecteur conserve la recherche bilingue, les zones, les favoris et le matériel. Dans Mes routines, le compteur reste visible pendant les ajouts successifs et les mouvements déjà ajoutés sont indiqués discrètement. Ils peuvent être choisis à nouveau.
- [Les profils de prescription](../../src/services/routinePrescriptionProfiles.json) couvrent les 223 identifiants sélectionnables, dont les 181 historiques et les 42 dédiés. Ils renseignent les unités, la latéralité, les maintiens, l’éligibilité aux intervalles et les facettes éditoriales vérifiées. Les unités ont été confrontées aux consignes et aux dispositions du catalogue, puis qualifiées pour Mes routines. Les champs du référentiel sportif conservent leurs usages.
- Séries et répétitions évoluent par 1. Le temps et le repos évoluent par 5 secondes. La distance est saisie en mètres, par pas de 5 mètres. La saisie directe conserve les valeurs exactes, dont 17 secondes. Les mouvements unilatéraux nouvellement ajoutés demandent un choix explicite. Pour un mouvement alterné, « Au total » et « Par côté » sont des portées de répétition distinctes. Les mouvements bilatéraux n’affichent pas de côté.
- Les nouveaux choix HIIT et Tabata sont bornés aux fiches vérifiées pour une fenêtre chronométrée. Pour chaque fenêtre unilatérale, l’auteur peut choisir le côté ou l’alternance entre passages. La durée du créneau reste celle du format. Les anciennes doses ou anciennes routines à intervalles restent lisibles et exécutables. Ouvrir ou enregistrer une routine ne convertit pas une dose héritée. Une conversion manuelle vers un format à intervalles revalide les exercices du catalogue.
- `set_recovery` ajoute un repos entre les séries d’un même mouvement en Séries / répétitions ou maintien. Le repos démarre après les côtés prescrits. La dernière série se termine sans ajouter de pause avant le mouvement suivant. Le repos entre côtés reste un réglage distinct. Zéro équivaut à l’absence de repos. Le budget des temps connus et la reprise incluent ce repos. Le Circuit conserve son repos par tour. HIIT et Tabata gardent leurs temps globaux.
- La migration DEV `20261202164756_ticket52_routine_set_recovery` est additive. La colonne nullable associe le repos à l’instantané ordonné des exercices. Elle conserve les écritures des anciennes routines. Une ancienne application qui modifierait les exercices d’une routine avec repos sans actualiser cet instantané reçoit un refus SQL, évitant d’associer un repos au mauvais mouvement. La fonction est invoker. Le Player Routines enregistre le décompte dans son checkpoint existant et affiche les consignes sous ses commandes.
- Les véritables comptages spécialisés sont conservés. EXW011 utilise des cycles Y-T-W et EX432 des pas. Les anciens enregistrements à répétitions se lisent sans conversion. Les métriques qui ne sont pas prises en charge (charge, RPE, calories machine et tempo) restent hors des réglages.
- Pour 5 fiches, il reste un point éditorial explicite. Elles restent disponibles en création manuelle et sont exclues des nouveaux choix à intervalles.
  - EX160 et EX162. La disposition #48 distingue la variante dynamique et le maintien. Préciser dans la fiche le point d’arrêt de la variante maintenue.
  - EXW016. La consigne autorise un bras ou deux. Le contrat manuel couvre les choix pertinents. Préciser les variantes dans la fiche.
  - EXW028. L’ancienne fiche admet plusieurs manières de lever les jambes. Privilégier EX588 ou EX589 quand la variante est connue. Conserver l’identité de la fiche générique.
  - EXW037. La source ne fixe pas une portée de comptage par sens. Garder la portée manuelle en répétitions et qualifier séparément le sens.

### Vérification

- La navigation, les comptes de catalogue, les résumés, les quatre formats, l’exécution droite/gauche, l’alternance, les comptages et la reprise sont couverts par les suites JavaScript de routines. La recette vérifie une récupération de 17 s après les deux côtés, sans ajout de récupération finale.
- La [recette SQL de récupération](../../supabase/tests/qa_routine_set_recovery_rollback.sql) passe sur PostgreSQL 17 local et sur DEV sous `ROLLBACK`. Elle couvre conservation du temps exact, compatibilité historique, validation du budget, désalignement et réordonnancement avec un ancien client. La recette des quatre formats avec fiches appliquées et RLS a aussi été rejouée sur DEV.
- Après migration, les 360 fiches et les 183 lecteurs sportifs directs ont les mêmes empreintes. Les 10 listes d’éligibilité et les 10 listes C2 restent identiques. La cellule `set_recovery` est vide pour les routines réelles existantes. Le contrôle final Web et la recette physique iPhone sont suivis dans #38 et #52.

## Suggestions facultatives et suivi de pratique

### Aide au choix dans l’éditeur

Le panneau « Suggestions du coach » est replié à l’étape Exercices. Sur demande, il propose jusqu’à trois fiches qualifiées pour la catégorie et le format, en écartant les exercices déjà présents et les profils signalés pour revue éditoriale. Chaque action ajoute une fiche à la fin du brouillon par le même parcours que le catalogue. L’utilisateur choisit son ordre et renseigne sa prescription.

- **Mobilité.** L’utilisateur peut filtrer par zone. L’objectif principal Force avance le contrôle actif et l’objectif Conditioning avance la mobilité dynamique. Les autres objectifs utilisent l’ordre général des familles qualifiées.
- **Gainage.** Le panneau propose des mouvements de niveau débutant et privilégie des familles absentes du brouillon.
- **Conditioning.** Les candidats suivent les règles du format. La liste présente un mouvement qui utilise le matériel déclaré lorsqu’il est disponible, puis des options sans matériel requis.
- **Kiné.** Le catalogue, la recherche et les exercices personnels constituent le parcours.

La lecture du profil, de l’inventaire et, pour la Mobilité, de l’objectif intervient à l’ouverture. La compatibilité du matériel des exercices historiques réutilise le contrôle existant. Les fiches dédiées utilisent leurs références de matériel et leur caractère obligatoire ou facultatif. En cas de précaution déclarée au profil, l’utilisateur poursuit dans le catalogue. L’aide et la composition manuelle utilisent les mêmes identifiants. Le Player Routines lit la prescription sauvegardée.

### Régularité hebdomadaire

- Une routine peut être ponctuelle ou récurrente selon les jours choisis. Le parcours courant distingue les routines prévues, en cours et réalisées pour la date locale. Le service enregistre une réalisation par compte, routine et date locale après confirmation de fin. Une nouvelle confirmation le même jour conserve une seule réalisation. Le checkpoint local permet de reprendre sur le même appareil. L’abandon efface le checkpoint sans valider une réalisation.
- **Mes routines → Régularité** ouvre la semaine courante du lundi au dimanche en date locale. Le haut de page compte les objectifs atteints parmi les objectifs applicables. Mes engagements présente le détail par routine récurrente. Mes habitudes affiche les réalisations par routine et par jour en vue Semaine, puis des cartes de chaleur sur 1 et 3 mois glissants jusqu’à la fin de la semaine choisie ou jusqu’à aujourd’hui. Les filtres de catégorie s’appuient sur la catégorie actuelle.
- DEV conserve les réalisations et les jours planifiés, séparés des objectifs. Les objectifs de cette livraison sont stockés par compte et appareil dans AsyncStorage. Définir un objectif demande de choisir entre 1 et 7 jours pour une routine récurrente. Le premier objectif s’applique à la semaine en cours, dont les réalisations sont déjà disponibles. Modifier un objectif programme la nouvelle cible au lundi suivant et conserve les versions précédentes. Les objectifs ne se transfèrent pas à un autre appareil.
- Les séries et records se calculent avec la version applicable à chaque semaine, à partir du premier objectif enregistré, jusqu’à la semaine affichée. Une semaine close et non réussie interrompt la série. La semaine courante incomplète conserve la série acquise et peut la prolonger dès que l’objectif est atteint. Une archive conserve les semaines durant lesquelles la routine était active. Le caractère récurrent utilise les jours planifiés actuels. Une routine passée à la demande reste visible dans Mes habitudes avec ses réalisations, et ses objectifs locaux sont conservés sans être affichés tant qu’elle reste à la demande.
- La lecture par compte et semaine utilise `user_routine_realizations` et le lien composite `(user_id, routine_id)` vers `user_routines`. Les règles RLS couvrent les deux tables, l’index par compte et date couvre la plage et la clé primaire garantit l’unicité quotidienne. Les routines archivées restent liées à leurs réalisations. La répartition s’appuie sur la catégorie actuelle, seule catégorie stockée. Une modification de catégorie se répercute sur les semaines précédentes.
- Les indicateurs utilisent les réalisations confirmées. La récurrence courante et les checkpoints restent propres à leurs parcours. Les challenges et badges sont reportés au [#53](https://github.com/ugosansh6/ucoach-mobile/issues/53).
- La recette DEV sous `ROLLBACK` couvre l’idempotence, l’isolation des comptes et du moteur sportif, l’enregistrement et l’édition des quatre formats, la copie, l’archivage, les favoris et le stockage de la prescription récupérable. Les ajouts individuels et la saisie manuelle ont aussi été vérifiés à 390 px sur Chromium en clair et sombre avec service simulé. La recette authentifiée sur Web et iPhone reste suivie dans [#38](https://github.com/ugosansh6/ucoach-mobile/issues/38).
- La [recette SQL hebdomadaire](../../supabase/tests/qa_routine_regularity_rollback.sql) vérifie les bornes, deux routines le même jour, les archives et l’isolation des comptes à partir de données synthétiques. Le relevé initial de DEV a trouvé zéro réalisation persistée.

## Historique — proposition de composition automatique

L’arbitrage du 2 décembre 2026 a remplacé cette proposition par l’aide au choix facultative décrite ci-dessus.

Proposition d’un composeur indépendant qui rend un brouillon ordinaire. Le format, la catégorie et la durée restent ceux confirmés par l’utilisateur. Le produit pourra présenter « Générer ma routine » à l’étape 4 avec les autres actions de composition. Cette action suppose les décisions ci-dessous et un catalogue de doses validées.

| Arbitrage PO | Proposition |
|---|---|
| Périmètre des candidats | Utiliser une liste explicite de mouvements qualifiés par catégorie, format et matériel. Réserver la Kiné à la création manuelle. Les champs sportifs servent uniquement en lecture. Les limitations déclarées créent des exclusions explicites quand une correspondance a été qualifiée. Une information manquante reste inconnue. |
| Dosage | Utiliser des exemples de prescriptions approuvés par famille, niveau et mécanique. Chaque modèle produit directement les champs structurés du Player. En l’absence de dose approuvée pour un profil, ne pas compléter le brouillon par un dosage supposé. Les formats à temps fixe réutilisent leurs intervalles. |
| Équilibrage | Pour la mobilité, équilibrer étirements, mobilisations et contrôle actif selon la zone demandée. Pour le gainage, répartir les familles et éviter plusieurs variantes redondantes. Pour le Conditioning, ajuster la sélection au matériel, à l’impact qualifié et à la mécanique. Les préférences et l’historique peuvent départager des candidats déjà compatibles. |
| Budget et absence de solution | Vérifier les bornes actuelles via le contrat des routines. Calculer uniquement le temps connu. Rendre explicite si une proposition ne couvre qu’une partie du créneau. Si la sélection ou la prescription est insuffisante, laisser composer manuellement. |
| Contrôle utilisateur | Présenter une proposition modifiable. Si une composition existe, demander confirmation avant de la remplacer. Enregistrer uniquement via le parcours habituel. Aucun impact sur les scores, le programme sportif, les objectifs hebdomadaires ou la progression. |
