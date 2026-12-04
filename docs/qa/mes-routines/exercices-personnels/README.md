# Corpus de création assistée

Les attendus ont été fixés avant l’implémentation. Le corpus comprend 20 descriptions par catégorie de routine, 10 recherches de fiches connues et 10 descriptions ambiguës. Deux formulations de l’abduction debout avec élastique couvrent les deux entrées du brief.

| Jeu | Mobilité | Gainage | Kiné | Conditioning | Officiels | Ambigus | Total |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Calibration | 16 | 16 | 16 | 16 | 8 | 8 | 80 |
| Évaluation réservée | 4 | 4 | 4 | 4 | 2 | 2 | 20 |

- [Calibration](corpus-calibration.json) et [évaluation réservée](corpus-evaluation.json). Chaque ligne donne le texte, le contexte de la routine, le nom fonctionnel attendu, les cinq champs, les suggestions acceptables ou explicitement exclues et les champs à laisser inconnus. Tout identifiant absent de la liste des suggestions acceptables est compté comme rapprochement erroné. Une suggestion autorisée reste facultative.
- [Extraction SQL du référentiel DEV](export-catalogue.sql). L’audit a utilisé 360 fiches sportives, 42 fiches dédiées, 53 références de matériel et les noms V6 de la branche DEV à `984da2e`. La comparaison a porté sur les deux noms et les alias normalisés, puis sur les variantes proches, leurs positions, leurs consignes et le matériel. Aucune correspondance exacte pour les 80 descriptions ou intitulés de variantes. Les différences constatées et les références proches figurent dans `absenceReview` pour chaque cas. La distinction vaut pour le contenu observé au moment du relevé. L’empreinte du JSON paginé de travail est `30f286799aef6e3420477d0a14f041bcf257e1a96a84007c4a015662db858445`.
- Une catégorie inconnue reste inconnue même si le contexte propose le filtre de la routine courante. Deux matériels concurrents restent inconnus dans une fiche qui n’a qu’une référence de matériel. Les qualificatifs déterminants, tels que la position ou l’ajout d’une résistance, doivent rester dans le texte source.
