# #68 · Correctifs de charge et préparation V23

**14 décembre 2026 · Candidat local sur `ux-navigation-coach-v1`.** Le commit de fusion `52cf08f` a pour parents `fbd286d` et `6550781`. Il conserve les trois commits multizones, Préparation V2 et la mémorisation du matériel par compte et lieu. Le commit `3cce954` contient les migrations candidates, les matrices et les contrôles ajoutés. [Décisions UX](UX-CONFIGURATION-VALIDEE.md) · [Contrat multizone](../../DAILY_MULTI_REGION_V1_WIP.md)

Le Web public continue à utiliser DEV. Une lecture après la qualification confirme 443 fiches sportives consultables, 84 sémantiques numériques existantes, zéro fiche V23 ouverte aux sélections et l’absence des deux migrations #68. La qualification a eu lieu sur PostgreSQL 17.12 local, par socket Unix, avec des profils synthétiques et des transactions annulées.

**Recette DEV du 15 décembre 2026.** Le périmètre intermédiaire a été installé sous les versions `20261215084139`, `20261215084144` et `20261215084149`. Le contrôle DEV confirme 26 contrats ajoutés, 360 exercices encore sélectionnables sur les deux autorités historiques et aucune ouverture V23. Le candidat `c45143e` reste en réserve pour Mon matériel V2. Une sauvegarde de quantité depuis l’ancien client a été confirmée en copie isolée sans être reprise par le moteur V2 après la première sauvegarde V2 du lieu. Les quatre arbitrages `EX515`, `GYM022`, `GYM008` et `EX530` restent ouverts. [Suivi #68](https://github.com/ugosansh6/ucoach-mobile/issues/68)

## Charges et progression

| Cas | Résultat observé |
|---|---|
| EX308, deux haltères identiques saisis séparément | Les quantités sont cumulées pour la même configuration, y compris si les valeurs s’écrivent 10 et 10,00. Le moteur obtient 10 kg par haltère et 20 kg au total. Il refuse la paire inégale et le filtre matériel continue d’exiger le banc. |
| EX118, paire réglable de 5 à 25 kg au pas de 2,5 kg | Un plafond de capacité de 18 kg donne 17,5 kg par haltère. Après une observation à 18 kg, le palier suivant est 20 kg. Un plafond à 19,99 kg écarte cette progression. Une plage sans incrément ne donne aucun kg. |
| Barre EX487 | Une disponibilité discrète déclarée renvoie 60 kg pour un plafond de 65 kg lorsque 65 kg manque à la liste. Depuis 60 kg, le premier palier disponible de la fixture est 75 kg. Une autre fixture confirme 150 kg pour une capacité de 150 kg et une disponibilité régulière jusqu’à 200 kg. |
| Résistance élastique ou assistance | Les 12 profils élastiques gardent leur progression qualitative, y compris le sens inversé de l’assistance. Le contrepoids des machines conserve son champ et la valeur 0 kg. |

C4 et le prochain palier des programmes utilisent la même sélection des charges déclarées. La correction agrège les configurations identiques. Une intersection entre réglages de deux plages différentes reste à qualifier. Les plages historiques déclarées gardent leur provenance. Le calcul du stock de disques, son affectation à plusieurs barres et l’inventaire par lieu relèvent des lots suivants. [Résolveur commun](../../../supabase/migrations/20261215084144_ticket68_realizable_inventory_loads.sql)

## Qualification des 56 historiques

**26 contrats entrent dans la migration candidate.** Il s’agit de 17 contrats sur des objets, dont les paires, et neuf sur la masse totale d’une barre libre avec ses disques. Pour ces 26, une observation sans portée explicite reste historique. L’écrivain de capacité réutilise la règle existante de deux observations comparables. Sur la première observation qualifiée, le calcul écarte l’ancienne référence ambiguë et conserve l’état d’origine dans l’événement. C2 peut utiliser la référence confirmée après la seconde observation. La migration ne réécrit aucun journal, résultat ni snapshot de séance.

Les nouveaux contrats n’alimentent pas encore le prochain palier automatique des programmes personnels. Leur appel de progression actuel transmet un plafond chiffré sans identifier la portée de cette référence. Le lot conserve la progression des contrats existants et la prescription C2 sur une capacité explicitement comparable.

**Les 30 autres décisions sont préparées par ID.** Les 22 appareils ou poulies, trois Smith et trois traîneaux ont besoin de la configuration réelle pour identifier la charge affichée, ajoutée ou effective. Deux exercices demandent une clarification du geste ou du lest facultatif. `GYM008` conserve sa fiche historique et son minimum d’un haltère. `EX530` conserve sa version au poids du corps et son suivi existant. Les mesures d’une poulie, d’une Smith, d’un traîneau ou de deux machines de configurations différentes restent indépendantes.

[Les 56 décisions individuelles](contrats-historiques-56.csv) · [Migration historique](../../../supabase/migrations/20261215084149_ticket68_qualify_historic_load_contracts.sql) · [Matrice complète des 443 exercices](matrice-qualification-443.csv)

## Préparation des 83 V23

Le registre de qualification rattache chaque ID au rôle du dossier canonique, aux attributs d’échauffement, à la dose, au matériel, au lieu et à la convention de charge. Il identifie la voie cardio continue de `EX644–EX646` et conserve la dose chronométrée actuelle de `EX667` avec sa proposition de charge facultative par main. Il distingue les trois suivis de charge non résolus, les dix usages à élastique à qualifier et les deux machines assistées. Les 83 rôles sont préparés dans le fichier de travail. Les portes manuelle et coach restent fermées dans le candidat et dans DEV. [Rôles et contrats préparés](contrats-v23-prepares.csv)

## Recette exécutée

- **#68** · Deux passages des migrations dans la même transaction, 51 contrats numériques historiques et 33 V23 numériques préservés, 26 nouveaux contrats vérifiés et 12 profils élastiques contrôlés. L’écrivain de capacité, le stockage et C2 ont été éprouvés sur une paire d’haltères, une barre et une distance chargée. La première mesure ne confirme aucun poids. Les mesures de la mauvaise portée ne remplacent pas la référence. [Tests SQL](../../../supabase/qa/ticket68_load_contracts_rollback.sql) · [Apprentissage](../../../supabase/qa/ticket68_scoped_capability_rollback.sql) · [Cohérence des matrices](../../../scripts/qa-ticket68-catalogue.py)
- **Multizone** · 44 combinaisons dans les quatre lieux, huit scénarios de contrainte et recette de cycle de vie réussis. Les 24 séances historiques appariées gardent les mêmes exercices et durées. Sur `GYM009`, la prescription contient désormais la portée `total_external`, avec les mêmes répétitions et sans ajout d’une charge chiffrée.
- **#48 en recette ciblée** · FLOW-02 rejoué sur le montage dédié avec neuf cas Jour J et neuf contraintes physiques, ainsi que reprise et séance engagée. La recette V23 rejoue 996 contrôles de sélection, quatre scénarios Salle, 27 cas de cardio continu, six contrepoids suivis jusqu’à C2, les surfaces des sliders et les autorités de visibilité. Ces deux campagnes restaurent leurs 30 empreintes après annulation. Les commandes ont utilisé la date du jour du banc pour les observations sportives.
- **#48 en campagne historique** · Les 98 scripts QA historiques ont été essayés sur la copie générique. 23 passent directement et 75 échouent aussi sur la référence de cette copie. Les réserves tiennent notamment aux empreintes attendues d’anciens états, aux IDs déjà présents et aux définitions absentes du banc. FLOW-02 passe sur son montage dédié. Pour FLOW-04, les 356 relations donnent des représentations identiques ligne à ligne et la même empreinte lorsque l’ordre de DEV est repris. L’ordre de tri de la copie change l’empreinte attendue par ces scripts. La recette exhaustive des archives reste à compléter sur leurs snapshots de référence.
- **Web et Edge** · Les 42 commandes JavaScript du workflow et les deux contrôles complémentaires multizone et Edge sont passés localement. Les médias nécessaires aux contrôles statiques ont été repris des fichiers Git correspondants. Aucun verdict de recette physique ni mesure réseau ou iPhone pour ce lot.

### Durées SQL du multizone

Chaque lieu contient 11 exécutions mixtes. Valeurs mesurées en secondes sur la copie locale. Le p95 est descriptif à cette taille d’échantillon.

| Lieu | Médiane | p95 | Maximum |
|---|---:|---:|---:|
| Maison | 14,315 | 27,236 | 29,749 |
| Box | 7,649 | 8,790 | 8,835 |
| Salle | 1,701 | 2,468 | 2,628 |
| Extérieur | 3,235 | 6,552 | 7,575 |

[Preuves détaillées et réserves par script](preuves-lot-isole.json)

## Migration et retour

Les deux migrations versionnées ajoutent un champ au référentiel de charge, les 26 lignes et les définitions de calcul. Elles préservent les anciennes définitions d’accès et n’introduisent aucun changement de portes, d’inventaire ou d’historique utilisateur. Les contrôles dédiés ont été rejoués dans le même ordre que le candidat. Le rollback transactionnel restaure les données de catalogue et les définitions de la copie de recette.

Une éventuelle intégration ultérieure nécessite une revue du SQL exact et des versions présentes dans la base cible. Un retour après intégration devra restaurer les définitions précédentes et écarter les seules nouvelles sémantiques intactes dans la même transaction, avec contrôle d’empreintes. Laisser ces 26 lignes à l’ancien résolveur lui ferait perdre la vérification de leur portée. Conserver les mesures et prescriptions déjà enregistrées. Une opération inverse durable relève de son propre GO.

**État du lot** · Correctifs candidats et recettes isolées disponibles. L’ouverture V23, la nouvelle interface, l’inventaire quatre lieux et toute migration sur la base utilisée par le Web public restent à leurs jalons distincts. [Ticket #68](https://github.com/ugosansh6/ucoach-mobile/issues/68)
