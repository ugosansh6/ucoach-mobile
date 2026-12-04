# Corpus de création assistée

Les attendus ont été fixés avant l’implémentation. Le corpus comprend 20 descriptions par catégorie de routine, 10 recherches de fiches connues et 10 descriptions ambiguës. Deux formulations de l’abduction debout avec élastique couvrent les deux entrées du brief.

| Jeu | Mobilité | Gainage | Kiné | Conditioning | Officiels | Ambigus | Total |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Calibration | 16 | 16 | 16 | 16 | 8 | 8 | 80 |
| Évaluation réservée | 4 | 4 | 4 | 4 | 2 | 2 | 20 |

- [Calibration](corpus-calibration.json) et [évaluation réservée](corpus-evaluation.json). Chaque ligne donne le texte, le contexte de la routine, le nom fonctionnel attendu, les cinq champs, les suggestions acceptables ou explicitement exclues et les champs à laisser inconnus. Tout identifiant absent de la liste des suggestions acceptables est compté comme rapprochement erroné. Une suggestion autorisée reste facultative.
- [Extraction SQL du référentiel DEV](export-catalogue.sql). L’audit a utilisé 360 fiches sportives, 42 fiches dédiées, 53 références de matériel et les noms V6 de la branche DEV à `984da2e`. La comparaison a porté sur les deux noms et les alias normalisés, puis sur les variantes proches, leurs positions, leurs consignes et le matériel. Aucune correspondance exacte pour les 80 descriptions ou intitulés de variantes. Les différences constatées et les références proches figurent dans `absenceReview` pour chaque cas. La distinction vaut pour le contenu observé au moment du relevé. L’empreinte du JSON paginé de travail est `30f286799aef6e3420477d0a14f041bcf257e1a96a84007c4a015662db858445`.
- Une catégorie inconnue reste inconnue même si le contexte propose le filtre de la routine courante. Deux matériels concurrents restent inconnus dans une fiche qui n’a qu’une référence de matériel. Les qualificatifs déterminants, tels que la position ou l’ajout d’une résistance, doivent rester dans le texte source.

## Résultats avant raccord de l’écran

`node scripts/qa-personal-routine-analysis.cjs` lance les régressions ciblées. Pour le corpus complet, fournir le JSON de l’extraction DEV suivi de `all` et, facultativement, du chemin du rapport. Jeu d’évaluation seul avec `evaluation`. Les 20 cas réservés ont été évalués après gel du moteur calibré sur les 80 autres cas. Le benchmark est reproductible et repose sur des attendus manuels, sans validation indépendante par des personnes.

| Champ | Corrects (100) | Erronés | Omis malgré un attendu | Inconnus correctement conservés | Corrects / erronés / omis / inconnus sur les 20 réservés |
| --- | ---: | ---: | ---: | ---: | --- |
| Nom du mouvement | 73 | 17 | 0 | 10 | 11 / 7 / 0 / 2 |
| Catégories | 59 | 0 | 30 | 11 | 14 / 0 / 4 / 2 |
| Matériel | 72 | 0 | 2 | 26 | 15 / 0 / 0 / 5 |
| Zone de travail | 58 | 1 | 24 | 17 | 11 / 1 / 4 / 4 |
| Latéralité | 30 | 0 | 4 | 66 | 7 / 0 / 2 / 11 |
| Type d’effort | 32 | 0 | 3 | 65 | 7 / 0 / 1 / 12 |

Neuf suggestions affichées, zéro rapprochement erroné sur les neuf. Quatre des treize cas qui acceptaient une suggestion n’en ont pas reçu. Sur le jeu réservé, une suggestion correcte affichée, sur deux cas qui en acceptaient une. Ces volumes limitent la portée de la mesure. La catégorie de la routine en contexte ne compte pas comme un champ interprété.

[Rapport par description](resultats.json). Dix-huit cas demandent une correction, dont huit sur le jeu réservé. Dix-sept concernent l’intitulé, souvent lorsqu’une phrase libre reste plus descriptive que le nom attendu ou qu’un alias approximatif n’atteint pas le seuil. Une zone est erronée. Quarante-sept cas présentent un champ attendu laissé vide, qui peut être complété. La mesure du nom compare les mots significatifs de l'intitulé au mouvement attendu. Le titre repris du texte d’un mouvement indéterminé compte comme non interprété.

L’analyse se limite aux indices du texte, aux noms et alias bilingues et aux attributs du catalogue. Les familles et relations entre variantes servent à départager des recherches proches. Les positions incompatibles, les directions opposées et les caractéristiques contradictoires peuvent faire disparaître une suggestion. La description d’origine reste disponible pour la correction et les consignes. Le moteur peut laisser une variante plausible sans suggestion ou une zone sans valeur. L’interprétation du matériel est limitée à une référence, et les consignes thérapeutiques, les quantités et les temps de récupération relèvent de la saisie.

## Captures de recette Web

[Création claire à 390 px](creation-clair.png) · [Création sombre à 320 px](creation-sombre.png) · [Résultat clair, variante debout](resultat-clair.png) · [Résultat sombre, avec suggestion](resultat-sombre.png)

## Vérification après stabilisation

Le premier passage réservé a signalé un cas où une opposition entre deux catégories renseignait à tort la zone. La règle préserve désormais les zones anatomiques explicitement nommées lorsque les catégories se contredisent. L’évaluation rejouée sur les mêmes données compte **18 zones correctement laissées inconnues**, contre 17 avant correction, et aucun champ structuré erroné. Les autres résultats du tableau restent identiques. Les 17 intitulés à corriger figurent dans `correctManually` du [rapport final par description](resultats.json). Le second passage réutilise le jeu consulté au premier passage.

## Rejouer la recette Web

La recette lance un export réel de l’application et intercepte son API Supabase avec des données synthétiques. Installer Playwright Core dans un répertoire d’outils séparé. Chromium doit être accessible à `/usr/bin/chromium`, ou indiquer son chemin dans `UGEROD_QA_CHROMIUM`. Les captures sont enregistrées dans le répertoire temporaire `ugerod-routine-web-qa`, configurable avec `UGEROD_QA_ARTIFACTS`.

```bash
npm ci
npm install --prefix /tmp/ugerod-qa-tools --no-save playwright-core
EXPO_PUBLIC_APP_ENV=development \
EXPO_PUBLIC_SUPABASE_URL=http://127.0.0.1:3000/mock-supabase \
EXPO_PUBLIC_SUPABASE_ANON_KEY=local-ui-fixture \
npx expo export --platform web --output-dir /tmp/ugerod-routine-web
node scripts/qa-routine-web/server.cjs /tmp/ugerod-routine-web
```

Dans un autre terminal, lancer les quatre scripts. La cible locale attendue est `http://127.0.0.1:3000`.

```bash
export UGEROD_QA_PLAYWRIGHT=/tmp/ugerod-qa-tools/node_modules/playwright-core
node scripts/qa-routine-web/manual.cjs
node scripts/qa-routine-web/library.cjs
node scripts/qa-routine-web/player.cjs
node scripts/qa-routine-web/assisted.cjs
```

## Recette authentifiée sur iPhone DEV

- En clair et sombre, ouvrir l’étape 04 puis « Exercice personnel ». Vérifier le retour, le clavier, le défilement, les actions accessibles avec VoiceOver et les cibles tactiles. Saisir un nom seul, annuler, puis créer. Refaire une sauvegarde après coupure et retour du réseau pour vérifier qu’une seule fiche apparaît.
- Décrire l’abduction debout avec élastique. Contrôler le texte original, la latéralité, l’absence de suggestion allongée et l’accès au formulaire commun. Modifier le nom et le type d’effort, puis confirmer. Rechercher aussi une fiche connue, ouvrir sa fiche et tester séparément la sélection officielle et la création personnelle.
- Retrouver la fiche dans « Mes exercices » après redémarrage, la modifier et la réutiliser dans une nouvelle routine mixte. L’archiver, vérifier sa disparition de la recherche et relancer une ancienne routine qui la contient. Vérifier le cloisonnement après passage à un deuxième compte DEV.
- En Séries, vérifier répétitions, maintien, travail gauche/droite et repos spécifique. En Circuit, vérifier la distance et le repos entre tours. En HIIT, vérifier un intervalle partagé et ses transitions. En Tabata, vérifier les huit cycles, la répartition des côtés et le refus d’une neuvième position dans un bloc plein. Vérifier aussi la distance refusée en format chronométré et la demande de côté si le mouvement est unilatéral.
- Interrompre entre deux côtés, reprendre après passage en arrière-plan puis après redémarrage le même jour. Abandonner sans réalisation, puis terminer et valider une autre routine. Vérifier la réalisation unique, le texte libre historique, la disponibilité des exercices officiels et l’absence de fiche personnelle dans le Coach et Ma semaine.
