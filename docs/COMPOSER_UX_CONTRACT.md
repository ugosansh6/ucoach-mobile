# Composer avec UGEROD — UX/UI contract

## Liberté de composition dans Ma semaine

Le brouillon `COMPOSER_FREE_SELECTION_V1` conserve les mouvements choisis et leur ordre dans le Skill libre, le renforcement et l’échauffement. Le moteur peut signaler une durée ou une sollicitation élevée. Les vérifications de compatibilité physique, de matériel et de protocole s’appliquent à l’aperçu, au Jour J et aux remplacements. Le Skill guidé, le WOD et le cardio utilisent leurs autorités propres.

Le Player exécute la prescription `COMPOSER_FREE_SERIES_V1` mouvement par mouvement. Pour chaque remplacement, la dose de l’alternative est calculée avant confirmation. L’annulation restitue la dose et la provenance sauvegardées. Une station protégée reste liée au travail enregistré ou à la saisie en cours. Les contrôles et les étapes de validation sont consignés dans le [dossier de recette du lot 1](audits/COMPOSER-LOT1-RECETTE.md).

## Cadre d'entraînement — arbitrage validé du 26/11/2026

Étape 0 uniquement : titre Bebas Neue, durée sous forme de molette à valeurs existantes (20/30/45/60/75/90, gestes horizontaux et +/-) ; chiffre sélectionné kaki pour 20/30, neutre pour 45/60, orange pour 75/90 via les tokens du thème ; quatre cartes photographiques Maison/Box/Salle/Extérieur, sélection contrastée, aucune coche décorative. Les images choisies par Ugo sont embarquées localement (JPEG, PNG ou WebP) ; provenance et fichiers actifs dans `assets/composer-environments/README.md`. Manrope pour libellés et actions, thème commun. Section « Choisir mon matériel » intégrée à la page, sans modale : bouton compact « Modifier mon matériel » immédiatement sous le titre, avec petite photo locale (4:3), ouvre la gestion existante du profil, seule interface pour modifier l'inventaire. Puis raccourcis Poids du corps et Tout mon matériel, sous-titre « Matériel retenu pour la séance » et compteur sélectionnés/total. Grille complète de trois colonnes alignées, largeur égale et hauteur minimale commune, dernière ligne non étirée ; tous les noms et détails de charge/quantité restent lisibles, hauteur de ligne extensible si nécessaire. Aucun défilement horizontal ; simple pression pour sélectionner (kaki) ou désélectionner (neutre), sans ×, +, déplacement ni suppression de pastille. Chargement distinct ; si aucun matériel enregistré, Tout mon matériel désactivé. Mêmes opérations de sélection et de persistance qu'auparavant. CTA Continuer fixe en bas.

Extérieur : deux bottom sheets pour les lieux et surfaces exacts du référentiel existant ; pas d'ajout ni d'option vide. Choix obligatoires avant Continuer ; si une seule surface est dérivée, elle est renseignée sans sélection supplémentaire. Si le lieu change, conserver la surface uniquement lorsqu'elle est compatible ; ne jamais inventer une surface. Ne pas exposer de nouveau le lieu historique non sélectionnable. Course : garder la possibilité explicite sans course, notamment sur piste (réglage discret, ne pas écraser un choix explicite antérieur). Le matériel n'est pas déduit du lieu. Aucun ajout de spécificités facultatives à ce stade, aucun nouveau comportement moteur. Le lot d'adaptation environnementale reste à faire dans #29.


## Récapitulatif / validation de séance — décision du 25 novembre 2026

Après validation par Ugo de la proposition graphique, l'étape finale de Ma semaine présente la séance comme un entraînement, non comme un rapport technique. Résumé contrasté (format réel, lieu, zones, orientation/cible et durées), blocs ouverts sur le fond de page séparés par un trait fin, traitement visuel distinct pour le WOD et sa mécanique, lignes d'exercices avec vignette réelle ou emplacement neutre, nom et prescription. Les actions de modification restent accessibles et « Valider ma séance » est fixe en bas de l'écran, hors du défilement. Les deux thèmes conservent les tokens existants ; aucun changement global du dashboard ni de Ma semaine.

Supprimer les textes de remplissage, répétitions, rappels d'arbitrages et pictogrammes purement décoratifs. Conserver les informations nécessaires : durée prévue distincte de l'estimation, protocole Tabata/WOD, charge ou résistance disponible, dosage réel, indication concise d'ajustements possibles le jour J, avertissements pertinents, refus, calcul en cours et états périmés. Un simple dépassement de durée reste non bloquant ; ne pas confondre cette propriété avec une autorisation de valider une prescription invalide.

Conserver sans modification la construction du brouillon, la sélection et l'ordre des blocs, les producteurs, les actions de modification/rétablissement/annulation, les champs éditables, les contrôles d'aperçu et d'enregistrement et le flux de retour à Ma semaine. Aucun dosage ni mécanisme de coaching nouveau. Les données réelles alimentent les valeurs ; les exemples de la maquette ne deviennent pas des prescriptions. Le contrôle de rédaction défini dans AGENTS.md s'applique à toute future revue d'interface.

## Mouvements : synthèse et blocs — décision du 24 novembre 2026

La page Mouvements présente trois cartes horizontales avec une icône et la valeur : durée totale, lieu et orientation courte (par exemple « 60 min », « Salle », « Force »). Aucun libellé visible « Durée / Lieu / Objectif » n'est ajouté ; les noms accessibles conservent le sens pour les lecteurs d'écran. Après la précision d'Ugo du même jour, les zones privilégiées sont regroupées dans un quatrième bloc du résumé, sous les trois cartes, plutôt qu'en pastilles isolées. Une cible technique explicite reste visible.

Les blocs sont de grands onglets avec leur nom et leurs minutes, dans l'ordre de la composition. Ils remplacent les petites pastilles ; le titre de page ne répète plus le nom du bloc et son budget. Le bandeau Strength garde les états calcul/périmé/erreur et les incompatibilités utiles ; il ne répète pas une durée déjà compatible. Le lien « Ajuster les blocs et leurs durées » est retiré de Mouvements sur demande explicite : l'étape Structure et son éditeur intégré restent présents dans le parcours.

Les cartes d'exercices retenus n'affichent plus de grosse coche ni la famille et le matériel dans leur vue repliée. Une vignette utilise l'image existante si disponible, avec un emplacement neutre si l'image manque ou échoue. Le nom reste lisible sans troncature et le dosage disponible est présenté sous forme courte, par exemple « 3 séries × 5 reps · repos 75 s ». Charge et résistance sont conservées dans les détails, avec matériel, consignes et actions explicites Remplacer/Retirer. L'ouverture des détails n'affecte pas la sélection ; les actions utilisent les méthodes de sélection/remplacement existantes. Les conflits importants restent visibles même carte repliée, et les prescriptions périmées ne sont pas réaffichées. Aucun remplacement/retrait d'exercice n'est proposé dans un bloc Cardio dont le protocole est géré par le producteur dédié.

Les prescriptions, sélections, budgets, appels moteur et formats exécutables ne changent pas. Le même composant et les tokens existants servent les deux thèmes. La sélection visuelle d'exercices par images reste une perspective ; elle n'est pas présentée comme livrée par cette modification.

## Bloc de travail commun et Mobilité — décision du 21 novembre 2026

La nouvelle composition ne propose plus deux blocs concurrents Skill/Musculation : un seul bloc de travail, nommé Skill en Maison/Box, Musculation en Salle et Renforcement en Outdoor. Le catalogue sélectionnable est commun aux contrats SKILL/STRENGTH : même lecture paginée, sans filtre de rôle ni limite de présélection artificielle ; matériel, environnement, zones et validation des prescriptions restent applicables. Le type historique reste un contrat moteur, pas un second choix utilisateur. Une cible technique explicite est transmise à l’autorité Skill et à ses progressions existantes, y compris en Salle, avec les durées conservées. Les anciennes compositions mixtes restent distinctes et ne sont pas fusionnées silencieusement.

Le futur bloc Mobilité utilise un catalogue dédié à créer et un contrat propre, comme Cardio possède ses exercices dédiés ; il ne remplace pas Skill/Musculation et n’est pas présenté comme jouable sans catalogue ni raccord au Player. Suivi unique et critères : [#28](https://github.com/ugosansh6/ucoach-mobile/issues/28), actualisé sur instruction explicite d’Ugo. Les séances complètes Mobilité/Pilates et routines historiques conservent leurs périmètres distincts.

## Éditeur intégré — décision du 21 novembre 2026

La page Structure affiche un seul aperçu de la composition courante, actualisé par l’éditeur « Personnaliser la structure », toujours visible et intégré au fond de page. Les cartes alternatives et le volet de personnalisation sont remplacés par cet éditeur. Les possibilités moteur restent conservées : Skill seul et WOD seul s’obtiennent en retirant l’autre bloc. Le choix de mécanique reste à son étape dédiée.

Échauffement et Tabata sont deux blocs grisés/verrouillés ; aucun n’est injecté dans un ancien brouillon qui l’omettait. Les principaux blocs permettent durée, suppression et ordre selon les capacités existantes ; au moins un bloc principal reste nécessaire et, lorsqu’il est seul, il occupe le budget principal restant. Maison/Box démarrent avec Skill + WOD, Salle avec Musculation. Outdoor utilise la proposition moteur (actuellement Renforcement), sans inventer un contrat Course/Cardio Outdoor. En créneau trop court pour le défaut, le choix d’un format seul reste explicite. Les choix enregistrés ne sont pas remplacés par le défaut à l’ouverture.

## Précision appliquée — 21 novembre 2026

En Maison et Box, les nouvelles cartes de proposition font varier la répartition Skill + WOD : conseillée, équilibrée, plus de temps pour l’autre bloc lorsque les durées le permettent. Skill seul et WOD seul restent proposés comme alternatives, en plus des répartitions Skill + WOD ; ils ne les remplacent pas. Seules les cartes Force/Renforcement seul sont retirées en Maison et Box. Cette précision explicite d’Ugo remplace le retrait erroné de Skill seul. Le retrait explicite du Skill et les ajustements manuels restent disponibles. Les anciennes compositions enregistrées sont conservées ; Salle et Extérieur gardent leurs alternatives propres. La répartition conseillée lit les champs réels C4 `skill_target_minutes` et `wod_target_minutes`, avec vérification de leur présence.

La personnalisation regroupe la durée de chaque bloc directement au-dessus de ses boutons − / +, avec le libellé « Durée ». Les flèches de déplacement et la suppression restent séparées ; leurs actions et le calcul de répartition ne changent pas (précision UX d’Ugo du 21/11/2026).

Le réglage explicite des durées est une contrainte pour la génération : une incompatibilité d’exercice ne doit pas rétablir une répartition conseillée. Avant la sélection initiale du Skill, les suggestions automatiques sont validées par l’autorité partagée ; un candidat explicitement refusé est écarté de cette proposition puis le classement existant est réutilisé, avec les mêmes durées. Les choix manuels et les leçons d’un parcours cible ne sont pas remplacés silencieusement. Une impossibilité réelle reste expliquée, sans supprimer les contrôles de sécurité.

## Cadrage courant — 19 novembre 2026

Le [ticket #29](https://github.com/ugosansh6/ucoach-mobile/issues/29) conserve le suivi unique de la stabilisation : besoins, couverture réelle, propriétaires, dépendances et preuves. Les règles ci-dessous sont acceptées ; leur présence dans ce contrat ne signifie pas qu'elles sont toutes implémentées ni que le développement a été lancé.

- Conserver les pages et composants existants : UGEROD propose, l'utilisateur garde ou ajuste. Aucun nouvel assistant obligatoire en sept étapes.
- Maison et Box restent deux lieux distincts. Skill + WOD est proposé par défaut dans chacun, mais la structure reste ajustable depuis Format : retrait/rétablissement du Skill et répartition des durées, sous validation moteur.
- Orientation, zones privilégiées multiples et cible de mouvement sont séparées. La cible apparaît directement en orientation technique et reste optionnelle pour force/conditionnement.
- Skill désigne un bloc, pas systématiquement un apprentissage technique : force/maîtrise ou progression spécifique, jusqu'à trois exercices, selon les contrats existants.
- Le sélecteur guidé explore zone/objectif/famille sans imposer trois menus ; choix et remplacement explicites, prescriptions réelles et détails à la demande. Réutiliser les cartes compactes et l'aperçu sous la mécanique sélectionnée.
- Mécaniques au choix parmi les compatibles : raisons et droits distingués, ajustement proposé seulement s'il est réellement évalué, aucune mutation silencieuse.
- Salle garde sa logique séries et cardio facultatif avant/après. Le contrat CARDIO n'est pas remplacé par un WOD.
- Les autorités moteur existantes déterminent proposition, dosage et faisabilité. L'interface n'invente pas de règles sportives ; le Player n'ajoute pas de volume. Budget, estimation et cap restent distincts.
- Préparation/Tabata protégé des nouvelles propositions, choix/versions des anciennes séances et réalisé conservés. Adaptations et réparations explicites.

Les sections historiques ci-dessous conservent les principes et preuves utiles. Le cadrage du 19 novembre prévaut sur leurs formulations incompatibles, notamment l'ancienne priorité structurelle par intention, l'assimilation Skill/Technique et toute lecture non ajustable du défaut Maison/Box.

## Raccord du parcours — 20 novembre 2026

Les nouveaux brouillons utilisent les propositions d’architecture serveur fondées sur `c4_session_architecture_targets_v2`. Maison et Box recommandent Skill + WOD quelle que soit l’orientation ; un créneau incompatible ne sélectionne pas une autre structure à la place de l’utilisateur. La structure reste ajustable. Les brouillons précédents gardent leur version et leurs choix.

Le Cardio Salle est un bloc distinct produit par `gym_build_cardio_block_v2`, ajouté ou retiré depuis Format, puis placé avant ou après le renforcement. Il conserve ses prescriptions et identités dans l’aperçu, la compilation et le Player natif ; il ne remplace pas la préparation ni le WOD. Le changement de machine passe actuellement par le matériel et le recalcul du protocole.

Le sélecteur et la bibliothèque partagent les filtres de zone, objectif, famille et favoris. La bibliothèque et les fiches lisent les identifiants et consignes du catalogue réel ; les favoris utilisent les préférences explicites existantes du moteur. Aucun dosage générique ni fiche de remplacement silencieuse n’est affiché pour un identifiant inconnu. Les détails sont accessibles à la demande. Un remplacement vise un mouvement explicitement désigné ; un bloc complet ne remplace plus automatiquement sa dernière ligne.

Le Player consomme les séries, répétitions, maintiens, distances, côtés et repos prescrits. Les maintiens et mouvements par côté du renforcement utilisent le même exécuteur de prescriptions, sans nouveau dosage. Charge facultative initialement vide ; seules les séries confirmées deviennent du réalisé. L’arrêt partiel conserve le détail exécuté.

La progression Composer est sauvegardée séparément des prescriptions, par utilisateur, séance et identité d’instance : cache local, synchronisation serveur avec révision, curseur, séries, saisies, repos et runtimes. Une révision périmée ne peut pas écraser une autre fenêtre. Un ajustement explicite du non-réalisé peut raccorder la sauvegarde si les prescriptions et protocoles déjà commencés restent identiques ; sinon la reprise est refusée avec conservation du réalisé. Une simple recharge n’accepte pas silencieusement un contrat modifié. Une composition déjà générée mais non commencée se modifie par une sauvegarde atomique avec confirmation : ancienne génération conservée comme remplacée, nouveau brouillon réexécutable au prochain lancement. Une séance commencée ou terminée ne passe jamais par ce remplacement. Les séances terminées relisent leurs résultats définitifs.

Vérifications automatisées et DEV détaillées dans #3/#38 ; elles ne remplacent pas la recette complète sur téléphone. Aucun ticket clos par ces changements.

## Principes et historique conservés

> **Lecture historique encadrée — consolidation du 13/11/2026.** Ce contrat du 14/10 reste utile pour les principes d'interaction, mais plusieurs détails ont évolué : voir [PRODUCT_REFERENCE.md](PRODUCT_REFERENCE.md), notamment les décisions du 26–27/10 et la séparation Aujourd'hui / Ma semaine du 12/11. Les choix de blocs enregistrés font autorité ; ne pas ajouter Warm-up/Tabata pour appliquer une ancienne formulation universelle. La date appartient à Ma semaine et le CTA cible a été actualisé en « Valider ma séance ». Ce bandeau ne demande aucune modification d'écran.

Status: LOCKED — 2026-10-14
Scope: MSW-032 → MSW-039

## Product rule

> UGEROD propose. L’utilisateur confirme ou corrige. La séance prend forme sous ses yeux.

Never:

> UGEROD asks → user fills a form → UGEROD calculates at the end.

The Composer is a guided composition workshop, not a programming wizard and not a static generated preview.

## Core interaction model

Seven functional decisions may exist, but they must not become seven visible wizard steps. The UI should feel like one continuous coaching experience.

The progress indicator is the workout itself: confirmed decisions compact into a quiet summary while the current decision occupies the visual focus.

Canonical transition:

1. UGEROD arrives with its best current proposal.
2. The user keeps it, adjusts it, replaces it, or asks for another option.
3. The confirmed decision contracts into the stable summary.
4. UGEROD reveals the next prepared decision.

No stepper, no `Step X/Y`, no progress bar and no generic `Next` CTA.

## Visual hierarchy

Every active Composer state has three levels:

1. **Already decided** — compact, stable, quiet.
2. **Current Coach proposal** — large, editorial, dominant.
3. **Take-back-control actions** — secondary and progressively disclosed.

At the end, this hierarchy disappears in favor of the payoff: the completed workout.

## Moment 1 — Frame

The Composer starts from context UGEROD already knows.

Typical surface:

- date;
- intended Coach direction if one already exists;
- planned duration;
- planned environment;
- available equipment summary.

Preferred copy:

> ON PART LÀ-DESSUS.
>
> 45 MIN
> BOX
>
> Barre · Haltères · Rameur

The main action confirms the frame. `Ajuster` is secondary.

Do not expose duration chips, environment grids or equipment selectors by default. Adjustment opens temporary UI such as a bottom sheet.

If an intent already exists in Ma semaine, it is the Coach frame and must not be arbitrarily challenged.

If the day is empty, UGEROD should still propose before asking wherever the backend has enough evidence. Missing information may be requested only when it cannot be inferred reliably.

## Moment 2 — Architecture

UGEROD proposes one primary architecture first. Alternatives are hidden until requested.

Preferred interaction:

> Voilà comment je construirais ta séance.

Primary architecture → contextual CTA such as `GARDER CETTE STRUCTURE`.

Secondary action: `Voir une autre option`.

Never present six equivalent format cards.

The time budget is managed by UGEROD, not by the user. A quiet estimated duration is enough. If a change would exceed the available time, the Coach explains the consequence and offers a correction.

## Moment 3 — Composition

UGEROD already chooses the recommended exercises and mechanics.

Exercise pattern:

> POUR LE STRENGTH
>
> BACK SQUAT
> 4 × 6

Primary action: `GARDER`.
Secondary: `Remplacer`.

Only after `Remplacer`, show a short engine-provided shortlist. The full library stays behind `Autre exercice`.

Mechanics follow the same rule. A mechanic is not a mandatory step. If UGEROD can choose a coherent EMOM / AMRAP / For Time / Circuit itself, it should show that choice directly. `Changer le format` progressively reveals compatible alternatives.

`Choisis pour moi` is only useful after the user has opened customization and wants to hand control back to the Coach.

The front must never recreate ranking/scoring logic or invent recommendations.

## Time budget

The user must not manage a technical time budget.

Allowed:

- `≈ 52 MIN`;
- a subtle visual distribution;
- a contextual warning when an edit creates a real conflict.

Forbidden:

- permanent `42 / 60 minutes used` counters;
- percentages;
- KPI dashboards;
- technical capacity bars.

Coach intervention example:

> Ça dépasserait ton créneau. Je garderais 45 min en réduisant le renforcement.

The intervention appears at the cause, contains a solution, and disappears after resolution.

## Coach voice

Performance Editorial, not chatbot.

Use short editorial annotations, potentially with a kaki left rule. No avatar, robot, speech bubble, sparkles, or `recommended by AI` label.

Coach advice is optional. Silence is valid.

## Motion

Motion is part of the coaching feeling.

On confirmation:

1. current proposal contracts;
2. it joins the stable summary;
3. next workout element appears already prepared by UGEROD.

The feeling must be `I confirm → UGEROD keeps building`, not `I click next → another form page`.

Transitions must remain implementable in React Native / Expo.

## Moment 4 — Completed workout

The final state is a reward, not a checkout summary.

Preferred hierarchy:

> TA SÉANCE EST PRÊTE.

Then show intention, duration, environment, blocks, exercises and mechanic in a fast-to-scan workout view.

Primary action in week-planning context: `AJOUTER À MA SEMAINE`.

Secondary actions when relevant:

- `Enregistrer dans Mes séances`;
- `Lancer maintenant`.

## Stability contract

After validation:

- blocks are stable;
- exercises are stable;
- mechanic is stable.

Day-J adaptation primarily changes dose:

- reps;
- load;
- volume;
- rest;
- fine intensity.

Do not silently rebuild the workout.

## Day-J Preparation handoff

Preparation must not ask again for context that is already known and unchanged.

Do not re-ask:

- duration;
- place;
- equipment;
- intent;
- structure;
- exercises;
- mechanic.

Day-J should mainly confirm:

- readiness;
- pain/discomfort;
- actual context changes.

## Reuse from Preparation

Composer and Preparation belong to the same design system and should share:

- header language;
- Manrope typography hierarchy;
- light/dark theme tokens;
- quiet elevated surfaces;
- bottom sheets;
- secondary choice controls;
- equipment choice rows;
- existing duration control when the user explicitly adjusts duration.

Do not reuse Preparation’s form-like information architecture.

In Composer, chips and selectors live behind `Ajuster`, `Remplacer`, or `Voir d’autres options`, not on the primary surface.

## Explicitly forbidden

- visible wizard / stepper;
- progress bar;
- generic `Suivant` on every state;
- permanent `Composer une séance` title on every state;
- open question when UGEROD already has a reliable answer;
- grids of chips everywhere;
- six equal format cards;
- equipment form visible by default;
- checkout-style recap;
- `Recommandé par IA`;
- systematic `Choisis pour moi`;
- orange primary CTA on every decision;
- fake/hardcoded Coach recommendations;
- frontend recommendation scoring.

## Clarifications accepted on 18 November 2026 (#29, #3, #40)

- Alternatives preserving the selected goal are separate from `Composer une autre structure`. Classification reuses #29's existing majority of main-block time; it adds no training score or new weighting. Free structures and saved drafts stay available without automatic rewriting.
- Structure descriptions explain the actual time allocation. A WOD's name or duration alone does not establish an endurance stimulus or guarantee alignment with a force goal.
- Movement cards display the existing backend Strength prescription (sets, reps or timed work, load when available, rest). A result from a different selection, duration, equipment or context is never presented as current. Other block prescriptions remain available in the validated recap; WOD dosage also appears with its format when the existing preview succeeds.
- `Min prévues` is a time budget. The backend estimate includes work, recoveries, installation, transitions and load changes. An underfilled block is diagnosed without silently adding exercises or sets; the existing structure editor remains directly accessible.
- The movement action says `Remplacer` at the current capacity limit. Since 19 November (#34), the manual WOD ceiling reads the existing C4 composition contracts for the formats exposed by the Composer RPC (currently up to six movements for Circuit). This does not activate advanced/Premium formats. Automatic defaults stay unchanged; selection count is distinct from prescribed volume. If contracts cannot be read, the previous ceiling of three applies to new additions, with retry; replacing an older larger selection preserves every other selected movement.
- Formats are exclusive radio choices. Compact cards explain execution, and a selected protocol uses only the current backend preview. Existing server compatibility/ranking and preview/save/Player gates remain authoritative; no new mechanic is advertised as executable by this UI change.

## Final test

For every visible state ask:

> Does this look like a Coach who has already thought and is proposing something?

If it instead looks like software waiting for the user to configure it, the design is wrong.

## WOD adapter delivered in DEV on 19 November 2026 (#33–#38)

This supersedes the five-format-only implementation note above for **new** compositions:

- `wod_engine_version=C4_COMPOSER_V2` opts a new draft into one shared C2/C3/C4 prescription authority, used by recommendations, preview and Day J. Historical drafts without this marker retain their compiler; explicitly editing their WOD uses the new format confirmation. Saved blocks, IDs, order and started sessions are never silently migrated.
- The server catalogue exposes active core formats and variants with their existing Free/Premium rights and composition contracts. Capacity comes from **entitled** contracts (currently up to 6 Free / 7 Premium), not a fixed quota of 3. Default exercise choices are unchanged. An incompatible format stays unavailable with an explanation; one real compatible protocol is recommended first and alternatives remain behind `Voir d’autres formats`.
- Identity is **mechanic + variant** throughout selection, draft, compilation and Player hydration. Couplet ascendant and descendant cannot select each other accidentally.
- Explicit Composer WOD budgets bypass the old preferred-duration truncation **only in the authenticated V2 context**. Athlete workload, readiness, pain, equipment, technical, complete-cycle and C4 quality gates still apply. Today/default and historical cap behavior are unchanged. No sporting threshold or weighting was raised.
- Display reserved minutes separately from the calculated estimate and any hard time cap. Show actual rounds/cycles/rest, the per-movement dose, progression or finite volume. Finishing before a budget is legitimate for a finite workload; never add repetitions just to fill it. At Day J, readiness and pain can change compatibility; the user's architecture is not rebuilt to hide a failure.
- Deck uses the existing safe, persistent card draw before execution; reopening/retrying retains it. Penalty and Buy-in/Cash-out remain overlays, not standalone choices; they are not enabled by this adapter. Running Outdoor is unchanged.

Software verification and its limits: [shared WOD delivery report](COMPOSER_SHARED_WOD_V2.md). Physical iPhone, sound and interactive resume still require device acceptance; DEV availability is not production promotion or ticket closure.

## Preview placement and hierarchy — 19 November 2026 (#40)

Ugo validated the compact WOD preview and explicitly requested it immediately below the selected mechanic. Keep the selected option first, with its preview directly after the radio card and before complementary options. Use one main protocol instruction, a concise time line, aligned movement/dose rows and a short Day-J note. Reserved-time explanations belong behind an accessible information control. Preserve computed quantities, per-side semantics, loading/stale/error guards and both theme palettes. This is a presentation change, not a new prescription rule.

### Plusieurs séances par jour — décision du 26/11/2026

Ajout explicite depuis Ma semaine et Aujourd’hui : le créneau et la composition sont enregistrés ensemble, avec identité de requête pour empêcher un doublon lors d'une relance. Une création supplémentaire ne sélectionne jamais une composition déjà présente. L'import utilise la même capacité de création, limite existante de cinq créneaux conservée ; chaque séance reste déplaçable, modifiable et retirable indépendamment. Jour J : sélection explicite parmi plusieurs compositions, et relecture exacte par plan_item_id avant compilation. Verrous de génération partagés ; une autre séance ouverte bloque la compilation sans abandon automatique. Aucune nouvelle limite quotidienne ni règle de charge. Création libre datée demeure bloquée pour les dates futures (chantier distinct).

### Correction de recette multi-séances — 26/11/2026

Séparation stricte : une action sur une séance existante ouvre sa modification avec son identifiant (`week_edit`). L'action distincte « Ajouter une séance » ouvre un nouveau Composer sans reprise par date (`week_additional`), y compris si une seule séance est présente ; une route sans identifiant ne modifie jamais implicitement un créneau. Les imports/création libre sont proposés au niveau ajout, pas comme modifications implicites d'un créneau. Le CTA final distingue ajout et enregistrement des modifications. Limite existante visible au lieu de masquer l'action. Le planning mémorise la semaine suivante dans son paramètre de navigation ; remount du Composer par identité de route. Aucun changement moteur ni données.
