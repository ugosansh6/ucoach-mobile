# Reprise V2.1 — qualification isolée

Base publiée : `2147e2fe483c596334f91b6dbdbec6a696f0564c`. Sources visuelles réutilisées : PR #60, `f4cf8d1` (sans les migrations ni les nouveaux exercices).

La dernière session privée de Codex n'est pas accessible dans GitHub. Ce lot est une reprise à partir des sources sauvegardées, à réconcilier avec son travail local lorsqu'il sera de nouveau disponible.

## Modifications
- Halo 3D mélangé après éclairage, avant tonemapping, sans toucher à l'opacité ni aux GLB.
- Générateur des atlas : contours M17/M18 élargis, anciens IDs protégés. M19 inchangé. Les PNG versionnés sont encore ceux de la PR #60 : la génération et le contrôle visuel sont indispensables avant validation.
- Générateur de replis : conservation des anciens tracés, captures de peau seule, recalibrage des halos 2D. Les masques PNG et les tracés JSON doivent être régénérés ensemble ; ne pas considérer la 2D finalisée avant cette étape.
- M12 conservé tant que l'élargissement ne peut pas être validé visuellement.

## Recette à exécuter dans un environnement de développement
1. Installer les dépendances exactes (`npm ci`) et les outils Python numpy, scipy, Pillow, contourpy, puis Chromium/Playwright.
2. `python scripts/extend-muscle-atlases.py`
3. `UGEROD_BODY_MAP_REVIEW_OUTPUT=/tmp/ugerod-v21 npm run build:body-map`
4. `node scripts/qa-catalogue-muscle-atlases.cjs /tmp/ugerod-v21 --v2` (avec Playwright disponible).
5. `python scripts/extend-muscle-fallbacks.py /tmp/ugerod-v21` puis `python scripts/build-garment-fallbacks.py /tmp/ugerod-v21`.
6. Examiner et versionner uniquement les fichiers générés conformes, tester les deux thèmes, les 16 zones, les couleurs combinées, le repli 2D, la rotation et l'iPhone. Revoir les points de raycasting si les contours changent, sans neutraliser les contrôles.

NO GO pour fusion, activation et déploiement. Aucun SQL ni changement des associations musculaires. La PR #60 reste intacte.
