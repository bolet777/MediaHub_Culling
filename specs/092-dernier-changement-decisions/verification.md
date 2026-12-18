# Vérification : 092 le dernier changement gagne pour les décisions

Date : 2026-12-18.

## Phase 1 : caractérisation

`PickLastChangeCharacterizationTests` (3 tests, T001) : vert sur le code d'avant, vert après. Un échec d'écriture survit à une relecture qui garde la décision ; le fichier seul qui bouge est adopté et l'absence ne retire rien ; une valeur invalide ne remplace jamais la décision locale. Les tests existants de `PickSyncRulesTests`, `PickCatalogTests` et `PickWriteModelTests` (3 tests, verts avant) couvrent le reste.

T002 abandonné : `writeGate` change de signature (`force` retiré), il est couvert en phase 2. T003 : `settleAgreedNotes` sur `.needsWrite` est déjà couvert par `RatingSyncCatalogTests.testAStaleConflictIsRecordedAsAgreedWithoutTouchingTheFileRead`.

## Phase 2 : nouveaux tests, rouges d'abord

| Test | Rouge avant |
|---|---|
| `PickWriteModelTests.testAFileChangedElsewhereBeforeTheWriteIsAdoptedWithoutANotice` (US3.1) | 3 échecs : relation `conflict`, avis « L'image indique « À revoir »… » avec « Garder Culling » et « Prendre celle de l'image » |
| `PickSyncRulesTests` : `testBothSidesChangingAdoptsTheFile`, `testAFirstReadKeepsCullingThenAFileThatMovesWins`, `testTheWriteGateAdoptsANewerFileDecisionAndNeverWritesOverIt`, première lecture dans `testExplicitZeroClearsOnlyWhenTheFileAloneMoved` | à la compilation (`adoptFile`, `force` retiré) ; l'ancien code rendait `.hold(.conflict)` |
| `PickCatalogTests` : `testAFirstDifferentReadKeepsCullingAndAStaleReadDoesNotWrite`, `testBothSidesChangedAdoptsTheFileAndInvalidIsNotADecision`, `testTheMigrationSettlesOldConflicts` | à la compilation (`adoptPickLabel`, v26) |

Tests adaptés, intention gardée :
- `RatingSyncCatalogTests.testTheMigrationAdoptsTheFileNoteOfAnOldConflict` lit désormais `'conflict'` en SQL brut : la valeur Swift n'existe plus.
- `testTheRulesNeverProduceAConflict` est retiré : la garantie est maintenant dans le type.
- `RelocationCatalogTests` et `PeriodIndexTests` comptent 26 migrations.

## Sabotages

Faits sur les sources, restaurés depuis une copie, puis vérifiés au vert.

| Sabotage | Résultat |
|---|---|
| `reconcile` : deux côtés changés → `needsWrite` (ancien comportement sans conflit) | 9 échecs (règles, catalogue, caractérisation) |
| Coordinateur : `adoptFile` n'adopte pas et écrit quand même | 2 échecs dans `testAFileChangedElsewhereBeforeTheWriteIsAdoptedWithoutANotice` (fichier réécrit, décision non adoptée) |
| Migration v26 vide | 4 échecs dans `testTheMigrationSettlesOldConflicts` |

## Passe complète (SC-003)

`./Scripts/test.sh full`, 2026-12-18 : **2 670 réussis, 89 sautés, 0 échec**. `swift build --build-tests` sans erreur.

## SC-001

Dans `Sources/`, `conflict` ne reste, pour les décisions et les notes, que dans :
- les contraintes `CHECK` historiques de `cull_pick_sync` et `cull_rating_sync`, gardées sans recréer les tables ;
- les migrations v21 et v26 ;
- `ON CONFLICT` en SQL.

Les conflits de mots-clés ne sont pas touchés (hors périmètre).

## Lignes (SC-004)

| Fichier | + | − |
|---|---|---|
| `CullingCore/Catalog.swift` | 5 | 0 |
| `CullingCore/CatalogPick.swift` | 46 | 76 |
| `CullingCore/PickLabel.swift` | 23 | 55 |
| `CullingCore/RatingSync.swift` | 2 | 4 |
| `MediaHubCulling/AppModel.swift` | 3 | 35 |
| `MediaHubCulling/AppShellText.swift` | 0 | 1 |
| `MediaHubCulling/DecisionPanel.swift` | 4 | 20 |
| `MediaHubCulling/LibraryWindow.swift` | 1 | 8 |
| `MediaHubCulling/PickSyncText.swift` | 6 | 37 |
| `MediaHubCulling/PickWriteCoordinator.swift` | 9 | 12 |
| `Resources/Localizable.xcstrings` (14 clés) | 0 | 268 |
| **Total `Sources/`** | **99** | **516** (net −417 ; Swift seul −149) |

`AppModel.swift` : 5 161 → 5 129 lignes. Tests : +164 / −74 sur les fichiers existants, plus `PickLastChangeCharacterizationTests.swift` (78). Constitution : +11 / −9.

## Écarts et décisions prises pendant le code

- **Valeur invalide dans un fichier inchangé** : une décision est désormais écrite par-dessus. Avant, le coordinateur notait un conflit, et seul « Garder Culling » écrivait. Le geste est le dernier changement (FR-003).
- **Fichier jamais synchronisé, inchangé, autre valeur explicite** : la décision est écrite. Avant, c'était un conflit. La première lecture garde Culling, comme les notes (FR-002).
- **Retirés en plus**, devenus sans appelant : `PickSyncText.decisionName` (déjà mort avant la slice) et `AppShellText.imageDecisionNotRestored` (seulement utilisé par `adoptFilePick`).
- `PickNotice.secondary` retiré : seul l'avis de conflit avait un second bouton.

## Contrôle manuel

Fait par l'auteur le 2026-12-18 : OK sur les quatre étapes (T016).
