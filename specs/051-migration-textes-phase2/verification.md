# Vérification — slice 051 (lots B et D)

**Date** : 2026-12-13

## Cliquet

- `Scripts/measure-localization-literals.py` : **697 → 226** littéraux et **37 → 10** fichiers non nuls sur 227 fichiers suivis.
- Lot B : **296 → 0** (20 fichiers) ; lot D : **175 → 0** (7 fichiers). Aucun autre plafond n'a changé.
- Les **226** littéraux restants relèvent des lots C, E et G (slice 052).
- Catalogue : **1 005** entrées (dont parité des spécificateurs d'arguments entre langues déclarées).

## Tests automatiques

- `./Scripts/test.sh fast` après le lot B : un échec sur le cas « format non pris en charge » du bloc note compact.
- **Correctif (sans changer la valeur française attendue)** : `NoteCompactPresentation.formatOnlyDetail` ne décide plus d'après le texte de la légende (`caption.contains(refusedFormat)`), mais d'après `record.kind != .failed` et une légende non vide ; équivalent en production (`selectedFileWriteCaption` ajoute toujours `refusedFormat` pour une extension non écrivable) ; seul diffère le cas d'une légende sans `refusedFormat`, que l'app ne produit pas ; le test passe `detailCaption: ""`.
- **Correctif logique ↔ texte** : `StatutLecture(closedHeader:)` → `StatutLecture(isStatus:text:)` (suppression d'une logique dépendant du texte affiché) ; assertions inchangées.
- `./Scripts/test.sh fast` après les lots B et D : **1 376 réussis, 52 ignorés, 0 échec**.
- `./Scripts/test.sh full` sur les changements finaux : **2 221 réussis, 81 ignorés, 0 échec** (456 s).

Les valeurs attendues en français des assertions existantes n'ont pas changé. `PhaseTwoLocalizationTests` couvre les compteurs indépendants, les formats numériques et les douze mois ; `LocalizationCatalogTests` couvre la complétude, les arguments, les pluriels et les clés orphelines.

### `verify-french-test-coverage.sh`

- **Réserve** : le script ne comparait pas `Tests/MediaHubCullingTests` avant la clôture 051 et pouvait réussir en silence lorsque le diff de référence était vide (`HEAD` sans changements test). La version de clôture exige un commit explicite, un diff non vide et inclut `MediaHubCullingTests` ; toute phrase française retirée doit subsister dans un fichier sous `Tests/` ou dans `Localizable.xcstrings`.
- `./Scripts/verify-french-test-coverage.sh b53b12a` (référence slice **050**) : **OK — 5** phrases retirées dans le diff 051 (changements de tests `MediaHubCullingTests` uniquement).
- `./Scripts/verify-french-test-coverage.sh de1afad` (référence slice **049**) : **OK — 51** phrases couvertes (produit retiré en 050 + retouches de tests 051).

## Manuel (Cyril)

**2026-12-13**, essais manuels de Cyril via `./Scripts/run-app.sh` (passage commun 051 et 052), distincts des tests automatisés ci-dessus : panneau « Filtres », barre latérale et arbre des périodes, inspecteur (mots-clés, statuts de lecture), note sur un format non écrivable, rapprochement et historique. Aucun défaut constaté.

## Clôture

Slice **051 phase 2** (lots **B et D**) : **close avec réserves** le 2026-12-13 — commit local ; pas de push. Réserves : essais manuels non consignés ; **226** littéraux / lots **C, E, G** en **052** ; anglais fixture en **053**.