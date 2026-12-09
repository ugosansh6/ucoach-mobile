# V2.2 — Qualification des cibles et de la nature des sollicitations

Référence : audit consolidé 402 mouvements, validé fonctionnellement par familles. Cette couche de qualification **ne remplace pas l'état actif** et reste une proposition catalogue à tester. Elle explicite la priorité de sélection, conserve les rôles visuels et qualifie l'exposition. Aucun coefficient numérique de fatigue ni score physiologique nouveau.

## Résultat

- 402 fiches (360 sport, 42 routines) avec propositions explicites de priorité et de politique de sollicitation.
- 23 réserves relues à partir des consignes DEV. 21 décisions fonctionnelles documentées, dont 5 limites taxonomiques (coiffe/dentelé). Deux exécutions restent à confirmer : EX555 J-hook et EX574 sled pull.
- 70 cas spécifiques qualifiés sémantiquement, avec distinction préparation, mobilité/contrôle, étirement et automassage. L'exposition dépend du bloc et de la dose ; ne pas exclure par principe toute mobilité active.
- EX585 : suspension passive, M17 prioritaire seul ; EX584 : suspension serviette, M17 prioritaire et dos secondaire faible selon stabilisation.
- M15/M16 peuvent être des cibles fonctionnelles, jamais des muscles locaux. M14 peut être local mais non dessiné.
- Les priorités conjointes sont explicites, notamment pour mouvements combinés, tirages et certains efforts polyarticulaires. Aucun choix selon le premier ID.
- Les niveaux qualitatifs sont des **conventions produit proposées** (dominant/strong/moderate/low), pas des mesures d'activation. La plupart des secondaires sont initialisés en moderate par convention, quelques exceptions documentées ; affiner si les tests justifient un effet sur le moteur. Ne pas imposer une pondération numérique avant qualification.
- Les données routines restent dans leur référentiel propre.
- Priorités et cibles sont calculées hors génération. Ne pas parser ce fichier CSV à chaque requête.

```json
{
  "counts": {
    "PROPOSED_QUALIFIED": 395,
    "TAXONOMY_LIMIT_DOCUMENTED": 5,
    "BLOCKED_EXPLICIT": 2
  },
  "modes": {
    "isometric_loaded": 40,
    "strength_active": 153,
    "technique_loaded": 53,
    "mixed_active": 1,
    "power": 13,
    "cardio_mixed": 32,
    "activation_resisted": 1,
    "mobility_control": 18,
    "stretch": 23,
    "preparation": 59,
    "regional_only": 5,
    "self_massage": 2,
    "blocked_execution": 2
  },
  "links": 1253,
  "reserve": 23,
  "semantic": 70
}
```

[Propositions structurées par fiche](v22-profils-musculaires-proposes.csv)

## Contrat minimal à implémenter après benchmark

1. Référentiel unique d'associations par exercice : visual_role, target_priority explicite, relative_importance, exposure_policy. La nature du mouvement peut être stockée au niveau exercice si commune, avec exception association lorsque nécessaire. Ne pas dupliquer le catalogue ; conserver la lecture legacy et les contrats C1–C4/W1–W4 pendant qualification. Les cibles fonctionnelles M15/M16 restent filtrables.
2. **Sélection** : cible prioritaire > principal complémentaire > secondaire ; recherche par zones, substitutions, warmup et gates actuels conservés. Une cible prioritaire n'est pas forcément le muscle le plus fatigué.
3. **Exposition** : tous les principaux locaux significatifs, secondaires en information pondérable selon mécanismes existants ; exclure les marqueurs fonctionnels et les cibles visuelles seules. Ne pas additionner une charge totale par muscle ni inventer de pourcentages EMG. Les cas non qualifiés gardent l'ancien comportement ou restent isolés jusqu'à validation.
4. **C4** : test shadow d'un contrôle multi-primaire, en gardant les contraintes de séance intentionnelles et les seuils existants tant que les tests n'établissent pas un changement. Les champs historiques de dominance unique ne doivent plus dépendre de l'ID ; si égalité, documenter les cibles conjointes et compatibilité de contrat.
5. **W1/W3/W4** : vérifier les snapshots et historiques, éviter de réinterpréter silencieusement les anciennes séances ; distinguer exposition passée de la version actuelle du catalogue.
6. **Performance** : récupération groupée des profils musculaires au même stade que les candidats ; pas de requête par exercice supplémentaire ni de nouveau calcul anatomique à chaud. Rejouer les tests avant/après, aucune régression de génération.

Aucune modification de schéma, aucun SQL d'écriture. NO GO durable maintenu.
