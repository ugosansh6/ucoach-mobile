# UGEROD – Body Map 3D (POC isolé)

Ouvrir index.html dans un navigateur WebGL (Safari/Chrome). Aucun serveur, aucune bibliothèque distante, aucune image ni IA, aucune API. Drag rotation 360°, pinch / wheel zoom, tap picking du maillage, sélection principal/secondaire, 5 exemples illustratifs, mode neutre et clair/sombre.

## Provenance
MakeHuman HM08, source `a8bc2d54ff0ac92e78ff71431b1023eda42bf482` :
- `makehuman/data/3dobjs/base.obj` (blob d26635e9326e3cca30778fd7b9c00062b03cce09)
- `makehuman/data/targets/macrodetails/caucasian-male-young.target` (blob c3b82f92c5ced85599199cd184b0faf3b3fc6881, poids 1/3)
- `makehuman/data/targets/macrodetails/african-male-young.target` (blob dd5743e48700267d76596f575bf17b4b5cc3b3e0, poids 1/3)
- `makehuman/data/targets/macrodetails/asian-male-young.target` (blob 8cd3ef3e9ddb06ee2d166f75f9ac10871251f938, poids 1/3)
- `makehuman/data/targets/macrodetails/universal-male-young-maxmuscle-averageweight.target` (blob b7c039c7f463fe1f1721b9ab269c7248d9c4f2f7, poids 0.72)

Les en-têtes des ressources identifient la licence CC0 depuis 2020. Copyright original Data Collection AB, Joel Palmius, Jonas Hauquier. Licence source : https://github.com/makehumancommunity/makehuman/blob/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/LICENSE.ASSETS.md. Le script de préparation est original ; seuls les assets CC0 sont utilisés, aucun code MakeHuman.

## Contrôles structurels réalisés
- 19 158 sommets source, 13 380 du corps, 13 378 polygones du corps.
- POC : 10039 sommets, 19886 triangles, 13/13 zones de surface non vides.
- Nombre de sommets par zone M00..M13 : 7857, 358, 112, 278, 136, 138, 196, 130, 124, 160, 107, 212, 85, 146.
- Indices valides et coordonnées finies ; script visionneuse compilé syntaxiquement.
- Modèle avec géométrie réelle, capuchon de tête neutre, finition short par couleur, éclairage WebGL, pas d'images générées.

## Limites / décision NO GO pour intégration immédiate
Les frontières par coordonnées et articulations sont des approximations de POC, non atlas anatomique validé. La pose d'origine est en A, le short est une finition de surface, pas un vêtement sculpté, le raccord tête/cou mérite une revue visuelle. Pas de validation anatomique, de recette visuelle sur appareil, ni de mesure FPS iPhone. Les exemples sont de démonstration, pas un nouveau mapping des exercices. Le psoas est profond ; M15/M16 ne sont pas des régions superficielles. Aucune modification du composant SVG, du référentiel, de Supabase ou du Player. La branche DEV n'est pas modifiée.

## Suite après validation visuelle
Remplacer le zoning approximatif par une annotation anatomique validée, améliorer la finition et tester le picking sur toutes les zones. Puis seulement tester un composant React Native / WebView local (ou renderer natif) avec gestion des gestes, mémoire et budget graphique, sans dépendance distante.
