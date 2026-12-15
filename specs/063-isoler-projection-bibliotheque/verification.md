# Vérification : 063 Isoler la portée et la projection de la bibliothèque

**Date** : 2026-12-15

**Statut** : close le 2026-12-15 ; tests automatisés et passe complète verts ; contrôle manuel réussi ; commit local dédié.

## 1. Périmètre réalisé

- `LibraryProjection` (`Sources/MediaHubCulling/LibraryProjection.swift`, 124 lignes) : type sans état, `base` (portée → filtres → ordre → couples, compte de fichiers), `ranked` (réordonnancement d'un classement, tri de session par chemin), `selection` (remappage, réduction au changement de vue).
- `AppModel.recomputeDisplayedPhotos` relit les couples, construit l'entrée, applique la sortie. Elle ne contient plus de logique de portée, de filtre, de couple, d'ordre, de réordonnancement ni de remappage (SC-004 vérifié par recherche dans la fonction).
- `publishedSelection` et le `matches` privé d'`AppModel` sont supprimés.
- Les deux classements (contenu, semblables) gardent leurs gardes et leurs effets ; leur réordonnancement dupliqué passe par `LibraryProjection.ranked`.
- `buildBrowseSnapshotForContentSearch`, qui recopiait le même calcul sans relire les couples, utilise `LibraryProjection.base` avec les couples en mémoire.
- `MediaHubCullingApp.swift` : 5 726 → 5 670 lignes. Aucun accès privé élargi, aucune API publique, aucun texte visible (`LibraryProjection.swift` au plafond 0).

## 2. Ligne de base (T001)

Filtre `ScopeTransitionTests|ScopeTransitionPeriodTests|SelectAllTests|FilterBarModelTests|ContentSearchModelTests|SimilarPhotoSearchModeTests|StarKeepModelTests|CapturePair|ContentSearchGridTests|SelectionGridTests` sur le code d'avant : **vert** (sortie 0). Les comptes par paquet n'ont pas été conservés ; la passe complète de clôture 062 (2 313 réussis) sert de référence globale.

## 3. Caractérisation ajoutée (T002-T003)

`ContentSearchModelTests.testFilterDuringContentSearchKeepsRankingAndNarrowsSelectionToVisiblePhotos` : 4 photos, 2 rejetées, recherche par contenu classée, sélection d'une photo qui reste et d'une photo qui sera retirée ; filtre « Sans décision » puis retrait du filtre. Vérifie : ordre classé conservé, photo retirée hors grille et hors sélection, l'autre reste principale, requête non réencodée, photo retirée non resélectionnée au retour.

**Passée sur le code d'avant extraction** (`ContentSearchModelTests` : 8 tests, 0 échec), puis après, sans modification.

## 4. Tests purs (T005-T006)

`LibraryProjectionTests` : 14 tests, 0 échec. Portées (7), filtres dans la portée, couple complet/partiel/séparé, sens descendant, lecture paresseuse de la note, résultat vide, classement (ordre, identités absentes, proximité, tri de session, liste vide), sélection (conservation et remappage de couple, photo sortie, changement de vue).

Une attente initiale sur l'ancre était fausse : la règle existante de `SelectionTransition.remap` reporte une ancre absente sur le dernier élément. L'attente a été alignée sur ce comportement, non modifié.

## 5. Filtres ciblés après extraction (T008, T012, T014)

```sh
swift test --filter 'LibraryProjectionTests|ScopeTransitionTests|ScopeTransitionPeriodTests|SelectAllTests|FilterBarModelTests|ContentSearchModelTests|ContentSearchGridTests|SimilarPhotoSearchModeTests|StarKeepModelTests|SelectionGridTests|CapturePair|ContentSearchRefreshTests|ContentSearchCharacterizationTests|SimilarPhotoSearchConcurrencyTests|NoteFilterModelTests|ManualCollectionModelTests|LocalizationLiteralCeilingTests'
```

MediaHubCulling 157 tests (1 sauté), CullingMedia 7, CullingCore 24. Seul échec au premier passage : plafond de localisation absent pour le nouveau fichier ; ajouté à 0, puis `LocalizationLiteralCeilingTests|LocalizationCatalogTests` : 10 tests, 0 échec.

## 6. Clôture automatique (T015)

```sh
swift build
./Scripts/test.sh full
```

Le 2026-12-15, journal `.build/test-profile-048-full-20261215-080629.log` : **2 328 réussis, 81 sautés, 0 échec** (CullingCore 492, CullingMedia 778 dont 62 sautés, MediaHubCulling 1 139 dont 19 sautés). Durée murale : 393 s. Première passe, sans échec. Données temporaires seulement.

## 7. Contrôle manuel (T016)

Réussi, rapporté par l'auteur le 2026-12-15 : parcours de [quickstart.md](quickstart.md). Distinct des tests automatisés.

## 8. Limites

- Lecture des couples dans le catalogue au recalcul, sur le fil principal : préexistante, hors périmètre.
- Sélection sur une entrée non affichée par un classement : comportement conservé, non corrigé.
- Aucun gain de temps revendiqué.
