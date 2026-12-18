# Vérification — 088 Retirer le code mort

**Date** : 2026-12-18. Base : commit `3689018`.

## Diff

Suppressions seulement : 5 fichiers, 184 lignes retirées, aucune ajoutée.

- `AppModel.swift` : `recheckPickLabels()` (10 lignes) ;
- `FilterBar.swift` : `ContentSearchAnalysisStatusRow` (20 lignes) ;
- `DecisionCommandBar.swift` : 9 membres de `FileWriteCopy` ;
- `Localizable.xcstrings` : les 9 clés `FileWriteCopy.*` correspondantes (réécriture JSON vérifiée identique à l'octet près sur le fichier d'origine avant modification) ;
- `DecisionPresentationTests.swift` : l'assertion sur `FileWriteCopy.grantButton`.

Corrigé par rapport à l'analyse : `writtenValue`, `writtenAbsentInFile` et `freshness` sont utilisés dans `FileWriteCopy` et restent ; `restoreButton` était mort aussi.

## Critères

- **SC-001** : `swift build` et `swift build --build-tests` réussis. Aucun nouvel avertissement (ceux affichés viennent de fichiers de test non touchés).
- **SC-002** : `LocalizationCatalogTests`, `DecisionPresentationTests`, `PickWriteModelTests`, `ContentSearchAnalysisPresentationTests` : 21 tests, 0 échec.
- **SC-003** : `./Scripts/test.sh full` : **2 621 réussis, 88 sautés, 0 échec** (même total que la 087).

## Échec intermittent observé, antérieur à 088

Premier passage complet : 1 échec, `NearbyFilterModelTests.testTheTextsFollowTheAppLanguage` (les textes anglais rendent leur clé brute). Vert seul (18/18) et vert au second passage complet.

Cause probable, corrigée par un commit de test séparé, juste après celui de la 088 : `LocalizationCatalogTests.testResolveStringsBundleFindsEmbeddedCatalogInFakeApp` et `testResolveStringsBundleDoesNotFallBackToModuleInsideApp` remplacent `L10n.bundle` sans le restaurer ; le premier supprime ensuite le dossier de l'app factice. Le français déjà chargé reste en cache, l'anglais ne se charge plus. Le résultat dépend de l'ordre et du découpage des processus de test.

## Contrôle manuel

Fait par l'auteur le 2026-12-18 : OK. Points vérifiés : le panneau de décision (avis et boutons de synchronisation) et la ligne d'état de la recherche par contenu.
