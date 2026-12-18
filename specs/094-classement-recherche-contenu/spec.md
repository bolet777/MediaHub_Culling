# Feature Specification: Extraire le classement de la recherche par contenu

**Feature Branch**: `094-classement-recherche-contenu` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-18

**Status**: Close le 2026-12-18 (contrôle manuel réussi ; écart SC-002 accepté)

**Input**: ordre fixé par l'auteur le 2026-12-18, étape 4 : les extractions d'`AppModel`, en commençant par le classement de la recherche par contenu. Tests de caractérisation d'abord : chemin synchrone et chemin asynchrone, au-dessus et au-dessous du budget, `showMoreContentSearchResults`.

**Constat avant** (2026-12-18, `AppModel.swift`, 5 134 lignes) :

Le classement occupe environ 250 lignes d'`AppModel`. Ses morceaux :

- `rankContentSearch(input:)`, classement asynchrone appelé par `ContentSearchController.Dependencies.rank`. Il construit l'instantané, lit le jeton du corpus, puis remplit ou relit le cache du corpus et classe hors du fil principal (`rankContentSearchDetached`). Il retient enfin les entrées classées (`contentSearchRankedEntryIDs`).
- `syncContentSearchRanking(for:)`, appelé à chaque `recomputeDisplayedPhotos` par `applyContentSearchRankingIfNeeded`. Il décide :
  - rien, si les entrées sont celles déjà classées, ou un sur-ensemble pendant une découverte ;
  - un reclassement synchrone, sur le fil principal, si le corpus est en cache et que les entrées ne dépassent pas `contentSearchSynchronousRankEntryBudget` (12 000) ;
  - sinon un reclassement asynchrone (`scheduleAsyncContentSearchRerank`, puis `controller.refreshRanking`).
- `rankContentSearchSynchronously(entries:vector:)` : même calcul que le chemin asynchrone, sur le fil principal.
- `applyContentSearchRankingIfNeeded` : applique l'ordre classé (préfixe `displayWindow.visibleCount`) aux entrées de la grille.
- `showMoreContentSearchResults()` : 200 de plus. Si les entrées déjà classées suffisent, la grille est recalculée. Sinon un reclassement asynchrone part, en gardant la fenêtre affichée et la présentation « correspondance faible ».
- Le calcul de disponibilité (`SemanticModelReadiness` depuis `contentSearchModelAvailability`) est recopié trois fois (`validateContentSearch`, `showMoreContentSearchResults`, `scheduleAsyncContentSearchRerank`).

`rankContentSearch` et `rankContentSearchSynchronously` dupliquent la préparation (index, `photosByID`, couples, contexte, limite de parcours).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Rien ne change pour la personne (Priority: P1)

Aucun comportement, texte ou écran ne change. Les cinq trajets suivants gardent leur forme exacte, observable par l'état du contrôleur (passage ou non par « recherche en cours ») et par le nombre de classements asynchrones demandés.

**Independent Test**: `ContentSearchRankingCharacterizationTests`, vert avant et après. Il contient aussi un test d'équivalence : pour les mêmes entrées, le classement immédiat et le classement en tâche de fond donnent exactement le même ordre, les mêmes scores et la même couverture.

**Acceptance Scenarios**:

1. **Sous le budget, corpus en cache** : **Given** un résultat affiché, **When** un filtre réduit les entrées, **Then** le reclassement est synchrone : aucun passage par « recherche en cours », aucun classement asynchrone, la grille est réduite et classée.
2. **Au-dessus du budget** : **Given** le même résultat et un budget plus petit que les entrées, **When** le même filtre est appliqué, **Then** l'état passe par « recherche en cours », un classement asynchrone est demandé, puis le résultat revient.
3. **Corpus absent du cache** : **Given** un résultat et un jeton de corpus oublié, **When** le filtre est appliqué, **Then** le reclassement est asynchrone, même sous le budget.
4. **Mêmes entrées** : **Given** un résultat, **When** la grille est recalculée sans changer ses entrées, **Then** aucun reclassement, ni synchrone ni asynchrone.
5. **« 200 de plus »** :
   - **Given** 450 entrées éligibles dont 200 classées, **When** on demande 200 de plus, **Then** un classement asynchrone part avec une limite de parcours de 400. La fenêtre garde 400 visibles à la publication et la grille montre 400 photos.
   - **Given** 450 entrées déjà toutes classées, **When** on demande 200 de plus, **Then** la grille passe à 400 tout de suite, sans classement.
   - **Given** toutes les entrées éligibles visibles, **When** on demande 200 de plus, **Then** rien ne change.

### User Story 2 - Le classement a sa frontière (Priority: P1)

Un type `ContentSearchRanking` possède :

- la décision « rien, synchrone, asynchrone » ;
- le budget ;
- les entrées déjà classées ;
- la préparation commune aux deux calculs ;
- le calcul de disponibilité.

`AppModel` lui fournit le contexte par un hôte étroit et garde des façades d'une ligne.

**Independent Test**: la caractérisation ; plus des tests directs de la décision, sur des entrées construites, sans `AppModel`.

## Requirements *(mandatory)*

- **FR-001** : `ContentSearchRanking` (fichier propre, `MediaHubCulling`) décide du trajet par une fonction pure. Elle prend les identités, les identités déjà classées, l'état de la découverte, la présence du corpus en cache, le budget et l'état du contrôleur, et rend `.none`, `.synchronous` ou `.asynchronous`.
- **FR-002** : la préparation commune (index ouvert, `photosByID`, couples, contexte, limite de parcours) n'existe qu'une fois. Les deux calculs l'utilisent.
- **FR-003** : `SemanticModelReadiness` pour la recherche par contenu est calculée en un seul endroit. Elle est recopiée 4 fois aujourd'hui : `validateContentSearch`, `showMoreContentSearchResults`, `scheduleAsyncContentSearchRerank` et `AppModel+ContentSearchAnalysis`.
- **FR-004** : les 4 propriétés qu'`AppModel` laisse aujourd'hui ouvertes à ses extensions passent dans `ContentSearchRanking` ou redeviennent privées :
  - `contentSearchRankedEntryIDs` : privée dans `ContentSearchRanking` ; seule `forgetCorpus()` l'efface de l'extérieur ;
  - `contentSearchLatestCorpusToken` : `private(set)` dans `ContentSearchRanking`, écrite par `recordCorpusToken(_:)` ;
  - `contentSearchCorpusCache` : constante de `ContentSearchRanking`, lue aussi par la recherche de photos semblables ;
  - `contentSearchSynchronousRankEntryBudget` : `synchronousEntryBudget` de `ContentSearchRanking`, seule valeur que les tests règlent.

  Aucune de ces 4 propriétés ne reste déclarée dans `AppModel`. Les tests qui les touchent (budget, jeton, compteur du cache) passent par `contentSearchRanking` ; c'est le seul changement permis dans les tests.
- **FR-005** : `AppModel` garde `rankContentSearch(input:)`, `showMoreContentSearchResults()` et `applyContentSearchRankingIfNeeded` comme façades. Le travail lourd reste hors du fil principal sur le chemin asynchrone ; le chemin synchrone reste borné par le budget.
- **FR-006** : aucune propriété `private` d'`AppModel` n'est élargie en bloc. L'hôte expose seulement ce que le classement lit.

## Hors périmètre

- Le corpus et son cache (`ContentSearchCorpusCache`, jetons, gel) : ils restent dans `AppModel+ContentSearchAnalysis`.
- `ContentSearchController` et le classement des photos semblables.
- Tout gain de performance : découper ne rend rien plus rapide. La mesure sert seulement à vérifier que rien n'est plus lent.

## Success Criteria *(mandatory)*

- **SC-001** : caractérisation verte avant et après, sans modification des assertions.
- **SC-002** : `AppModel.swift` perd au moins 150 lignes ; le nouveau fichier reste sous 500 lignes.
- **SC-003** : `./Scripts/test.sh full` vert.
- **SC-004** : contrôle manuel : une recherche par contenu, un filtre pendant le résultat, « 200 de plus », retrait de la pastille.
- **SC-005** : mesure `ContentSearchRankingMeasureTests` (release, fenêtre affichée, 10 000 et 30 000 photos avec vecteurs ; recherche validée, puis filtre posé et retiré) avant et après : pas plus lent, à la dispersion près.
