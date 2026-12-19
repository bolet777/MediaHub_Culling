# Journal du chantier « types propres »

Plan : [`07-chantier-types.md`](07-chantier-types.md). Une entrée par slice,
écrite **avant** de passer à la suivante. Pour reprendre après une interruption :
être sur `refactor/appmodel-types`, `git status` propre (sinon annuler la slice
non commitée et la recommencer), relancer `./Scripts/test.sh full`, puis
reprendre à la première slice du plan sans entrée « faite » ci-dessous.

Outils de mesure (hors dépôt, recréables) :

- membres non privés d'`AppModel` : déclarations de premier niveau du corps de
  la classe et des `extension AppModel` ; `private`/`fileprivate` exclus,
  `private(set)` compté comme ouvert ;
- avertissements : compilation propre `swift build --build-tests
  --scratch-path <dossier jetable>`, lignes `fichier:ligne:col: warning:`
  uniques ;
- bancs : `swift build -c release --build-tests -Xswiftc -enable-testing`, puis
  `CULLING_MEASURE_TESTS=1 MEDIAHUB_MEASURE_STAR_WINDOW=1 swift test -c release
  -Xswiftc -enable-testing --skip-build --filter StarClickMeasureTests` et
  `CULLING_MEASURE_TESTS=1 swift test -c release -Xswiftc -enable-testing
  --skip-build --filter ContentSearchRankingMeasureTests`.

## Étape 0 — état de départ (2026-12-18)

Contrôles : branche `refactor/appmodel-types`, arbre propre ; `chantier-depart`,
`main` et `HEAD` pointent tous sur `a7b0d3c` (dernier commit de `main`).
Étiquette et branche créées lors d'une session précédente interrompue, non
recréées.

**Passe complète** (`./Scripts/test.sh full`) : verte, 2 695 réussis, 90 sautés,
0 échec, 97 s.

**Tailles** : 298 fichiers Swift dans `Sources/`, 59 950 lignes. Fichiers de 400
lignes et plus :

| Fichier | Lignes |
|---|---:|
| MediaHubCulling/AppModel.swift | 5 009 |
| MediaHubCulling/FilterBar.swift | 1 237 |
| MediaHubCulling/LibraryWindow.swift | 904 |
| MediaHubCulling/DecisionCommandBar.swift | 899 |
| CullingCore/CatalogRelocation.swift | 800 |
| CullingCore/CatalogRelocationProposals.swift | 788 |
| MediaHubCulling/PhotoGridView.swift | 763 |
| CullingCore/Catalog.swift | 698 |
| CullingMedia/HEICNoteWriter.swift | 695 |
| CullingMedia/ThumbnailDiskIndex.swift | 637 |
| MediaHubCulling/RelocationProposalViews.swift | 607 |
| CullingCore/CatalogRatings.swift | 597 |
| MediaHubCulling/ContentSearchText.swift | 575 |
| MediaHubCulling/AppModel+ContentSearchModel.swift | 550 |
| MediaHubCulling/ViewerController.swift | 521 |
| MediaHubCulling/RelocationSheet.swift | 521 |
| MediaHubCulling/ViewerCanvas.swift | 517 |
| CullingCore/CatalogKeywords.swift | 489 |
| MediaHubCulling/SemanticSearchSession.swift | 488 |
| MediaHubCulling/PhotoGridCells.swift | 485 |
| MediaHubCulling/ContentSearchStatusLine.swift | 473 |
| CullingMedia/TechnicalAnalysisConversion.swift | 470 |
| CullingMedia/SemanticIndexer+Workers.swift | 455 |
| CullingMedia/FileWriteCoordination.swift | 455 |
| MediaHubCulling/PhotoPreview.swift | 448 |
| CullingCore/CapturePair.swift | 448 |
| MediaHubCulling/RelocationModel.swift | 422 |
| CullingMedia/XMPNoteEditing.swift | 420 |
| MediaHubCulling/PhotoGridCellViews.swift | 418 |
| MediaHubCulling/ContentSearchStatusLineModel.swift | 418 |
| CullingMedia/HEICNoteContainer.swift | 415 |
| MediaHubCulling/InspectorHeader.swift | 414 |
| CullingMedia/TechnicalIndicators.swift | 406 |
| CullingCore/CatalogPick.swift | 402 |
| CullingCore/Collection.swift | 401 |

**Membres d'`AppModel`** : 536 non privés (450 ouverts, 86 `private(set)`), 217
privés. Par fichier (ouverts / `private(set)` / privés) : `AppModel.swift`
325 / 86 / 186 ; `AppModel+SemanticSession` 28 / 0 / 0 ;
`AppModel+ContentSearchModel` 26 / 0 / 16 ; `AppModel+ContentSearchAnalysis`
11 / 0 / 0 ; `AppModel+FilterHeader` 10 / 0 / 1 ; `AppModel+SimilarPhotoSearch`
10 / 0 / 3 ; `TechnicalReadingSession` 9 / 0 / 9 ; `AppModel+SemanticIndexing`
8 / 0 / 0 ; `AppModel+CaptureDayFilter` 6 / 0 / 0 ; `InspectorHeader` 5 / 0 / 1 ;
`AppModel+ContentSearchAnalysisPresentation` 4 / 0 / 1 ; `AppModel+NearbyFilter`
4 / 0 / 0 ; `AppModel+ContentSearchCollection` 3 / 0 / 0 ;
`ContentSearchStatusLineModel` 1 / 0 / 0.

**Avertissements du compilateur** : 73 uniques (1 dans `Sources/` :
`PickWriteCoordinator.swift`, résultat de `try?` inutilisé ; 72 dans `Tests/`).
Référence pour toutes les slices : **73 au plus**.

**Bancs fenêtre affichée** (release) :

- `StarClickMeasureTests` — 81 102 photos : bloqué méd 48 ms, étoile affichée
  méd 48 ms, écrite méd 376 ms, plus long blocage méd 78 ms, occupé méd
  422 ms ; 12 374 photos : bloqué 36, étoile 36, écrite 156, plus long blocage
  38, occupé 261 ms.
- `StarClickMeasureTests`, second passage (dispersion) — 81 102 : étoile 44,
  écrite 404, plus long blocage 84, occupé 427 ; 12 374 : étoile 30, écrite
  147, plus long blocage 31, occupé 245.
- `ContentSearchRankingMeasureTests` (deux passages, budget 250) :

  | Médiane (ms) | 1er | 2e |
  |---|---:|---:|
  | 10 000 — recherche validée | 425 | 444 |
  | 10 000 — plus long blocage (recherche) | 51 | 44 |
  | 10 000 — filtre posé, résultat (recherche) | 224 | 267 |
  | 10 000 — filtre retiré, résultat (recherche) | 447 | 456 |
  | 30 000 — recherche validée | 1 174 | 1 254 |
  | 30 000 — plus long blocage (recherche) | 39 | 52 |
  | 30 000 — filtre posé, résultat (recherche) | 487 | 527 |
  | 30 000 — filtre retiré, résultat (recherche) | 1 232 | 1 274 |

**Règle de comparaison des bancs** : d'un passage à l'autre, sans changement de
code, les médianes bougent jusqu'à 20-30 % sur les petites valeurs (12 374 :
étoile 36 puis 30 ; 30 000 : blocage 39 puis 52). Une médiane n'est donc
déclarée en régression que si elle dépasse de plus de 10 % **la plus haute des
deux médianes de départ**, et seulement si un second passage le confirme.

## A1 — Liste des mots-clés → `KeywordListModel` (faite)

**Ce qui a bougé.** `isKeywordListOpen`, `libraryKeywords`, `keywordSearchText`,
l'observation de la liste, `visibleLibraryKeywords`, `releaseKeywordList` et
`setKeywordSearchText` sortent d'`AppModel` vers `KeywordListModel`
(`@MainActor final class`, observé : `isOpen`, `keywords`, `searchText` en
`@Published private(set)`). `AppModel` possède `let keywordList`, relaie son
`objectWillChange` (comme `filterPanelModel`) et garde `toggleKeywordList`,
`openKeywordList`, `loadKeywordList` et `closeKeywordList`, qui combinent la
liste avec le focus de la grille et la bibliothèque affichée. Vues adaptées :
`KeywordFilterBar.swift` (`KeywordListView`), `FilterBar.swift` (sous-partie
« Mots-clés » du panneau). Aucun membre privé rendu visible.

**Tailles.** `AppModel.swift` 5 009 → 4 978 ; `KeywordListModel.swift` 64 (neuf) ;
`KeywordFilterBar.swift` 351 → 351 ; `FilterBar.swift` 1 237 → 1 237.
**Membres non privés d'`AppModel`** : 536 → 531.

**Tests.** Caractérisation ajoutée avant l'extraction, verte sur l'ancien code :
`KeywordListCharacterizationTests` (la liste ouverte suit le catalogue, fermée
elle ne lit plus rien ; ouverture par le panneau sans prendre le clavier ;
bascule ; les vues qui observent `AppModel` entendent chaque changement de la
liste). Accès aux membres déplacés adaptés dans 11 fichiers de tests.
Plafond de littéraux : entrée `0` pour le fichier neuf (pas une exemption).

**Sabotages** (tous annulés, fichiers revenus identiques, vérifié par `cmp`) :
1. la liste ouverte n'applique plus les mises à jour du catalogue → repéré par
   `testTheOpenListFollowsTheCatalogAndTheClosedListDoesNot` et
   `KeywordFilterTests.testTheListOfTheNewLibraryIsNeverTheOldOne` ;
2. relais `objectWillChange` retiré → repéré par
   `testViewsObservingTheAppModelHearEveryChangeOfTheList` ;
3. `release()` ne vide plus la recherche → repéré par 3 tests
   (`testClosingTheListClearsTheSearch…`, `testChoosingAKeywordClosesTheList…`,
   `testOpeningFromThePanelDoesNotTakeTheKeyboard…`).

**Passe complète** : verte, 2 699 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (ensemble identique au départ).

**Bancs** (1er passage / 2e) : étoile 81 102 méd 50 / 44 ; 12 374 méd 39 / 34 ;
plus long blocage 12 374 : 42 / 35 ; recherche 10 000 : 419 / 426 ; 30 000 :
1 165 / 1 201 ; filtre posé 30 000, plus long blocage : 92 / 80. Les deux
dépassements du 1er passage (42 > 38 × 1,1 ; 92 > 81 × 1,1) ne se confirment
pas au second : pas de régression.

**Contrôles manuels.** Ouvrir la liste des mots-clés au-dessus de la grille,
taper dans son champ (la liste se réduit, la grille non), fermer (le clavier
revient à la grille) ; dans le panneau « Filtres », déplier puis replier
« Mots-clés ».

## A2 — Liste des personnes → `PeopleListModel` (faite)

**Ce qui a bougé.** `people`, `peopleReadLimits`, `isPeopleListExpanded`, les
deux observations (personnes, limites), `peopleRows`, `visiblePeopleRows` et
`collapsedPeopleRowCount` sortent d'`AppModel` vers `PeopleListModel`
(observé ; `people`, `readLimits`, `isExpanded` en `@Published private(set)`).
Les lignes se calculent par `rows(keeping:)` / `visibleRows(keeping:)`, qui
reçoivent la personne affichée : la vue d'une personne (`activePerson`) est une
portée et reste dans `AppModel`, comme la mise à jour de son orthographe (rappel
`onPeople` après chaque publication de la liste, même ordre qu'avant).
`AppModel` garde `togglePeopleList` (dépliant + focus de la grille) et
`arePeopleCountsProvisional` (dépend de la découverte). Vue adaptée :
`PeopleSection.swift`. Aucun membre privé rendu visible.

**Tailles.** `AppModel.swift` 4 978 → 4 949 ; `PeopleListModel.swift` 73
(neuf) ; `PeopleSection.swift` 354 → 354.
**Membres non privés d'`AppModel`** : 531 → 526.

**Tests.** `PeopleListCharacterizationTests`, verte sur l'ancien code : la
personne affichée suit l'orthographe la plus fréquente et la liste suit le
catalogue ; une personne affichée sortie de la liste garde une ligne à 0 à sa
place triée ; les vues entendent le dépliant. Accès adaptés dans 7 fichiers de
tests. Plafond `0` pour le fichier neuf.

**Sabotages** (annulés, `cmp` identique) :
1. rappel d'orthographe supprimé → repéré par
   `testTheOpenPersonFollowsTheMostFrequentSpelling…` ;
2. la ligne de la personne affichée n'est plus ajoutée → repéré par
   `testAnOpenPersonMissingFromTheList…` et
   `PeopleModelTests.testRefreshFollowsTheFilesAndAPersonWithNoPhotoLeft…` ;
3. relais `objectWillChange` retiré → **d'abord non repéré** : la bascule rend
   aussi le clavier à la grille, ce qui publie déjà. Test renforcé (liste des
   mots-clés ouverte, la bascule ne touche plus au focus, vérifié par le jeton) ;
   le sabotage est alors repéré par
   `testViewsObservingTheAppModelHearEveryChangeOfTheList`. Le test renforcé
   reste vrai sur l'ancien code (`isPeopleListExpanded` y était publié par
   `AppModel` lui-même).

**Passe complète** : verte, 2 702 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (ensemble identique).
**Bancs** : étoile 81 102 méd 42, 12 374 méd 34 ; plus long blocage 78 / 36 ;
recherche 10 000 : 431, 30 000 : 1 222 ; filtre posé 30 000, blocage 77 ;
filtre retiré 10 000, résultat 480 (plafond 502). Pas de régression.

**Contrôles manuels.** Section « Personnes » : déplier « Toutes les
personnes », replier ; ouvrir une personne puis revenir à la bibliothèque.

## A3 — Arbre des périodes → `PeriodTreeModel` (faite)

**Ce qui a bougé.** `periodIndex`, `expandedYears`, `isPeriodTreeCollapsed`,
`rebuildPeriodIndex`, `isYearExpanded`, `toggleYear` et `togglePeriodTree`
sortent d'`AppModel` vers `PeriodTreeModel` (observé ; `index`,
`expandedYears`, `isCollapsed` en `@Published private(set)`). Le dépliage
provoqué par le choix d'une période devient `reveal(_:)`, appelé au même
endroit de `selectPeriod` (après le changement de portée). Les remises à zéro
gardent leur place dans `select(libraryID:)` et `clearDisplayedLibrary`
(`resetFolding()`, `clearIndex()` juste après `photos = []`). Restent dans
`AppModel` : `activePeriod` et `selectPeriod`/`leavePeriod` (portée),
`hasPeriodTree` (combine la bibliothèque affichée et l'arbre : façade gardée,
lue par `LibraryWindow` et 8 tests), `arePeriodCountsProvisional` (découverte).
Vues adaptées : `PeriodTree.swift`, `LibraryWindow.swift`. Aucun membre privé
rendu visible.

**Tailles.** `AppModel.swift` 4 949 → 4 918 ; `PeriodTreeModel.swift` 62
(neuf) ; `PeriodTree.swift` 347 → 347 ; `LibraryWindow.swift` 904 → 904.
**Membres non privés d'`AppModel`** : 526 → 521.

**Tests.** `PeriodTreeCharacterizationTests`, verte sur l'ancien code : une
relance de la même bibliothèque vide l'arbre puis le reconstruit en gardant le
dépliage ; choisir une période déplie son année et montre l'arbre (« hors
structure » ne déplie rien) ; retirer la seule bibliothèque vide l'arbre ; les
vues entendent dépliage et repli (sans mouvement du clavier, donc sans
publication parasite). Accès adaptés dans 5 fichiers de tests. Plafond `0`.

**Sabotages** (annulés, `cmp` identique) :
1. années disparues gardées dépliées → `PeriodRefreshModelTests.testAMonthWhoseFilesAllDisappear…` ;
2. « hors structure » ne montre plus l'arbre → `testChoosingAPeriodExpandsItsYearAndShowsTheTree` ;
3. relais retiré → `testViewsObservingTheAppModelHearEveryChangeOfTheTree` ;
4. index non vidé à la relance → `testRestartingTheSameLibraryKeepsTheFoldState…`.

**Passe complète** : verte, 2 706 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Bancs** : étoile 81 102 méd 40, 12 374 méd 30 ; plus long blocage 85 / 32
(plafond 92 / 42) ; recherche 10 000 : 426, 30 000 : 1 250 ; filtre posé
30 000, résultat 549 (plafond 580). Pas de régression.

**Contrôles manuels.** Arbre des périodes : déplier une année, replier tout
l'arbre par le chevron de la bibliothèque, choisir un mois (l'année se
déplie), revenir à toute la bibliothèque.

## A4 — Focus de l'inspecteur → `InspectorFocusPolicy` (faite)

**Ce qui a bougé.** `keepsInspectorFocus`, `activationIsPointer`,
`performFromInspector` et `performInspectorSetting` sortent d'`AppModel` vers
`InspectorFocusPolicy` (non observé : aucune vue n'affiche cet état ;
`keepsFocus` en `private(set)`, `perform`, `performSetting`, `activationIsPointer`
remplaçable par les tests comme avant). `AppModel` possède `let inspectorFocus`
et garde `returnFocusAfterAction` (privé) et les deux réglages, qui lisent
`inspectorFocus.keepsFocus` avant de rendre le clavier à la grille. Vues
adaptées : `DecisionPanel`, `GroupActionPanel`, `CollectionMembershipPanel`,
`PhotoPreview`, `InspectorHeader` (dont son extension d'`AppModel`). Aucun
membre privé rendu visible.

**Tailles.** `AppModel.swift` 4 918 → 4 894 ; `InspectorFocusPolicy.swift` 36
(neuf) ; `InspectorHeader.swift` 414 → 414.
**Membres non privés d'`AppModel`** : 521 → 518.

**Tests.** `InspectorFocusCharacterizationTests`, verte sur l'ancien code :
l'état ne vaut que pendant le geste et revient après un geste imbriqué ; un
réglage est un geste de l'inspecteur ; hors geste, un réglage rend le clavier
à la grille. Accès adaptés dans 6 fichiers de tests. Plafond `0`.

**Sabotages** (annulés, `cmp` identique) :
1. l'état n'est plus rétabli après le geste → 2 tests de caractérisation ;
2. une activation au clavier est traitée comme un clic → 3 tests de
   caractérisation, `InspectorFocusTests.testPointerClickReturnsTheKeyboard…`
   et `testSettingsFollowTheSameRule` ;
3. l'avance automatique ne rend plus le clavier → 
   `InspectorFocusTests.testAutomaticAdvanceChangesThePhoto…`.

**Passe complète** : verte, 2 709 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Bancs** : étoile 81 102 méd 40, 12 374 méd 32 ; plus long blocage 76 / 34 ;
recherche 10 000 : 419, 30 000 : 1 217 ; filtres dans les plafonds. Pas de
régression.

**Contrôles manuels.** Inspecteur : cliquer une décision ou une étoile (le
clavier revient à la grille, les flèches marchent aussitôt) ; Tab jusqu'à une
décision puis Espace (le focus reste sur la commande).

## Point d'arrêt à mi-parcours (après A4)

Bloc A terminé : 4 sous-modèles, `AppModel.swift` 5 009 → 4 894 lignes,
membres non privés 536 → 518, 73 avertissements, bancs stables. En attente du
« continue » de l'auteur après les contrôles manuels (liste ci-dessous) avant
le bloc B.

Contrôles manuels (≤ 5 min). Construire l'application isolée
(`./Scripts/run-app.sh --isolated`, identifiant `…MediaHubCulling.test`, donc
catalogue séparé) et l'ouvrir depuis `.build/app-test/`, sur une bibliothèque
de démonstration ou une copie jetable, jamais sur la photothèque :

1. Mots-clés : ouvrir la liste au-dessus de la grille, taper un début de mot
   (la liste se réduit, pas la grille), choisir un mot-clé (la grille se
   filtre, la liste se ferme, les flèches marchent).
2. Panneau « Filtres » : déplier puis replier la sous-partie « Mots-clés ».
3. Personnes : « Toutes les personnes » puis « Moins de personnes » ; ouvrir
   une personne, revenir à la bibliothèque.
4. Périodes : déplier une année, replier l'arbre par le chevron de la
   bibliothèque, choisir un mois (l'année se déplie et l'arbre réapparaît).
5. Inspecteur : clic sur « Garder » puis flèche droite (la grille a le
   clavier) ; Tab jusqu'à une étoile puis Espace (le focus reste dessus).
6. Changer de bibliothèque : liste des mots-clés fermée, personnes repliées,
   années repliées.

Reprise après le point d'arrêt : contrôles manuels du bloc A **OK sur les 6
points** (auteur, 2026-12-18). Plan ajusté (`07-chantier-types.md` §5) : bloc B
regroupé en 6 slices, slice C15 ajoutée, cible ≈ 450-500 lignes et ≈ 130 membres.

## B1 — `FilterBar.swift` découpé (faite)

**Ce qui a bougé** (déplacement pur, lignes identiques et dans le même ordre) :
`FilterBarText` → `FilterBarText.swift` ; `FlowGrows`, l'extension `View` et
`FlowLayout` → `FlowLayout.swift` ; `FilterSearchField` →
`FilterSearchField.swift` ; `FilterChips` → `FilterChips.swift` ;
`ContentSearchResultHeader`, `ContentSearchLimitsSheet`,
`ContentSearchDetailsPopover` et leurs boutons privés →
`ContentSearchResultHeader.swift` ; voile, superposition, sections et
`FilterPanelView` → `FilterPanelView.swift`. Restent dans `FilterBar.swift` :
le commentaire de tête (slices 024, 026, 034), les ancrages du panneau et la
ligne de recherche de l'en-tête (`FilterSearchRow`, `PresentationChoice`,
`HeaderMenuButton`, `FiltersButton`, `SmartCollectionHeaderButton`,
`FilterOptionRow`). Chaque type privé est resté dans le fichier de ses seuls
utilisateurs : **aucune visibilité élargie**. Vérification : 1 143 lignes hors
imports et lignes vides, identiques avant et après (comparaison triée), plus
relecture des coupes.

**Tailles.** `FilterBar.swift` 1 237 → 245 ; neufs : `FilterBarText` 151,
`FlowLayout` 129, `FilterSearchField` 141, `FilterChips` 102,
`ContentSearchResultHeader` 200, `FilterPanelView` 292.
**Membres non privés d'`AppModel`** : 518 (inchangé, hors `AppModel`).

**Tests.** Pas de caractérisation neuve : les types déplacés sont rendus par
les tests hébergés existants (`FilterBarLayoutTests`,
`FilterPanelInteractionTests`, `DateFilterPanelInteractionTests`,
`HeaderCompactLayoutTests`, `ContentSearchHeaderLayoutTests`,
`ContentSearchLayoutTests`), ce que les sabotages confirment. Plafond `0` pour
les 6 fichiers neufs.

**Sabotages** (annulés, `cmp` identique) :
1. marqueur du bouton « Appliquer » du panneau → 3 tests (panneau, date, mise en page) ;
2. marqueur « Tout effacer » des pastilles → 5 tests (`FilterBarLayoutTests`, `HeaderCompactLayoutTests`) ;
3. marqueur de l'en-tête du résultat → `ContentSearchHeaderLayoutTests`, `ContentSearchLayoutTests`.

**Passe complète** : verte, 2 709 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Bancs** : étoile 81 102 méd 40, 12 374 méd 31 ; plus long blocage 86 / 33
(plafonds 92 / 42) ; recherche 10 000 : 451 (plafond 488), 30 000 : 1 265
(plafond 1 379). Pas de régression.

**Contrôles manuels.** En-tête : pastilles et « Tout effacer », panneau
« Filtres » (ouvrir, Appliquer, Fermer), mode Contenu et son en-tête de
résultat.

## B2 — `LibraryWindow.swift` découpé (faite)

**Ce qui a bougé** (déplacement pur) : `LibraryText` → `LibraryText.swift` ;
`SidebarView`, `SidebarRow`, `TreeLabel` → `LibrarySidebar.swift` ;
`SemanticAnalysisGlobalIndicatorLine` et `LibraryContent` →
`LibraryContent.swift` ; `PhotoArea` et `ContentSearchGridFooter` →
`PhotoArea.swift` ; `WelcomeView`, `ContentSearchGridStatus`, `MessageView` →
`LibraryMessageViews.swift` ; `LayoutMarker` → `LayoutMarker.swift`. Restent
dans `LibraryWindow.swift` : la fenêtre et la présentation de la feuille de
rapprochement (`RelocationSheetPresenter` et l'extension privée
`relocationSheet`, utilisées seulement par la fenêtre).
**Visibilité élargie** (privé → interne au module, utilisés par la fenêtre
depuis un autre fichier) : `SidebarView`, `LibraryContent`, `WelcomeView`. Ce
sont les trois seules lignes différentes (comparaison triée hors imports).

**Tailles.** `LibraryWindow.swift` 904 → 123 ; neufs : `LibraryText` 28,
`LibrarySidebar` 215, `LibraryContent` 330, `PhotoArea` 102,
`LibraryMessageViews` 82, `LayoutMarker` 36.
**Membres non privés d'`AppModel`** : 518 (inchangé).

**Outil.** `swift test --skip-build --filter …` n'exécutait plus aucun test
(« No matching test cases ») après les bancs release ; les exécutions ciblées
passent désormais par `xcrun xctest -XCTest <classes>` sur les bundles debug,
comme `Scripts/test.sh`. Les exécutions ciblées et sabotages d'A1 à B1 avaient
bien échoué là où attendu : ils avaient tourné.

**Sabotages** (annulés, `cmp` identique) :
1. marqueur `header-counter` de l'en-tête → `ViewerLayoutTests.testOpeningTheViewerRemovesTheLibraryHeader…` ;
2. la ligne de bibliothèque n'annonce plus « sélectionnée » →
   `SidebarPresentationLayoutTests.testEmptySectionsSeparatorsMinimumWidthAndChevronTargets` ;
3. la comparaison n'est jamais montrée au centre → 3 tests
   (`CompareLayoutTests`, `CompareModelTests`) ;
4. **non repérés** (lacunes notées, sans effet sur la slice) : le marqueur
   `sidebar-name` de la ligne de bibliothèque (les tests trouvent le même nom
   sur les lignes de collection) et le `hitTest` de `LayoutMarker` qui
   laisserait passer les clics (aucun test ne clique à travers un marqueur).

**Passe complète** : verte, 2 709 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Bancs** : étoile 81 102 méd 38, 12 374 méd 30 ; plus long blocage 79 / 32 ;
recherche 10 000 : 429, 30 000 : 1 264 ; filtre retiré 30 000, résultat 1 325
(plafond 1 401). Pas de régression.

**Contrôles manuels.** Fenêtre vide (accueil, « Choisir un dossier »), barre
latérale (bibliothèque sélectionnée, chevron de l'arbre), vue agrandie puis
comparaison au centre.

## B3 — `DecisionCommandBar.swift` découpé (faite)

**Ce qui a bougé** (déplacement pur) : `DecisionRatingCopy`,
`NotePanelPresentation`, `WrittenFileFreshness` et `DecisionChoiceCopy` →
`DecisionCopy.swift` ; `FileWriteCopy` → `FileWriteCopy.swift` (textes
seulement, aucune logique d'écriture : hors du circuit d'écriture des
fichiers) ; `DecisionChoiceStyle`, `DecisionAccessibilityOverride`, sa clé
d'environnement privée et `DecisionChoiceMetrics` →
`DecisionChoiceStyle.swift` ; `DecisionRatingRow` → `DecisionRatingRow.swift` ;
`DecisionChoiceGeometry`, sa clé et `DecisionChoiceCard` →
`DecisionChoiceCard.swift`. Restent : `DecisionCommandID`, la barre et
`DecisionClearCommand` (utilisé par la seule barre).
**Visibilité élargie** (privé → interne au module, appelés par la barre) :
`DecisionRatingRow`, `DecisionChoiceCard`. Seules lignes différentes.

**Tailles.** `DecisionCommandBar.swift` 899 → 128 ; neufs : `DecisionCopy` 75,
`FileWriteCopy` 208, `DecisionChoiceStyle` 74, `DecisionRatingRow` 189,
`DecisionChoiceCard` 235.
**Membres non privés d'`AppModel`** : 518 (inchangé).

**Sabotages** (annulés, `cmp` identique) :
1. le style actif perd sa barre → 3 tests (`DecisionChoiceStyleTests`, `DecisionCommandBronzeTests`) ;
2. statut de note sans son marqueur → 3 tests (`InspectorAccessibilityTests`,
   `InspectorHeightBudgetTests`, `InspectorNoteGroupTests`) ;
3. repère de la carte active absent → 3 tests `DecisionPresentationTests` ;
4. **non repéré** (lacune notée) : `FileWriteCopy.local` lisant une autre clé ;
   aucun test n'affiche ce texte, et la slice ne le touche pas.

**Passe complète** : verte, 2 709 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Bancs** : étoile 81 102 méd 27, 12 374 méd 21 ; plus long blocage 78 / 24 ;
recherche 10 000 : 409, 30 000 : 1 229. Pas de régression (machine plus
calme que lors des passes précédentes).

**Contrôles manuels.** Inspecteur d'une photo : les trois cartes, la gomme, la
rangée d'étoiles et son état ; un groupe mêlé (aucune carte active).

## B4 — textes de rapprochement et de recherche par contenu (faite)

**Ce qui a bougé** (déplacement pur) : `RelocationNotice` et `RelocationText`
(`RelocationSheet.swift`) → `RelocationText.swift` ; l'extension de textes des
propositions (`RelocationProposalViews.swift`) → `RelocationText+Proposals.swift` ;
`ContentSearchText.Analysis` et les deux fonctions de faible part qui le
suivent → `ContentSearchText+Analysis.swift`, dans un
`extension ContentSearchText { … }` (lignes identiques, même indentation ;
seules l'ouverture et la fermeture de l'extension sont neuves). Aucune
visibilité élargie : les fonctions privées (`number`, `summaryNotice`,
`carryExplanation`, `humanRoundedETA`, `shortReason`) restent avec leurs
seuls utilisateurs. Vérification : 1 049 lignes identiques (rapprochement) ;
recherche : identiques hors les deux lignes de l'extension.

**Tailles.** `RelocationSheet.swift` 521 → 338, `RelocationProposalViews.swift`
607 → 373, `ContentSearchText.swift` 575 → 392 ; neufs : `RelocationText` 186,
`RelocationText+Proposals` 236, `ContentSearchText+Analysis` 188.
**Membres non privés d'`AppModel`** : 518 (inchangé).

**Caractérisation ajoutée** : `RelocationTextCharacterizationTests` (3 tests,
textes purs). Trois premiers sabotages de `RelocationText.swift` (nombre sans
locale, avis sans les mises à part, nombre connu remplacé) passaient la suite
existante : la lacune est antérieure au chantier, ces tests la ferment (verts
avant et après le déplacement, le code étant identique).

**Sabotages** (annulés, `cmp` identique) :
1. nombre sans locale → `RelocationTextCharacterizationTests` (non repéré avant ajout) ;
2. avis muet pour les seules mises à part → idem (non repéré avant ajout) ;
3. explication du report absente → `RelocationProposalModelTests.testAConfirmedEvidenceIsExplained…` ;
4. seuil de faible part 20 % → 25 % → `ContentSearchTextTests.testActivityLabelsAreDistinct…`.

**Passe complète** : 1re passe **1 échec**, 2e passe verte (2 712 réussis, 90
sautés, 0 échec). Voir l'incident ci-dessous.
**Avertissements** : 73 (identiques).
**Bancs** : étoile 81 102 méd 30, 12 374 méd 27 ; plus long blocage 78 / 29 ;
recherche 10 000 : 414, 30 000 : 1 213. Pas de régression.

**Incident — test instable.**
`ViewerLayoutTests.testOpeningTheViewerRemovesTheLibraryHeaderAndGivesThatSpaceToTheImage`,
ligne 657 : « la grille reprend sa hauteur », `maxY` 722 au lieu de 745 (± 2)
après la fermeture de la vue agrandie. La slice ne touche ni la grille, ni la
vue agrandie, ni l'en-tête (textes seulement). La classe de tests ajoutée a
rééquilibré les lots du profil `full` : ce test a tourné dans le lot s1
(d'habitude s4 ou s5). **Non reproduit** : 7 exécutions isolées, 2 de la classe,
18 exécutions parallèles de la classe (6 à la fois), 3 rejeux du lot s1 exact
dans son ordre, une 2e passe complète. Hypothèse non prouvée : l'attente
« retour à la grille » se termine dès que les marqueurs reviennent, la hauteur
de la grille est lue avant un dernier passage de disposition. Cause non
établie → arrêt prévu par la section 6, sans modifier le test.

**Contrôles manuels.** Feuille « Rapprochements » (avis, propositions et
explication d'un report), panneau d'analyse de contenu (état en cours,
pause, faible part analysée).

## Décisions de l'auteur (après B4)

- Test instable de B4 : **option 1**, on continue sans modifier le test, sous
  surveillance (arrêt s'il échoue de nouveau).
- B5 : découpage de `PhotoGridView` avec visibilité élargie accepté.
- **Exception accordée** : `ThumbnailDiskIndex.swift` (637 lignes) reste d'un
  bloc (justification en B6).
- « Ne demande plus de confirmation, termine tout sur cette branche » : les
  arrêts W deviennent un plan écrit ici avant chaque slice W, sans attente.

## B5 — vue agrandie et grille découpées (faite)

**Ce qui a bougé.**
- `ViewerCanvasView` (la classe AppKit) → `ViewerCanvasView.swift` ;
  `ViewerCanvas.swift` garde le pont SwiftUI. Déplacement pur (463 lignes identiques).
- `ViewerPlan` et la section « Dérivés » de `ViewerController` (`fitZoom`,
  `actualImage`, `orientedSize`, `imageFitsZone`, `level`, `plan`) →
  `ViewerController+Plan.swift`, dans `extension ViewerController`. Propriétés
  calculées seulement, lisant des `private(set)` : aucune visibilité élargie.
- `PhotoGridView` : la géométrie et l'ancre de défilement (`layoutWidth` …
  `scrollIntoView`) et l'extension `GridScrollHost` →
  `PhotoGridView+Layout.swift` ; les aides de sélection (`revealCurrentPrimary`,
  `columns`, `moveSelection`, `selectionRole`, `applyStarClick`,
  `selectionContains`, `sharedStarNote`, `publishSelection`) et l'extension
  `GridInteractionOwner` → `PhotoGridView+Interaction.swift`. Restent dans la
  classe : les propriétés stockées, les surcharges AppKit (`layout`,
  `resizeSubviews`, `viewDidMoveToWindow`) et les méthodes de source de
  données et de délégué (`@objc` déduit de la conformité déclarée par la
  classe : on ne les déplace pas en extension pour ne pas risquer un délégué
  silencieusement plus appelé).

**Visibilité élargie** (privé → interne au module, `PhotoGridView` seulement) :
- lecture seule hors de la classe, `private(set)` : `appliedState`,
  `primaryID`, `isApplying`, `displayMode`, `showThumbnailFileNames` ;
- `let` : `scrollKeeper` ;
- écrite depuis l'extension : `pendingReveal` ;
- fonctions et propriétés calculées : `reflect`, `scrollIntoView`,
  `prepareCollectionContentHeight`, `layoutShowsFileNames`, `primaryItemIndex`,
  `revealCurrentPrimary`, `selectionRole`, `applyStarClick`, `publishSelection`.
Ce sont les seules lignes différentes (comparaison triée), avec l'ouverture et
la fermeture des deux extensions.

**Tailles.** `ViewerCanvas.swift` 517 → 47 (+ `ViewerCanvasView` 475) ;
`ViewerController.swift` 521 → 427 (+ `ViewerController+Plan` 100) ;
`PhotoGridView.swift` 763 → 481 (+ `PhotoGridView+Layout` 166,
`PhotoGridView+Interaction` 126).
**Membres non privés d'`AppModel`** : 518 (inchangé).

**Sabotages** (annulés, `cmp` identique) :
1. `scrollIntoView` sans effet → 3 tests (`DecisionGridTests`, `GridAnchorTests`) ;
2. clic d'étoile sans la note commune → `StarGridTests.testClickingAStarRatesTheSelectionAndClearsOnlyARepeatedOne` ;
3. miniature en cache non estompée → `ViewerControllerTests.testUnavailablePhotoNeverReadsTheOriginal…` ;
4. flèches ignorées par la vue agrandie → 3 tests (`CompareModelTests`, `ViewerLayoutTests`).

**Passe complète** : verte, 2 712 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Bancs** (grille et vue agrandie touchées) : étoile 81 102 méd 38, 12 374 méd
30 ; plus long blocage 75 / 31 ; recherche 10 000 : 406, 30 000 : 1 162.
Pas de régression.

**Contrôles manuels.** Grille : flèches, clic, ⇧-clic, étoile sur une
sélection, retour de la vue agrandie (cellule visible, ancre gardée au
redimensionnement). Vue agrandie : flèches, 100 %, miniature estompée d'une
photo indisponible.

## B6 — catalogue : rapprochement et `Catalog` découpés (faite)

**Ce qui a bougé** (déplacement, sections entières) :
- `CatalogRelocation.swift` : les types publics (`RelocationCause` …
  `RelocationReconciliation`) → `CatalogRelocationTypes.swift` ; la section
  « Défaire (règle R10) » → `CatalogRelocation+Undo.swift`. La migration v7
  **n'est pas touchée** (reste en place, octet pour octet).
- `CatalogRelocationProposals.swift` : les types publics
  (`RelocationCandidateInfo` … `RelocationConfirmResult`) →
  `CatalogRelocationProposalTypes.swift` ; les sections « Aperçu et
  confirmation » et « Refus mémorisé » (qui partagent le contexte de
  rattachement privé) → `CatalogRelocationConfirmation.swift`.
- `Catalog.swift` : les sections « Bibliothèques » → `Catalog+Libraries.swift`
  et « Photos » → `Catalog+Photos.swift`. Migrations, décisions et
  observations restent en place.
Les sections d'une classe ou d'une extension sont placées dans
`extension Catalog { … }` : seules l'ouverture et la fermeture sont neuves.
Aucune requête, aucun schéma, aucune migration ne change.

**Visibilité élargie** (privé → interne à `CullingCore`, rien de public) :
`Catalog.library(from:)`, `Catalog.photo(from:)` (lecture de lignes),
`hasOpenDeparture`, `DataSnapshot`, `dataSnapshot(of:db:)`,
`candidateInfo(_:path:db:)`, `candidateKey(…)`, `collectionNames(_:db:)`.
`attachContext` et `AttachContext` restent privés (déplacés avec leurs seuls
utilisateurs). Outil : `widen.sh` considérait à tort une compilation sans
erreur « inaccessible » comme réussie ; un diagnostic de type de fermeture
masquait deux membres. Corrigé (le script exige désormais une compilation
sans aucune erreur).

**Exception accordée par l'auteur : `ThumbnailDiskIndex.swift` (637 lignes)
reste d'un bloc.** Une seule classe de cache disque, partagée entre fils,
dont l'état (une quinzaine de propriétés) est protégé par un verrou et une
file de maintenance privés. La découper en extensions exposerait cet état au
module et rendrait l'invariant « tout accès sous le verrou » invérifiable à la
lecture d'un seul fichier.

**Tailles.** `CatalogRelocation.swift` 800 → 489 (+ `CatalogRelocationTypes`
133, `CatalogRelocation+Undo` 184) ; `CatalogRelocationProposals.swift` 788 →
245 (+ `CatalogRelocationProposalTypes` 180, `CatalogRelocationConfirmation`
369) ; `Catalog.swift` 698 → 454 (+ `Catalog+Libraries` 130,
`Catalog+Photos` 122).
**Membres non privés d'`AppModel`** : 518 (inchangé).

**Sabotages** (annulés, `cmp` identique) :
1. Défaire ne distingue plus le fichier changé → `RelocationDiscoveryTests.testUndoIsRefused…` ;
2. deux décisions différentes sans choix exigé → 3 tests `RelocationProposalModelTests` ;
3. retrait de bibliothèque sans effet → 3 tests `LibraryWithdrawalModelTests` ;
4. ordre de lecture des photos inversé → 3 tests `LibraryPresentationModelTests`.

**Passe complète** : verte, 2 712 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Bancs** : étoile 81 102 méd 37, 12 374 méd 29 ; recherche 10 000 : 415,
30 000 : 1 160. Pas de régression.

**Contrôles manuels.** Ajouter un dossier, retirer puis réajouter une
bibliothèque ; feuille « Rapprochements » : confirmer, refuser, défaire.

**Bilan du bloc B.** Fichiers au-dessus de 500 lignes : 17 → 4
(`AppModel` 4 894, `HEICNoteWriter` 695 et `CatalogRatings` 597 attendent
le bloc W ; `AppModel+ContentSearchModel` 550 attend C9) ; plus
`ThumbnailDiskIndex` 637 en exception.

## C1 — informations de la photo sélectionnée (faite)

**Ce qui a bougé.** `keywordInfo`, `keywordInfoPhotoID`, `peopleInfo`,
`peopleInfoPhotoID` et les deux abonnements (`keywordSubscription`,
`peopleInfoSubscription`) quittent `AppModel` pour
`SelectedPhotoInfoModel` (`@MainActor final class`, observé : inspecteur).
Méthodes : `keywords(of:)`, `people(of:)` (rien tant que le catalogue n'a pas
répondu pour CETTE photo), `follow(_:in:isSelected:)` (corps repris de
`selectionChangedForKeywords`, la garde « encore sélectionnée » passe par la
fermeture), `stopObserving()`. Relais `objectWillChange` comme en A1-A3.
`AppModel` garde `selectedKeywordInfo` et `selectedPeopleInfo` : ils
**combinent** la sélection et l'information (façade justifiée, §2), et
`selectionChangedForKeywords` (une ligne). `shutDown` appelle
`selectedPhotoInfo.stopObserving()` à la place des deux remises à zéro.
Aucune vue ni aucun test ne change d'accès.

**Tailles.** `AppModel.swift` 4 894 → 4 865 ; `SelectedPhotoInfoModel` 57.
**Membres d'`AppModel`** : non privés 518 → 519 (+ `selectedPhotoInfo` ; les
membres sortis étaient tous privés) ; privés 217 → 211.

**Caractérisation** : `SelectedPhotoInfoCharacterizationTests` (3 tests,
verts avant extraction) — jamais l'information de la photo précédente (ni
mots-clés ni personnes), suivi du catalogue pour la seule photo choisie,
relais vers les vues.

**Sabotages** (annulés, `cmp` identique) :
1. mots-clés jamais suivis → 3 tests `KeywordPanelTests` ;
2. personnes jamais suivies → `PeopleModelTests.testAKeywordNamedLikeAPerson…` ;
3. relais retiré → `SelectedPhotoInfoCharacterizationTests.testViewsObserving…` ;
4. réponse rangée sans sa photo (réponse d'une autre photo acceptée) → 3 tests `KeywordPanelTests`.

**Passe complète** : verte, 2 715 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Bancs** (inspecteur) : étoile 81 102 méd 37, 12 374 méd 30 ; recherche
10 000 : 412, 30 000 : 1 145. Pas de régression.

**Contrôles manuels.** Inspecteur : passer vite d'une photo à l'autre, les
mots-clés et personnes affichés sont toujours ceux de la photo choisie ;
ajouter un mot-clé à la photo sélectionnée, il apparaît.

## C2 — présentation de la bibliothèque (faite)

**Ce qui a bougé.** `advanceAfterDecision`, `automaticTechnicalReading`,
`sortDirection`, `displayMode`, `showThumbnailFileNames`,
`keepInspectorVisible`, `presentationRevealToken` (→ `revealToken`),
`openPresentationMenu` (→ `openMenu`), la clé `advancePreferenceKey`, la
lecture des préférences de l'`init` et les deux réglages sans coordination
(`setShowThumbnailFileNames`, `setKeepInspectorVisible`) quittent `AppModel`
pour `LibraryPresentationModel` (`@MainActor final class`, observé, relais).
Le modèle adopte et mémorise : `adoptSortDirection` (rend `false` sans rien
écrire si le sens est déjà le bon), `adoptDisplayMode` (écrit puis révèle),
`revealPrimary`, `open`/`closeMenu`, `setAdvanceAfterDecision`,
`setAutomaticTechnicalReading`. `AppModel` garde ce qui coordonne : 
`setSortDirection` (recherche par contenu, recalcul de la grille, l'ordre
« écrire, recalculer, révéler » est conservé), `setDisplayMode`,
`togglePresentationMenu` (abandon du brouillon de filtres),
`closePresentationMenu` (clavier), `setAdvanceAfterDecision` (focus de
l'inspecteur), `setAutomaticTechnicalReading` (lecture technique), et la façade
`showsInspector` (préférence + sélection). Les préférences sont lues au même
moment de l'`init` qu'avant.
Accès changés : vues (`DecisionPanel`, `FilterBar`, `LibraryContent`,
`MediaHubCullingApp`, `PhotoArea`, `PhotoPreview`), extensions
(`AppModel+FilterHeader`, `TechnicalReadingSession`) et 14 fichiers de tests
(`model.presentation.x`, `LibraryPresentationModel.advancePreferenceKey`).

**Tailles.** `AppModel.swift` 4 865 → 4 811 ; `LibraryPresentationModel` 117.
**Membres non privés d'`AppModel`** : 519 → 509.

**Caractérisation** : `LibraryPresentationCharacterizationTests` (4 tests,
verts avant extraction) — six préférences écrites puis relues par un nouveau
modèle, jeton seulement sur un vrai changement et menu fermé par un choix,
menu qui bascule et rend le clavier seulement s'il était ouvert, relais.

**Sabotages** (annulés, `cmp` identique) :
1. mode non mémorisé → 3 tests (caractérisation, `LibraryPresentationModelTests`) ;
2. jeton incrémenté sur le mode déjà actif → caractérisation ;
3. relais retiré → `InspectorVisibilityTests.testTheColumnFollows…` et caractérisation ;
4. avance lue « vraie » par défaut → 3 tests `DecisionSelectionTests`.

**Passe complète** : verte, 2 719 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Bancs** (grille) : étoile 81 102 méd 29, 12 374 méd 21 ; recherche 10 000 :
410, 30 000 : 1 200. Pas de régression.

**Contrôles manuels.** Menus Trier et Affichage (ouvrir, choisir, Échap) ;
vignettes ↔ liste ; noms sous les vignettes ; « Cacher l'inspecteur sans
sélection » ; préférences retrouvées après relance.

## C3 (avec la part « listes » de C4) — listes de collections (faite)

**Écart au plan, justifié.** C3 et C4 partagent les mêmes listes : relecture
immédiate commune (`refreshCollectionsNow` relit les deux), remise à zéro
commune, recherche d'une collection par identifiant dans les deux tables. Un
seul type les porte. Les feuilles (`collectionDraft`, création/renommage et
leur validation, `pendingCollectionDeletion`, `pendingMissingForgetID`)
restent dans `AppModel` : leur validation touche la portée, le panneau de
filtres, le bilan de groupe et l'erreur affichée (coordination). C4 ne garde
donc que l'ajout et le retrait de membres, qui écrivent le catalogue et la
portée : ils restent aussi dans `AppModel` (coordination).

**Ce qui a bougé.** `collections`, `manualCollections`,
`membershipCollectionIDs`, les abonnements (`collectionSubscription`,
`manualCollectionSubscription`, `membershipSubscription`) et
`membershipPhotoID` → `CollectionListsModel` (`@MainActor final class`,
observé, relais). Méthodes : `observe(catalog:libraryID:isDisplayed:onManual:)`
(la sortie d'une collection active supprimée ailleurs reste dans `AppModel`,
appelée par `onManual` après adoption de la liste, comme avant),
`refreshNow`, `followMembership` (lecture immédiate puis observation, gardes
inchangées), `refreshMembershipNow`, `knownCollection`,
`selectedPhotoCollections`, `reset`, `stopObserving`. Accès changés : 3 vues
(`CollectionMembershipPanel`, `CollectionSidebar`, `ManualCollectionSection`)
et les tests (`model.collectionLists.x`).
Incident d'outil : la substitution « nom nu → `collectionLists.nom` » avait
aussi touché 5 commentaires (« collections ») ; rétablis avant compilation.
Vérifié que les substitutions de C1 et C2 n'avaient touché aucun commentaire.

**Tailles.** `AppModel.swift` 4 811 → 4 779 ; `CollectionListsModel` 112.
**Membres non privés d'`AppModel`** : 509 → 507.

**Caractérisation** : `CollectionListsCharacterizationTests` (4 tests, verts
avant extraction) — les deux listes suivent le catalogue, appartenances jamais
celles de la photo précédente (lues tout de suite puis suivies), collection
affichée supprimée ailleurs → retour à la bibliothèque, relais.

**Sabotages** (annulés, `cmp` identique) :
1. suppression ailleurs ignorée → caractérisation ;
2. appartenances non lues tout de suite → caractérisation, `ManualCollectionModelTests` ;
3. relais retiré → caractérisation ;
4. relecture immédiate sans les manuelles → 3 tests `ManualCollectionGridTests`.

**Passe complète** : verte, 2 723 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Bancs** : étoile 81 102 méd 27, 12 374 méd 21 ; recherche 10 000 : 415,
30 000 : 1 207. Pas de régression.

**Contrôles manuels.** Barre latérale : créer, renommer, supprimer une
collection intelligente et une manuelle ; inspecteur : « Collections » de la
photo sélectionnée en changeant vite de photo ; supprimer la collection
affichée.

**C5 (retrait d'une bibliothèque) : non faite, décision.** Tout y est
coordination de la bibliothèque active (sessions, session sémantique, vue
agrandie, choix de la voisine) ; seul `pendingLibraryWithdrawal` sortirait,
pour un gain de quelques lignes et une indirection de plus. Elle reste dans
`AppModel`, dont c'est le rôle (§3 : « bibliothèque active »).

## C6 — glissement de photos (faite)

**Ce qui a bougé.** `photoDragCount` (→ `count`), `photoDropCue` (→ `cue`),
`draggedPhotos` (→ `payload`, `private(set)`), `photoDropChrome(manualID:)` et
`(smartID:)` (→ `chrome`), `finishPhotoDrag` (→ `finish`),
`clearPhotoDropTarget` (→ `clearTarget`) → `PhotoDragModel`
(`@MainActor final class`, observé, relais). `setTarget(_:acceptsManual:)`
garde la logique de surbrillance ; la règle d'acceptation (collection manuelle
de la même bibliothèque, celle qui est affichée) est passée par `AppModel`,
qui garde `setPhotoDropTarget`, `beginPhotoDrag` (développe les couples avec
`browseEntries` puis fige), `dropDraggedPhotos` (écrit des appartenances dans
le catalogue, bilan de groupe) et `refusePhotoDrop` (bilan). Le modèle
n'écrit jamais rien. Accès changés : `PhotoDragSupport`, `CollectionSidebar`,
`ManualCollectionSection`, `PhotoArea`, `LibrarySidebar` et 4 fichiers de
tests.

**Tailles.** `AppModel.swift` 4 779 → 4 738 ; `PhotoDragModel` 63.
**Membres non privés d'`AppModel`** : 507 → 502.

**Caractérisation** : `PhotoDragCharacterizationTests` (2 tests, verts avant
extraction) — surbrillance seulement pendant un glissement, nombre figé,
quitter une ligne garde le glissement, la fin efface tout ; relais.

**Sabotages** (annulés, `cmp` identique) :
1. nombre non figé → caractérisation, `CapturePairLifecycleTests` ;
2. la fin garde les photos figées → caractérisation, `PhotoDragModelTests` ;
3. relais retiré → caractérisation, `PhotoDragSidebarTests` ;
4. **non repéré** (lacune antérieure, notée) : une collection manuelle d'une
   autre bibliothèque acceptée en surbrillance. Aucun test ne monte deux
   bibliothèques pendant un glissement ; le dépôt lui-même reste refusé par
   `dropDraggedPhotos` (garde inchangée, couverte).

**Passe complète** : verte, 2 725 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques). Pas de bancs (ni clic, ni grille, ni
recherche, ni inspecteur touchés).

**Contrôles manuels.** Glisser une photo puis plusieurs sur une collection
manuelle (surbrillance, dépôt, message) ; sur une collection intelligente
(refus) ; relâcher hors cible.

**C7 (vue agrandie et comparaison) : reportée, décision.** Ouverture,
fermeture et pas à pas lisent et écrivent la sélection, la grille affichée,
le panneau de filtres et le clavier à chaque ligne ; un sous-modèle ne
porterait que trois booléens et un identifiant, la logique restant dans
`AppModel`. Reprise possible après C14 (portée), quand la grille affichée
aura son propre type.

## C9 (partie fichier) — `AppModel+ContentSearchModel.swift` découpé (faite)

**Ce qui a bougé** (déplacement pur) : la présentation du panneau d'état de
la recherche par contenu (`refreshContentSearchPanelPresentation` et ses aides
privées, `contentSearchLegacyRecipeNotice`,
`contentSearchShowsRedundantModelIndicator`) et l'extension privée de
`SemanticIndexingStatus.Phase` → `AppModel+ContentSearchPanel.swift`. Reste :
le cycle de vie du modèle sémantique (disponibilité, import, remplacement,
restauration, retrait de copie, contrôleur). Aucune visibilité élargie (chaque
membre privé reste avec ses seuls utilisateurs). Comparaison : identique hors
l'ouverture de la nouvelle extension.
**Le type `SemanticModelManager` prévu par C9 n'est pas fait** : ce découpage
ne sert que la limite de taille ; l'extraction du type reste ouverte (§ fin).

**Tailles.** `AppModel+ContentSearchModel.swift` 550 → 369 ;
`AppModel+ContentSearchPanel.swift` 185.
**Membres non privés d'`AppModel`** : 502 (inchangé).

**Sabotages** (annulés, `cmp` identique) :
- repérés : ancienne recette jamais signalée (panneau) →
  `ContentSearchLegacyRecipeAutoStartTests.testLegacyVectorsDoNotStartAnalysis` ;
  disponibilité non adoptée (modèle) → 3 tests `ContentSearchModelAvailabilityTests`.
- **non repérés, même par la passe complète** (lacunes antérieures,
  notées pour la fin) : corpus jamais « trop grand » pour le panneau ; panneau
  bloquant fermé qui reste fermé après un changement de disponibilité ; modèle
  invalide présenté comme « non configuré » ; restauration qui ne retire pas
  le paquet actif. Le code étant identique avant et après, la slice ne crée
  pas ces risques.

**Passe complète** : verte, 2 725 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Bancs** : étoile 81 102 méd 27, 12 374 méd 20 ; recherche 10 000 : 401,
30 000 : 1 213. Pas de régression.

**Contrôles manuels.** Mode Contenu : panneau d'état (modèle absent,
vérification, prêt), Réglages : importer, remplacer, restaurer le modèle
intégré, retirer la copie redondante.

## Plan W7 et W8 (écrit avant les slices, sans attente : consigne de l'auteur)

Deux découpages de fichiers du circuit d'écriture, **déplacements purs** :
aucune ligne de l'écriture ne change, aucun ordre d'appel, aucune garde.
- **W7** `HEICNoteWriter.swift` (695) : `HEICExifNote` (notes Exif d'un item
  HEIC) → `HEICExifNote.swift` ; la section « Vérification » de
  `HEICNoteWriter` (autocontrôle) → `HEICNoteWriter+Verification.swift`.
- **W8** `CatalogRatings.swift` (597) : la section de synchronisation des notes
  (`ratingSync`, `reconcileCurrentRating`, `observeRatingSync`,
  `reconcileRating`, `adoptRatingConflicts`, `fetchRatingSync`) →
  `CatalogRatingSync.swift`.
Les fichiers neufs portent du code couvert par une exemption de littéraux
(`heic_internal_diagnostics`, `catalog_invalid_read_developer`) : ils sont
ajoutés **à la même exemption**, pour la même raison (le texte déplacé ne
change pas de nature), sans en créer de nouvelle. Contrôles : tests HEIC,
notes et écritures (`HEIC*`, `Rating*`, `NoteWrite*`, `FileWrite*`), deux
sabotages au moins, passe complète, bancs de l'étoile (écriture de la note).

## W7 — `HEICNoteWriter.swift` découpé (faite)

**Ce qui a bougé** (déplacement pur, plan ci-dessus) : `HEICExifNote` →
`HEICExifNote.swift` ; la section « Vérification » (`verify`, `sameSemantics`)
→ `HEICNoteWriter+Verification.swift` dans `extension HEICNoteWriter`.
Admission et écriture restent dans `HEICNoteWriter.swift`, octet pour octet.
Aucune visibilité élargie. Comparaison : identique hors l'ouverture de
l'extension.
**Exemption** : les deux fichiers neufs sont ajoutés à
`heic_internal_diagnostics` (diagnostics d'écriture HEIC jamais affichés
bruts) : c'est le même texte, déplacé ; aucune exemption neuve. Plafond `0`
pour chacun.

**Tailles.** `HEICNoteWriter.swift` 695 → 411 ; `HEICExifNote` 165,
`HEICNoteWriter+Verification` 127.

**Sabotages** (annulés, `cmp` identique) :
1. `RatingPercent` 50 lu comme 2 étoiles → `HEICGainMapFamilyTests.testPercentConversions…` ;
2. autocontrôle qui compte un écart hors zone même nul → 3 tests `HEICFileWriteProtectionTests` ;
3. autocontrôle qui dit toujours les propriétés changées → les mêmes 3 tests.
Non repérés (lacune antérieure, notée) : un autocontrôle **aveugle** (écart
hors zone ou longueur ignorés). Les tests ne lui soumettent que des écritures
correctes ; aucun ne lui présente une sortie corrompue.

**Passe complète** : verte, 2 725 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Banc de l'étoile** : 81 102 méd 29, écrite 372 ; 12 374 méd 21, écrite 138.
Pas de régression.

**Contrôles manuels** (bibliothèque de test, écriture activée) : noter une
photo HEIC, la relire dans l'inspecteur ; retirer la note.

## W8 — `CatalogRatings.swift` découpé (faite)

**Ce qui a bougé** (déplacement, plan ci-dessus) : la synchronisation des
notes (`ratingSync(forPhoto:)`, `reconcileCurrentRating`, `observeRatingSync`,
`reconcileRating`, `adoptRatingConflicts`, les deux `fetchRatingSync`,
`ratingSync(from:)`) → `CatalogRatingSync.swift`, dans `extension Catalog`.
Aucune requête, aucune règle, aucun schéma ne change.
**Visibilité élargie** (privé → interne à `CullingCore`) :
`Catalog.ratingValue(_:db:)`, lu par l'écriture des notes (resté) et par la
réconciliation (déplacée). Seule ligne différente avec l'enveloppe.
**Exemption** : `CatalogRatingSync.swift` ajouté à
`catalog_invalid_read_developer` (même texte déplacé, même raison). Plafond `0`.

**Tailles.** `CatalogRatings.swift` 597 → 467 ; `CatalogRatingSync` 134.

**Sabotages** (annulés, `cmp` identique) :
1. accord fichier jamais relu → 3 tests `RatingSyncCatalogTests` ;
2. « garder la note locale » ignoré → `RatingSyncCatalogTests.testARestoreKeepsTheLocalRating…` ;
3. **non repéré** (lacune antérieure, notée) : un effacement local (« sans
   note » posé dans Culling) ignoré par la réconciliation.

**Passe complète** : verte, 2 725 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Banc de l'étoile** : 81 102 méd 27, écrite 362 ; 12 374 méd 20, écrite 137.
Pas de régression.

**Contrôles manuels** (bibliothèque de test) : note changée dans le fichier
par un autre logiciel puis relue ; note posée dans Culling puis fichier remis
sans note.

**Fichiers au-dessus de 500 lignes après W8** : `AppModel.swift` (4 738)
seulement, plus l'exception `ThumbnailDiskIndex.swift` (637).

## C8 — lecture technique (faite)

**Ce qui a bougé.** L'état (`technicalReadings` → `readings`, `technicalJob`
→ `job`, `technicalNotice` → `notice` en `private(set)`, tâche, porte,
`technicalJobIsAutomatic` → `isAutomaticJob` en `private(set)`, attente de
stabilisation, photo suspendue, crochet de mesure, délai) et toute la logique
de l'ancienne extension `TechnicalReadingSession.swift` (demande, annulation,
abandon, attente, action, présentation, automatisme, intégration, abonnement)
→ `TechnicalReadingModel` (`@MainActor final class`, observé, relais).
`TechnicalReadingSession.swift` ne garde que `TechnicalJobStatus` et
`TechnicalRunGate`. Le modèle lit l'app par un `Context` de fermetures
(bibliothèque, principale, ordre de la sélection, photos, racine, catalogue,
réglage automatique, décodage de la vue), branché une fois dans `init` ; il
n'écrit que la table technique du catalogue (inchangé). `AppModel` garde
`setAutomaticTechnicalReading` (réglage, puis `automaticSettingChanged`, puis
focus), la façade `technicalComparisonWarning` (elle combine comparaison et
lectures) et `viewerIsDecoding` (privé : vue agrandie et comparaison).
`job` reste `@Published var` : un test de mise en page le pose directement,
comme avant. Accès changés : `PhotoPreview`, `PhotoComparison` et 4 fichiers
de tests.

**Tailles.** `AppModel.swift` 4 738 → 4 737 (les propriétés sortent, le
contexte entre) ; l'extension de 309 lignes devient `TechnicalReadingModel`
(336) plus `TechnicalReadingSession` (47).
**Membres non privés d'`AppModel`** (fichier principal) : 502 → 482 ; les
membres de l'ancienne extension ne sont plus des membres d'`AppModel`.

**Caractérisation** : `TechnicalReadingCharacterizationTests` (3 tests, verts
avant extraction, stables sur 5 passes) — refus publié et avis effacé par une
demande valide ; automatisme annulé sans relance tant que la principale ne
change pas ; changement de bibliothèque qui abandonne une demande en cours
sans enregistrer sa lecture.

**Sabotages** (annulés, `cmp` identique) :
1. relais retiré → caractérisation (refus publié) ;
2. annulation d'un automatisme sans suspension → caractérisation ;
3. abandon qui garde la demande → caractérisation ;
4. **non repéré** (lacune antérieure, notée) : couper l'automatisme sans
   passer la demande automatique en « annulée ». La porte annulée la termine
   en « annulée » de toute façon ; seul l'état intermédiaire diffère.

**Passe complète** : verte, 2 728 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Bancs** (inspecteur touché) : étoile 81 102 méd 26, 12 374 méd 21 ;
recherche 10 000 : 420, 30 000 : 1 208. Pas de régression.

**Contrôles manuels.** Inspecteur : lecture automatique à la sélection,
bouton « Lire » sur un groupe, annulation pendant la lecture, interrupteur
automatique ; comparaison de deux photos lues dans des conditions
différentes (avertissement) ; changer de bibliothèque pendant une lecture.

**C11 (photos semblables) : pas de type neuf, décision.** Le type existe
déjà (`SimilarPhotoSearchController`). `AppModel+SimilarPhotoSearch.swift`
(273) ne fait que relier ce contrôleur à la recherche par contenu, au corpus,
à la projection et au focus : c'est de la coordination, comme C5.

## Plan W2 — autorisation d'écriture (écrit avant la slice)

**Sort** vers `WriteAuthorizationModel` (`@MainActor final class`, observé,
relais : `DecisionPanel` affiche l'avis) : `writeNotice` (→ `notice`),
`writeGrantInvalid` (→ privé, avec `grantFailed` / `grantWorks`),
`writeBookmarkUsable`, `raiseWriteNotice`, `refreshWriteNotice` (reçoit la
liste des bibliothèques et la bibliothèque affichée),
`libraryMenuOffersAuthorization`. Uniquement de l'état et des règles déjà
dans `WriteAuthorizationRules` ; le modèle n'ouvre aucun signet, n'écrit ni
le catalogue ni un fichier.
**Reste dans `AppModel`** (coordination : liste des bibliothèques, catalogue,
accès, écritures en attente, focus, erreur de décision) :
`authorizeFromNotice`, `authorizeFromLibraryMenu`, `authorizeWrites`,
`claimWriteBookmark`, `writeBookmarkOpens`, `activateNotesWriting`, les
commandes de menu et les `store…Choice`, le `WriteAuthorizationFlow`.
**Ordre des appels inchangé** à chaque site : chaque appel de règle est
remplacé sur place par l'appel au modèle.
**Risque** : faible à moyen (circuit d'écriture, mais aucune ligne
d'écriture ne bouge). Contrôles : `WriteAuthorization*`, `*WriteActivation*`,
`FileWrite*`, `LibraryAddWriteChoice*`, deux sabotages au moins, passe
complète, bancs de l'étoile (la note passe par `notesWritable`).

## W2 — autorisation d'écriture (faite)

**Ce qui a bougé** (plan ci-dessus, suivi tel quel) : `writeNotice` →
`writeAccess.notice`, `writeGrantInvalid` → privé dans le modèle
(`grantFailed` / `grantWorks`), `writeBookmarkUsable` → `bookmarkUsable`,
`raiseWriteNotice` → `raise`, `refreshWriteNotice` → `refresh(libraries:selectedLibraryID:)`,
`libraryMenuOffersAuthorization` → `menuOffersAuthorization`, et la remise à
zéro au changement de bibliothèque → `dismiss()`. Type :
`WriteAuthorizationModel` (52 lignes, observé, relais). Chaque appel est
remplacé sur place : aucun ordre d'appel ne change. Le parcours
d'autorisation, les menus, `store…Choice`, la reprise des écritures et le
`WriteAuthorizationFlow` restent dans `AppModel`. Accès changés :
`DecisionPanel`, `LibrarySidebar` et 6 fichiers de tests.

**Tailles.** `AppModel.swift` 4 737 → 4 710 ; `WriteAuthorizationModel` 52.
**Membres non privés d'`AppModel`** : 482 → 481 (l'avis ; les autres
membres déplacés étaient privés).

**Caractérisation** : `WriteNoticeCharacterizationTests` — l'avis suit le
dernier geste (notes puis décisions), sans aucune fenêtre ; une autre
bibliothèque fait tomber l'avis et le retour ne le repose pas sans nouveau
geste (2 tests, verts avant extraction, stables sur 3 passes). Un troisième
test, **ajouté après l'extraction** parce qu'il ne peut exister qu'avec le
sous-objet : `dismiss()` publie exactement un changement du modèle de l'app
(relais). Le relais retiré n'était repéré par aucun autre test ; il l'est
maintenant.

**Incident (corrigé avant le commit).** La caractérisation a d'abord été
écrite sous le nom `WriteAuthorizationCharacterizationTests.swift`, **qui
existait déjà** (6 tests de la slice 091) : le fichier a été écrasé. La
première passe complète l'a montré (2 725 réussis au lieu de 2 731 ; la
comparaison des noms de tests a désigné les 6 manquants). Le fichier a été
restauré à l'identique depuis `HEAD` et la caractérisation renommée
`WriteNoticeCharacterizationTests`. Contrôle fait sur tout le chantier
depuis `chantier-depart` : aucun `func test` supprimé, chaque fichier de
tests modifié a autant de lignes retirées qu'ajoutées (accès renommés),
assertions 14 994 → 15 191. Les fichiers de caractérisation des slices
précédentes ont tous été **ajoutés** (vérifié). Désormais, l'existence du
fichier est vérifiée avant toute création.

**Sabotages** (annulés, `cmp` identique) :
1. changement de bibliothèque qui garde l'avis → caractérisation ;
2. signet invalide ignoré → `FileWriteModelTests`, `WriteAuthorizationFlowTests`,
   `WriteAuthorizationNoticeTests` ;
3. avis jamais retiré → 3 tests `WriteAuthorizationFlowTests` ;
4. relais retiré → repéré seulement par le test de relais ajouté (voir plus haut).

**Passe complète** : verte, 2 731 réussis, 90 sautés, 0 échec (seconde
passe, après la restauration). **Avertissements** : 73 (identiques).
**Banc de l'étoile** : 81 102 méd 28, écrite 363 ; 12 374 méd 21, écrite 136.
Pas de régression.

**Contrôles manuels** (bibliothèque de test jamais autorisée) : noter,
décider, ajouter un mot-clé → avis du bon type, aucune fenêtre ; « Autoriser… »
de l'avis ; menu de la bibliothèque (réparer un signet) ; changer de
bibliothèque puis revenir : pas d'avis.

## Plan W1 — sélecteur de mots-clés (écrit avant la slice)

**Sort** vers `KeywordPickerModel` (`@MainActor final class`, observé,
relais) : `keywordPickerOpen` (→ `isOpen`, `private(set)`),
`keywordPickerQuery` (→ `query`, réglable : lié au champ de saisie),
`keywordNotice` (→ `notice`, `private(set)`, posé par `setNotice`), les
cibles figées à l'ouverture (`targetIDs`, bibliothèque), l'ouverture et la
fermeture, le filtrage des choix, et l'association dans le catalogue
(mot-clé connu, mot-clé créé) avec son avis. Le modèle reçoit le catalogue en
paramètre et rend ce qui a été associé.
**Reste dans `AppModel`** : `toggleKeywordPicker` (la cible des gestes vient
de la sélection), `addKnownKeyword` / `createKeyword` (appellent le modèle,
puis, si demandé, `considerKeywordWrite` : décision d'écrire dans le fichier,
avis d'autorisation, `KeywordWriteCoordinator`), le bilan d'écriture du
coordinateur (posé par `setNotice`), `sectionKeywords`, `sectionPresences`,
`keywordTargetCoverages` (ils combinent cibles et informations de la photo
sélectionnée) et la façade `keywordPickerChoices` (catalogue + requête).
**Ordre inchangé** : l'avis est posé avant la décision d'écrire, comme avant.
La vue lie le champ par une `Binding` explicite (le sous-modèle est une
constante de l'app).
**Risque** : faible à moyen (aucune ligne d'écriture dans un fichier ne
bouge). Contrôles : `Keyword*`, `Inspector*`, `WriteAuthorization*`, deux
sabotages au moins, passe complète, bancs (inspecteur).

## W1 — sélecteur de mots-clés (faite)

**Ce qui a bougé** (plan ci-dessus, suivi tel quel) : `keywordPickerOpen`
→ `keywordPicker.isOpen`, `keywordPickerQuery` → `keywordPicker.query`,
`keywordNotice` → `keywordPicker.notice` (posé par `setNotice`, y compris
par le bilan du `KeywordWriteCoordinator`), cibles figées, `closeKeywordPicker`
→ `keywordPicker.close()`, association d'un mot-clé connu et création →
`addKnown` / `create`, qui rendent ce qui a été associé. Type :
`KeywordPickerModel` (82 lignes, observé, relais). `AppModel` garde
`toggleKeywordPicker`, `addKnownKeyword` / `createKeyword` (modèle, puis
`considerKeywordWrite` si demandé : même ordre), `sectionKeywords`,
`sectionPresences`, `keywordTargetCoverages` et la façade
`keywordPickerChoices`. Le champ de saisie de `KeywordAssociationPicker` est
lié par une `Binding` explicite. Accès changés : `KeywordAssociationPicker`,
`KeywordPanel` et 4 fichiers de tests.
Un premier remplacement trop large a touché `WriteAuthorizationText.keywordNotice`
(une autre chose) dans un fichier de tests : vu à la compilation, fichier
restauré depuis `HEAD` avant toute suite ; les autres changements ont été
relus un par un.

**Tailles.** `AppModel.swift` 4 710 → 4 681 ; `KeywordPickerModel` 82.
**Membres non privés d'`AppModel`** : 481 → 478.

**Caractérisation** : `KeywordPickerCharacterizationTests` (2 tests, verts
avant extraction, stables sur 3 passes ; nom vérifié libre avant création) —
cibles figées à l'ouverture (association, présences, choix, couvertures) et
reprise par la sélection à la fermeture ; réouverture avec requête vide,
bascule qui ferme et publie, refus d'ouvrir sans cible, nom vide sans avis.
Montage sans lecture des mots-clés : la couverture enregistrée est
« partielle », comportement actuel.

**Sabotages** (annulés, `cmp` identique) :
1. relais retiré → caractérisation ;
2. cibles non figées (seule la dernière) → `KeywordAssociationModelTests` ;
3. fermeture qui garde la requête → caractérisation ;
4. écriture jamais demandée après un ajout → `KeywordAssociationModelTests`,
   2 tests `KeywordWriteActivationTests`.

**Passe complète** : verte, 2 733 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Bancs** (inspecteur) : étoile 81 102 méd 29, 12 374 méd 24 ; recherche
10 000 : 411, 30 000 : 1 174. Pas de régression.

**Contrôles manuels.** Inspecteur, « + » des mots-clés : chercher, choisir,
créer ; sélection de plusieurs photos puis changement de sélection pendant
que le sélecteur est ouvert (les photos visées ne changent pas) ; Échap
ferme ; bibliothèque autorisée : le bilan d'écriture s'affiche.

## Arrêt (2026-12-19, 02:40) — session verrouillée, passe complète impossible

**Cause.** L'écran du Mac s'est éteint à 02:12 et la session est verrouillée
(`CGSSessionScreenIsLocked = Yes`). Dans cet état, aucune fenêtre ne peut être
principale et active : `ViewerModelTests.testSpaceIsRefusedUnderTheSameGuardAsTheDecisions`
échoue (ligne 203, « la garde levée, Espace ouvre bien »), **y compris sur
`HEAD` sans aucun changement** (3 essais isolés). Il passe dès que l'écran est
allumé (2 essais après `caffeinate -u`, avant que le verrouillage ne
l'éteigne de nouveau). `caffeinate -d` ne garde pas l'écran allumé derrière
l'écran de verrouillage. Ce n'est ni le code ni le test : c'est l'état de la
machine. Point d'arrêt de la section 6 (passe complète pas verte), sans
toucher au test.

**W1 : bancs à refaire.** La passe complète de W1 a fini à 02:11 (écran
allumé, valide). Ses bancs (02:13 et 02:15), puis leur reprise (02:21-02:30),
ont tourné **écran verrouillé**. Les valeurs sont dans la plage habituelle
(étoile 81 102 méd 29 / 30, 12 374 méd 24 / 23 ; recherche 10 000 : 411 / 398,
30 000 : 1 174 / 1 179), mais elles ne satisfont pas la règle « fenêtre
affichée ». Toutes les mesures précédentes ont été prises écran allumé
(vérifié dans `pmset -g log` : l'écran était éteint de 21:21 à 23:41 le 18,
sans aucun banc dans cet intervalle).

**C13 — couples (presque faite, mise de côté).** Rangée dans
`stash@{0}` (« chantier C13 CapturePairBrowsing… »), arbre propre.
Contenu : `CapturePairBrowsing` (65 lignes, observé, relais :
`consultedByEntry`, couples enregistrés, recherche du couple d'une entrée ou
de la sélection, couples liés visés) ; `AppModel` garde consultation
(prévisualisation, vue agrandie, comparaison), séparation et regroupement,
`pairContext`, `consultedFile`, la clause des fichiers concernés. AppModel
4 681 → 4 662 lignes. Caractérisation `CapturePairBrowsingCharacterizationTests`
(2 tests, verts avant extraction). Sabotages 4/4 repérés (relais, consultation
non retenue, effacement qui garde le choix, couple d'un DNG ignoré). Passe
complète, écran verrouillé : 2 734 réussis, 90 sautés, **1 échec** (le test
ci-dessus, environnement). Avertissements et bancs : pas faits.

**Reprise** (écran allumé et session ouverte) :
1. `git stash pop` (sur `refactor/appmodel-types`, arbre propre) ;
2. passe complète, avertissements et bancs de C13 (bancs aussi pour W1) ;
3. si tout est vert : entrée de journal C13, commit
   `refactor(capture-pairs): extract CapturePairBrowsing from AppModel (chantier 21)` ;
4. suite du plan : C14 (portée), C12 (barre de filtres), C10 (recherche par
   contenu), C15 (relance de bibliothèque), W3 à W6, C7 ; puis rapport final
   (section 8).

**État au moment de l'arrêt.** Dernier commit : `52ada05` (W1, chantier 20).
`AppModel.swift` 5 009 → 4 681 lignes ; membres non privés 536 → 478.
Fichiers de `Sources` au-dessus de 500 lignes : `AppModel.swift` seul, plus
l'exception `ThumbnailDiskIndex.swift` (637). Passe complète de `52ada05` :
2 733 réussis, 0 échec (écran allumé). Avertissements : 73, identiques au
départ.

## Reprise (2026-12-19, 07:19) — écran allumé, session ouverte

Branche `refactor/appmodel-types`, arbre propre, `stash@{0}` (C13) rendu par
`git stash pop`. Écran allumé (`pmset -g log` : « Display is turned on » à
07:19), session ouverte (`CGSSessionScreenIsLocked` absent).

**Bancs de ce matin : machine plus lente, pas le code.** Le premier banc de
C13 a donné étoile 81 102 méd 49 (12 374 : 35), contre 27-29 hier soir. Le
même banc sur `HEAD` sans C13 (W1, C13 mis de côté le temps de la mesure) :
50 / 33. Sur `36f2efc` (W2, mesuré 28 / 21 hier), construit dans un worktree
jetable hors du dépôt puis retiré : 42 / 33. Time Machine (`backupd`) tournait
et la session était active (WindowServer ≈ 25 % du processeur). Mesures
alternées, mêmes conditions :

| passe | W2 81 102 | W2 12 374 | C13 81 102 | C13 12 374 |
|---|---|---|---|---|
| 1 | 43 | 34 | 43 | 31 |
| 2 | 42 | 30 | 39 | 32 |

C13 est au niveau de W2 : aucune régression imputable. Les comparaisons de ce
jour se font donc contre une référence mesurée le même jour.

**W1, bancs refaits écran allumé** (`HEAD` = W1) : étoile 50 / 33 (même plage
que W2 aujourd'hui) ; recherche 10 000 : 424, 30 000 : 1 228. Pas de
régression.

## C13 — couples : consultation (faite)

**Ce qui a bougé.** `consultedByEntry` et les couples enregistrés de la
bibliothèque affichée → `CapturePairBrowsing` (65 lignes, observé, relais) :
`reload(catalog:libraryID:)`, `clear()`, `consult(_:forEntry:)`,
`consultedFileID(for:)`, `pair(for:entry:)`, `pair(forSelected:entry:)`,
`linkedCouples(in:)`. `AppModel` garde la consultation telle que les gestes la
demandent (prévisualisation, vue agrandie, comparaison), la séparation et le
regroupement (ils écrivent le catalogue puis relisent), `pairContext`,
`consultedFile` et la clause des fichiers concernés. Le bilan d'écriture d'un
couple reste au circuit d'écriture (W4), comme prévu. Accès changés :
`CapturePairLifecycleTests` (1 ligne). Plafond des textes : le nouveau fichier
à 0.

**Tailles.** `AppModel.swift` 4 681 → 4 662 ; `CapturePairBrowsing` 65.
**Membres non privés d'`AppModel`** : 478 → 478 (l'état déplacé était
privé).

**Caractérisation** : `CapturePairBrowsingCharacterizationTests` (2 tests,
verts avant extraction ; nom vérifié libre) — choix consulté retenu par
entrée, perdu avec la bibliothèque, retour sur le JPEG ; contexte du couple et
séparation qui suivent le couple enregistré.

**Sabotages** (annulés, `cmp` identique) :
1. relais retiré → caractérisation ;
2. consultation non retenue → caractérisation,
   `CapturePairConsultationTests`, `CapturePairLifecycleTests` ;
3. `clear()` qui garde le choix → caractérisation ;
4. couple recherché par le seul JPEG (un DNG membre ignoré) →
   caractérisation (contexte du couple).

**Passe complète** : verte, 2 735 réussis, 90 sautés, 0 échec (écran allumé).
**Avertissements** : 73 (identiques).
**Bancs** : voir la reprise ci-dessus (étoile au niveau de W2 mesuré le même
jour ; recherche 10 000 : 424 / 421, 30 000 : 1 175 / 1 174).

**Contrôles manuels.** Couple JPEG + DNG : bascule JPEG/DNG dans
l'inspecteur, la vue agrandie et la comparaison ; changer de photo puis
revenir (le choix reste) ; changer de bibliothèque puis revenir (retour au
JPEG) ; séparer puis regrouper.

## C14 — portée de la vue (faite)

**Ce qui a bougé.** `keywordFilter`, `activeCollectionID`, `memberPhotoIDs`,
`activePerson`, `activePeriod`, `activeNoteFilter`, `ruleCriteria`, les
photos du filtre et de la personne, les trois observations de portée,
`currentScope` et `clearScopeState` → `ViewScopeModel` (138 lignes, observé,
relais) : `current`, `clear()`, `replace(with:)`, des écritures nommées
(`setActiveCollectionID`, `setFilteredPhotoIDs`, `setMemberPhotoIDs`,
`setPersonPhotoIDs`, `setActivePersonDisplayName`) et
`keep…Observation(_:)`. `AppModel` garde `replaceScope(with:)` (fermeture de
la vue agrandie et de la comparaison, `pendingViewChange`, recalcul de la
grille, focus), toutes les entrées et sorties, l'installation des
observations (même ordre : la nouvelle est créée avant que l'ancienne soit
relâchée, comme avec l'affectation d'avant), `shutDown` (même ordre de
relâchement). Les comparaisons « rien n'a changé » des observations restent
dans `AppModel`. Accès changés : 8 vues (`KeywordFilterBar`, `LibraryContent`,
`LibrarySidebar`, `PeopleSection`, `PeriodTree`, `CollectionSidebar`,
`ManualCollectionSection`, `NoteFilterSection`) et 33 fichiers de tests
(accès aux membres déplacés seulement : +205 / −204 lignes, la ligne de plus
est l'entrée du plafond). Trois commentaires de type qui disaient « reste
dans `AppModel` » nomment maintenant `ViewScopeModel`. Plafond des textes :
le nouveau fichier à 0.

**Tailles.** `AppModel.swift` 4 662 → 4 578 ; `ViewScopeModel` 138.
**Membres non privés d'`AppModel`** : 478 → 472.

**Caractérisation** : `ViewScopeCharacterizationTests` (2 tests, verts
avant extraction, stables sur 3 passes ; nom vérifié libre) — période puis
vue des notes qui se remplacent, même période sans effet, sortie sans vue sans
effet, nombre exact de notifications de la fenêtre pour chaque changement
(15, 13, 12, relevés sur le code d'avant) ; changement de bibliothèque qui
efface la période, rien de restauré au retour.

**Sabotages** (annulés, `cmp` identique) :
1. relais retiré → caractérisation seule (aucun test existant ne le voyait) ;
2. `replace(with:)` sans remise à zéro → `ScopeTransitionTests`,
   `ScopeTransitionPeriodTests`, caractérisation ;
3. orthographe de la personne ouverte non suivie →
   `PeopleListCharacterizationTests` ;
4. remise à zéro qui garde la vue des notes → `NoteFilterModelTests` (2),
   caractérisation.

**Passe complète** : verte, 2 737 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Bancs** (grille) : étoile 81 102 méd 40, 12 374 méd 31 (référence du jour,
C13 : 36-43 / 30-32) ; recherche 10 000 : 424 (421-424), 30 000 : 1 280
(1 174-1 228 ; +4 % sur la plus haute, sous 10 %). Pas de régression.

**Contrôles manuels.** Barre latérale : un mot-clé, une collection
intelligente, une collection manuelle, une personne, une période, une vue des
notes, chacun remplaçant le précédent ; la barre au-dessus de la grille et le
bouton de sortie ; retirer une photo de la collection manuelle affichée ;
changer de bibliothèque puis revenir (rien n'est restauré).

## C12 — barre de filtres combinables (faite)

**Ce qui a bougé.** `filters`, `filterSearchText`, `filterSearchMode`,
`contentSearchDraftText`, `isFilterSearchFocused`, les photos du critère de
mot-clé et leur observation → `FilterBarModel` (104 lignes, observé,
relais). Les gardes du champ y sont aussi : `takeSearchText` (mode Nom, texte
changé), `takeDraftText` (mode Contenu, texte changé), `switchMode`, `focus`
(rendent `false` quand rien ne change) ; écritures nommées `setFilters`,
`setKeyword`, `setKeywordIDs`, `keepKeywordObservation`,
`dropKeywordObservation`, `discard`, `clearSearchText`, `setDraftText`,
`resetMode`, `unfocus`. `AppModel` garde `updateFilters` (comparaison,
recalcul, focus), le critère de mot-clé (résolution dans le catalogue,
erreur), le panneau « Filtres », « Tout effacer », l'envoi de la recherche
par contenu et `resetFilterBar` (même ordre d'écriture : mode et brouillon,
tri de session, focus). Les photos du mot-clé sont posées **avant** la
création de l'observation, comme avant. Accès changés : 6 vues
(`FilterSearchField`, `KeywordFilterBar`, `FilterChips`, `FilterNearbyChip`,
`FilterPanelView`, `LibraryContent`), 3 extensions d'`AppModel` et 16
fichiers de tests (accès aux membres déplacés seulement : +109 / −108, la
ligne de plus est l'entrée du plafond). Plafond des textes : le nouveau
fichier à 0.
**Hors slice** : `captureDayStats` et les sources de date et de lieu restent
dans leurs extensions (`AppModel+CaptureDayFilter`, `AppModel+NearbyFilter`)
et leurs types (`CaptureDayFilterSource`, `LocationFilterSource`) : elles
lisent les critères sans les tenir ; les déplacer aurait doublé la slice
pour aucun gain de responsabilité.

**Tailles.** `AppModel.swift` 4 578 → 4 555 ; `FilterBarModel` 104.
**Membres non privés d'`AppModel`** : 472 → 468.

**Caractérisation** : `FilterBarCharacterizationTests` (2 tests, verts
avant extraction, stables sur 3 passes ; nom vérifié libre) — chaque geste de
la barre et du champ avec son nombre exact de notifications (5, 1, 5, 2, 1,
1, 2, 8, relevés sur le code d'avant), gestes sans effet (même texte, même
focus, texte refusé dans l'autre mode), chaque mode garde son texte,
« Tout effacer » garde le mode ; changement de bibliothèque qui remet mode,
brouillons, focus et critères à zéro, rien de restauré au retour.

**Sabotages** (annulés, `cmp` identique) :
1. relais retiré → caractérisation seule ;
2. texte Nom accepté en mode Contenu → caractérisation seule ;
3. remise à zéro qui garde le texte → `FilterBarModelTests` (2),
   caractérisation (2) ;
4. changement de bibliothèque qui garde le brouillon Contenu →
   caractérisation seule ;
5. critère de mot-clé retiré sans arrêter l'observation → **non repéré** ;
   sans effet visible : l'observation restante ne fait rien tant que le
   critère n'est plus le sien (garde `keywordPathKey == pathKey`), et la
   suivante la remplace. Noté, pas une lacune de comportement.

**Passe complète** : verte, 2 739 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Bancs** (grille, recherche) : étoile 81 102 méd 42, 12 374 méd 29 (plage du
jour) ; recherche 10 000 : 421, 30 000 : 1 283. Le 30 000 étant à 1 280 dès
C14, contre 1 174 sur C13 ce matin, A/B alterné C13 (worktree jetable, retiré
après) / arbre C12 : 30 000 → C13 1 341 puis 1 216, C12 1 227 puis 1 226 ;
10 000 → C13 448 / 417, C12 451 / 433. Même niveau : variation de la
machine, pas de régression.

**Contrôles manuels.** Barre : décisions, étoiles, formats, mot-clé de la
liste en critère, chips retirées une à une, « Tout effacer » dans une
collection (la vue reste) ; champ : saisie du nom (la grille suit, le focus
reste au champ), Entrée et Échap, bascule Nom / Contenu (chaque mode garde son
texte), effacement du champ ; changement de bibliothèque (mode Nom, champ
vide).

## Plan W3 — état des notes (écrit avant la slice)

**Sort** vers `NoteStateModel` (observé, relais ; propriété `notes`) :
`ratings`, `ratingClears`, `fileRatings` (chacune invalide l'index des notes,
comme aujourd'hui), `ratingSync`, `fileWrites`, les épingles d'affichage
(slice 089), l'index des notes et sa validité (slice 090). Méthodes :
`clear()` (les cinq dictionnaires, même ordre), `removeAllPins()`,
`invalidateIndex()` (pour `photos`), `showCommitted(_:photoID:)` (épingle,
comparaison, affectations par clé, mise à jour de l'index ; rend « les notes
ont changé »), `apply(_:)` (protection par les épingles, photos changées,
affectations, mise à jour de l'index ; rend « notes changées » et
« écritures changées »), `currentIndex(photoIDs:)` (les identifiants ne sont
calculés que si l'index doit être reconstruit, comme aujourd'hui),
`displayedNote(for:)`, `externalNote(for:)`, `hasLocalNote(_:)`,
`agreedButNotRecordedIDs()`.
**Reste** dans `AppModel` : l'observation des cinq sources, le recalcul de
la grille quand l'affichage dépend des notes, l'accord des notes
(`settleAgreedNotes`, qui écrit le catalogue), le geste de note et le
groupe, tout le circuit d'écriture (W4), les présentations qui combinent la
sélection, la bibliothèque et l'autorisation (`noteCompactInput`,
`selectedFileWriteCaption`, `canWriteSelectedFile`…).
**Risque** : le clic étoile et la grille (index de la slice 090). Bancs
obligatoires, comparés à une référence du jour. Ordre des publications
inchangé (mêmes affectations conditionnelles, même ordre).
**Tests** : caractérisation d'abord (nombre de notifications d'un clic de
note et d'une reprise de la note du fichier ; index et décomptes du filtre
après un clic ; changement de bibliothèque qui vide les notes) ; accès des
tests aux cinq dictionnaires renommés (`model.notes.ratings`…).

## W3 — état des notes (faite)

**Ce qui a bougé** (plan ci-dessus, suivi tel quel) : `ratings`,
`ratingClears`, `fileRatings`, `ratingSync`, `fileWrites`, les épingles
d'affichage et l'index des notes → `NoteStateModel` (152 lignes, observé,
relais ; propriété `notes`), avec `showCommitted`, `apply` (et
`changedNoteIDs`), `currentIndex(photoIDs:)`, `displayedNote(for:)`,
`externalNote(for:)`, `hasLocalNote`, `agreedButNotRecordedIDs`, `clear`,
`removeAllPins`, `invalidateIndex`. Les invalidations de l'index sont les
mêmes (chacun des trois dictionnaires de note, et `photos` quand ses
identifiants changent). La fermeture de `LibraryProjection.Input` lit
`self.notes.displayedNote(for:)` à l'appel, comme avant. L'observation des
cinq sources, le recalcul de la grille, l'accord des notes et le circuit
d'écriture restent dans `AppModel`. Accès changés : 32 fichiers de tests
(`model.notes.ratings`…, y compris `host.model.notes.$ratings` dans
`StarClickDisplayModelTests` et les fermetures `box.wait { $0.notes… }` ;
+257 / −256, la ligne de plus est l'entrée du plafond) ; aucune vue (elles
passaient déjà par les présentations d'`AppModel`). Plafond des textes : le
nouveau fichier à 0.

**Tailles.** `AppModel.swift` 4 555 → 4 454 ; `NoteStateModel` 152.
**Membres non privés d'`AppModel`** : 468 → 463.

**Caractérisation** : `NoteStateCharacterizationTests` (3 tests ; nom
vérifié libre). Les deux premiers verts avant extraction, stables sur 3
passes : un clic montre la note tout de suite et tient l'index et les
décomptes, la relecture ne ramène pas l'ancienne note, nombre exact de
notifications (5, 5, 2, relevés sur le code d'avant) ; changement de
bibliothèque qui vide les notes, relues au retour. Le troisième ajouté après
les sabotages 3 et 5 (non repérés), **vérifié vert sur le code d'avant**
(changements mis de côté par `git stash`, test seul compilé et lancé deux
fois, puis retiré et changements rendus) : un effacement posé dans Culling se
reprend (photo seule et groupe), une photo arrivée sans note entre dans
l'index.

**Sabotages** (annulés, `cmp` identique) :
1. relais retiré → caractérisation ;
2. épingles ignorées à la relecture → `StarClickDisplayModelTests` ;
3. effacement local non compté comme note locale → d'abord **non repéré**,
   puis caractérisation (test 3) ;
4. changement de bibliothèque qui garde `fileWrites` → non repéré ;
   transitoire : le premier instantané de la nouvelle bibliothèque remplace
   les cinq sources (et `photos` est vide entre les deux). Noté ;
5. index non invalidé quand les photos changent → d'abord **non repéré**,
   puis caractérisation (test 3).

**Passe complète** : verte, 2 742 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Bancs** (clic étoile, grille) : étoile 81 102 méd 41, 12 374 méd 31
(plage du jour 36-43 / 29-32) ; recherche 10 000 : 429, 30 000 : 1 232.
Pas de régression.

**Contrôles manuels.** Clic étoile rapide sur plusieurs photos (la note
s'affiche tout de suite, jamais l'ancienne) ; filtre par note (décomptes) ;
reprendre la note du fichier après un effacement ; notes d'un groupe ;
changement de bibliothèque puis retour (les notes reviennent du catalogue).

## Plan W4 — planification des écritures de note (écrit avant la slice)

**Sort** vers `NoteWriteScheduling` (`final class`, **non observé** : aucune
vue ne l'affiche ; le menu de la note reste prévenu par `AppModel`, comme
aujourd'hui) : le `NoteWriteCoordinator` (inchangé, construit par `AppModel`
puis confié), les diagnostics par photo, le registre d'un groupe, les
intentions différées, `fileWriteInFlight` et `fileWriteLaunches`
(`private(set)`). Méthodes : écriture directe (`schedule`), échec
enregistré, issue d'une écriture (`apply(outcome:)`), diagnostic visible,
activité, mémoire d'une note non écrite, reprise d'une bibliothèque et
relance de la sélection, écritures d'un groupe et leur registre, valeur
locale à écrire, « déjà fait » (vérifiée inchangée, déjà en file, note du
fichier égale), « remplacerait le fichier », abandon, arrêt. Un `Context` de
fermetures lit l'état d'`AppModel` à l'appel (photo, bibliothèque,
catalogue, cible d'un fichier, notes accordées, message d'erreur, bilan du
groupe) ; `notes` et `writeAccess` sont passés tels quels.
**Reste** dans `AppModel` : les menus et l'autorisation (activer,
désactiver, signet d'écriture, choix stockés), la cible d'un fichier
(`directTarget` : sessions, observateur de fichiers), le bilan affiché d'un
groupe (`publishGroupBalance`, W6), la prévention du menu de la note
(`applyNoteWriteActivity` compare le menu avant et après), les présentations
de la note sélectionnée.
**Risque** : élevé (écritures dans les fichiers ; mais seulement dans des
bibliothèques de test). Ordre des opérations inchangé dans chaque méthode.
Bancs (clic étoile).
**Tests** : caractérisation d'abord (note posée sans accord : intention en
attente, aucun lancement ; groupe avec une photo absente : bilan et échec
enregistré) ; accès des tests à `fileWriteInFlight` et `fileWriteLaunches`
renommés (`model.noteWriting.…`).

## W4 — planification des écritures de note (faite)

**Ce qui a bougé** (plan ci-dessus, suivi tel quel) : le
`NoteWriteCoordinator` (construit par `AppModel` puis confié par
`attach`), `writeDiagnostics`, le registre d'un groupe, les intentions
différées, `fileWriteInFlight`, `fileWriteLaunches` et 17 fonctions →
`NoteWriteScheduling` (341 lignes, **non observé**, `final class`) :
`schedule` (écriture directe), `wouldReplace`, `abandonUnstarted`, `apply`
(issue d'une écriture), `resumePending`, `retry`, `rememberUnwritten`,
`scheduleGroup`, `localValue`, `pendingWriteIDs`, `recordActivity`,
`isWriting`, `hasPendingWrite`, `diagnostic(for:)`, `shutDown` ; privées :
échec enregistré, diagnostic visible, intention en attente, « déjà fait »
(trois vérifications), registre du groupe. Le corps de chaque fonction est
recopié tel quel ; seuls changent les accès à l'état d'`AppModel`, par un
`Context` de fermetures lues à l'appel (photo, bibliothèque, catalogue,
cible d'un fichier, notes accordées, message d'erreur, bilan du groupe), et
`notes` / `writeAccess` passés tels quels. `AppModel` garde les menus et
l'autorisation, `directTarget`, `notesWritable`, `publishGroupBalance`
(W6), `applyNoteWriteActivity` (qui compare le menu de la note avant et
après, puis prévient la fenêtre), les présentations de la note. Les lignes
vides doubles laissées par la découpe ont été ramenées à l'état d'origine.
Accès changés : 11 fichiers de tests (`model.noteWriting.fileWriteInFlight`,
`…fileWriteLaunches`, y compris dans les fermetures `$0` ; +87 / −86, la
ligne de plus est l'entrée du plafond). Plafond des textes : le nouveau
fichier à 0.
**Taille du diff** : environ 700 lignes de diff dans `Sources`, dont 272
lignes de fonctions déplacées telles quelles (comptées deux fois) ; hors
déplacement, environ 120 lignes changées (en-tête du type, `Context`,
branchement, appels).

**Tailles.** `AppModel.swift` 4 454 → 4 191 ; `NoteWriteScheduling` 341.
**Membres non privés d'`AppModel`** : 463 → 462.

**Caractérisation** : `NoteWriteSchedulingCharacterizationTests` (2 tests ;
nom vérifié libre). Le premier vert avant extraction, stable sur 3 passes :
sans accord, une note et un groupe restent en attente dans Culling, l'avis
est posé, rien n'est lancé, la relance ne lance rien, « remplacerait le
fichier » vaut vrai. Le second ajouté après le sabotage 5 (non repéré),
**vérifié vert sur le code d'avant** (changements mis de côté par
`git stash`, test seul lancé deux fois, puis retiré et changements rendus) :
un fichier supprimé du disque (bibliothèque de test) est annoncé tout de
suite et enregistré comme absent, la note reste dans Culling.

**Sabotages** (annulés, `cmp` identique) :
1. relance qui ignore les intentions différées → **non repéré** (lacune
   antérieure : il faudrait une écriture vérifiée suivie d'une autre
   intention restée différée ; notée pour la fin) ;
2. note non écrite sans intention en attente → `FileWriteModelTests`,
   `NotesWriteActivationTests`, `WriteAuthorization…`, caractérisation ;
3. lancement non compté → `FileWriteModelTests` (4) ;
4. registre d'un groupe jamais soldé → `FileWriteModelTests`
   (`testAGroupFailureIsTheOnlyBalanceShown`) ;
5. messages d'échec perdus (`showError` sans effet) → d'abord **non
   repéré**, puis caractérisation (test 2).

**Passe complète** : verte, 2 744 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Bancs** (clic étoile, grille) : étoile 81 102 méd 40, 12 374 méd 29
(plage du jour) ; recherche 10 000 : 415, 30 000 : 1 254. Pas de
régression.

**Contrôles manuels** (bibliothèque de test seulement). Notes sans accord
d'écriture (avis, ligne « en attente ») ; accorder l'écriture puis noter
(écriture, ligne vérifiée) ; « Réessayer l'écriture » ; note d'un groupe avec
un fichier absent (bilan) ; désactiver les notes dans le menu Fichier (les
écritures pas encore faites ne partent pas).

## Plan W5 — décisions et étiquettes de choix (écrit avant la slice)

**Type** : `DecisionModel` (`@MainActor final class`, `ObservableObject`),
propriété `decisionState` d'`AppModel`, **observé** (relais vers
`objectWillChange`, comme les sous-modèles précédents) : la grille, la
comparaison, le panneau de décision et la barre d'état affichent
`decisions`, `pickNotice`, `pickSync`, `pickAttention`, `decisionError`.

**Sort** (noms gardés) : `decisions`, `pickSync`, `pickNotice`,
`pickAttention`, `decisionError` (`@Published private(set)`),
`decisionRevision` (`private(set)`), `pickVisible` et le cache des photos
visibles, les deux observations du catalogue (décisions, attention des
étiquettes). Mutateurs nommés : observer, oublier la synchronisation,
oublier les décisions, avancer la révision, poser ou effacer l'erreur,
relire l'avis de la photo, noter les photos visibles.

**Reste dans `AppModel`** : `decide` et `decideGroup` (sélection, avance,
groupe), `dismissDecisionError` (focus), `runPickSync` (portée de travail),
`schedulePickWrites` et le `PickWriteCoordinator` (photos, bibliothèque,
autorisation), `noteVisiblePhotos` (intention des vues, délègue), l'annulation
de groupe (W6).

**Tests** : caractérisation d'abord (décision publiée par l'observation et
comptes de `objectWillChange`, filtre de décision recalculé, avis de la photo,
révision, erreur posée puis effacée, changement de bibliothèque et retour,
photos visibles). Accès renommés : `model.decisions`, `decisionError`,
`pickNotice`… → `model.decisionState.…`.

## W5 — décisions et étiquettes de choix (faite)

**Ce qui a bougé** (plan ci-dessus, suivi tel quel) : `decisions`,
`pickSync`, `pickNotice`, `pickAttention`, `decisionError`
(`@Published private(set)`), `decisionRevision`, `pickVisible`, le cache des
photos visibles et les deux observations du catalogue → `DecisionModel`
(97 lignes, **observé** : relais `decisionStateSink`, ajouté après
`notesSink`), propriété `decisionState`. Mutateurs : `observe` (décisions et
attention ; `onDecisions` garde dans `AppModel` le recalcul de la grille sous
filtre de décision et la relecture de l'avis), `resetPicks`,
`dropDecisionObservation`, `clearDecisions`, `stopObserving`, `setPickSync`,
`refreshPickNotice(catalog:photoID:)`, `setDecisionError`,
`advanceRevision`, `noteVisiblePhotos`. Les 26 écritures de
`decisionError` d'`AppModel` passent par `setDecisionError`, les trois
`decisionRevision += 1` par `advanceRevision`. À la fermeture, les deux
observations sont coupées ensemble, à la place de la première (deux
affectations à `nil` sans effet entre elles). `AppModel` garde `decide`,
`dismissDecisionError` (focus), `runPickSync`, `schedulePickWrites` et le
`PickWriteCoordinator`, `noteVisiblePhotos` (intention des vues, délègue),
`refreshPickNotice` (une ligne).
Vues : 5 fichiers, accès seulement (`model.decisionState.…`).
Accès changés dans 56 fichiers de tests (410 lignes, renommages purs ; le
renommage trop large de `reopened.` dans `CullingCoreTests` et de `$0.` dans
`FilterPanelSessionTests` a été repris par le compilateur et annulé).
Plafond des textes : le nouveau fichier à 0.

**Tailles.** `AppModel.swift` 4 191 → 4 159 (le gros de la logique des
décisions — gestes, groupe, annulation — reste pour W6) ; `DecisionModel` 97.
**Membres non privés d'`AppModel`** : 462 → 456.

**Caractérisation** : `DecisionStateCharacterizationTests` (5 tests ; nom
vérifié libre). Quatre verts avant extraction, stables sur 3 passes : décision
publiée par l'observation seulement (jamais copie optimiste), filtre de
décision qui suit, avis « pas encore dans l'image », révision (+1 par
décision, y compris identique), comptes de `objectWillChange` [4, 4, 2] ;
erreur posée puis effacée par la personne et par la décision suivante [2, 4] ;
changement de bibliothèque et retour ; photos visibles transmises sans
prévenir la fenêtre [0, 0]. Le cinquième (relance de la bibliothèque : avis et
décisions effacés tout de suite, décisions relues ensuite) ajouté après le
sabotage 3, **vérifié vert sur le code d'avant** (`git stash`, test seul lancé
deux fois, retiré, changements rendus).

**Sabotages** (annulés, `cmp` identique) :
1. relais absent → caractérisation (2 tests), `DecisionPresentationTests`,
   `InspectorDecisionTests` ;
2. suite de l'observation non appelée (grille sous filtre non recalculée) →
   caractérisation ;
3. avis gardé au changement de bibliothèque → **non repéré, non observable** :
   chaque remise à zéro vide aussi la sélection, dont le `didSet` relit l'avis
   (vide sans photo) ; le test 5 le confirme ;
4. révision figée → caractérisation ;
5. photos visibles non transmises à la synchronisation → caractérisation.

**Passe complète** : verte, 2 749 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Bancs** (la grille affiche les décisions) : étoile 81 102 méd 42,
12 374 méd 34 (plage du jour 36–43 / 29–32 : +6 % au plus sur la référence
haute, sous le seuil de 10 %) ; recherche 10 000 : 422, 30 000 : 1 197. Pas
de régression.

**Contrôles manuels** (bibliothèque de test seulement). Décider au clavier
(marque dans la grille, avance si l'option est active) ; filtre « Conservées »
puis rejeter une photo (elle sort de la grille) ; avis « pas encore dans
l'image » et bouton d'enregistrement ; message d'échec fermé par la croix ;
barre d'état pendant la lecture des étiquettes ; changement de bibliothèque
et retour (décisions relues).

## Plan W6 — actions groupées et annulation (écrit avant la slice)

**Type** : `GroupActionModel` (`@MainActor final class`, `ObservableObject`),
propriété `groupActions` d'`AppModel`, **observé** (relais) : le bandeau du
résultat affiche `groupResult`, la grille reçoit le gestionnaire
d'annulation.

**Sort** : `groupResult` (`@Published private(set)`), l'annulation en
attente (`pendingGroupUndo`, privée), le gestionnaire d'annulation à un
niveau (`undoManager`), le point d'accroche des tests `beforeGroupWrite`, le
bilan d'écriture ajouté au message (corps de `publishGroupBalance`),
l'expiration de l'annulation (corps de `expireGroupUndo`), l'inscription des
deux annulations (décision, note). L'annulation appelle `AppModel` par une
fermeture posée une fois dans l'`init`.

**Reste dans `AppModel`** : les gestes (`decideGroup`, `rateGroup`,
`releaseGroup`, ajout à une collection, glisser) et `performGroupUndo`
(catalogue, écritures d'étiquette et de note, focus), qui lit l'annulation en
attente par sa révision ; `dismissGroupResult` (focus) ; le message posé par
chaque geste passe par un mutateur nommé.

**Tests** : caractérisation d'abord (résultat d'une décision groupée et
comptes de `objectWillChange`, annulation par le gestionnaire, annulation
refusée après une décision isolée, fermeture du bandeau, note groupée et son
annulation, point d'accroche appelé une fois par geste). Accès renommés :
`model.groupResult`, `undoManager`, `beforeGroupWrite` →
`model.groupActions.…`.

## W6 — actions groupées et annulation (faite)

**Ce qui a bougé** (plan ci-dessus, suivi tel quel) : `groupResult`
(`@Published private(set)`), `undoManager` (un niveau), `beforeGroupWrite`
(point d'accroche des tests), l'annulation en attente (privée) et quatre
fonctions → `GroupActionModel` (83 lignes, **observé** : relais
`groupActionsSink`, ajouté après `decisionStateSink`), propriété
`groupActions`. Corps recopiés : `publishBalance` (ex-`publishGroupBalance`),
`expireUndo` (ex-`expireGroupUndo`), `registerUndo` et `registerRatingUndo`
(ex-`registerGroupUndo`, `registerGroupRatingUndo` ; la révision est passée
par l'appelant, lue au même moment qu'avant). Nouveaux accès nommés : `show`
(les 17 affectations du message), `pendingUndo(atRevision:)`,
`forgetPendingUndo`, `connect(performUndo:)`.
**Seul écart de forme** : la cible de l'inscription dans le gestionnaire
d'annulation est maintenant `GroupActionModel` (au lieu d'`AppModel`) ; le
bloc appelle la restauration d'`AppModel` posée une fois dans l'`init`
(fermeture `[weak self]`). Aucun code n'appelle `removeAllActions(withTarget:)` ;
le menu Édition passe par le même gestionnaire (`GroupUndoTests`, dont
`testANewSelectionDoesNotChangeTheUndoTarget`, restent verts).
`AppModel` garde les gestes groupés, `performGroupUndo`, `dismissGroupResult`.
Vues : 2 fichiers, accès seulement. Tests : 83 lignes d'accès renommées
(`model.groupActions.…`), plafond des textes : le nouveau fichier à 0.

**Tailles.** `AppModel.swift` 4 159 → 4 113 ; `GroupActionModel` 83.
**Membres non privés d'`AppModel`** : 456 → 454.

**Caractérisation** : `GroupActionCharacterizationTests` (4 tests ; nom
vérifié libre). Trois verts avant extraction, stables sur 3 passes : décision
groupée, point d'accroche appelé une fois, annulation par le gestionnaire,
bandeau fermé, comptes [7, 5, 2] ; décision isolée qui fait expirer
l'annulation (message gardé sans annulation, restauration refusée) [5] ; note
groupée annulée puis groupe sans changement, sans annulation [6, 5]. Le
quatrième ajouté après le sabotage 5 (non repéré), **vérifié vert sur le code
d'avant** (`git stash`, test seul lancé deux fois, retiré, changements
rendus) : échec d'écriture d'un groupe (fichier verrouillé d'une
bibliothèque temporaire) ajouté après le message du geste, annulation gardée,
relance proposée. Il a sa propre boîte (catalogue et dossiers temporaires),
le helper de `FileWriteModelTests` étant privé.

**Sabotages** (annulés, `cmp` identique) :
1. relais absent → caractérisation (3 tests) ;
2. restauration non branchée → caractérisation, `GroupUndoTests` (3),
   `RatingGroupTests` ;
3. révision ignorée → **non repéré, non observable** : chaque décision
   enregistrée fait déjà expirer l'annulation en attente, la révision n'est
   qu'une garde ;
4. gestionnaire non vidé à l'expiration → caractérisation, `GroupUndoTests`
   (2) ;
5. bilan sans le message du geste → d'abord **non repéré**, puis
   caractérisation (test 4).

**Passe complète** : verte, 2 753 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Bancs** : étoile 81 102 méd 29, 12 374 méd 22 (machine revenue à sa
vitesse de la veille) ; recherche 10 000 : 401, 30 000 : 1 207. Pas de
régression.

**Contrôles manuels** (bibliothèque de test seulement). Décision sur trois
photos, bandeau, « Annuler » du bandeau puis ⌘Z depuis la grille ; nouvelle
décision isolée (le bandeau perd « Annuler ») ; note groupée puis ⌘Z ; ⌘Z dans
un champ de texte (annule la saisie, pas le groupe) ; fermer le bandeau.

**Bloc W terminé** (W1 à W8).

## Plan C15 — état de la découverte et de la relance (écrit avant la slice)

**Écart au plan, justifié.** Le plan prévoyait un `LibraryRunCoordinator`
qui emporterait le lancement (`refreshAccessAndDiscover`). Relu : ce
lancement ne fait que coordonner (sessions de dossier, catalogue, découverte,
synchronisation des étiquettes, lecture des mots-clés, portée de travail), et
le §4 du plan laisse précisément « découverte et actualisation » à
`AppModel`. Le déplacer demanderait un contexte d'une dizaine de fermetures
pour quelques dizaines de lignes. Ce qui sort est l'**état** de la relance,
que les vues affichent, et ses transitions.

**Type** : `LibraryRunModel` (`@MainActor final class`, `ObservableObject`,
**observé** : barre d'état, panneaux des mots-clés et des personnes, bandeau
d'actualisation), propriété `libraryRun`.

**Sort** : `discovery`, `keywordIndexing`, `activeRun` (son `didSet` prévient
le rapprochement par une fermeture posée dans l'`init`), `keywordFreshness`,
`refreshReport`, la garde « Retirer quand même » (`bypassSuspectGuardOnce`).
Transitions : lancement, remise à zéro, progrès de la découverte et de la
lecture (avec leur garde « en cours »), fin de la lecture des mots-clés
(fraîcheur et bilan), fin de la tâche.

**Reste dans `AppModel`** : `refreshAccessAndDiscover`, `refresh`,
`retry`, les rappels et leur garde de portée (bibliothèque affichée, même
portée de travail), la fin de la découverte (rapprochement, grille, message,
session sémantique), `keywordError` (message de nombreux gestes),
`canRefresh`, `dismissRefreshReport` (focus).

**Tests** : caractérisation d'abord (ouverture, actualisation et son bilan,
demande ignorée pendant une relance, bilan fermé, bibliothèque introuvable,
changement de bibliothèque ; comptes de `objectWillChange`). Accès renommés :
`model.discovery`, `keywordIndexing`, `activeRun`, `keywordFreshness`,
`refreshReport` → `model.libraryRun.…`.

## C15 — état de la découverte et de la relance (faite)

**Ce qui a bougé** (plan ci-dessus, suivi tel quel) : `discovery`,
`keywordIndexing`, `activeRun`, `keywordFreshness`, `refreshReport`
(`@Published private(set)`) et la garde `bypassSuspectGuardOnce` →
`LibraryRunModel` (110 lignes, **observé** : relais `libraryRunSink`, ajouté
après `groupActionsSink`), propriété `libraryRun`. Le `didSet` de
`activeRun` appelle une fermeture posée dans l'`init` (rapprochement :
`updateCanMutate(canRefresh)`, lu après l'affectation comme avant).
Transitions : `begin`, `reset` (les deux remises à zéro identiques),
`setDiscovery`, `discoveryProgress` (garde « en cours » déplacée avec lui),
`setFreshness`, `dismissRefreshReport`, `armSuspectGuardBypass`,
`takeSuspectGuardBypass`, `keywordIndexingStarted`, `keywordProgress`
(garde « en cours »), `keywordIndexingEnded` (fraîcheur et bilan ; le message
`keywordError` d'un arrêt du catalogue reste posé par `AppModel`, juste après,
dans le même ordre), `finish`. `AppModel` garde le lancement, les rappels et
leur garde de portée, la fin de la découverte, `canRefresh`.
Vues : 5 fichiers, une extension (`AppModel+ContentSearchPanel`), accès
seulement. Tests : 307 lignes d'accès renommées dans 77 fichiers (les
récepteurs autres que `model` — `relaunched`, `second`, `made`… — repris
ligne par ligne d'après le compilateur). Plafond des textes : le nouveau
fichier à 0.

**Tailles.** `AppModel.swift` 4 113 → 4 082 ; `LibraryRunModel` 110.
**Membres non privés d'`AppModel`** : 454 → 450.

**Caractérisation** : `LibraryRunCharacterizationTests` (3 tests ; nom
vérifié libre). Deux verts avant extraction, stables sur 3 passes :
actualisation posée de façon synchrone, seconde demande ignorée, bilan puis
fermeture, comptes [5, 0, 2] ; changement de bibliothèque (bilan effacé),
dossier introuvable (dossier de test déplacé puis remis) → mots-clés
« anciens », compte [77]. Le troisième ajouté après le sabotage 4 (non
repéré), **vérifié vert sur le code d'avant** (`git stash`, test seul lancé
deux fois, retiré, changements rendus) : « Retirer quand même » ne lève la
garde du dossier suspect que pour une découverte (dossier de test vidé, puis
une photo ajoutée et retirée : l'avis revient).

**Sabotages** (annulés, `cmp` identique) :
1. relais absent → caractérisation (2 tests) ;
2. rapprochement non prévenu du changement de relance →
   `RelocationProposalModelTests.testNoWriteGestureActsWhileAReadIsRunning` ;
3. bilan précédent gardé au lancement → caractérisation (2 tests) ;
4. garde du dossier suspect levée pour toujours → d'abord **non repéré**,
   puis caractérisation (test 3) ;
5. bilan à l'ouverture au lieu de l'actualisation → `KeywordRefreshModelTests`
   (6).

**Passe complète** : verte, 2 756 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Bancs** : étoile 81 102 méd 28, 12 374 méd 22 ; recherche 10 000 : 412,
30 000 : 1 193. Pas de régression.

**Contrôles manuels** (bibliothèque de test seulement). Ouverture (barre
d'état : exploration puis lecture des mots-clés) ; ⌘R deux fois de suite (une
seule relance) et bilan fermé ; changer de bibliothèque pendant une lecture ;
dossier renommé dans le Finder (mots-clés « anciens ») ; dossier vidé (avis
« dossier suspect », « Retirer quand même »).

## Plan C9 (type) — état du modèle sémantique (écrit avant la slice)

**Type** : `SemanticModelManager` (`@MainActor final class`,
`ObservableObject`, **observé** : ligne des réglages, panneau bloquant),
propriété `semanticModel`.

**Sort** : disponibilité (`contentSearchModelAvailability`, et sa trace de
test), source, avis de migration, progrès et échec d'import, échec de
maintenance, les trois confirmations en attente (remplacement, restauration,
retrait de copie) — tous `@Published private(set)` (ils étaient
`@Published var`) —, le magasin du modèle, la place de l'import (portée et
drapeau d'annulation), le travail d'import injectable et les trois réglages
de test (`testing…`, laissés en `var` : ce sont des points d'accroche).
Mutateurs nommés pour chaque écriture.

**Reste dans `AppModel+ContentSearchModel.swift`** (extension d'`AppModel`)
: la logique — lancement, vérification, import, restauration, retrait,
réinstallation des contrôleurs, services d'indexation, présentation du
panneau, démarrage automatique —, qui coordonne ces éléments d'`AppModel` ;
`semanticModelReadiness` (protocole `SemanticSessionHost`).

**Tests** : caractérisation d'abord (confirmations demandées et annulées,
refus pendant un import, échec d'import fermé, disponibilité publiée et trace,
comptes de `objectWillChange`). Accès renommés :
`model.contentSearchModel…`, `semanticModel…`, `pending…`, `testing…Root` →
`model.semanticModel.…` (les deux écritures directes des tests passent par
le mutateur).

## C9 (type) — état du modèle sémantique (faite)

**Ce qui a bougé** (plan ci-dessus, suivi tel quel) : disponibilité, source,
avis de migration, progrès et échec d'import, échec de maintenance, les trois
confirmations (dix `@Published var` devenus `@Published private(set)`), la
trace des disponibilités, le magasin (`private(set)`), la place de l'import
(portée `private(set)`, drapeau d'annulation privé), le travail d'import et
les trois réglages de test → `SemanticModelManager` (113 lignes, **observé** :
relais `semanticModelSink`, ajouté après `libraryRunSink`), propriété
`semanticModel`. Mutateurs : `setStore`, `setAvailability` (trace puis
valeur, comme avant), `setSource`, `setMigrationNotice`, `setImportProgress`,
`setImportFailure`, `setMaintenanceFailure`, `requestReplacement` (garde
« pas pendant un import » déplacée avec lui), `closeReplacement`,
`requestRestore`, `closeRestore`, `requestRedundantImportRemoval`,
`closeRedundantImportRemoval`, `startImport`, `isCurrentImport`, `endImport`
(seul l'import courant libère sa place), `cancelImport`.
`AppModel+ContentSearchModel.swift` (363 lignes) garde toute la logique et
passe par ces mutateurs ; quatre extensions et deux vues : accès seulement.
`semanticModelReadiness` reste dans `AppModel` (protocole de la session).
Tests : 53 lignes d'accès dans 5 fichiers ; les quatre écritures directes des
tests (source, échec d'import, avis de migration, dont une dans une
extension de test) passent par le mutateur. Plafond des textes : le nouveau
fichier à 0.

**Tailles.** `AppModel.swift` 4 082 → 4 064 ; `SemanticModelManager` 113.
**Membres non privés d'`AppModel`** : 450 → 434.

**Caractérisation** : `SemanticModelCharacterizationTests` (3 tests ; nom
vérifié libre). Deux verts avant extraction, stables sur 3 passes :
confirmations demandées puis fermées, retrait de copie sans copie embarquée
sans effet, comptes [1, 1, 1, 1, 1] ; disponibilité publiée, tracée, et
disponibilité du modèle qui suit, échec d'import fermé, comptes [2, 2, 1].
Le troisième ajouté après le sabotage 2 (non repéré), **vérifié vert sur le
code d'avant** (`git stash`, test seul lancé deux fois, retiré, changements
rendus) : pendant un import (travail injecté bloqué), pas de remplacement,
une restauration demandée se ferme sans rien faire ; à la fin, la place est
libre. Il a son propre modèle (dossiers temporaires), le helper des tests de
concurrence d'import étant privé.

**Sabotages** (annulés, `cmp` identique) :
1. relais absent → caractérisation (2 tests) ;
2. remplacement accepté pendant un import → d'abord **non repéré**, puis
   caractérisation (test 3) ;
3. un import qui n'est plus le courant libère la place → **non repéré, non
   observable** : un seul import à la fois (le second est refusé tant que la
   place est prise), la portée ne change donc jamais sous un import en cours ;
   la garde reste ;
4. trace non tenue → caractérisation,
   `ContentSearchModelAvailabilityTests.testFirstIntegrityPassSurfacesVerifyingThenReady` ;
5. annulation sans le drapeau → `SemanticModelImportRaceTests.testARefusalAfterCancellationShowsNoMessage`.

**Passe complète** : 1er essai **rouge**, 1 échec :
`ViewerLayoutTests.testOpeningTheViewerRemovesTheLibraryHeaderAndGivesThatSpaceToTheImage`,
ligne 657, « la grille reprend sa hauteur », 745 au lieu de 722 (± 2) —
exactement l'échec instable de B4 (mêmes valeurs). Relancé seul juste après :
un échec puis 5 succès ; la classe : 3 succès ; 3 lancements à froid (juste
après une compilation) : 3 succès. 2e essai de la passe complète : **vert**,
2 759 réussis, 90 sautés, 0 échec.
**Avertissements** : 73 (identiques).
**Bancs** (la slice touche le panneau de la recherche par contenu) : étoile
81 102 méd 28, 12 374 méd 21 ; recherche 10 000 : 400, 30 000 : 1 188. Pas
de régression.

**Contrôles manuels** (modèle et bibliothèque de test seulement). Réglages :
importer un modèle puis annuler ; « Remplacer » pendant un import (rien) ;
restaurer le modèle embarqué ; retirer la copie inutile ; panneau bloquant en
mode Contenu (sans modèle, modèle invalide) et sa fermeture.

## C11 — recherche de photos semblables : non faite, décision

Le type existe déjà : `SimilarPhotoSearchController` (état publié
`private(set)`, session, classement, génération, couverture). `AppModel` ne
garde que la référence, l'abonnement et la portée classée (3 membres) ;
`AppModel+SimilarPhotoSearch.swift` (273 lignes) ne fait que coordonner la
grille, la portée et le panneau d'analyse. Un `SimilarPhotoSearchModel` de
plus serait une indirection sans état propre.

## Arrêt (2026-12-19) — test instable de B4 de nouveau en échec

La décision de l'auteur après B4 était : « option 1, on continue sans
modifier le test, sous surveillance (**arrêt s'il échoue de nouveau**) ». Il
a échoué de nouveau au 1er essai de la passe C9 (vert au 2e). Arrêt ici,
arbre propre, C9 commitée.

**Cause probable, maintenant étayée.** La grille restaurée finit 23 pt plus
bas que la grille de départ (745 contre 722), et `minY` est identique : une
rangée de 23 pt a disparu entre les deux mesures. C'est la hauteur de la
ligne d'état de `LibraryContent` (« lecture des mots-clés », synchronisation
des choix), affichée **seulement pendant la relance d'ouverture**. Le test
mesure la grille de départ dès que « les trois photos » sont là (ligne 505),
sans attendre la fin de l'ouverture (`libraryRun.activeRun == nil`, `pickSync`
au repos). Sous la charge de la passe complète, la lecture dure plus
longtemps : la ligne d'état est visible à la première mesure et partie à la
seconde. Seul, le test va trop vite pour la voir. Aucune slice ne touche
cette ligne ni la grille (B4 : textes ; C9 : état du modèle sémantique).

**Correctif proposé** (commit `test:` séparé, sans affaiblir d'assertion) :
dans ce test, attendre aussi la fin de l'ouverture avant de mesurer la grille
de départ (`model.libraryRun.activeRun == nil` et
`model.decisionState.pickSync == .idle` dans l'attente « les trois photos »).
À appliquer seulement avec l'accord de l'auteur.

**Reste à faire après la reprise** : C10 (état restant de la recherche par
contenu, risque élevé, bancs) ; C7 (vue agrandie et comparaison, bancs) ;
rapport final (§8).

## Reprise (2026-12-19) — correctif du test instable (accord de l'auteur)

L'auteur accepte le correctif proposé ci-dessus, puis la suite (C10, C7).

**Cause prouvée.** Expérience temporaire (annulée, `cmp` identique) : la
lecture des mots-clés de test (`IdleKeywordIndexer`) retardée de 300 ms.
Avec l'ancienne attente, le test échoue exactement comme dans les passes
complètes (745 au lieu de 722, ligne 657) ; avec la nouvelle, il passe.
(À 500 ms, la lecture dure encore au retour à la grille : les deux mesures
voient la ligne d'état et le test passe, ce qui explique la rareté.)

**Correctif** (`ViewerLayoutTests`, une attente seulement) : la grille de
départ est mesurée quand les trois photos sont là **et** l'ouverture finie
(`libraryRun.activeRun == nil`, `decisionState.pickSync == .idle`). Aucune
assertion retirée ni assouplie, aucun délai relevé (8 s, inchangé). Classe
lancée 3 fois : verte.

## Plan C10 — état restant de la recherche par contenu (écrit avant la slice)

**Type** : `ContentSearchModel` (`@MainActor final class`, `ObservableObject`,
**observé** : en-tête de résultat, ligne d'état, panneau bloquant, champ de
recherche), propriété `contentSearchState`.

**Sort** (noms gardés) : `contentSearchSessionSort`,
`contentSearchPanelPresentation`, `contentSearchAnalysisStartBlockedMessage`
(`@Published private(set)`) ; `isContentSearchDetailsPresented`,
`isContentSearchLimitsPresented` (`@Published var` : liés par les vues,
`$model.…` en `popover`/`sheet`) ; la mécanique du panneau (génération,
recalcul différé d'un tour, cadence 0,5 s), le panneau bloquant fermé, le
jeton figé (génération de capture), la relève du jeton pendant l'analyse
(tâche, cadence 1 s), le classement (`ContentSearchRanking`), l'encodeur et
le découpeur de requête — tous privés ou `private(set)`, avec mutateurs.

**Écart au plan, justifié** : le contrôleur (`ContentSearchController`)
reste une référence d'`AppModel`. C'est déjà le type de la session de requête
(état publié, classement, session) ; `AppModel` l'installe avec les services
d'indexation, comme `SimilarPhotoSearchController` (C11). Le déplacer ne
ferait que renommer 70 accès.

**Reste dans `AppModel` et ses extensions** : le calcul de la présentation du
panneau, la lecture du jeton dans le catalogue, l'installation du contrôleur,
l'application du classement à la grille.

**Tests** : caractérisation d'abord (tri de session, panneau bloquant fermé
puis rouvert, message d'analyse refusée, jeton figé capturé et effacé, volets
« détails » et « limites », comptes de `objectWillChange`). Bancs (grille,
classement).

## C10 — `ContentSearchModel` (chantier 30)

**Fait.** Nouveau type `ContentSearchModel` (165 lignes, observé, relais
`objectWillChange` vers `AppModel`), propriété `contentSearchState`. Sortis
d'`AppModel` : tri de session, volets « détails » et « limites », panneau
d'état et sa mécanique (génération, recalcul différé d'un tour, cadence
0,5 s), panneau bloquant fermé, message d'analyse refusée, jeton figé (et sa
génération de capture), relève du jeton (tâche, cadence 1 s), classement,
encodeur et découpeur de requête. Tout est `private(set)` ou privé, sauf les
deux volets (`@Published var` : les vues les lient en `popover`/`sheet`, via
deux `Binding` du type, car `AppModel` le porte en constante).
`AppModel.swift` : 4 064 → 4 046 lignes ; membres non privés : 434 → 421.
Diff Sources ≈ 375 lignes (nouveau fichier compris).

**Écart au plan** (écrit au plan C10) : le contrôleur de requête reste dans
`AppModel`.

**Tests.** `ContentSearchStateCharacterizationTests` (3 tests) écrits avant,
verts sur l'ancien code (le troisième, ajouté après S6, validé ×2 sur l'ancien
code par remisage). Comptes `objectWillChange` inchangés : [1, 1, 10],
[2, 0, 1]. Dans les tests, seuls les accès ont changé ; deux écritures
passent par un mutateur (`setTextEncoder`, `setQueryTokenizer`) et une par
`testingSetPanelPresentation` (le test de mise en page pose chaque
présentation du panneau). `ContentSearchModel.swift` ajouté au plafond de
littéraux à 0 (aucun texte : fichier sans chaîne visible).

**Sabotages** (6, tous rendus identiques, `cmp`) :
- S1 relais absent → 5 échecs (chrome, caractérisation) ;
- S3 effacement du jeton sans invalider la capture en cours → `ContentSearchRefreshTests` ;
- S4 volet « détails » gardé en fin de session → caractérisation ;
- S6 encodeur gardé à la restauration du modèle → non vu, test ajouté, puis attrapé ;
- S2 (un ancien calcul du panneau publié) et S5 (cadence de 0,5 s ignorée) :
  non vus, jugés inobservables sans horloge injectée (course d'un tour,
  cadence) ; aucun changement de code pour les rendre observables.

**Passe complète.** 1ʳᵉ : 1 échec, le plafond de littéraux (nouveau fichier
non listé) ; 2ᵉ : voir ci-dessous. Avertissements : 73, identiques.
Bancs (fenêtre affichée) : étoile 27 / 22 ms ; recherche 421 / 1 214 ms
(base 400–420 / 1 190–1 280) : pas de régression.
2ᵉ passe : 2 762 réussis, 90 sautés, 0 échec. Avertissements : 72 (le seul
manquant, `KeywordRefreshTests` « discovered never used », vient d'un fichier
de test non recompilé en build incrémental ; sans lien avec la slice).

## Plan C7 — vue agrandie et comparaison (écrit avant la slice)

**Type** : `ViewerSessionModel` (`@MainActor final class`, observé : zone
photo, contenu de la bibliothèque, panneau de décision, comparaison),
propriété `viewerSession`. **Sort** : `isViewerOpen`, `isComparing`,
`compareMark` (`@Published private(set)`), et leurs règles propres :
ouverture/fermeture idempotentes, action de la touche `C`
(`ComparePairRules`), Échap sur la marque, marque effacée quand sa photo
quitte la grille.

**Écart au plan, justifié** : l'ouverture et la fermeture restent des
méthodes d'`AppModel` qui appellent le type. Elles coordonnent la sélection
(réduction à la principale, photo active), le panneau de filtres, le focus
clavier et les deux contrôleurs de rendu (`viewer`, `comparison`, 104 accès
dans les tests). Ces contrôleurs restent des références d'`AppModel`.

**Tests** : caractérisation d'abord (ouverture/fermeture répétées, pas,
sélection multiple, changement de vue ; marque, retrait, comparaison qui ferme
la vue agrandie, Échap ; marque effacée par le filtre et par le changement de
bibliothèque ; comptes de `objectWillChange`). Bancs (clic, grille).

## C7 — `ViewerSessionModel` (chantier 31)

**Fait.** Nouveau type `ViewerSessionModel` (71 lignes, observé, relais
`objectWillChange`), propriété `viewerSession`. Sortis d'`AppModel` :
`isViewerOpen`, `isComparing`, `compareMark` (`@Published private(set)`) et
leurs règles propres (ouverture/fermeture idempotentes, action de `C` par
`ComparePairRules`, Échap sur la marque, marque effacée hors de la grille).
L'ouverture et la fermeture restent des méthodes d'`AppModel` (écart écrit au
plan C7). `AppModel.swift` : 4 046 → 4 034 lignes ; membres non privés :
421 → 419. Diff Sources ≈ 190 lignes (nouveau fichier compris).

**Tests.** `ViewerSessionCharacterizationTests` (3 tests) écrits avant, verts
×3 sur le code d'avant, puis ×2 sur l'ancien code par remisage après
l'extraction. Comptes `objectWillChange` inchangés : [2, 0, 2, 0],
[1, 1, 5, 2, 0]. Dans les tests existants, seuls les accès ont changé
(126 lignes, diff ligne pour ligne). `ViewerSessionModel.swift` ajouté au
plafond de littéraux à 0.

**Sabotages** (5, tous rendus identiques, `cmp`) :
- S1 relais absent → caractérisation (2) ;
- S3 marque gardée hors de la grille → caractérisation ;
- S4 la même photo ne retire pas la marque → `CompareModelTests`, caractérisation ;
- S5 la vue agrandie ne se ferme pas → 5 échecs (`CompareModelTests`, `SelectionCharacterizationTests`, `ViewerLayoutTests`, `ViewerModelTests` ×2) ;
- S2 (Échap retire la marque pendant la comparaison) : non vu, inobservable :
  la marque est effacée à l'ouverture de la comparaison et `C` y est sans effet.

**Passe complète** : verte du premier coup, 2 765 réussis, 90 sautés,
0 échec. Avertissements : 73, identiques au départ.

**Bancs** (fenêtre affichée) : étoile 40 / 31 ms, puis 39 / 30 ms au second
passage ; recherche 440 / 1 253, puis 443 / 1 267 ms. Plus haut que les
27 / 22 de C10 : mesuré aussitôt sur `HEAD` sans la slice (remisage), même
niveau (40 / 31 ; 449 / 1 256). C'est la machine, pas la slice, comme ce
matin. Sous la règle de départ (étoile 48 → 52,8 et 36 → 39,6 ; recherche
444 → 488 et 1 254 → 1 379) : pas de régression.

## Rapport final (2026-12-19)

Branche `refactor/appmodel-types`, depuis `chantier-depart` (`a7b0d3c`) :
37 commits avant ce rapport, 31 slices `refactor(…)` (chantiers 1 à 31), 1 commit `test:` et
5 commits `docs:`. Rien n'est poussé, rien n'est fusionné. Arbre propre.

### Tailles (Sources)

298 fichiers / 59 950 lignes → 354 fichiers / 61 265 lignes (+1 315 : en-têtes,
imports et commentaires des nouveaux types).

| Fichier (≥ 500 lignes au départ) | Avant | Après |
|---|---:|---:|
| MediaHubCulling/AppModel.swift | 5 009 | **4 034** |
| MediaHubCulling/FilterBar.swift | 1 237 | 242 |
| MediaHubCulling/LibraryWindow.swift | 904 | 123 |
| MediaHubCulling/DecisionCommandBar.swift | 899 | 128 |
| CullingCore/CatalogRelocation.swift | 800 | 489 |
| CullingCore/CatalogRelocationProposals.swift | 788 | 245 |
| MediaHubCulling/PhotoGridView.swift | 763 | 481 |
| CullingCore/Catalog.swift | 698 | 454 |
| CullingMedia/HEICNoteWriter.swift | 695 | 411 |
| CullingMedia/ThumbnailDiskIndex.swift | 637 | **637** |
| MediaHubCulling/RelocationProposalViews.swift | 607 | 373 |
| CullingCore/CatalogRatings.swift | 597 | 467 |
| MediaHubCulling/ContentSearchText.swift | 575 | 392 |
| MediaHubCulling/AppModel+ContentSearchModel.swift | 550 | 357 |
| MediaHubCulling/ViewerController.swift | 521 | 427 |
| MediaHubCulling/RelocationSheet.swift | 521 | 338 |
| MediaHubCulling/ViewerCanvas.swift | 517 | 46 |

Fichiers au-dessus de 500 lignes : **17 → 2**.
- `ThumbnailDiskIndex.swift` (637) : exception acceptée par l'auteur (B6).
- `AppModel.swift` (4 034) : voir « Justification » ci-dessous.

Le plus gros fichier suivant fait 489 lignes.

### Membres d'`AppModel`

Non privés : **536 → 419**. Ouverts : 450 → 393. `private(set)` : 86 → 26.
Privés : 217 → 159.

22 sous-types créés (chantiers 1-4, 11-14 et 18-31), tous `@MainActor final class`, à état `private(set)` ou
privé :
- **observés** (un seul relais `objectWillChange` chacun) : listes,
  présentation, filtres, notes, décisions, actions groupées, relance, modèle
  sémantique, recherche par contenu, vue agrandie, etc. ;
- **non observés** (contexte de fermetures) : focus de l'inspecteur, lecture
  technique, planification des écritures de note, etc.

Chaque slice a sa ligne au journal.

### Justification d'`AppModel.swift` au-dessus de 500 lignes

Ce qui reste est la coordination entre les sous-modèles :
- lancement, ajout, sélection, relance et retrait d'une bibliothèque ;
- application des filtres combinables à la grille (projection, comptes,
  panneau, enregistrement) ;
- actions de décision et d'étoiles sur la sélection, avec leurs écritures ;
- règles « la sélection pilote la vue agrandie et la comparaison » ;
- glisser vers une collection et collections manuelles ;
- branchement de la recherche par contenu sur la grille ;
- fermeture.

Chaque section lit ou écrit plusieurs sous-modèles à la fois. Les slices C5
(retrait) et C11 (photos semblables) n'ont pas été faites, pour cette raison
(décisions au journal). Descendre sous 500 lignes demanderait de découper la
coordination elle-même en extensions de fichier : ce serait un déplacement de
texte, pas un type. Ce n'était pas l'objet du chantier (types propres) et ce
n'est pas fait. C'est le premier point de « Reste à faire ».

### Avertissements et bancs

- **Avertissements** : 73 → 73, même ensemble. Une passe a compté 72 (fichier
  de test non recompilé en build incrémental).
- **Bancs** (fenêtre affichée, release) :

| Médiane (ms) | Départ (max des 2) | C10 | Fin (C7, 2 passages) |
|---|---:|---:|---:|
| Étoile, 81 102 photos | 48 | 27 | 40 / 39 |
| Étoile, 12 374 photos | 36 | 22 | 31 / 30 |
| Recherche validée, 10 000 | 444 | 421 | 440 / 443 |
| Recherche validée, 30 000 | 1 254 | 1 214 | 1 253 / 1 267 |

Les chiffres de fin suivent la charge de la machine : `HEAD` sans C7, mesuré
juste après, donne 40 / 31 et 449 / 1 256. Aucune régression au sens de la
règle de départ. Dans un état de machine comparable, l'étoile est plus rapide
qu'au départ (27 / 22 contre 48 / 36, plusieurs passages dans la journée).

**Passe complète finale** (C7) : 2 765 réussis (2 695 au départ, +70 tests ajoutés par
les slices, caractérisation surtout), 90 sautés, 0 échec.

### Commits

Chantiers 1-4 (bloc A, sous-modèles) : `e82916c`, `72d7faa`, `c0f689f`,
`f2fb2b7`. Chantiers 5-10 (bloc B, découpes de fichiers) : `dac3a3c`, `f4f9da2`,
`27c665a`, `3b4307a`, `5912d6b`, `c668ed3`. Chantiers 11-31 (blocs C et W,
types) : `602b7a0`, `5ad435b`, `5e772b7`, `fa90555`, `a8f2ad9`, `df295d5`,
`05247bd`, `ec8372e`, `36f2efc`, `52ada05`, `0a948dc`, `a27c286`, `3dedb40`,
`b70ee50`, `1bacb7f`, `c613bc4`, `9dafb38`, `f11fb7c`, `dd1dc9d`, `571fbf1`,
`6ea0e18`. Test : `e697e95`. Docs : `59b8489`, `4926adb`, `cf157b6`, `7b26b38`,
`3978b03`.

### Contrôles manuels (≤ 15 min)

Application isolée seulement (`./Scripts/run-app.sh --isolated`, identifiant
`…MediaHubCulling.test`, catalogue séparé), ouverte depuis `.build/app-test/`,
sur une bibliothèque de démonstration ou une copie jetable, **jamais sur la
photothèque**.

1. **Ouverture** : ajouter le dossier de test. La ligne d'état de lecture
   apparaît puis disparaît, la grille se remplit, l'arbre des périodes et la
   liste des mots-clés sont justes.
2. **Décisions** : Garder / Rejeter / Peut-être au clavier sur une photo, puis
   sur une sélection de 3. Le bilan de groupe s'affiche, ⌘Z annule. Avancer
   après décision marche.
3. **Étoiles** : 1 à 5 au clavier ; filtre par note ; écriture dans le fichier
   seulement si elle est activée pour cette bibliothèque de test.
4. **Filtres** : filtre par décision, par mot-clé, par date ; ouvrir le panneau
   « Filtres », modifier le brouillon, Appliquer puis Fermer. Les pastilles
   suivent, le focus revient à la grille.
5. **Vue agrandie** : Espace, flèches, Échap ; la sélection suit. Depuis la
   grille, `C` sur une photo, `C` sur une autre : la comparaison s'ouvre, Tab
   change de volet, Échap la ferme et la dernière photo active reste
   sélectionnée.
6. **Recherche par contenu** (si le modèle est installé dans l'app isolée) :
   mode Contenu, une requête. Résultats triés par proximité, volet
   « détails », retrait de la pastille (tri et volets fermés). Sans modèle :
   le panneau bloquant s'affiche et se ferme.
7. **Collections** : glisser deux photos vers une collection manuelle ; créer
   une collection intelligente depuis les filtres.
8. **Couples RAW+JPEG** (si le dossier en contient) : consultation du fichier
   et séparation.
9. **Changer de bibliothèque**, puis revenir : vue agrandie fermée, marque `C`
   effacée, filtres remis, bilan de relance absent.
10. **Réglages** : l'autorisation d'écriture demande confirmation ; refuser ne
    change rien.

### Reste à faire

- `AppModel.swift` (4 034 lignes) : découper la coordination par section en
  extensions de fichier (filtres combinables, décisions, collections,
  fermeture/retrait), si l'auteur veut la règle des 500 lignes appliquée à la
  lettre. C'est du déplacement de texte, sans nouveau type.
- C5 (retrait d'une bibliothèque) et C11 (photos semblables) : non faites, par
  décision (coordination ; contrôleur déjà propriétaire de son état).
- Trous de tests notés pendant les sabotages, jugés inobservables sans horloge
  ou sans course injectée :
  - W4 S1, une relance qui ignore les intentions différées ;
  - C10 S2/S5, l'ordre des recalculs du panneau et sa cadence.
- `ThumbnailDiskIndex.swift` (637) : exception acceptée, à reprendre dans un
  chantier du cache de vignettes.
- Fusion : à la main de l'auteur, après les contrôles manuels. Aucune fusion ni
  poussée n'est faite ici.

## Bloc D — après le rapport final (l'auteur : « continue »)

**Décision sur `AppModel.swift` (4 034 lignes).** J'ai étudié le découpage en
fichiers d'extension (`AppModel+Section.swift`), section par section. Chaque
section partage des membres privés avec le reste. Par exemple :

| Sections sorties | Membres privés à ouvrir |
|---|---:|
| Filtres combinables + panneau + enregistrement | 7 |
| Décisions | 16 |
| Sélection + retrait d'une bibliothèque | 18 |

Une extension dans un autre fichier ne voit pas `private`. Ce découpage
ouvrirait donc l'état et les aides que le chantier vient de fermer. **Non
fait.** La justification du rapport final tient.

**Bloc D** : il reste dans `AppModel` quelques grappes d'état qui ne sont pas
de la coordination. Elles deviennent de vrais types, leur état privé partant
avec elles. Même protocole, une slice par grappe :
- **D1** — bilan d'écriture d'un couple et clause des fichiers concernés →
  `CoupleWriteReportModel` (observé : retrait de bibliothèque, suppression de
  collection, bilan de note de l'inspecteur).
- **D2** — liste des bibliothèques et comptes de photos, avec leurs deux
  observations → `LibraryListModel` (observé : barre latérale).

L'état central de la grille (`photos`, `displayedPhotos`, `browseEntries`,
sélection) reste dans `AppModel` : c'est ce que la coordination relie.

## D1 — `CoupleWriteReportModel` (chantier 32)

**Fait.** Nouveau type `CoupleWriteReportModel` (68 lignes, observé, relais),
propriété `coupleWriteReport`. Sortis d'`AppModel` : `memberWriteReport`,
`memberWriteReportCategory`, `concernedFilesClause` (`@Published
private(set)`), le couple visé (privé), le type `WriteReportCategory`, le
calcul du bilan (échec du JPEG seulement). `AppModel` garde le choix du
couple (entrées de la grille) et des noms de fichiers concernés.
`AppModel.swift` : 4 034 → 3 998 lignes ; membres non privés : 419 → 416.
Diff Sources ≈ 150 lignes (nouveau fichier compris).

**Tests.** `CoupleWriteReportCharacterizationTests` (2 tests) écrits avant,
verts ×3 sur l'ancien code ; le second couple ajouté après S2, revalidé ×2
sur l'ancien code par remisage. Comptes [1, 1, 3]. Tests existants : accès
seulement (15 lignes). Fichier ajouté au plafond de littéraux à 0.

**Sabotages** (5, rendus identiques) : S1 relais absent → caractérisation ;
S2 bilan montré pour tout couple → non vu (un seul couple), test étendu,
puis attrapé ; S3 une décision garde le bilan → caractérisation ; S4 bilan
après une écriture vérifiée → `CapturePairWriteReportTests` ; S5 clause
jamais effacée → 2 échecs.

**Passe complète** : verte du premier coup, 2 767 réussis, 90 sautés, 0 échec.
Avertissements 73, identiques. Bancs : étoile 28 / 21 ms ; recherche
398 / 1 204 ms : pas de régression (machine revenue au niveau de C10).

## D2 — `LibraryListModel` (chantier 33)

**Fait.** Nouveau type `LibraryListModel` (36 lignes, observé, relais),
propriété `libraryList`. Sortis d'`AppModel` : `libraries`, `photoCounts`
(`@Published private(set)`), les deux observations du catalogue (privées),
la relecture après une écriture (6 sites identiques → `reload(from:)`).
`AppModel` garde la bibliothèque affichée et tout ce qui suit un changement de
liste (retrait, voisine affichée). `AppModel.swift` : 3 998 → 3 995 lignes ;
membres non privés : 416 → 415. Diff Sources ≈ 115 lignes (nouveau fichier
compris).

**Tests.** `LibraryListCharacterizationTests` (1 test) écrit avant, vert ×3 ;
la vérification « liste là dès le lancement » ajoutée après S4, revalidée ×2
sur l'ancien code. Une première validation par remisage n'avait exécuté
aucun test : le `sed` de macOS ignore `\|`, la copie gardait les nouveaux
accès et ne compilait pas. Refaite avec `sed -E` : verte ×2. Les
validations C7, C10 et D1 n'avaient pas d'alternative dans leur motif :
0 accès restant et 3 ou 2 tests exécutés, donc valides. Compte
`objectWillChange` du retrait : [80], inchangé. Tests existants : accès
seulement (41 lignes). Fichier ajouté au plafond de littéraux à 0.

**Sabotages** (4, rendus identiques) :
- S1 relais absent → caractérisation ;
- S2 comptes non observés → caractérisation ;
- S3 relecture sans effet → 5 échecs (`WriteAuthorization…`) ;
- S4 liste non lue au lancement → non vu (l'observation la livre juste
  après) alors que la fenêtre montrerait un instant l'écran « aucune
  bibliothèque » ; vérification ajoutée, puis attrapé.

**Passe complète** : verte du premier coup, 2 768 réussis, 90 sautés, 0 échec.
Avertissements 73, identiques. Pas de bancs : la slice ne touche ni le clic,
ni la grille, ni la recherche, ni l'inspecteur.

**Fin du bloc D.** Ce qui reste de l'état d'`AppModel` est celui que la
coordination relie : bibliothèque affichée, photos, grille affichée, entrées,
sélection, sessions de dossiers, avis, quelques confirmations (retrait,
suppression de collection : C3/C4/C5, décisions au journal) et les références
aux sous-modèles et contrôleurs. Je n'extrais rien de plus.

## Addendum au rapport final — après le bloc D

- **Avancement** : `AppModel.swift` 4 034 → 3 995 lignes ; membres non privés
  419 → 415 (départ : 5 009 lignes, 536 membres). 24 sous-types au total.
- **Commits** : D1 `5c1d4c3`, D2 `9c5483c`.
- **Passe complète** : 2 768 réussis, 90 sautés, 0 échec.
- **Avertissements** : 73, identiques.
- **Bancs** (D1) : étoile 28 / 21 ms, recherche 398 / 1 204 ms.
- **Contrôles manuels** : la liste du rapport vaut toujours. Les points 1
  (ouverture), 9 (changer de bibliothèque) et 10 (autorisation) couvrent D2 ;
  le point 3 (écriture d'étoiles sur un couple) couvre D1.
- **Reste à faire** : inchangé.

## Justification de l'exception `AppModel` (avant fusion, 2026-12-19)

Décision de l'auteur : **fusion telle quelle** ; exception écrite au plan
(`07-chantier-types.md` §6) ; cliquet à 4 000 lignes ; second chantier noté
dans l'audit, pas maintenant.

**Découpage mesuré des 3 995 lignes** (taille de chaque membre ; les sections
`MARK` ont été remises à jour, commentaires seulement, 3 999 lignes) :

| Thème | ≈ lignes | Verdict |
|---|---:|---|
| En-tête : état central, références aux sous-modèles, relais | 300 | coordination ; relais (≈ 50) extractibles |
| `init` : branchement, contextes, relais | 190 | coordination |
| Notes, étoiles, étiquettes de choix, écritures dans les fichiers | 530 | en partie coordination, en partie extractible (arrêt obligatoire) |
| Filtres : application, projection, pastilles, champ, panneau | 530 | coordination ; ≈ 40 lignes de relais |
| Collections : brouillon, manuelles, suppression, dépôt | 600 | en partie extractible (brouillon) |
| Ouverture, relance, découverte, fichiers affichés | 365 | en partie extractible |
| Vue agrandie, comparaison, consultation des couples | 310 | coordination ; ≈ 50 lignes de positions |
| Décisions (une photo, groupe, annulation) | 120 | coordination |
| Recherche par contenu : branchement, classement | 230 | ≈ 90 lignes extractibles |
| Retrait d'une bibliothèque, bibliothèque affichée | 135 | coordination |
| Mots-clés : sélecteur, sections, écriture | 80 | relais ; écriture derrière arrêt |
| Personnes, périodes, sélection multiple, focus, fermeture | 200 | coordination |

**Où sont passés les gros circuits :**
- **Écriture des notes** : état dans `NoteStateModel` (W3), planification dans
  `NoteWriteScheduling` (W4, 341 lignes), autorisation dans
  `WriteAuthorizationModel` (W2). Restent les gestes, la présentation dans
  l'inspecteur et la prise du signet. Non extrait : la planification des
  étiquettes de choix (≈ 90 lignes).
- **Filtres** : `FilterBarModel` (C12), `FilterPanelModel`, `ViewScopeModel`
  (C14), sources date et lieu. Reste l'application à la grille.
- **Collections** : `CollectionListsModel` (C3/C4), `PhotoDragModel` (C6).
  Restent le brouillon, les confirmations, l'ajout et le retrait, le dépôt.
- **Comparaison** : `ViewerSessionModel` (C7), `CompareController`,
  `CapturePairBrowsing` (C13). Restent les règles de synchronisation avec la
  sélection.
- **Découverte** : état dans `LibraryRunModel` (C15). Reste le déroulement.

**Justification.** Ce qui reste est de la coordination. Chaque section lit et
écrit au même moment plusieurs sous-modèles et l'état central de la grille,
dans un ordre qui compte :
- **Changement ou retrait de bibliothèque** : une transition remet à zéro
  environ 15 sous-modèles, les abonnements et le focus.
- **Application des filtres** : critères, portée, notes, décisions, couples et
  classement donnent ensemble la grille affichée.
- **Gestes de décision, de note et de choix** : ils écrivent le catalogue,
  lancent l'écriture dans les fichiers, enregistrent l'annulation, font
  avancer la sélection et rendent le focus.
- **Vue agrandie et comparaison** : la sélection pilote deux contrôleurs,
  le panneau de filtres et le focus.
- **Recherche par contenu** : le contrôleur, le classement et la projection
  sont reliés.

Séparer ces sections ouvrirait l'état privé ou disperserait la seule source de
vérité de la grille dans des contextes de fermetures. Sous 500 lignes, il
faudrait refondre la coordination en plusieurs coordinateurs : risque élevé,
non entrepris.

**Fait avant la fusion :**
- **Sections `MARK`** : 15 renommées selon leur contenu réel, 2 ajoutées
  (portée et filtre par mot-clé ; préférences, découverte, relance). Les
  fonctions ne sont pas rangées par thème dans le fichier : les regrouper
  serait du déplacement de code, hors consigne. Diff limité aux commentaires.
- **Cliquet** : `AppModelLineCeilingTests`, plafond 4 000, compris dans le
  profil fast (vérifié contre l'expression de `Scripts/test.sh`). Sabotage :
  avec 2 lignes ajoutées (4 001), il échoue avec le message demandé ; fichier
  rendu identique.
- **Passe complète** : 2 769 réussis, 90 sautés, 0 échec. Avertissements :
  73, identiques au départ.
