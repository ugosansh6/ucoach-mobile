# Mannequin 3D UGEROD

Le GLB et son masque reprennent les fichiers présentés pour la recette du POC au commit `7225060`. La silhouette et la cartographie ont été préparées sur la topologie HM08. M01 à M13 sont les groupes dessinés sur la surface. Le short est un second maillage du même modèle.

Le maillage et les morphologies MakeHuman proviennent du commit `a8bc2d54ff0ac92e78ff71431b1023eda42bf482` et relèvent de la licence CC0 1.0. Le vêtement et les annotations ont été réalisés pour UGEROD dans le POC. [Licence CC0](makehuman-cc0.md) · [Ressources MakeHuman](https://github.com/makehumancommunity/makehuman/blob/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/LICENSE.ASSETS.md)

La silhouette féminine de **L-Sit groupé au sol** (`EX480`) reprend le GLB et le masque validés au commit `c7f60df`. Elle utilise les données féminines MakeHuman HM08 de la même révision. La brassière, le short, les cheveux et les annotations sont issus du POC UGEROD. Les replis de face et de dos en deux thèmes sont des captures de ce même GLB. Les contours de repli suivent les zones visibles sur la peau.

`npm run build:body-map` prépare la visionneuse statique pour le Web et son équivalent embarqué pour la WebView. Le script inclut la notice MIT de Three.js et le texte de la licence des données MakeHuman dans les deux exports. [Build de la visionneuse](../../scripts/build-body-map.mjs) · [Licence de React Native WebView](https://github.com/react-native-webview/react-native-webview/blob/v13.15.0/LICENSE)
