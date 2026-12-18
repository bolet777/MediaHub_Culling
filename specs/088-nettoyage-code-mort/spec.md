# Feature Specification: Retirer le code mort repéré par l'analyse du 2026-12-18

**Feature Branch**: `088-nettoyage-code-mort` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-18

**Status**: Terminée le 2026-12-18 (contrôle manuel fait par l'auteur)

**Input**: décision de l'auteur du 2026-12-18, après l'analyse des hotspots au commit `3689018` : « Slice de nettoyage : code mort confirmé par le compilateur (`recheckPickLabels`, `ContentSearchAnalysisStatusRow`, membres de `FileWriteCopy`). Rien d'autre. »

Slice de suppression seulement : aucun comportement ne change.

## Périmètre

| Élément | Fichier | Constat |
|---|---|---|
| `AppModel.recheckPickLabels()` | `Sources/MediaHubCulling/AppModel.swift` | aucun appelant dans `Sources/` ni `Tests/` |
| `ContentSearchAnalysisStatusRow` (vue privée) | `Sources/MediaHubCulling/FilterBar.swift` | jamais instanciée |
| 9 membres de `FileWriteCopy` : `writeButton`, `restoreButton`, `grantButton`, `decisionsLater`, `writeHelp`, `grantHelp`, `restoreHelp`, `writtenInFileSingularSuffix`, `writtenInFilePluralSuffix` | `Sources/MediaHubCulling/DecisionCommandBar.swift` | aucun appelant dans `Sources/` ; restes des slices 071 et 073 (actions et restauration manuelle retirées) |

Conséquences obligatoires, et seulement celles-ci :

- les 9 clés `FileWriteCopy.*` correspondantes sortent de `Localizable.xcstrings`, sinon `LocalizationCatalogTests.testCatalogKeysMatchCodeUsage` signale des clés orphelines ;
- l'assertion `XCTAssertEqual(FileWriteCopy.grantButton, …)` de `DecisionPresentationTests` est retirée : elle vérifiait le texte d'un bouton qui n'existe plus. Le reste du test ne change pas.

## Requirements *(mandatory)*

- **FR-001** : les éléments du tableau sont supprimés, avec leurs clés de traduction.
- **FR-002** : aucun autre code ne change. Les membres que la vue supprimée lisait (`primaryStatusText`, `showsAnalyzeButton`, `ContentSearchAnalysisControlButtons`, `ContentSearchAnalyzeButton`) restent : ils ont d'autres appelants.
- **FR-003** : aucune autre clé de traduction ne change.

## Success Criteria *(mandatory)*

- **SC-001** : confirmation par le compilateur : `swift build` et `swift build --build-tests` réussissent sans les éléments supprimés.
- **SC-002** : `LocalizationCatalogTests` vert (ni clé absente, ni clé orpheline).
- **SC-003** : passe complète `./Scripts/test.sh full` verte, même nombre d'échecs (0) qu'avant.

## Hors périmètre

- `FileWriteCopy.freshness` : appelé en interne par `stale`, donc vivant.
- Le rangement de `FilterBar.swift` (plus tard) et celui de `DecisionCommandBar.swift`.
- Toute autre recherche de code mort.
