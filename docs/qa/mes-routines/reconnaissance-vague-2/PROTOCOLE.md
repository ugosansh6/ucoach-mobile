# Protocole arrêté avant le premier passage indépendant

- Vague 1 publiée : `1783cf19dc700a83adb8186451ee3cdd6e24990b`.
- Vague 2 de production : `68189cbd706d35bea77f0ccacfb24326e78fca57`.
- Méthodes comparatives et seuils expérimentaux : `79f41536d73528efc99b7b560f42d6a12dd0aaf6`.
- [Corpus et attendus figés](independant/figement.json) par un agent distinct. Il a annoté les gestes à partir des sources sportives et du catalogue, et contrôlé la disjonction des entrées avec les campagnes précédentes sans charger le moteur Vague 2 ni consulter ses sorties.

Les deux versions reçoivent les mêmes 500 saisies, la même matrice de compatibilité et le même snapshot catalogue. Le moteur, les seuils et les attendus restent figés après lecture des résultats. Les cinq approches sont comparées sur le contexte propre à chaque saisie. Les deux moteurs de production sont en plus rejoués dans les 16 contextes catégorie × format. Le corpus comprend 428 descriptions libres qui ne présentent pas de titre explicite. Les étiquettes de nouveauté et d'absence du catalogue sont des jugements éditoriaux.
