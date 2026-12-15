# Research: Donner une frontière à la session de filtres

## 1. Sous-modèle observé ou coordinateur

**Décision** : `FilterPanelModel`, `ObservableObject` (patron 061). Le panneau, le voile et le bouton « Filtres » affichent son état.

**Relais** : `AppModel` s'abonne à `objectWillChange` du sous-modèle et relaie, comme pour `ContentSearchController` (`contentSearchStateSink`). `LibraryWindow` (voile de la barre latérale, superposition) et `CollectionSidebar` (dialogue d'enregistrement) lisent encore la façade ; sans relais, ils ne seraient pas rafraîchis.

**Alternatives écartées** : un coordinateur non observé (062) — les vues affichent la session, il faut une publication.

## 2. Frontière entre session et effets

**Dans le sous-modèle** : phase, couverture, brouillon ; jetons de focus du panneau et du bouton ; règles d'ouverture, d'édition, d'abandon, de tenue, d'enregistrement (déjà pures dans `FilterPanelSession`) ; incrément des jetons associé à chaque issue.

**Dans `AppModel`** : gardes qui dépendent d'autres états (bibliothèque, vue agrandie, comparaison, feuille de collection), écriture de `filters`, résolution du mot-clé avant écriture, abonnement au mot-clé, recalcul de la grille, `releaseKeywordList`, `beginSavingCollection`, `requestGridFocus`.

**Règle reprise du `didSet` de `collectionDraft`** : `guard collectionDraft == nil, phase == .held, cover == .sheet` → `sheetCancelled` + jeton. Devient `FilterPanelModel.collectionSheetClosed()`, qui porte la garde de phase et de couverture ; `AppModel` garde seulement « la feuille est fermée ».

**Équivalences à préserver** :

- `abandonFilterDraft` : `guard isOpen` ; jeton du bouton seulement si demandé ; `releaseKeywordList` par `AppModel` seulement si la session a été abandonnée.
- `endFilterPanelSession` : `guard isPresent` ; `releaseKeywordList` seulement si une session a pris fin.
- `syncFilterPanelWithSurface` : tenir si vue agrandie ou comparaison ; sinon révéler **seulement** si la couverture est `.hidden`, et incrémenter le jeton dans ce seul cas.
- `resolveFilterSavePrompt` : jeton sur `.backToPanel`, sur l'échec d'ouverture de la feuille, sur l'échec d'application.

## 3. Présentation de l'en-tête

**Décision** : `FilterHeaderPresentation.swift`, sans état :

- `SortMenuPresentation.items(proximityActive:sessionSort:sortDirection:)` → entrées (identité, titre, sélection) ; `accessibilityValue(…)` reprend exactement la règle actuelle (proximité seulement si la session trie par proximité, sinon la préférence). `AppModel.sortMenuChoices` associe chaque identité à son action existante.
- `ContentSearchHeaderText.progressSuffix(phase:)`, `coverageUnit(hasCouples:)`, `newlyAnalyzedLabel(isActive:contentSearch:)`.

Les propriétés d'`AppModel` lues par les tests et par `ContentSearchStatusLineModel` restent, en une ligne chacune, dans `AppModel+FilterHeader.swift`.

**Alternatives écartées** : déplacer l'extension telle quelle dans un autre fichier — simple déplacement, exclu par le plan.

## 4. Ce qui reste hors de la slice

Le champ de recherche (mode, texte, brouillon de contenu, focus) reste dans `AppModel` : il pilote la recherche immédiate et le contrôleur de recherche par contenu, et participe à `requestGridFocus`. Les vues de l'en-tête qui l'affichent observent encore `AppModel`.
