# Vérification — slice 065

Base : `f013a6a` (passe complète de 064 : 2 356 réussis, 81 ignorés, 0 échec).

## T001 — ligne de base (code actuel)

Filtre de `quickstart.md` : 235 tests (203 + 4 + 28), 1 ignoré, 0 échec.

## T002-T003 — parcours bout en bout, avant refactor

`FilterSessionFlowTests` (8 tests, modèle réel, recherche par contenu déterministe) :

- brouillon appliqué pendant une recherche de proximité : tri de proximité conservé, préférence de tri non écrite, deux pastilles, clavier à la grille, menu Trier sur « Proximité » ;
- pastille retirée panneau ouvert : fin de session, effet immédiat seul, clavier à la grille, brouillon non revenu ;
- menu Trier ouvert : brouillon abandonné sans rendre le focus à « Filtres » ;
- Fermer : rien d'écrit, focus à « Filtres » ;
- feuille de nom annulée : panneau, même brouillon, jeton du panneau ;
- « Annuler » du dialogue : panneau, jeton ;
- vue agrandie : session tenue puis révélée avec le même brouillon ;
- champ de recherche : fin d'une session ouverte, pas d'une session tenue.

Sur le code actuel : 8/8 réussis.

## T004-T007 — sous-modèle et délégation

`FilterPanelModel` héberge `FilterPanelSession` et les deux jetons de focus. `AppModel` garde gardes et effets, relaie `objectWillChange`, et expose la même façade (`filterPanel`, `isFilterPanelOpen`, jetons, `toggleDraftDecision`…). Le `didSet` de `collectionDraft` appelle `collectionSheetClosed()`.

`FilterPanelModelTests` (12 tests). Une attente de test était fausse (le brouillon garde la décision déjà appliquée) : corrigée dans le test, pas dans le code.

Filtre : 223 tests, 0 échec.

## T008-T009 — vues

`FiltersButton`, `FilterPanelOverlay`, `FilterPanelView` observent le sous-modèle pour l'ouverture, le brouillon et les jetons ; `FilterVeil` n'observe plus rien (commande seule). Appels inchangés. Filtre : 223 tests, 0 échec.

## T010-T012 — en-tête

`FilterHeaderPresentation.swift` : `SortMenuPresentation` (entrées, valeur accessible), `ContentSearchHeaderText` (unité, progression, offre « nouvellement analysées »). `AppModel+FilterHeader.swift` : façade d'une ligne par propriété. L'extension d'`AppModel` est retirée de `FilterBar.swift`. `FilterHeaderPresentationTests` (6 tests).

Filtre + `ContentSearchExplorationContentionTests` + localisation : 250 + 6 + 28 tests, 0 échec.

## T013 — critères

- SC-002 : aucune `extension AppModel` dans `FilterBar.swift` (1 268 → 1 213 lignes).
- SC-003 : `FilterBar.swift` ne lit plus `model.filterPanel` ni les jetons d'`AppModel`. Reste une lecture par la façade dans `KeywordFilterBar.swift:327` (liste de mots-clés du panneau, mot-clé du brouillon) ; elle reste à jour par le relais.
- Le sous-modèle et les constructeurs ne lisent pas `AppModel`.
- `MediaHubCullingApp.swift` : 5 670 → 5 652 lignes.

## T014 — clôture automatique

Passe complète (`./Scripts/test.sh full`) : 2381 réussis, 81 ignorés, 1 échec.
Échec : `SemanticIndexFileMutationTests.testConcurrentInitialOpenOrCreatePreservesFirstWrittenVector` (CullingCore, non touché par 065) —
`SQLite error 1: duplicate column name: encoding_session_id` : course entre deux migrations concurrentes à l'ouverture.
Relancé seul 5 fois : 5/5 réussis. Test instable préexistant, hors périmètre ; correctif éventuel en commit séparé.

## T015 — contrôle manuel

Contrôle manuel de `quickstart.md` réussi (2026-12-15).

Deux défauts antérieurs relevés pendant le contrôle, hors périmètre (correctif en commit séparé) :

- « Collection intelligente… » paraît actif pendant une recherche de proximité : il est désactivé par conception, mais `QuietButtonStyle` n'affiche pas l'état désactivé ;
- recherche de proximité : la rangée des pastilles, sans largeur prioritaire, reçoit une part étroite du `HStack` ; une pastille par rangée et ligne d'état tronquée.

## T016 — clôture

README, plan d'audit et commit local.
