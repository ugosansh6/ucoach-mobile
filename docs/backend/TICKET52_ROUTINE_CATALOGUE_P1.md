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
