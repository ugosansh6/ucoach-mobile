# V2.2 — Revue fonctionnelle des associations musculaires (7 décembre 2026)

**Qualification uniquement — pas de GO données.** Base DEV vérifiée en lecture seule : 360 sportifs, 42 routines, 778 associations, 16 entrées. Empreinte associations : `32724fbd7d6a65ae0e894d90d00e6fc4`. Les 360 états avant de l'audit Codex correspondent exactement aux liens DEV, après normalisation de l'ordre des IDs. Les 402 IDs correspondent aux deux catalogues. Les 112 candidats V2.3 restent hors périmètre.

## Résultat de la première revue

```json
{
  "sports": 360,
  "routines": 42,
  "matched": 360,
  "initialLinks": 778,
  "reviewed": 151,
  "changedFromCodex": 98,
  "sportChanged": 209,
  "states": {
    "CONSERVER_SOUS_RESERVE": 102,
    "CANDIDAT_TEST": 170,
    "RESERVE": 16,
    "QUALIFIER_SEMANTIQUE": 72,
    "ROUTINE_NON_INTEGREE": 42
  },
  "routineReviewed": 14,
  "proposedAssociations": 1036
}
```

[Tableau des 402 lignes](audit-v22-revue.csv) : avant DEV, proposition Codex, proposition V2.2, nature, justification, statut. Les 151 lignes ciblées sont relues par famille, avec consultation directe des consignes sur les cas discriminants. Les autres restent des propositions héritées : **pas de validation anatomique individuelle exhaustive**. Aucun nouveau groupe hors M01–M19. Le CSV est un document de qualification, pas un script d'import.

## Principes de correction

- Pompes/développés : M01 dominant sauf variante triceps ciblée. Tractions suspendues : M02, biceps et prise ; supination distincte. Tirages horizontaux : M02/M13 selon mouvement. Squats/fentes : harmoniser M06/M08 ; adducteurs selon charge et amplitude. Curl marteau M04/M17 ; adduction machine M18.
- Ne pas promouvoir systématiquement tous les assistants au rang de primaire. La nature de la sollicitation ne se déduit pas de l'ID musculaire.
- Étirements, automassages, mobilisations légères : cible visuelle, sans fatigue de renforcement automatique. Cossack et pull-apart : travail actif à qualifier, pas d'exclusion mécanique de tout mouvement type mobility. Pour le dentelé antérieur, aucune zone exacte n'existe dans la taxonomie ; ne pas remplacer par un deltoïde fictif.
- Les exercices ambigus EX574 (corde/traîneau) et EX555 (J-hook) nécessitent confirmation de l'exécution. La consigne actuelle EX574 décrit un tirage de corde par segments puis replacement, et non une marche avec traîneau à la ceinture.

Sources anatomiques générales : [OpenStax haut du corps](https://openstax.org/books/anatomy-and-physiology-2e/pages/11-5-muscles-of-the-pectoral-girdle-and-upper-limbs), [OpenStax membre inférieur](https://openstax.org/books/anatomy-and-physiology/pages/11-6-appendicular-muscles-of-the-pelvic-girdle-and-lower-limbs), [ACE exercices](https://www.acefitness.org/resources/everyone/exercise-library/body-part/?equipment=1). Les choix de priorité restent des conventions UGEROD, pas des mesures EMG.

## Risques moteur vérifiés dans les fonctions DEV

11 fonctions référencent directement exercise_muscles : c2_candidate_pool_v2, c3_unit_estimate, c4_apply_skill_path_v2, c4_candidate_quality_gate_v2, c4_warmup_candidate_for_target_v1, c4_wod_primary_muscle_concentration_v1, progression_session_learning_snapshot_v1, simulate_session_engine_c2_raw et sa variante shadow, w3_longitudinal_exposure_shadow_v1, w4_performance_context_v1.

1. **C4 concentration WOD et W1 learning snapshot** choisissent un primaire avec `order by em.muscle_id limit 1`. Une nouvelle association M04/M17 ou M06/M08 peut donc modifier la dominance apparente selon l'ordre numérique, et masquer une partie de la charge. Ne pas traiter cet ordre comme une priorité physiologique. Qualifier une approche multi-groupes ou une dominance explicite, en conservant les seuils existants tant qu'un changement n'est pas justifié.
2. **W3** agrège les liens des exercices réalisés dans Skill/WOD sans filtrer la nature de la sollicitation dans cette jointure. **W4** reprend le booléen `muscles.local_fatigue_eligible`, qui ne suffit pas à distinguer un stretch d'un effort utilisant le même muscle. Distinguer cible visuelle et charge effective, avant introduction des associations de mobilité.
3. **C2** utilise les primaires M02/M12/M13 pour la région Back. **C4 warmup** utilise le chevauchement des primaires pour sélectionner des préparations ; conserver l'utilité d'un muscle ciblé sans l'assimiler à une fatigue. **C3** expose tous les primaires à ses consommateurs.
4. **Routines** : référentiel distinct `routine_catalogue_exercises`, aucun lien musculaire dédié identifié dans le schéma. La fiche actuellement ne demande pas les muscles pour routineOnly. Nécessite un contrat séparé pour afficher les 42 cibles sans créer de faux exercices sport ni alimenter le coach par accident.

## Lots de qualification restants

- A. Relecture individuelle des propositions héritées et cas ambigus ; validation des consignes et médias.
- B. Qualifier une séparation explicite entre cibles visuelles et exposition/fatigue. Ne pas désactiver globalement M17/M18/M19, ni modifier les seuils de programmation sans preuve.
- C. Préparer SQL versionné à partir d'états avant/après, contrôle de collision, rollback et comparaison des empreintes. L'ancien pilote de 12 corrections reste une preuve partielle et doit être réaligné sur le CSV après validation ; ne pas l'appliquer tel quel.
- D. Routines : choisir une relation référentielle adaptée et tester le chemin de lecture de la fiche, sans fusion avec les exercices du coach. Préserver RLS et historiques.
- E. Comparaisons avant/après Maison, Box, Salle, Extérieur ; charge locale, échauffement, substitutions, répartition de la semaine, statistiques, données historiques, absence de fixture persistante. L'équilibre doit être testé avec plusieurs primaires réels, cardio, mobilité et variantes.

Pas de migration durable, pas de modification des données actives, pas de nouvelle branche, pas de déploiement. La V2.1 livrée est préservée.
