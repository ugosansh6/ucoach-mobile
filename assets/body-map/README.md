# Mannequin 3D UGEROD

Le GLB et son masque reprennent les fichiers présentés pour la recette du POC au commit `7225060`. La silhouette et la cartographie ont été préparées sur la topologie HM08. M01 à M13 sont les groupes dessinés sur la surface. Le short est un second maillage du même modèle.

Le maillage et les morphologies MakeHuman proviennent du commit `a8bc2d54ff0ac92e78ff71431b1023eda42bf482` et relèvent de la licence CC0 1.0. Le vêtement et les annotations ont été réalisés pour UGEROD dans le POC. [Licence CC0](makehuman-cc0.md) · [Ressources MakeHuman](https://github.com/makehumancommunity/makehuman/blob/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/LICENSE.ASSETS.md)

La silhouette féminine de **L-Sit groupé au sol** (`EX480`) reprend le GLB et le masque validés au commit `c7f60df`. Elle utilise les données féminines MakeHuman HM08 de la même révision. La brassière, le short, les cheveux et les annotations sont issus du POC UGEROD. Les replis de face et de dos en deux thèmes sont des captures de ce même GLB. Les contours de repli suivent les zones visibles sur la peau.

`npm run build:body-map` prépare la visionneuse statique pour le Web et son équivalent embarqué pour la WebView. Le script inclut la notice MIT de Three.js et le texte de la licence des données MakeHuman dans les deux exports. [Build de la visionneuse](../../scripts/build-body-map.mjs) · [Licence de React Native WebView](https://github.com/react-native-webview/react-native-webview/blob/v13.15.0/LICENSE)

## Extension anatomique en qualification

M17, M18 et M19 couvrent les avant-bras, les adducteurs et les tibiaux antérieurs sur les deux cartes du catalogue. Les fichiers `muscle-mask-extension.png` utilisent des canaux séparés pour l’identifiant et la couverture. Les vêtements opaques portent un halo calculé à partir de poids interpolés sur leur propre géométrie. Les replis superposent les projections de ce halo aux captures neutres de la même scène. [Qualification V2](../../docs/audits/catalogue-2026-12-06/ANATOMIE-V2.md)

`python scripts/extend-muscle-atlases.py` régénère les atlas avec NumPy, Pillow et SciPy. Les empreintes des modèles limitent le calcul à la pose examinée. Pour une capture de recette, définir `UGEROD_BODY_MAP_REVIEW_OUTPUT` vers un dossier local avant `npm run build:body-map`. Le mode de capture produit ses propres pages et laisse les exports de l’application disponibles pour le build standard. [Projection des zones](../../scripts/extend-muscle-atlases.py) · [Contours des replis](../../scripts/extend-muscle-fallbacks.py)

Le script `node scripts/qa-catalogue-muscle-atlases.cjs <dossier-de-recette>` capture les quatre angles et vérifie le clic et la rotation dans les deux thèmes. `UGEROD_PLAYWRIGHT_PATH` et `UGEROD_CHROMIUM` permettent de réutiliser Playwright et Chromium installés localement. `extend-muscle-fallbacks.py` utilise les captures et les masques masculins déjà produits dans `poc/body-map-female/review/media` au commit `c7f60df`. [Recette Chromium](../../scripts/qa-catalogue-muscle-atlases.cjs)

L’option `--v2` produit aussi les 16 zones individuelles et les captures limitées au vêtement. `python scripts/build-garment-fallbacks.py <dossier-de-recette>` régénère les calques 2D à partir de ces captures et permet de garder l’alignement avec les vues neutres.
