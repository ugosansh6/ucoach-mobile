# UGEROD — Expression de besoin
## Coach intelligent, personnalisation sportive et intelligence artificielle

**Version :** 1.2 — 17 décembre 2026 (personnalisation locale et apprentissage §24 ; V1.0/V1.1 conservées)  
**Statut :** Vision fonctionnelle consolidée, inscription validée par le Product Owner  
**Ticket de référence :** [#55 — Coach intelligent](https://github.com/ugosansh6/ucoach-mobile/issues/55)  
**Périmètre :** Évolutions futures du moteur sportif et de l'expérience utilisateur  
**Priorité immédiate :** Finalisation et consolidation de l'application existante

Ce document formalise la vision discutée et validée avec Ugo. Les exemples sont des illustrations fonctionnelles, non des prescriptions sportives universelles. Il ne constitue pas un GO de développement, de modification des règles ou de déploiement. Les arbitrages du 09/12 et 10/12 dans le #55 définissent les priorités et les frontières ; les tickets restent le suivi unique des travaux et preuves.

---

# 1. Vision et ambition du produit

UGEROD a vocation à devenir une application de coaching sportif intelligent capable d'accompagner un utilisateur tout au long de son parcours sportif, indépendamment de son niveau initial, de son environnement d'entraînement et de l'évolution de ses pratiques.

L'application ne doit pas être exclusivement orientée vers le CrossFit, la musculation, le fitness, la calisthénie ou la course à pied.

Elle doit permettre à chaque utilisateur de développer ses capacités physiques selon ses aspirations, ses possibilités, ses préférences et ses performances réelles.

UGEROD doit notamment être capable d'accompagner :

- Une personne n'ayant jamais pratiqué de sport.
- Une personne souhaitant reprendre une activité physique.
- Une personne souhaitant perdre du poids ou améliorer sa condition physique.
- Un pratiquant régulier de musculation.
- Un sportif orienté vers le développement musculaire ou la force.
- Un pratiquant de CrossFit ou de Functional Training.
- Un pratiquant de gymnastique ou de calisthénie.
- Une personne souhaitant développer son endurance.
- Une personne souhaitant entretenir ses capacités physiques.
- Un sportif amateur souhaitant améliorer globalement ses performances.

La préparation physique hautement spécialisée d'athlètes professionnels ou de disciplines sportives spécifiques ne constitue pas le cœur de cible de l'application.

L'ambition est de construire un Coach suffisamment accessible pour accompagner une personne débutante, mais suffisamment intelligent pour continuer à accompagner cette même personne lorsqu'elle devient un sportif expérimenté.

L'évolution du sportif ne doit pas nécessiter de changer d'application, de recréer son profil ou de perdre son historique.

---

# 2. Principes directeurs

Les développements futurs devront respecter les principes suivants.

**P01 — Simplicité**

L'utilisateur ne doit pas avoir besoin de connaissances approfondies en sport pour utiliser UGEROD.

**P02 — Personnalisation progressive**

L'application doit apprendre à connaître l'utilisateur à travers ses entraînements, ses performances, ses habitudes et ses décisions.

**P03 — Liberté utilisateur**

Le Coach recommande, accompagne et conseille. L'utilisateur conserve la maîtrise de ses entraînements.

**P04 — Cohérence sportive**

Les séances proposées doivent être pertinentes au regard des capacités, des aspirations, des entraînements précédents et du contexte réel.

**P05 — Faisabilité et sécurité**

Aucune recommandation sportive ne doit contourner les règles de sécurité, de compatibilité matérielle ou de faisabilité.

**P06 — Continuité**

Toutes les séances effectivement réalisées et suffisamment documentées doivent contribuer à une connaissance commune du sportif.

**P07 — Progression individualisée**

La progression doit s'appuyer sur les performances et la tolérance observées, et non uniquement sur le temps écoulé ou le nombre de séances réalisées.

**P08 — Intelligence maîtrisée**

Le moteur sportif déterministe constitue le socle d'UGEROD. L'intelligence artificielle générative pourra enrichir ce moteur, mais ne doit pas s'y substituer.

**P09 — Préservation des acquis**

Les évolutions futures doivent réutiliser les fonctionnalités et les composants existants, sans créer de moteur concurrent ni dégrader les parcours déjà fiabilisés.

---

# 3. Connaissance du sportif

## 3.1. Inscription minimale

L'inscription doit être rapide, accessible et peu contraignante.

L'utilisateur ne doit pas être obligé de sélectionner une discipline sportive ou de définir précisément ses pratiques avant de pouvoir utiliser l'application.

Les premières informations sportives demandées doivent se limiter aux informations réellement utiles au démarrage.

### Niveau d'expérience général

Trois niveaux visibles peuvent être conservés :

- Je débute ou je reprends une activité sportive.
- Je pratique régulièrement.
- Je suis expérimenté.

Le niveau déclaré constitue une information de départ et non une évaluation définitive des capacités du sportif.

Un utilisateur expérimenté peut être performant dans certains domaines et débutant dans d'autres.

Une capacité inconnue ne doit pas être assimilée automatiquement à une capacité faible.

### Aspirations générales

L'utilisateur doit pouvoir exprimer ses aspirations dans un langage simple.

Exemples d'aspirations :

- Me remettre en forme.
- Perdre du poids.
- Développer ma musculature.
- Améliorer mes performances.
- Entretenir ma condition physique.

L'utilisateur doit également pouvoir commencer sans objectif précisément défini.

La liste définitive des aspirations, leur formulation et les modalités de sélection restent à arbitrer lors de la conception UX/UI.

Il n'est pas nécessaire d'exposer immédiatement des notions telles que l'hypertrophie, la force maximale, la force relative, la répétabilité ou les différents types d'endurance.

Ces notions constituent principalement des leviers de développement que le moteur doit savoir mobiliser.

## 3.2. Profil sportif multidimensionnel facultatif

En complément de l'inscription minimale, l'utilisateur doit pouvoir enrichir volontairement son profil sportif.

Il pourra notamment renseigner :

- Ses pratiques sportives habituelles.
- Ses préférences d'entraînement.
- Les domaines dans lesquels il souhaite progresser.
- Ses capacités ou performances déjà connues.
- Ses records.
- Ses restrictions ou difficultés particulières.
- Ses activités réalisées en dehors d'UGEROD.

Ces informations doivent pouvoir être renseignées lors de l'inscription ou ultérieurement.

Elles ne doivent pas constituer une condition préalable à l'utilisation du Coach.

Les restrictions physiques et les informations nécessaires à la sécurité doivent rester accessibles et pouvoir être actualisées facilement.

## 3.3. Connaissance acquise progressivement

Le moteur doit progressivement construire une représentation multidimensionnelle du sportif.

Cette connaissance pourra notamment couvrir :

| Dimension | Informations exploitées |
|---|---|
| Force avec charges | Charges, répétitions, séries, performances comparables |
| Force au poids du corps | Variantes, assistance, répétitions, maîtrise |
| Développement musculaire | Travail réalisé, volume, intensité, tolérance |
| Gymnastique | Mouvements maîtrisés, progressions, assistance |
| Technique | Acquisition et consolidation des mouvements |
| Endurance musculaire | Capacité à maintenir et répéter un effort |
| Endurance cardiovasculaire | Durée, distance, allure, effort |
| Explosivité | Performances spécifiques lorsqu'elles sont mesurables |
| Mobilité | Capacités et restrictions lorsqu'elles sont connues |
| Récupération | Travail récent, ressenti et tolérance |
| Régularité | Fréquence réelle et interruptions |
| Habitudes | Durées, environnements, formats pratiqués |
| Préférences | Choix déclarés, modifications, favoris et créations personnelles |

Le moteur doit distinguer les informations :

- Déclarées par l'utilisateur.
- Directement observées.
- Déduites à partir de plusieurs observations.
- Estimées avec un degré d'incertitude.
- Inconnues ou devenues anciennes.

Aucune classification globale arbitraire du niveau sportif ne doit remplacer cette connaissance multidimensionnelle.

---

# 4. Compréhension des préférences et des habitudes

UGEROD doit pouvoir combiner deux sources de personnalisation :

1. Les préférences explicitement déclarées par l'utilisateur.
2. Les préférences progressivement identifiées à travers son comportement.

L'utilisateur ne doit pas être obligé de définir précisément ses préférences dès son inscription.

Le moteur doit pouvoir exploiter différents signaux au fil de l'utilisation.

| Comportement | Interprétation possible |
|---|---|
| Création régulière de séances de musculation | Préférence probable pour ce format |
| Modification régulière d'un WOD en renforcement | Préférence explicite ou contextuelle |
| Ajout d'un exercice aux favoris | Intérêt pour le mouvement |
| Remplacement répété d'un exercice | Difficulté, inconfort, préférence ou contrainte à identifier |
| Réalisation des séances proposées | Acceptation de la proposition |
| Abandon d'une séance | Cause potentiellement inconnue |
| Entraînement régulier plusieurs fois par semaine | Habitude observée |
| Interruption prolongée | Changement temporaire ou durable de régularité |

Une séance proposée automatiquement puis réalisée ne doit pas être considérée comme une preuve certaine que l'utilisateur préfère ce format.

Le moteur doit éviter de renforcer artificiellement ses propres décisions en interprétant systématiquement leur acceptation comme une préférence utilisateur.

Les préférences explicites doivent rester modifiables et ne doivent pas être réécrites silencieusement.

L'utilisateur doit également pouvoir faire évoluer ses habitudes et découvrir de nouvelles pratiques sans que le moteur l'enferme dans son historique.

---

# 5. Objectifs sportifs et axes de développement

## 5.1. Aspirations de l'utilisateur

Les aspirations générales donnent une direction au Coach.

Elles ne doivent pas nécessairement prendre la forme d'un objectif chiffré, d'une échéance ou d'un programme structuré.

Un sportif peut simplement souhaiter devenir meilleur dans sa pratique habituelle.

Une personne débutante peut simplement souhaiter retrouver une meilleure condition physique.

## 5.2. Identification des axes de progression

Le moteur doit être capable d'identifier les qualités physiques qui pourraient favoriser la progression de l'utilisateur.

Exemple :

Un utilisateur réalise régulièrement des entraînements variés. Ses performances avec charges progressent, mais ses capacités de tirage au poids du corps évoluent peu.

Le Coach peut alors identifier le développement de la force relative et du tirage comme des axes de progression pertinents.

L'utilisateur n'a pas besoin d'avoir explicitement défini cet objectif au préalable.

Cette priorité peut se traduire par :

- Une sélection plus pertinente des exercices.
- Une modification des prescriptions.
- Une fréquence d'exposition adaptée.
- Une meilleure organisation des séances.
- Une progression des variantes ou de l'assistance.
- Une répartition différente du travail musculaire.

Les autres qualités physiques doivent continuer à être développées ou entretenues lorsque cela est pertinent.

## 5.3. Priorités évolutives

Les aspirations générales peuvent rester relativement stables, tandis que les axes de développement identifiés par le moteur évoluent.

Une priorité sportive ne doit pas nécessairement devenir un programme visible ou un cycle imposé à l'utilisateur.

Le moteur doit pouvoir organiser ses stratégies internes de développement, de consolidation, de maintien et de récupération sans complexifier l'expérience utilisateur.

---

# 6. Environnements et architecture des séances

## 6.1. Distinction entre environnement et intention sportive

L'environnement d'entraînement doit être considéré comme une information contextuelle.

Il correspond au lieu dans lequel l'utilisateur se trouve aujourd'hui ou prévoit de s'entraîner lors d'un créneau futur.

Les quatre environnements actuels sont conservés :

- Maison.
- Box.
- Salle.
- Extérieur.

Le lieu ne doit pas constituer une caractéristique permanente du profil sportif.

Un utilisateur peut s'entraîner en salle le mardi, à la maison le jeudi et en extérieur le dimanche.

Ces séances doivent contribuer à une même stratégie sportive et à un même historique.

À terme, l'environnement ne doit pas déterminer systématiquement l'intention sportive.

Il doit être possible, lorsque les conditions le permettent, de réaliser du renforcement à la maison, du conditioning en salle, un WOD en extérieur ou un travail de force en Box.

## 6.2. Conservation des protections existantes

Les restrictions historiques liées aux environnements ont permis de mieux encadrer la génération des séances et de réduire les incohérences.

Elles ne doivent pas être supprimées de manière globale.

Une dissociation entre environnement et intention sportive ne signifie pas que tous les exercices doivent devenir admissibles dans tous les formats.

La faisabilité doit être appréciée selon plusieurs dimensions complémentaires.

| Dimension | Contrôles attendus |
|---|---|
| Environnement | Lieu, surface, espace, supports |
| Matériel | Disponibilité, quantité, charges et alternatives |
| Format | Séries classiques, circuit, WOD, HIIT, cardio |
| Bloc | Échauffement, technique, renforcement, conditioning |
| Mécanique | AMRAP, EMOM, For Time, intervalles, etc. |
| Sportif | Capacités, expérience, maîtrise et restrictions |
| Prescription | Charge, volume, repos, durée et intensité |
| Cohérence globale | Complémentarité, fatigue, équilibre et faisabilité |

Par exemple, un exercice adapté à une séance de musculation en salle ne doit pas devenir automatiquement sélectionnable dans un WOD à la maison.

De même, un exercice matériellement réalisable n'est pas nécessairement pertinent dans une mécanique d'entraînement particulière.

## 6.3. Élargissement progressif des possibilités

Les architectures actuelles doivent être conservées comme références tant que de nouvelles architectures n'ont pas été qualifiées.

Les évolutions pourront notamment permettre :

- Du renforcement seul à la maison.
- Du Functional Bodybuilding en Box.
- Du conditioning ou des circuits en salle.
- Du renforcement, du Street Workout ou du WOD en extérieur.
- Des séances accessibles à des personnes débutantes sans imposer une structure CrossFit.
- Des séances orientées force ou développement musculaire selon le contexte.

Chaque évolution devra faire l'objet d'une analyse des impacts sur le moteur, le catalogue, les prescriptions, les blocs et le Player.

Aucune ouverture de format ne doit être réalisée sans recette de non-régression des formats existants.

---

# 7. Génération intelligente des séances

Lorsqu'un utilisateur délègue la création de sa séance à UGEROD, le moteur doit rechercher l'entraînement le plus pertinent au regard des informations disponibles.

## 7.1. Données d'entrée

Le moteur doit notamment exploiter :

- Les aspirations générales.
- Le niveau initial déclaré.
- Les capacités sportives observées.
- Les préférences déclarées et apprises.
- Les entraînements précédents.
- Les performances réalisées.
- La récupération et la tolérance.
- Les priorités sportives identifiées.
- Le lieu d'entraînement.
- Le matériel réellement disponible.
- La durée disponible.
- Les restrictions applicables.
- Les séances ou programmes déjà planifiés.

## 7.2. Décisions attendues

Le moteur doit pouvoir déterminer :

1. L'intention sportive pertinente.
2. Les qualités physiques à développer ou entretenir.
3. L'architecture de la séance.
4. Les blocs d'entraînement nécessaires.
5. Les exercices et variantes adaptés.
6. Les prescriptions individuelles.
7. L'ordre des exercices.
8. Les temps de travail et de récupération.
9. La cohérence globale de la séance.
10. Les adaptations éventuelles selon le contexte.

Ces décisions sont interdépendantes.

Si une prescription ne permet pas de respecter la durée disponible ou les contraintes matérielles, le moteur doit pouvoir revoir la sélection, la dose ou la structure de la séance.

## 7.3. Familles d'entraînement à couvrir

Les familles fonctionnelles suivantes doivent pouvoir être prises en compte dans la cible du moteur :

| Famille | Finalité |
|---|---|
| Remise en forme | Développement progressif des capacités générales |
| Entretien physique | Maintien et développement adapté des capacités |
| Renforcement musculaire | Développement de la capacité musculaire |
| Force | Amélioration de la production de force |
| Hypertrophie | Développement musculaire |
| Gymnastique et calisthénie | Force relative et maîtrise corporelle |
| Technique | Acquisition et consolidation d'un mouvement |
| Functional Training | Développement polyvalent des capacités |
| Conditioning | Développement de la capacité à produire et répéter des efforts |
| Cardio et endurance | Développement des capacités cardiovasculaires |
| Mobilité | Développement et entretien des amplitudes et du contrôle |

Ces familles ne constituent pas une liste de nouveaux modes ou boutons obligatoires dans l'application.

Une même séance peut combiner plusieurs finalités sportives.

Le moteur doit réutiliser les architectures et mécaniques existantes avant d'en introduire de nouvelles.

---

# 8. Liberté de création et de personnalisation

UGEROD doit permettre différents degrés d'autonomie.

## 8.1. Génération automatique — Aujourd'hui

L'utilisateur renseigne son contexte réel.

Le moteur propose une séance adaptée à ses capacités, ses besoins et ses habitudes.

L'utilisateur doit pouvoir accepter la proposition ou la modifier.

## 8.2. Personnalisation d'une proposition

L'utilisateur doit pouvoir notamment :

- Modifier l'orientation de la séance.
- Remplacer un exercice.
- Modifier une prescription.
- Adapter une charge ou une difficulté.
- Retirer ou ajouter un exercice lorsque le contrat du bloc le permet.
- Modifier la structure ou le format lorsque cette évolution est supportée.

La liberté ne doit pas se limiter au remplacement individuel des exercices.

Si l'utilisateur souhaite faire du cardio alors que le moteur recommande du renforcement, il doit pouvoir modifier son intention sportive sans devoir reconstruire manuellement l'intégralité de la séance.

## 8.3. Création et programmation — Ma semaine

L'utilisateur doit pouvoir organiser ses entraînements futurs en fonction de ses disponibilités réelles.

Il peut choisir les jours, les environnements, les durées, les intentions sportives et les contenus souhaités.

Le moteur peut proposer une organisation cohérente ou compléter les informations manquantes.

Ma semaine doit rester facultative.

L'utilisateur qui ne souhaite pas planifier ses entraînements doit continuer à bénéficier d'un accompagnement pertinent dans Aujourd'hui.

## 8.4. Autorité de l'utilisateur

Une recommandation du Coach ne doit pas devenir une obligation.

Si le choix explicite de l'utilisateur est compatible avec les règles de sécurité et de faisabilité, celui-ci doit être respecté.

Le moteur peut signaler une incohérence sportive, expliquer une recommandation ou suggérer une alternative.

Il ne doit pas bloquer un entraînement uniquement parce que l'utilisateur souhaite s'écarter de la stratégie proposée.

Les choix manuels ne doivent pas être modifiés silencieusement.

---

# 9. Prescription et progression sportive

## 9.1. Individualisation des prescriptions

Un même exercice doit pouvoir être utilisé pour différentes finalités sportives.

Le moteur doit adapter notamment :

- La variante du mouvement.
- Le nombre de séries.
- Le nombre de répétitions.
- La charge.
- L'assistance.
- La durée.
- La distance.
- Les temps de récupération.
- L'intensité et l'effort recherchés.
- La densité du travail.
- Les modalités d'exécution.

Exemple indicatif :

| Utilisation des pompes | Prescription possible |
|---|---|
| Débutant | Pompes contre un mur, 2 × 8 |
| Renforcement | Pompes strictes, 3 × 12 |
| Force | Variante plus difficile, séries courtes |
| WOD | Répétitions définies par tour |
| Conditioning | Travail pendant une durée définie |

Ces exemples illustrent la nécessité d'adapter la prescription au stimulus sportif et ne constituent pas des règles universelles de dosage.

## 9.2. Calibration initiale

Lorsque les capacités du sportif sont inconnues, le moteur doit proposer une première prescription raisonnable et exploiter les premières performances pour affiner sa connaissance.

La calibration passive à travers les séances doit être privilégiée.

L'utilisateur ne doit pas être obligé de réaliser une batterie de tests avant de commencer à s'entraîner.

Des évaluations ponctuelles pourront être proposées lorsqu'elles apportent une réelle valeur à la décision sportive.

Le moteur ne doit pas inventer une charge ou une capacité maximale en l'absence de données suffisantes.

## 9.3. Apprentissage à partir du réalisé

Le moteur doit distinguer :

- La prescription proposée.
- La prescription modifiée.
- La performance effectivement réalisée.
- Le contexte d'exécution.
- Le ressenti et l'effort.
- Les difficultés rencontrées.
- Les adaptations réalisées.

Une prescription non exécutée ne constitue pas une preuve de capacité.

Une série sous-maximale réussie ne constitue pas nécessairement une limite maximale de performance.

Les performances doivent être comparées dans des conditions suffisamment similaires.

## 9.4. Progression continue

Le moteur doit être capable de faire évoluer progressivement les entraînements lorsque les observations le justifient.

Les leviers peuvent notamment inclure :

| Domaine | Leviers de progression |
|---|---|
| Musculation | Charge, répétitions, séries, volume |
| Calisthénie | Variante, assistance, difficulté, répétitions |
| Gymnastique | Maîtrise, amplitude, contrôle, progression technique |
| Endurance | Durée, distance, allure, intensité |
| Conditioning | Densité, cadence, répétabilité, récupération |
| Gainage | Durée, difficulté et qualité d'exécution |

La progression ne doit pas être automatique à chaque séance.

Le moteur doit pouvoir développer, maintenir, consolider, recalibrer ou réduire temporairement la sollicitation selon les preuves disponibles.

Il doit également conserver suffisamment d'exercices de référence pour mesurer l'évolution des capacités.

La recherche de variété ne doit pas empêcher la mesure des progrès.

---

# 10. Récupération, régularité et adaptation

UGEROD doit progressivement comprendre la fréquence réelle des entraînements de chaque utilisateur.

Cette fréquence doit être observée et non considérée comme une obligation fixée lors de l'inscription.

Le moteur doit distinguer :

- La fréquence habituelle.
- Les disponibilités futures explicitement renseignées.
- Le volume réellement effectué.
- La tolérance à l'entraînement.
- La fatigue immédiate.
- La fatigue cumulée.
- La fatigue locale.
- Les éventuelles interruptions.

Une fréquence élevée ne constitue pas nécessairement une preuve de fatigue excessive.

Une fréquence faible ne constitue pas nécessairement un manque de motivation.

Une diminution temporaire des performances ne constitue pas automatiquement une perte durable de capacité.

Lorsqu'un utilisateur reprend après une période d'interruption, le moteur doit adapter la reprise sans lui imposer de rattraper les séances non réalisées.

Les règles existantes de récupération devront être qualifiées afin d'éviter notamment le double comptage de certains signaux, les adaptations excessives et les conclusions insuffisamment justifiées.

---

# 11. Modèles et programmes spécifiques

## 11.1. Mes modèles

Un modèle correspond à une séance réutilisable créée, enregistrée ou adaptée par l'utilisateur.

Il doit permettre de retrouver facilement une organisation d'entraînement appréciée.

Les séances réalisées à partir d'un modèle doivent alimenter la connaissance commune du sportif.

## 11.2. Mes programmes

Un programme correspond à un parcours structuré sur plusieurs semaines, pouvant comporter différentes phases, fréquences, séances et objectifs spécifiques.

Deux origines de programmes doivent être possibles :

- Programmes conçus par des coachs et mis à disposition dans l'application.
- Programmes créés directement par les utilisateurs.

Exemples :

- Préparation Hyrox.
- Préparation Spartan Race.
- Progression vers un Muscle-up.
- Développement du 1RM au Back Squat.
- Programme de musculation Push/Pull/Legs.
- Programme personnel de calisthénie.
- Préparation d'une course de 10 kilomètres.

Ces objectifs spécialisés ne nécessitent pas la création d'un moteur sportif indépendant pour chaque discipline ou compétition.

## 11.3. Interaction entre programmes et Coach

Le moteur commun doit pouvoir exploiter les entraînements réellement effectués dans le cadre d'un programme.

Il doit être capable de :

- Comprendre le travail déjà planifié et réalisé.
- Éviter les incohérences avec les séances complémentaires.
- Apprendre des performances.
- Identifier les difficultés.
- Proposer des adaptations lorsqu'elles sont pertinentes.
- Respecter les choix de l'auteur et les prescriptions explicitement conservées.

Aucune adaptation ne doit modifier silencieusement un programme conçu par un coach ou par l'utilisateur.

---

# 12. Parcours utilisateurs de référence

## 12.1. Profil A — Sophie, reprise d'activité physique

Sophie ne pratique actuellement aucun sport.

Lors de son inscription, elle renseigne uniquement son niveau débutant et son souhait de se remettre en forme. Elle peut également indiquer une aspiration de perte de poids.

### Première séance

Sophie est chez elle, dispose de 30 minutes, d'un tapis et d'une chaise stable.

Le moteur propose une séance accessible de renforcement général, composée de mouvements adaptés à ses premières capacités.

Exemples :

- Squats sur chaise.
- Pompes contre un mur.
- Glute Bridge.
- Bird Dog.
- Dead Bug.
- Marche dynamique.

Les résultats montrent que certains mouvements sont faciles, tandis que d'autres sont plus difficiles.

Le moteur commence à adapter ses prescriptions.

### Évolution du parcours

Sophie réalise progressivement des séances à la maison et en extérieur.

Lorsqu'une marche active lui est proposée, elle peut préférer un circuit dynamique.

Le moteur respecte cette modification et l'utilise comme signal de préférence, sans conclure immédiatement à une préférence définitive.

Après plusieurs semaines, le moteur connaît mieux ses capacités, ses habitudes et sa régularité.

Il peut proposer des variantes plus difficiles lorsque les performances le permettent.

Si Sophie interrompt ses entraînements pendant plusieurs semaines, le Coach adapte sa reprise sans imposer de rattrapage.

Si elle rejoint ultérieurement une salle de sport, ses connaissances et son historique restent disponibles.

### Résultat attendu

Sophie doit pouvoir évoluer progressivement d'une personne inactive vers une pratique régulière, sans devoir définir au préalable une discipline sportive ou un programme précis.

## 12.2. Profil B — Julien, sportif régulier

Julien pratique régulièrement le CrossFit, mais ne renseigne pas nécessairement cette discipline lors de son inscription.

Il indique qu'il possède une expérience sportive et souhaite améliorer ses performances.

### Premières séances

Julien réalise une séance en Box, puis une séance à la maison et une séance en salle.

Il peut accepter les propositions du moteur ou modifier leur orientation.

Il réalise notamment des exercices de force, de gymnastique, de renforcement et de conditioning.

Le moteur observe ses performances, sans supposer que son niveau général implique une maîtrise équivalente de tous les mouvements.

### Identification des axes de progression

Après plusieurs séances comparables, le moteur constate que ses performances avec charges progressent, tandis que le tirage au poids du corps reste plus difficile.

Il peut proposer davantage de travail de tirage, de gymnastique et de force relative, tout en conservant une programmation polyvalente.

Julien n'a pas besoin d'activer un programme spécifique pour que le Coach identifie cet axe de progression.

### Liberté utilisateur

Si Julien souhaite remplacer une séance de gymnastique par un WOD ou une séance de musculation, le moteur doit respecter son choix lorsqu'il est réalisable.

La stratégie suivante est réévaluée à partir du travail réellement effectué.

### Objectif spécifique

Julien décide ultérieurement de préparer une Spartan Race.

Il peut alors choisir un programme disponible dans UGEROD ou créer son propre programme.

Le moteur commun accompagne son exécution, apprend de ses performances et adapte les recommandations complémentaires.

### Résultat attendu

Julien doit bénéficier d'une progression sportive continue, capable de s'adapter à ses différents environnements et à l'évolution de ses ambitions, sans perdre la maîtrise de ses entraînements.

## 12.3. Autres profils à couvrir lors de la recette

La qualification devra également couvrir :

- Un pratiquant de musculation orienté hypertrophie.
- Un pratiquant de musculation orienté force.
- Une personne pratiquant principalement des entraînements en extérieur.
- Une personne souhaitant entretenir sa condition physique.
- Un pratiquant de calisthénie.
- Un sportif ayant une pratique mixte et irrégulière.
- Un sportif confronté à une stagnation ou à une période de reprise.

Les parcours décrits constituent des scénarios fonctionnels de référence et non des résultats sportifs garantis.

---

# 13. Architecture fonctionnelle du Coach intelligent

Les évolutions doivent réutiliser les composants et responsabilités déjà présents dans le moteur UGEROD.

| Composante | Responsabilité cible |
|---|---|
| Athlete State | Connaissance du sportif, capacités, historique, tolérance et récupération |
| Sport Knowledge | Connaissances sportives et référentiels qualifiés |
| Program Coach | Stratégie, priorités et organisation longitudinale |
| Session Coach | Intention, sélection, prescriptions et construction des séances |
| C1–C4 | Autorités existantes de génération, simulation et validation |
| Catalogue | Exercices, variantes, matériel, compatibilités et caractéristiques |
| Player | Exécution, prescriptions et enregistrement du réalisé |
| Learning Engine | Qualification des observations et apprentissage sportif |

La boucle fonctionnelle attendue est la suivante :

**Connaissance du sportif → Stratégie sportive → Proposition de séance → Personnalisation utilisateur → Exécution → Résultats → Apprentissage → Nouvelle proposition.**

Cette architecture ne constitue pas une demande de création de nouveaux services ou de nouvelles tables systématiques.

Il convient de réutiliser les contrats, données et fonctions existants, puis de qualifier leur autorité effective dans les différents parcours.

---

# 14. Enseignements de l'audit moteur à intégrer

L'audit réalisé le 9 décembre 2026 confirme la présence de nombreuses briques nécessaires à la vision cible.

Il met également en évidence des limites devant être traitées lors des futures phases de développement.

| Axe | Besoin identifié |
|---|---|
| Profil sportif | Qualifier les interactions entre informations déclarées et capacités observées |
| Référentiels de capacité | Fiabiliser les standards provisoires et leur utilisation |
| Prescription initiale | Différencier davantage les mouvements, stimuli et capacités |
| Calibration | Éviter les prescriptions initiales trop génériques |
| Progression | Permettre l'exploration encadrée de capacités supérieures |
| Charges | Qualifier la proposition autonome d'une augmentation de charge |
| Assistance | Fiabiliser la progression des mouvements assistés |
| Apprentissage | Distinguer capacité démontrée et performance sous-maximale |
| Récupération | Éviter le double comptage des signaux de fatigue |
| Régularité | Distinguer fréquence observée, disponibilité et tolérance |
| Stagnation | Améliorer l'identification des situations de plateau |
| Programmation | Qualifier les transitions et stratégies réellement appliquées |
| Environnements | Élargir les formats sans dégrader les protections existantes |
| Préférences | Exploiter les choix explicites et comportements avec prudence |
| Recette longitudinale | Démontrer la progression des décisions sur plusieurs semaines |

Les résultats d'audit portant sur des fonctions isolées ne doivent pas être assimilés à une qualification complète du parcours utilisateur.

Les simulations comportant des décisions prédéfinies ne constituent pas une preuve de programmation autonome.

Les futures recettes devront démontrer le fonctionnement complet de la chaîne, depuis la génération jusqu'à l'adaptation des prescriptions suivantes.

---

# 15. Intelligence artificielle — Vision future

## 15.1. Positionnement général

L'intelligence artificielle générative constitue une évolution future d'UGEROD.

Elle ne doit pas être nécessaire au fonctionnement du moteur sportif déterministe.

La version sans IA doit déjà être capable de proposer des entraînements pertinents, personnalisés et évolutifs.

L'intégration de l'IA ne doit pas conduire à réserver la qualité sportive, la sécurité, l'apprentissage ou la progression fondamentale aux utilisateurs Premium.

L'IA doit apporter des capacités supplémentaires dont la valeur peut être identifiée et démontrée.

## 15.2. Coach conversationnel contextualisé

Le Coach conversationnel constitue un axe majeur de développement futur et de différenciation Premium.

L'utilisateur doit pouvoir échanger directement avec le Coach dans l'application lorsqu'il rencontre une question, un doute, une difficulté ou une insatisfaction.

Exemples de questions :

- Pourquoi m'as-tu proposé cet exercice ?
- Pourquoi seulement six répétitions ?
- Quelle charge dois-je utiliser ?
- Comment dois-je me positionner ?
- Est-ce que mon amplitude doit être différente ?
- Je trouve cet exercice trop difficile.
- Je trouve ma séance trop facile.
- Pourquoi est-ce que je travaille encore les jambes aujourd'hui ?
- Je préférerais faire un WOD.
- Je ne comprends pas ma prescription.
- Pourquoi est-ce que je ne progresse plus ?
- Comment pourrais-je mieux organiser mes entraînements ?

L'objectif est de réduire les incompréhensions et les frustrations liées à l'utilisation du moteur.

Le Coach doit pouvoir exploiter, lorsque nécessaire et autorisé :

- La fiche de l'exercice concerné.
- La prescription actuelle.
- Les raisons réelles de la décision du moteur.
- Les capacités connues du sportif.
- Son historique.
- Ses préférences.
- Son contexte d'entraînement.
- Les connaissances sportives qualifiées d'UGEROD.

Les réponses doivent être compréhensibles, contextualisées, honnêtes et orientées vers une solution.

Le Coach doit reconnaître lorsqu'une information est inconnue ou insuffisante.

Il ne doit pas inventer de justification sportive lorsqu'il ne dispose pas de la raison réelle d'une décision du moteur.

## 15.3. Passage de la conversation à l'action

La valeur ajoutée du Coach IA ne doit pas se limiter à une réponse textuelle.

Lorsque cela est pertinent, le Coach pourra proposer une action concrète dans l'application.

| Situation | Action envisageable |
|---|---|
| Exercice trop difficile | Proposer une variante adaptée |
| Prescription trop facile | Préparer un ajustement de difficulté |
| Matériel indisponible | Proposer une alternative compatible |
| Format non souhaité | Préparer une autre architecture de séance |
| Difficulté technique | Afficher les consignes et progressions adaptées |
| Incompréhension d'une prescription | Expliquer puis proposer une alternative |
| Stagnation | Proposer une analyse ou une réorientation à évaluer |
| Organisation de semaine inadaptée | Proposer une modification de la programmation |

Les actions doivent être validées par le moteur déterministe et confirmées selon les contrats utilisateur existants.

Le Coach IA ne doit pas modifier silencieusement une séance, un programme, les capacités enregistrées ou l'historique.

## 15.4. Intégration dans l'expérience utilisateur

Le Coach conversationnel ne doit pas nécessairement être limité à une page de discussion indépendante.

Des points d'accès contextuels pourront être étudiés dans :

- Aujourd'hui.
- La fiche exercice.
- L'aperçu d'une séance.
- Le Player.
- Ma semaine.
- Mes programmes.
- L'historique.
- Le suivi de progression.
- Un éventuel espace Mon Coach.

L'expérience devra rester simple et ne pas gêner l'exécution sportive.

## 15.5. Import intelligent de séances externes

L'IA pourra faciliter l'intégration d'entraînements réalisés en dehors d'UGEROD.

Exemple :

Un utilisateur réalise une séance de CrossFit avec son coach dans une Box. Il photographie le tableau de la séance et transmet cette photo à UGEROD.

Le système doit pouvoir :

1. Reconnaître les informations présentes sur le tableau.
2. Identifier les exercices.
3. Comprendre les blocs et mécaniques.
4. Extraire les prescriptions.
5. Rapprocher les mouvements du catalogue.
6. Identifier les informations manquantes ou incertaines.
7. Permettre à l'utilisateur de confirmer et compléter son réalisé.
8. Enregistrer la séance dans son historique.

La prescription photographiée ne doit pas être automatiquement considérée comme une performance réalisée.

Les charges, répétitions, adaptations, tours et résultats personnels doivent être confirmés lorsque ces informations sont nécessaires.

Les séances externes qualifiées doivent alimenter le même moteur d'apprentissage que les séances réalisées directement dans l'application.

Cette fonctionnalité améliore à la fois l'expérience utilisateur et la connaissance sportive du moteur.

## 15.6. Analyse sportive avancée

L'IA pourra également être utilisée pour explorer des situations complexes.

Exemples :

- Analyse approfondie d'une stagnation.
- Recherche de facteurs limitants potentiels.
- Comparaison de différentes stratégies sportives.
- Analyse de la cohérence de plusieurs semaines d'entraînement.
- Identification d'interactions entre fatigue, choix d'exercices et performance.
- Bilans sportifs personnalisés.
- Proposition de méthodes alternatives.

L'intérêt est de pouvoir interpréter des combinaisons d'informations dont les interactions n'ont pas nécessairement été anticipées dans les règles du moteur.

Les conclusions de l'IA doivent rester des analyses ou propositions à confronter aux données et connaissances disponibles.

Une corrélation observée dans l'historique ne constitue pas automatiquement une relation causale démontrée.

## 15.7. Autres évolutions envisageables

À plus long terme, les fonctionnalités suivantes pourront être étudiées :

- Reconnaissance d'exercices à partir de descriptions libres.
- Assistance à la création de programmes.
- Import de séances à partir de notes vocales.
- Analyse technique de mouvements filmés.
- Feedback sur certains éléments visibles de l'exécution.
- Coaching vocal.

Ces fonctionnalités nécessiteront des qualifications spécifiques.

L'analyse vidéo ne devra notamment pas prétendre identifier des capacités, des douleurs ou des défauts qui ne peuvent pas être évalués de manière fiable à partir des informations disponibles.

L'IA ne doit pas établir de diagnostic médical ni se substituer à un professionnel de santé.

---

# 16. Architecture IA et moteur commun

UGEROD doit conserver un moteur sportif unique.

La couche IA doit intervenir en complément du moteur déterministe.

### Responsabilités du moteur déterministe

- Validation des exercices.
- Compatibilité des environnements et du matériel.
- Sécurité et restrictions.
- Contrôle des prescriptions.
- Calcul et exploitation des performances.
- Apprentissage des capacités.
- Récupération.
- Programmation.
- Validation des séances.
- Persistance et protection de l'historique.

### Responsabilités potentielles de l'IA

- Compréhension du langage naturel.
- Interprétation des demandes complexes.
- Dialogue contextualisé.
- Explication des décisions.
- Analyse complémentaire.
- Exploration de stratégies candidates.
- Reconnaissance de contenus externes.
- Proposition d'actions à faire valider par le moteur.

L'intégration doit privilégier des interfaces contrôlées permettant à l'IA d'exploiter les données nécessaires et de soumettre des propositions structurées.

L'IA ne doit pas disposer d'une autorité indépendante lui permettant de contourner les règles du moteur.

Le fonctionnement normal de l'application doit rester possible en cas d'indisponibilité du fournisseur IA.

L'intégration devra également prendre en compte la confidentialité, la minimisation des données transmises, les droits d'accès, les coûts, la latence et la maîtrise des consommations.

---

# 17. Positionnement Free et Premium

La différenciation commerciale envisagée repose sur deux niveaux d'accompagnement.

## UGEROD Free — Un entraînement intelligent

L'utilisateur bénéficie du socle commun :

- Génération personnalisée des séances.
- Création et personnalisation.
- Apprentissage sportif.
- Adaptation des prescriptions.
- Suivi des performances.
- Progression individualisée.
- Prise en compte de la récupération.
- Programmation cohérente.
- Sécurité et faisabilité.

## UGEROD Premium — Un Coach personnel augmenté par l'IA

En complément du socle, l'utilisateur pourrait bénéficier :

- D'un Coach conversationnel contextualisé.
- D'explications personnalisées.
- D'une assistance à la résolution de difficultés.
- D'analyses sportives approfondies.
- De bilans enrichis.
- De propositions stratégiques complémentaires.
- De l'import intelligent de séances externes.
- De fonctionnalités d'assistance et d'analyse avancées.

La promesse Premium ne doit pas simplement être de générer des séances avec une IA.

Elle doit permettre à l'utilisateur de disposer d'un véritable interlocuteur sportif capable de comprendre ses questions, ses doutes et son parcours, puis de l'accompagner vers des solutions concrètes.

Les droits définitifs, les quotas, le modèle économique, les tarifs et les fournisseurs restent à définir.

---

# 18. Démonstration de la valeur ajoutée de l'IA

Avant d'attribuer à l'IA une autorité supplémentaire dans les décisions sportives, il convient de démontrer son intérêt par rapport au moteur déterministe seul.

Une campagne comparative devra confronter :

- Le moteur déterministe.
- Le même moteur enrichi d'une couche IA.

Les deux approches devront être évaluées à partir des mêmes données, du même historique et des mêmes contraintes.

| Critère | Résultat recherché |
|---|---|
| Pertinence sportive | Amélioration réelle des propositions |
| Personnalisation | Exploitation pertinente des informations individuelles |
| Analyse | Meilleure compréhension des difficultés |
| Fiabilité | Absence de conclusions inventées ou injustifiées |
| Sécurité | Respect des mêmes protections |
| Expérience | Réduction des incompréhensions et frustrations |
| Adhésion | Meilleure acceptation des recommandations |
| Coût | Valeur supplémentaire proportionnée aux dépenses |
| Performance technique | Latence acceptable et disponibilité |

Une explication plus longue ou une séance différente ne constitue pas à elle seule une preuve d'amélioration du coaching.

La valeur sportive devra être qualifiée à travers des scénarios contrôlés, une revue par des coachs compétents et, ultérieurement, des expérimentations utilisateurs adaptées.

La valeur conversationnelle et la simplification de l'expérience pourront également constituer des bénéfices Premium indépendants d'une amélioration démontrée de la prescription sportive.

---

# 19. Exigences de recette et de non-régression

Les futures évolutions devront être qualifiées sur plusieurs niveaux.

## Recette fonctionnelle

- Inscription minimale et enrichissement facultatif du profil.
- Génération sans connaissance préalable de la discipline.
- Prise en compte du contexte réel.
- Respect des préférences explicites.
- Création et modification manuelles.
- Continuité entre Aujourd'hui, Ma semaine, modèles et programmes.

## Recette sportive

- Pertinence des exercices.
- Adaptation des prescriptions.
- Cohérence des blocs.
- Équilibre du travail.
- Progression des capacités.
- Respect des contraintes.
- Adaptation à la récupération.
- Conservation des exercices de référence.
- Gestion de la stagnation et de la reprise.

## Recette longitudinale

Des trajectoires de quatre, huit et douze semaines devront notamment être simulées à partir de profils distincts.

Les résultats injectés devront être indépendants des décisions attendues du moteur.

Les scénarios devront couvrir :

- Progression favorable.
- Performance stable.
- Échec ou difficulté.
- Fatigue.
- Modification utilisateur.
- Interruption et reprise.
- Changement d'environnement.
- Changement de matériel.
- Informations insuffisantes.

Le moteur doit calculer ses décisions à partir des événements simulés, sans que les étapes de progression soient prédéterminées par le scénario.

## Recette de non-régression

Toute évolution concernant les environnements, les formats ou les prescriptions devra vérifier :

- La génération des séances historiques.
- Les incompatibilités attendues.
- Les quatre environnements.
- Les contrats des blocs et mécaniques.
- Les modifications et substitutions.
- La compilation et le lancement.
- Le Player.
- La conservation du réalisé.
- L'historique et l'apprentissage.
- Les performances techniques.

Les garanties existantes doivent être conservées avant l'ouverture de nouvelles possibilités.

---

# 20. Priorisation et trajectoire de développement

La présente expression de besoin définit la destination fonctionnelle d'UGEROD.

Elle ne constitue pas une autorisation de développer immédiatement l'ensemble des fonctionnalités décrites.

## Étape 1 — Finalisation du socle actuel

Priorité immédiate :

- Finalisation du catalogue V2.1, V2.2 et V2.3.
- Exploitation cohérente des données du catalogue.
- Finalisation des raccordements moteur engagés.
- Finalisation d'Aujourd'hui et Ma semaine.
- Consolidation du Player et de l'historique.
- Finalisation des interfaces UX/UI engagées.
- Finalisation des routines.
- Finalisation des modèles.
- Finalisation des programmes personnels.
- Recette transverse et non-régression.

## Étape 2 — Coach intelligent

Reprise du ticket #55 après stabilisation du socle et validation du Product Owner.

Les évolutions devront couvrir progressivement :

- La connaissance multidimensionnelle du sportif.
- La qualification des prescriptions.
- L'apprentissage et la progression.
- La récupération et la tolérance.
- La programmation adaptative.
- L'exploitation des préférences et habitudes.
- L'élargissement maîtrisé des architectures de séance.
- La restitution des décisions dans l'expérience utilisateur.
- La qualification sportive et longitudinale.

## Étape 3 — Coach IA Premium

Après consolidation de l'application et qualification du moteur intelligent :

- Cadrage de l'intégration IA.
- Coach conversationnel contextualisé.
- Explication et résolution des insatisfactions.
- Import intelligent de séances externes.
- Analyses et bilans enrichis.
- Expérimentation de stratégies complémentaires.
- Qualification de la valeur ajoutée.
- Définition du modèle économique Premium.

Les fonctionnalités d'analyse vidéo, de coaching vocal et les autres extensions avancées restent des évolutions ultérieures à arbitrer.

---

# 21. Rattachement aux tickets existants

| Ticket | Responsabilité |
|---|---|
| #55 | Vision et développement du Coach intelligent, apprentissage, programmation et IA future |
| #48 | Catalogue, connaissances des exercices et exploitation des données |
| #57 | Prescriptions et cohérence sportive |
| #58 | Sport Knowledge et reconnaissance complexe |
| #29 | Création et programmation dans Ma semaine |
| #33 | Cohérence des budgets et durées |
| #42 | Contrats communs du moteur |
| #43 | Apprentissage technique et Skill |
| #38 | Recette transverse |
| #3 | Player et historique |
| #45 | Sélection et remplacement des exercices |
| #46 | Adaptations au contexte du jour |
| #49 | Modèles de séances |
| #52 | Routines |
| #54 | Programmes personnels et futurs programmes de coachs |

Cette expression de besoin doit enrichir les tickets existants sans entraîner la création systématique de nouveaux tickets, la réouverture de développements terminés ou la duplication des responsabilités.

---

# 22. Conclusion

UGEROD doit devenir une application capable de proposer un accompagnement sportif intelligent sans imposer à l'utilisateur de connaître les méthodes d'entraînement, de définir précisément sa discipline ou de suivre un programme spécifique.

L'application doit apprendre à connaître le sportif, comprendre ses capacités, respecter ses préférences et adapter ses recommandations au fil du temps.

Elle doit être suffisamment souple pour accompagner l'évolution de ses pratiques, tout en préservant la cohérence, la sécurité et la qualité sportive des entraînements.

Son moteur déterministe constitue le socle propriétaire de cette intelligence.

L'intégration future d'une couche IA permettra d'enrichir cette intelligence par la conversation, la compréhension des besoins, l'analyse approfondie, l'interprétation de contenus externes et la résolution des difficultés rencontrées par les utilisateurs.

**L'ambition d'UGEROD est de proposer un Coach qui évolue avec son utilisateur, plutôt qu'un programme auquel l'utilisateur doit constamment s'adapter.**

La priorité reste de terminer les développements engagés, de consolider l'application existante et de démontrer la qualité du moteur avant d'engager ces évolutions futures.


---

# 23. Doctrine de décision sportive — approfondissement métier

**Addendum V1.1 — 10 décembre 2026.** Inscription validée par le Product Owner (« ok et bien on peut completer »). Cet addendum précise les §5, 7, 9, 10, 13, 14 et 19 ainsi que les volets E, H, I, J et K du #55. Il ne crée ni moteur parallèle, ni chantier supplémentaire, ni autorisation de développement. Les arbitrages précédents, la liberté de l'utilisateur, les protections C1–C4, la segmentation commerciale non figée et la priorité de finalisation du socle restent inchangés.

**Source métier :** [Webinaire « Comment passer un cap en CrossFit sans s'entraîner toujours plus ? »](https://www.youtube.com/live/Ryn3l8ef_QM), transcription fournie par Ugo le 10/12/2026. Passages utiles : 10:29–13:42 (transfert force/haltérophilie), 21:44–29:32 (structure, stimulus et mesure), 30:54–37:14 (priorité, preuves, ajustement), 38:46–49:09 (dose, récupération et surcharge), 59:52–1:01:35 (adaptation après séance externe, stratégie WOD et chrono). Retour d'expérience et présentation commerciale, non validation scientifique. Les relations de transfert et méthodes devront être qualifiées par les sources et la revue sportive indépendante prévues au #55 §K.

## 23.1. Exigences indispensables à la qualification du futur Coach

Ces exigences complètent les contrats existants : « indispensable » signifie nécessaire à la qualité de la cible, pas à la livraison immédiate ni nécessairement à un développement nouveau. L'audit doit d'abord établir ce qui existe, son autorité réelle, ses consommateurs et les écarts démontrés.

### A — Choisir une intervention pertinente, pas uniquement un point faible

Distinguer aspiration, objectif, capacité cible, écart observé, hypothèse de facteur limitant, intervention et mesure de résultat. Un point faible n'est pas forcément prioritaire ; le mouvement cible n'est pas forcément le meilleur moyen de développer son prérequis. Le moteur doit exploiter les relations entre capacités, prérequis, exercices et transfert, avec contexte, provenance, confiance et limites. Réutiliser Skill Paths, Capability Model, Limiting Factor, Goal Gap, Opportunity et Sport Knowledge avant toute nouvelle structure. Ne pas confondre relation plausible et causalité démontrée ; une capacité inconnue n'est pas une faiblesse. Si les preuves sont insuffisantes, conserver une stratégie prudente ou demander une observation ciblée seulement si elle change la décision.

Exemple : un Snatch limité par la force pourrait bénéficier de squats/tirages plutôt que d'un supplément de Snatch ; un Pistol pourrait être limité par la force unilatérale, l'équilibre ou la mobilité. Les interventions sont des hypothèses à qualifier, pas des équivalences automatiques entre exercices.

### B — Donner une autorité effective aux priorités

Distinguer développement, consolidation, maintien, récupération, évaluation et report temporaire des qualités secondaires, en réutilisant les intentions existantes (pas de nouvelle taxonomie imposée). La priorité doit influencer réellement la sélection, la fréquence d'exposition, la dose, l'ordre des blocs et l'allocation du temps. Lorsque temps ou récupération deviennent limitants, arbitrer le travail secondaire plutôt que réduire mécaniquement toutes les doses ; préserver les priorités compatibles avec la sécurité et le choix explicite de l'utilisateur. Maintenir les acquis selon une dose à qualifier, pas une pondération ou un quota universel.

Une spécialisation forte peut être utile à un sportif bloqué sur un objectif précis ; la remise en forme, l'entretien et les objectifs généralistes peuvent nécessiter plusieurs qualités complémentaires simultanément. Ne pas imposer une priorité unique ou un cycle visible à tous. Respecter les programmes personnels et les séances choisies ; aucune réécriture silencieuse.

### C — Choisir et conserver un levier de surcharge

Pour chaque intervention pertinente, le Coach doit savoir ce qu'il cherche à faire évoluer, pourquoi, quelles preuves permettent la progression et quand maintenir, consolider, alléger ou changer de levier. Leviers possibles : charge, reps, séries, assistance, variante, amplitude, contrôle, tempo, durée, distance, allure, densité ou repos, selon stimulus et contexte. Préserver des références suffisamment comparables et éviter les modifications simultanées inutiles qui rendent l'interprétation impossible. Des changements coordonnés peuvent être nécessaires (ex. charge et reps lors d'une transition de phase) ; aucune règle « une variable exclusivement » ni hausse hebdomadaire automatique. Ne pas assimiler davantage de volume-charge, moins de repos ou un effort supérieur à une amélioration universelle. Raccorder aux prescriptions, capacités répétables, maîtrise et garde-fous existants (#57 et #55 E).

### D — Évaluer l'intervention avant de changer de stratégie

Avant de qualifier un plateau, examiner comparabilité, maturité/fraîcheur des preuves, assiduité, exposition spécifique, effort et dose, récupération, technique observable et transfert vers la cible. Une seule baisse, une absence ou une performance non comparable ne prouve pas une stagnation. Distinguer réponse insuffisante malgré travail adéquat, disponibilité insuffisante, stimulus insuffisant, fatigue et mesure insuffisante. Le bilan doit pouvoir justifier poursuite, consolidation, allègement, réallocation, recalibration ou changement de stratégie. Apprendre non seulement des performances, mais aussi de l'efficacité apparente de l'intervention, sans attribuer une causalité certaine à une corrélation. Conserver les preuves, hypothèses et raisons de transition ; utiliser le calendrier pour organiser les revues, pas pour garantir une progression ou imposer une transition.

### E — Optimiser les ressources disponibles avant d'ajouter du volume

Partir du planning réaliste et des séances externes réellement réalisées. Chercher à réorganiser les créneaux, intégrer le travail prioritaire dans les séances compatibles et ajuster les sollicitations secondaires avant de recommander un complément. Une augmentation de fréquence ou de volume reste possible si justifiée, acceptée, faisable et compatible avec la récupération ; le volume peut être un facteur limitant. Ne pas imposer de dette, d'activité quotidienne, de minimum de jours de repos fixe ni modifier le contenu d'un cours de Box imposé. Ma semaine reste facultative ; le Coach s'adapte aussi dans Aujourd'hui. Les actuals externes qualifiés alimentent le même historique et les mêmes décisions, sans double comptage ni déduction de stimulus à partir de la durée seule. Réutiliser Program Coach, Weekly Budget, Recovery State et Rolling Stimulus.

### F — Distinguer stimulus, stratégie d'exécution et résultat

Séparer mécanique/format, intention sportive, dose et effort attendus, stratégie d'exécution éventuelle, résultat brut, contexte et appréciation du stimulus obtenu. Un AMRAP n'est pas nécessairement un test maximal ; une séance technique ou de développement peut être pertinente avec un score inférieur. Le Player doit restituer l'intention utile sans complexifier l'exécution ; le debrief doit utiliser uniquement des preuves disponibles (ex. splits réellement mesurés). Ne pas qualifier une réussite technique, une intensité ou une régularité sans observation correspondante. Conserver les données brutes, les fenêtres de chronométrage contrôlées et les contrats de comparabilité. Auditer la transmission de Session Intent jusqu'à la prescription finale, au Player et à l'apprentissage, sans créer de mécanique concurrente.

### G — Prendre en compte la qualité technique sans prétendre observer l'inobservable

La progression peut inclure amplitude, contrôle, respect d'un standard, maîtrise et effort comparable, même sans hausse de charge ou de score. Distinguer auto-déclaration, feedback technique, observation mesurée et inconnu. Exploiter les micro-feedbacks Skill et les informations existantes ; une question supplémentaire n'est utile que si elle change une décision (nouvelle variante, difficulté, échec, progression). Aucune note technique inventée, aucune collecte systématique à chaque série, aucun diagnostic médical. La vidéo automatisée n'est pas un prérequis.

## 23.2. Compléments à valeur potentielle, non bloquants

| Sujet | Périmètre et conditions |
|---|---|
| Réponse individuelle aux méthodes | Étudier à long terme la réponse observée à différentes stratégies, doses et fréquences, avec preuves comparables et prise en compte des facteurs confondants. Pas de profil figé « volume » ou « intensité », pas d'expérimentation risquée ou de causalité déduite d'un seul cycle. |
| Stratégie WOD personnalisée | Conseils de pacing, fractionnement et transitions à partir de capacités répétables, mécanique, effort attendu et fatigue ; un max de répétitions seul ne suffit pas. S'abstenir si données insuffisantes. Préserver liberté et invariants du Player ; aucun algorithme chiffré validé. |
| Routines ciblées | Recommander les routines existantes de mobilité, gainage ou renforcement lorsqu'un besoin documenté et le contexte le justifient. Raccord futur #52 / #55, sans prescription de rééducation ni ajout automatique de charge. |
| Pédagogie contextualisée | Expliquer brièvement ce qui est travaillé, pourquoi et comment constater le progrès. Réutiliser Progression, debrief, Pourquoi ? et futur Coach conversationnel ; pas de cursus imposé. |
| Chronomètre autonome | Confort utilisateur à étudier ultérieurement, sans priorité nouvelle ni dépendance au Coach. |
| Vidéo, sommeil, nutrition | Conserver les périmètres et arbitrages existants ; aucune activation ou extension immédiate à partir du webinaire. |

## 23.3. Scénarios complémentaires de qualification

Intégrer aux trajectoires 4/8/12 semaines déjà prévues, avec résultats indépendants des prescriptions. Ces cas illustrent les comportements attendus, non des seuils sportifs validés.

| Scénario | Preuve attendue |
|---|---|
| Objectif technique, prérequis limitant confirmé ou seulement supposé | L'intervention distingue les deux cas, expose la raison et mesure à la fois le prérequis et le transfert vers l'objectif ; une information manquante ne devient pas un diagnostic certain. |
| Sportif généraliste vs sportif bloqué sur un mouvement | Programmations différenciées ; pas de spécialisation forcée pour le premier, continuité suffisante pour le second. |
| Disponibilité réduite de quatre à deux créneaux, puis séance externe imposée | Arbitrage explicable des priorités, entretien quand faisable, prise en compte du réalisé, aucun rattrapage forcé ; choix et contraintes respectés. |
| Même mouvement avec objectif force vs capacité de répétition | Levier, référence, prescription et progression cohérents ; évolution conditionnée aux preuves et à la récupération, pas uniquement au calendrier. |
| Plateau avec régularité faible vs plateau malgré exposition suffisante vs baisse avec fatigue | Actions différenciées et justifiées, aucune augmentation ou rotation automatique ; insuffisance de preuves explicite. |
| Pré-requis amélioré sans progrès du mouvement cible | Le Coach examine le transfert et la spécificité avant de poursuivre ou changer d'intervention ; aucun succès proclamé sur le seul progrès indirect. |
| WOD de développement/technique vs WOD de performance | Intention transmise au Player et à l'interprétation ; résultats bruts intacts et comparabilité qualifiée. |
| Même charge/reps, qualité améliorée déclarée ou inconnue | Différencier preuve déclarée et absence de mesure ; aucune maîtrise ou qualité technique inventée. |

## 23.4. Rattachement et limites de réalisation

- #55 reste le suivi unique de ces exigences et de leur qualification, avec les phases 01–07 existantes. A/B/D/E relèvent principalement de la stratégie longitudinale (phase 04), C/G des prescriptions et de l'apprentissage (phases 01–02), la récupération de la phase 03, F de l'articulation stratégie–prescription–Player et de la recette ; raccords précis à confirmer lors de l'audit.
- Réutiliser #48/#58 pour les connaissances et relations qualifiées, #57 pour les prescriptions, #43 pour Skill/feedback, #3 pour Player/historique, #33 pour budgets, #52 pour routines, #54 pour programmes et #38 pour recette. Aucun de ces tickets n'est rouvert ou repriorisé par l'addendum.
- Avant GO : matrice existant / écart / autorité / preuve / action, référentiel sportif sourcé, revue indépendante, simulations et pilote prévus au #55. Une règle de coaching issue d'un témoignage ne devient pas une hard rule. Pas de seuil, nombre d'expositions, dose d'entretien, durée de cycle, pondération, tarif ou droit nouveau.
- Ne pas reproduire le questionnaire obligatoire de 15 minutes, les cycles/deloads fixes, deux jours de repos imposés, une seule priorité obligatoire, l'activité quotidienne, la saisie RPE systématique, la formation obligatoire ni les programmes de réhabilitation.
- Priorité inchangée : finaliser le catalogue et les parcours du socle, puis engager #55 uniquement sur GO explicite. L'IA demeure différée et ne constitue pas un prérequis à la qualité sportive.

**Principe directeur :** identifier ce qui aurait le plus de valeur à développer maintenant, le travailler suffisamment longtemps, entretenir les acquis pertinents et vérifier si l'intervention fonctionne, dans le respect de la sécurité, des preuves et de la liberté de l'utilisateur.

---

# 24. Personnalisation locale et boucle d'apprentissage — arbitrage du 17/12/2026

**Statut : expression de besoin V1.2, inscription approuvée par Ugo le 17/12/2026 ; à qualifier lors de la reprise du chantier moteur #55.** La finalisation du socle et les recettes déjà engagées restent prioritaires. Aucun GO développement, migration, activation, déploiement ou nouvelle règle chiffrée. Ce complément précise §2, §4, §7–9, §13 et §19 ; il prévaut pour la cible future sur toute interprétation imposant une re-optimisation automatique de la séance après chaque remplacement. Il ne modifie pas en soi le contrat P4 livré ni les protections d'exécution.

## 24.1. Besoin et responsabilités

Le Coach construit une proposition à partir des aspirations, capacités connues et incertaines, historique, récupération, énergie, objectif et zones prioritaires du jour, durée, lieu, terrain, matériel et contraintes physiques/environnementales. La génération recherche une séance pertinente et faisable, y compris au niveau de la complémentarité des blocs Skill/WOD. Une spécialisation musculaire, un mouvement commun aux blocs ou une compétence avancée sans historique ne constituent pas en eux-mêmes une incohérence : distinguer choix sportif intentionnel, profil déclaré, preuve de maîtrise et dose estimée.

**Le Coach propose, l'utilisateur décide, le Player exécute, le moteur apprend du réel.** La personnalisation volontaire d'une proposition n'est pas une nouvelle génération automatique. L'utilisateur doit pouvoir modifier un ou plusieurs exercices, faciliter ou complexifier la séance ou choisir un mouvement différent, sans que le moteur cherche systématiquement à retrouver le stimulus ou la difficulté initiaux. Pas de quota arbitraire de remplacements. La modification globale du format, du contexte ou de l'architecture demeure une action explicite distincte. Préserver la simplicité UX ; aucune justification de choix obligatoire.

## 24.2. Sélection et contraintes : découverte distincte de l'application

- Présenter les recommandations du Coach, puis les progressions/régressions/équivalences qualifiées, et l'accès à d'autres mouvements du catalogue officiellement sélectionnable. Ne pas inventer une relation d'équivalence ou une difficulté individuelle inconnue ; un mouvement d'une autre famille est un choix libre. Ne pas imposer une voie technique unique : distinguer changement volontaire de cible/curriculum et travail Skill libre, sans falsifier la progression acquise (#43).
- La disponibilité du matériel, une estimation de difficulté ou un écart au stimulus recommandé ne doivent pas masquer systématiquement les alternatives. Montrer les conditions concrètes de réalisation et une action pour les résoudre : ex. mur dégagé, box/banc/support stable adapté, matériel supplémentaire confirmé pour cette séance, variante effectivement qualifiée avec un autre équipement. Ne pas supposer qu'un lieu fournit du matériel, qu'une chaise quelconque convient ou qu'un haltère remplace toujours un kettlebell. Ne pas ajouter silencieusement à l'inventaire permanent. Les portes de qualification catalogue restent distinctes (#48/#68).
- Distinguer conseil (préférence, fatigue/charge estimée, choix moins optimal), condition vérifiable (matériel, unité, environnement, protocole) et contrainte impérative toujours applicable (contre-indication physique/environnementale, matériel indispensable absent, impossibilité d'exécuter le protocole, intégrité des résultats/protections de reprise). Une option conditionnelle peut être découverte sans être présentée comme déjà réalisable ; l'application confirme les conditions nécessaires. Ne jamais rendre exécutable un exercice réellement incompatible ni contourner les protections via un fallback.
- Si aucune variante du mouvement n'est applicable, permettre la recherche libre d'un autre exercice éligible ; expliquer une impossibilité réelle avec cause et action concrète. Ne pas promettre artificiellement une alternative de chaque niveau. Pas de second catalogue ou moteur de Swap. Éviter la validation coûteuse de compositions entières pour la seule découverte.

## 24.3. Contrat de mutation locale et prescription

Lorsque le nouvel exercice supporte la prescription courante (unités, portée et sémantique du protocole), conserver par défaut la dose et la structure : répétitions/durée, tours, séries, récupération, ordre, autres mouvements et blocs, mécanique et paramètres. Choisir volontairement plus facile ou plus difficile est précisément un levier de modulation ; ne pas annuler le choix par une compensation automatique de difficulté. Actualiser les estimations de temps, volume et stimulus et signaler un écart utile sans modifier la dose à l'insu de l'utilisateur. Si un dépassement estimé est possible, distinguer cette incertitude du temps maximal déclaré et du chrono fixe ; proposer un plafond/ajustement autorisé ou une modification explicite du contexte, jamais une extension implicite.

Si une donnée n'est pas transférable (reps → secondes/mètres, portée total/par côté, charge/assistance, comptages spécialisés, rôle technique), proposer la seule adaptation locale nécessaire via les autorités C2/C3/C4, ou demander la précision indispensable. Aucune conversion arbitraire d'unités ni transfert de charge/capacité entre mouvements non comparables. L'utilisateur peut ajuster volontairement la dose. Si la mécanique est réellement incompatible, proposer une autre substitution ou une modification explicite de mécanique, sans régénération silencieuse. Préserver occurrences réalisées, chrono, protections de séance commencée, effet différé, Undo, concurrence/idempotence, historique et reprise existants.

Le changement volontaire de mécanique reste une action distincte : le compilateur peut rechercher des paramètres et des compositions pertinentes comme étudié le 16/12, avec préservation des choix manuels, validation commune et explicitation des changements. Les marges de durée/volume discutées (3–4 min ou 3–5 reps selon contexte) restent des hypothèses à qualifier, pas des droits de dépassement ni des seuils adoptés. Aucune interdiction générale du cumul musculaire, de l'isométrie ou des exercices techniques.

## 24.4. Exécution, bilan et apprentissage

Réutiliser les données existantes pour distinguer (1) proposition initiale et contexte, (2) choix volontaire et prescription finale, (3) réel par occurrence/exercice et conditions, (4) effort/tolérance/échec ou absence de données, (5) interprétation et décisions suivantes. Un changement avant séance, un exercice non exécuté ou une sélection annulée ne prouve pas une capacité. Une réussite sous-maximale ne prouve pas un maximum ; un ressenti global ne localise pas à lui seul la difficulté. Une préférence ponctuelle (matériel, fatigue, envie, inconfort) n'est pas un rejet durable d'un exercice. Aucune réécriture silencieuse des préférences déclarées ni des historiques, aucun double comptage. Le bilan reste simple : exploiter les informations déjà enregistrées, éventuellement une question ciblée et facultative si elle apporte une valeur réelle. Distinguer préférence, difficulté du mouvement, dose cumulée, contexte et maîtrise technique.

Lors d'une génération future, exploiter des observations pertinentes et comparables, avec incertitude, fraîcheur et contexte. Ex. une variante plus difficile réussie sur un circuit court peut être recommandée dans un contexte comparable ; une variante plus facile volontairement choisie sur un volume supérieur ne prouve pas une régression générale. Aucune progression/régression automatique systématique à partir du seul Swap ; le Coach conserve le choix des leviers, de la dose et des références sportives déjà prévus. La connaissance s'enrichit au fil des séances plutôt que d'imposer un test ou une régénération à chaque choix.

## 24.5. État de qualification — constats et limites

La vision globale existe déjà (§13). Observations techniques DEV en lecture seule des 16–17/12/2026, à reproduire sur la version de reprise ; les cas seront reproduits avec fixtures synthétiques sans données personnelles.

| Capacité | Existant / preuve | Écart à qualifier |
|---|---|---|
| Génération cohérente | C1–C4, contrats Skill/WOD, gate et budget de patterns | Le budget transversal `pattern_budget_shadow` est en observation sur le cas audité et ne porte pas la composition finale adaptée ; une répétition Skill/WOD non explicitée a passé le gate. Distinguer redondance accidentelle et spécialisation volontaire. Revoir aussi la projection de distance/temps des mouvements techniques en cas de preuve faible. |
| Découverte du Swap | Graphe `exercise_variants`, prévisualisation, sélection explicite, pagination, Undo | Rejeu de 12 directions sur 4 occurrences Pike/Handstand : 11 refus, un disponible ; certaines variantes présentes sont rejetées avant compilation (`candidates_tested: 0`), d'autres après. `c4_non_wod_swap_candidate_v3` limite le Skill au parcours ; `c4_wod_swap_candidate_v3` peut arrêter sur échec des variantes directes. `c4_wod_swap_candidate_v3_base` filtre via C2, environnement, fatigue, puis compile/valide. Distinguer motifs justifiés, estimations, qualification et absence de fallback libre. |
| Mutation locale | `c4_wod_swap_candidate_v3_base` appelle prepare/finalize ; protections de conservation pour certains contrats | Vérifier le périmètre réellement modifié (dose de la station, tours et autres stations) avant/après, notamment avant départ ; ne pas assimiler conservation des actuals à conservation de toute la prescription. |
| Historique et bilan | `workout_session_swap_history`, `selection_provenance`, prescriptions et actuals dans `workout_session_exercises` / `exercise_logs`, RPE/ressenti dans `workout_sessions`, `complete_workout_session_v3` | Présence des briques confirmée, parité proposition/choix/réalisé/Undo et transmission complète aux consommateurs non démontrées dans ce cadrage. |
| Apprentissage | `user_exercise_capabilities`, `apply_capability_observation`, `progression_session_learning_snapshot_v1`, préférences/contextes et départage C4 | `get_user_exercise_preference_evidence_v1` compte les réalisations selon provenance mais retourne `automatic_state_derivation_enabled=false` (`PM_THRESHOLD_NOT_CONFIGURED`); le profil de départage lit les préférences enregistrées. Cela ne démontre ni l'absence de tout apprentissage de capacité, ni que les choix répétés influencent déjà la génération suivante. Qualifier cette boucle, sans activer de seuil arbitraire. |

L'audit distinct des changements de mécanique a relevé 46 refus sur 102 alternatives pour six séances (29 liés à l'enveloppe estimée) ; des essais de composition alternative ont réussi. Il s'agit d'un échantillon, non d'un taux global. Ne pas confondre recherche de faisabilité d'une nouvelle mécanique avec le contrat conservateur d'un Swap local.

## 24.6. Scénarios de recette et reprise

À intégrer à #38 et aux trajectoires #55, après GO explicite :
- Même unité, plus facile/équivalent/plus difficile : cible choisie exacte, dose et autres stations inchangées, estimation actualisée ; sortie libre vers une autre famille, aucun changement non consenti.
- Unité ou latéralité différente, charge/assistance non transférable : seule adaptation nécessaire visible avant confirmation ; contrôles temps/protocole et contraintes réelles.
- Variante conditionnée à un support/matériel non déclaré : découverte, confirmation de disponibilité ponctuelle ou alternative, aucun équipement inventé ; environnement interdisant le mouvement et restriction physique non contournés.
- Variantes épuisées : accès au catalogue sélectionnable, cause et résolution pour les refus réels, respect des portes de qualification ; pas de fausse alternative.
- Changement de mécanique suivi d'un Swap ; quatre environnements, Aujourd'hui/Ma semaine, Skill libre/guidé, séquence de Player, occurrences différées, annulation et performances protégées, historique sans double comptage.
- Trajectoire indépendante de plusieurs séances : variante plus difficile volontairement choisie puis réellement réussie, variante plus facile sur volume différent, choix annulé/non réalisé, ressenti global et preuve par exercice ; vérifier résultat enregistré puis génération suivante et explicabilité du levier. Ne pas déclarer une progression ou une préférence acquise sans preuve suffisante.
- Répliquer les cas de génération automatique incohérente (Chipper isométrique continu, projection Handstand, transitions EMOM, unités/tempo/latéralité, HIIT et progressions), sans introduire de plafonds universels ni contourner les contraintes confirmées ; distinguer ces corrections de la liberté manuelle.

**Rattachement :** #55 (pilotage futur, phases 01–02 apprentissage et prescription, 02–04 Session Coach/stratégie), #42 (autorité de mutation partagée), #57 (dose / adaptation locale), #33 (temps / estimation), #43 (Skill), #45 (sélecteur), #48 (référentiel), #68 (matériel), #38 (recette). Réutiliser les contrats Player/historique existants ; aucune ouverture de périmètre avancé #58/IA ni changement des priorités actuelles. Première action au GO moteur : matrice existant / preuves / écarts / autorités / actions, fixtures indépendantes, qualification des refus et préservation de la dose ; décider les adaptations minimales avant tout développement.
