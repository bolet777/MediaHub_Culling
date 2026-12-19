# Vérification : 096 barre d'outils macOS native

Date : 2026-12-19. État : code écrit, passe complète verte, contrôle manuel de l'auteur à faire (T021).

## Phase 1 : caractérisation, avant le code (SC-001)

`LibraryToolbarCharacterizationTests` (9 tests), écrit sur le code d'avant : **9 sur 9 verts**, sur trois passes de suite. Ses assertions n'ont pas changé pendant la slice. Elle est verte après le code (passe complète ci-dessous).

Premier passage : un échec sans rapport avec le code. Le test des libellés lisait l'anglais laissé par le test du sous-titre. Cause : l'observateur qui remet le français était enregistré par une globale Swift privée que personne ne lisait, et une globale n'est initialisée qu'à sa première lecture. Il ne s'est donc jamais déclenché, dans aucune classe. Corrigé au niveau du support partagé par le commit `f6e4a26` (`test(support): register the French language observer at bundle load`) : un constructeur C du module `CullingTestBootstrap` l'enregistre au chargement du paquet de tests. Gardes : `TestLanguageIsolationTests` et `CoreTestLanguageIsolationTests`, rouges avant, vertes après, rouges avec le constructeur sabordé. Le contournement local (`L10n.resetForTests()` dans `setUp`/`tearDown`) est retiré.

## Phase 1 : sonde du pont SwiftUI → AppKit (risques 1 et 2)

`ToolbarBridgingChromeTests` (2 tests, vue de test seulement) : **2 sur 2 verts**, sur trois passes de suite.

| Question | Réponse mesurée |
|---|---|
| `NSHostingView` publie-t-il la barre dans un `NSWindow` de test ? | Oui. `window.toolbar` existe, `window.title` et `window.subtitle` viennent de `navigationTitle` et `navigationSubtitle`. |
| Le bouton de la barre latérale est-il fourni par `NavigationSplitView` ? | Oui : `com.apple.SwiftUI.navigationSplitView.toggleSidebar`. |
| Un `LayoutMarker` dans un élément de la barre se trouve-t-il ? | Oui, en partant de `window.contentView.superview` (le cadre de la fenêtre), pas de `contentView`. Il est au-dessus de `contentLayoutRect`. |
| L'ordre du `ToolbarItemGroup` est-il gardé ? | Oui : le champ est à gauche du bouton. |
| Un vrai clic (`NSEvent`) atteint-il un bouton de la barre ? | Oui. |
| Un `Menu` natif expose-t-il ses options ? | Pas directement : c'est un `NSPopUpButton` (adaptateur SwiftUI) dont le `NSMenu` est **vide tant qu'il n'est pas ouvert**. Méthode retenue : `performClick` ouvre le menu, et une minuterie en mode `eventTracking` lit les options, en choisit une si besoin, puis appelle `cancelTracking()`. |
| La coche du système suit-elle le choix ? | Oui : `state == .on` sur l'option courante, avant et après le choix. |

## Constats pendant le code

| Constat | Trouvé par | Suite |
|---|---|---|
| Dans la barre d'outils, `@FocusState` ne suit pas le premier répondeur AppKit : ⌘F ne donnait pas le clavier au champ, et l'entrée dans le champ n'abandonnait pas le brouillon. | `LibraryToolbarChromeTests.testCommandF…` | Relais AppKit dans `FilterSearchField.swift` : ⌘F rend le champ premier répondeur, et un observateur du premier répondeur de la fenêtre rapporte au modèle si un champ de recherche de la barre a le clavier. L'éditeur de champ n'est relié au champ qu'après être devenu premier répondeur : la lecture se fait au tour suivant de la boucle. Le modèle reste la source ; le `@FocusState` le suit. |
| « Collection intelligente… » à droite de la rangée des pastilles élargissait la fenêtre minimale (1 164 pt au lieu de 1 020). | `FilterBarLayoutTests` (largeur minimale inchangée) | Le bouton est le dernier élément de la rangée qui passe à la ligne (FR-012 mis à jour). |
| Le `NSPopUpButton` d'un `Menu` SwiftUI n'a ni titre ni libellé propres. Le libellé « Trier » / « Affichage » est porté par l'`NSToolbarItem` (`label`), que lisent VoiceOver et le menu ». | `FilterBarLayoutTests` (menus) | Les tests prennent le menu par l'élément qui porte ce libellé. VoiceOver est à confirmer à la main (T021, point 4). |
| Un vrai clic sur le champ AppKit de la barre suit la souris jusqu'au relâchement : un relâchement envoyé après l'appui n'arrive jamais. Le test bloquait. | `ContentSearchChromeTests`, `SelectAllTests` | `WindowChrome.click` dépose le relâchement dans la file avant l'appui ; une vue SwiftUI qui ne le lit pas le reçoit ensuite. |

## Tests d'interface modifiés (SC-003)

Règle (D5) : une intention ne disparaît que si la fonction qu'elle vérifiait est retirée par la spec, et la ligne le dit. Tous les tests de ce tableau sont verts après le code.

### `FilterBarLayoutTests`

| Test | Avant | Après |
|---|---|---|
| `testTheClosedHeaderIsTwoShortLinesWithSearchAndTheFiltersButtonOnly` → `testTheClosedLibraryShowsItsCommandsInTheToolbarAndNothingAboveTheGrid` | L'en-tête fermé est compact. Recherche, Filtres, Trier et Affichage sont présents avec leurs libellés et valeurs (Filtres ; Trier = Croissant ; Affichage = Vignettes). Recherche > 150 pt. Nom et Contenu sont dans le champ. Les boutons ont la hauteur du champ, sur sa rangée, dans l'ordre Filtres < Trier < Affichage. Les contrôles du panneau sont absents. La grille commence aussitôt sous l'en-tête. La fenêtre minimale tient. | À 1 020 × 640 et 1 280 × 800 : recherche, Nom, Contenu, Filtres, Trier et Affichage sont **dans la bande de la barre** et dans la fenêtre, dans cet ordre, sur la ligne de la recherche (±3). Mêmes libellés et valeurs. Recherche > 150 pt. Nom et Contenu sont à droite du champ (D1). La hauteur égale au champ est remplacée par « dans la bande de la barre » : la hauteur est celle du système. Pastilles, « Tout effacer », badge, densité, anciens boutons de filtre, enregistrement, panneau, voile, `header-title` et `header-counter` sont absents, de la barre comme du contenu. L'en-tête vide mesure ≤ 0,5 pt et la grille suit directement la bande de période (±2) : plus strict qu'avant. La fenêtre minimale tient. |
| `testTheFullBarStaysInsideTheMinimumWindowAndOnlyOffersWhatWorks` | Toutes les catégories et les quatre décisions : les pastilles passent à la ligne, la taille minimale est inchangée, une pastille par critère, Filtres vaut « N filtres appliqués », message sans résultat, « Tout effacer ». | Inchangé (largeur minimale égale à vide, ±0,5). `filters-button` est lu dans la barre. Ajout : chaque commande de la barre y est, dans la fenêtre à 1 020 pt. |
| `testSavingIsOfferedForALibraryCombinationAndHiddenInAnotherView` | Le bouton d'enregistrement est présent pour une combinaison de bibliothèque et absent dans une période. Les filtres restent effaçables. | Inchangé. Ajout (D3) : le bouton est dans le cadre de `filter-chips`, pas dans la barre, et la taille idéale reste ≤ 640,5. |
| `testTheOpenPanelNeverMovesTheGridAndStaysInsideTheWindow` | Panneau ouvert ou fermé, la grille ne bouge pas. Le panneau est sous l'en-tête. Le voile couvre la grille, la barre latérale et l'aperçu, mais pas l'en-tête. La taille minimale est inchangée. Le défilement se fait dans le panneau. | Inchangé, avec l'ancre nouvelle (FR-013). Ajout : les voiles ne couvrent pas la barre d'outils (`maxY` ≤ `contentLayoutRect.maxY`). |
| `testManyChipsWrapAndStayReachableWhileThePanelIsOpen` | Plus de dix pastilles et un titre long à 1 020 pt : les pastilles passent à la ligne, « Tout effacer » reste visible, les pastilles sont au-dessus du voile et du panneau, à un clic. Taille idéale ≤ 646 pt. | Inchangé. Le titre long est `window.title` et ne pousse plus le contenu. Taille idéale remesurée : **640 pt** (645,5 avant). Le plafond descend de 646 à **640,5**. |
| `testSortAndDisplayMenusMarkTheCurrentChoiceAndDensityStaysAbsent` → `…ChangeTheGridAndDensityStaysAbsent` | Menus maison : options Croissant/Décroissant et Vignettes/Liste, l'option courante vaut « choisi ». Échap ferme sans changer l'ordre ni le jeton de révélation. Pas de bouton de densité. | Menus natifs, ouverts pour de vrai (élément de barre « Trier » / « Affichage »). Options identiques, **coche du système** sur l'option courante. Fermer sans choisir (`cancelTracking`, l'équivalent d'Échap) ne change ni l'ordre ni le jeton. **Choisir Décroissant inverse l'ordre affiché**, change la valeur et déplace la coche. **Choisir Liste passe en liste** (D5). D7 : ouvrir puis fermer laisse le brouillon ; choisir l'abandonne sans l'appliquer. Densité toujours absente. |

### Autres tests de fenêtre

| Test | Avant | Après |
|---|---|---|
| `ContentSearchChromeTests` (trois tests, D6) | Un vrai clic sur « Contenu », puis chacun des états du panneau. Inchangés à ±1 pt : la hauteur minimale de la fenêtre, le haut de l'en-tête, du titre et de la barre latérale. Tout reste dans la fenêtre, la bande des boutons (28 pt) reste libre, et le panneau a la hauteur de son contenu. | Fenêtre titrée ordinaire, barre publiée par la vue. Vrai clic sur le segment « Contenu » de la barre (`WindowChrome.click`). Inchangés à ±1 pt : la hauteur minimale, le haut de `library-header` et celui de la barre latérale. Le titre reste `window.title`. Recherche et Nom/Contenu restent dans la barre et dans la fenêtre. `library-header` ne passe pas au-dessus de `contentLayoutRect.maxY` : c'est ce qui remplace « bande des boutons libre ». Le panneau a la hauteur de son contenu. **Sabotage : échoue** (ci-dessous). |
| `ViewerLayoutTests.testOpeningTheViewerRemovesTheLibraryHeaderAndGivesThatSpaceToTheImage` | À l'ouverture, l'en-tête (nom, nombre, Filtres) et la barre des mots-clés ne gardent aucune vue. La barre de la photo prend la place haute, sans bande vide. L'image gagne la place de l'en-tête moins la barre, garde la largeur et le bas de la grille, et reste à moins de 20 pt de la hauteur de la grille. | Avant l'ouverture : titre = nom de la bibliothèque, sous-titre non vide, Filtres et recherche dans la barre, en-tête sous la barre, rien au-dessus de la grille (la grille commence sous la barre, ±2). Visionneuse : titre gardé, sous-titre vide, recherche, Nom/Contenu, Filtres, Trier et Affichage absents (D2). La barre de la photo est collée sous la barre d'outils (±2). L'égalité « gagné = retiré − barre » reste (±3). **Règle changée** : « au plus 20 pt de moins que la grille » ne peut plus tenir, car la grille a repris la place de l'en-tête parti dans la barre ; l'image, elle, garde sa hauteur. Elle est remplacée par une égalité plus stricte : l'image a toute la hauteur sous la barre d'outils, moins la barre de la photo (±2). Au retour : Filtres, recherche et sous-titre reviennent ; la grille reprend sa hauteur. |
| `FilterPanelInteractionTests` (trois tests) | Vrai clic sur `filters-button`, sur le voile et sur une pastille. Le badge ne compte pas le brouillon et compte la condition appliquée. Feuille d'enregistrement réelle. | Inchangé. Le marqueur est cherché depuis le cadre de la fenêtre ; le clic sur Filtres passe par la barre. (Le test de la feuille reste optionnel, `CULLING_FILTER_PANEL_SHEET_TEST=1`.) |
| `DateFilterPanelInteractionTests.testTheDateSubsectionSits…` | Vrai clic sur `filters-button`, puis la sous-section Date. | Inchangé. Le clic passe par la barre. |
| `HeaderCompactLayoutTests` (trois tests) | Hauteur du groupe en-tête + pastilles + bande de période sous 274 pt. Moins de 16 pt entre le champ et les pastilles. Rangée anglaise sans débordement. « Effacer » dans le bandeau d'erreur. | Fenêtre titrée ordinaire. Le champ est dans la barre (vérifié). L'écart mesuré va du haut du contenu aux pastilles : **10 pt** (< 16). Groupe : **147 pt** (< 274). Le reste est inchangé. |
| `ContentSearchHeaderLayoutTests` (trois tests) | Monte `AppWindowRoot`. Le titre est sous la bande de 28 pt (`contentTopInset`). Accessibilité et géométrie de l'en-tête des résultats. Pastilles de proximité sur une rangée. | Fenêtre titrée ordinaire. « Titre sous la bande » devient : `window.title` = nom de la bibliothèque, et `library-header` sous `contentLayoutRect.maxY`. Le reste est inchangé. |
| `ContentSearchStatusLineLayoutTests.testV057_CompactOverflowMenuActionsReachModel` | Titre à au moins 24 pt (`contentTopInset − 4`) du haut. | Même remplacement. Les actions du menu de débordement de la ligne d'état sont inchangées. |
| `ContentSearchLimitsLayoutTests.testCombinedResultHeaderWithAnalysisRefreshAndLimitsSheet` | Monte `AppWindowRoot`. Hauteur et haut de `library-header` stables avec la feuille « limites ». | Fenêtre titrée ordinaire. Inchangé (la feuille est maintenant présentée par `LibraryWindow`). |
| `ContentSearchLayoutTests` (deux tests touchés) | `search-mode-name`, `search-mode-content` et `content-search-limits-field` présents à la fenêtre minimale ; le bouton des limites seulement en mode Contenu. | Les deux segments sont **dans la barre et dans la fenêtre à 1 020 pt** (pas de passage dans le menu »). Le bouton des limites, dans le champ de la barre, est présent en Contenu et absent en Nom. |
| `NearbyFilterLayoutTests.testTUI_TheLocationChip…` | Bouton d'enregistrement présent et inactif (Q5). | Inchangé. Marqueurs cherchés depuis le cadre. |
| `SelectAllTests.testTheSearchFieldAndTheCollectionNameKeepCommandAForTheirText` | ⌘A dans le champ sélectionne son texte, pas la grille. | Inchangé. Le champ est trouvé dans la barre ; le clic de secours passe par `WindowChrome.click`. |
| `StarLayoutTests.testTheStarButtonAndTheClearControlFitTheMinimumWindow` | Libellé « Filtres », badge absent puis « 1 filtre appliqué ». | Inchangé. Lu dans la barre. |
| `InspectorRatingClickTests.testTheOpenWindowChromeStillDeliversAMixedStarClick` (hors du plan) | Fenêtre « aux attributs de l'application » : barre de titre fondue, contenu pleine taille, sans barre d'outils. Clic mixte sur une étoile par `NSApp.sendEvent`. | La fenêtre de l'application porte maintenant la barre unifiée : la scène la garde. Même clic, même résultat. |
| `StarClickMeasureTests`, `ContentSearchRankingMeasureTests` | Mesures avec `AppWindowRoot` dans une fenêtre fondue affichée. | Fenêtre titrée ordinaire, barre comprise. Pas d'assertion de marqueur. Seuils inchangés. Exécutées avec `CULLING_MEASURE_TESTS=1` : **vertes** (60,9 s et 524,4 s). |

### Tests du modèle

| Test | Avant | Après |
|---|---|---|
| `FilterSessionFlowTests.testOpeningTheSortMenuAbandonsTheDraftWithoutReturningFocusToFilters` → `testChoosingASortOptionAbandonsTheDraftWithoutReturningFocusToFilters` | Ouvrir Trier pendant un brouillon : le panneau se ferme, le focus ne va pas à Filtres, rien n'est écrit, puis le tri de proximité se choisit. | Le même abandon se produit au **choix** d'une option (FR-009, D7), avec les mêmes assertions. Décroissant s'applique ; puis le tri de proximité. |
| `LibraryPresentationModelTests.testOpeningSortAbandonsTheFilterDraftWithoutFocusingTheFiltersButton` → `testChoosingASortOrDisplayOptionAbandonsTheFilterDraftWithoutFocusingTheFiltersButton` | Même règle, à l'ouverture du menu. | Même règle, au choix d'une option de Trier **et** d'Affichage. |
| `LibraryPresentationCharacterizationTests.testTheRevealTokenMovesOnlyOnARealChangeAndAChoiceClosesTheMenu` → `testTheRevealTokenMovesOnlyOnARealChange` | Le jeton ne bouge que sur un vrai changement, et un choix ferme le menu maison. | Le jeton : inchangé. « Un choix ferme le menu » est retiré avec `openMenu` (D4) : c'est le système qui ferme le menu. |
| `LibraryPresentationCharacterizationTests.testTheMenuTogglesAndClosingGivesTheKeyboardBackOnlyWhenItWasOpen` | Ouverture et fermeture du menu maison, clavier rendu à la grille à la fermeture. | **Supprimé** : la fonction est retirée (D4). Le retour du clavier à la grille après un choix reste couvert par `LibraryToolbarCharacterizationTests.testChoosingADisplayOptionChangesTheModeAndIsRemembered`. |
| `AppModelLineCeilingTests` | Plafond 4 000. | Plafond **3 978** (SC-005). |

## Nouveaux tests (rouges d'abord)

| Test | Sur le code d'avant | Après |
|---|---|---|
| `LibraryToolbarChromeTests` (5 tests : titre et compteur, ordre des commandes, fenêtre minimale, visionneuse et comparaison, ⌘F) | 5 sur 5 rouges : pas de barre, titre vide, commandes dans le contenu, pas d'élément « Rechercher… ». | 5 sur 5 verts. |
| Abandon au choix (FR-009) dans `FilterSessionFlowTests` et `LibraryPresentationModelTests` | Rouges : le panneau restait ouvert après le choix. | Verts. |
| `LibraryToolbarChromeTests.testTheSearchFieldTakesTheFreeSpace…` (ajustement de la largeur du champ : 220 à 560 pt, place libre entre le titre et Nom/Contenu, aucun bouton dans », titre entier ; 1 020 → 1 280 → 1 600 → retour direct à 1 020) | Non exécuté sur le champ fixe à 220 pt ; il ne peut pas y passer (assertion « plus large que 220 pt à 1 020 pt »). Rouge vérifié par sabotage (ci-dessous). | Vert. |

## Sabotages

| Sabotage | Résultat attendu | Résultat |
|---|---|---|
| `.fixedSize(horizontal: false, vertical: true)` remis sur deux `Text` de `ContentSearchStatePanel` (titre et corps) : le bug du 2026-12-09 | `ContentSearchChromeTests` échoue | **3 sur 3 rouges**, 118 assertions en échec (haut de l'en-tête à −398 pt au lieu de 52, barre latérale hors de la fenêtre, en-tête au-dessus de la zone du contenu). Fichier restauré. |
| `.navigationSubtitle` retiré | `LibraryToolbarChromeTests` échoue | **Rouge** : `testTheUnifiedToolbarShows…` (sous-titre vide au lieu de « 8 photos », puis de « 1 photo sur 8 ») et `testTheViewerAndTheComparison…` (le sous-titre ne revient pas). `ViewerLayoutTests` aussi. Restauré. |
| Reprise après débordement retirée (`recoverFromOverflow` non appelé, `ToolbarSearchFieldWidth.swift`) | `testTheSearchFieldTakesTheFreeSpace…` échoue | **Rouge** : au retour direct 1 600 → 1 020 pt (comme une sortie du plein écran), le champ et les quatre boutons restent dans ». Restauré. |
| Option de Trier qui n'appelle plus l'intention (`set: { _ in }` dans `ToolbarPresentationMenu`) | `FilterBarLayoutTests` (menus) échoue | **Rouge** : l'ordre ne s'inverse pas, la direction reste `ascending`, la valeur reste « Croissant », la coche ne bouge pas. Restauré. |

## Passe complète (SC-004)

`./Scripts/test.sh full`, journal `.build/test-profile-048-full-20261219-135210.log` : **`summary_cases: passed=2788 skipped=90 failed=0`**, `PROFILE full: OK`. Avant la slice : 2 784 (+5 `LibraryToolbarChromeTests`, −1 test supprimé). Les 90 sautés sont les tests optionnels habituels (mesures, feuille réelle, modèle sémantique).

Après l'ajustement de la largeur du champ : journal `.build/test-profile-048-full-20261219-145206.log`, **`summary_cases: passed=2789 skipped=90 failed=0`**, `PROFILE full: OK` (+1 `LibraryToolbarChromeTests`).

## Lignes (SC-005)

| Fichier | Avant | Après |
|---|---|---|
| `AppModel.swift` | 3 999 | **3 978** (plafond 4 000 → 3 978) |
| `AppModel+FilterHeader.swift` | 62 | 98 |
| `LibraryToolbar.swift` (nouveau) | — | 143 |
| `FilterSearchField.swift` | 142 | 191 |
| `FilterBar.swift` | 242 | 150 |
| `FilterChips.swift` | 102 | 109 |
| `FilterBarModel.swift` | 104 | 113 |
| `LibraryContent.swift` | 330 | 296 |
| `LibraryWindow.swift` | 123 | 127 |
| `MediaHubCullingApp.swift` | 143 | 104 |
| `LibraryPresentationModel.swift` | 113 | 101 |
| `CullingCore/LibraryPresentation.swift` | 117 | 111 |

Sources : 13 fichiers, +235 / −316. Aucun fichier source touché ne dépasse 500 lignes, hors `AppModel.swift` (exception écrite). Côté tests, `ViewerLayoutTests.swift` (782) dépassait déjà 500 lignes avant la slice.

## Contrôle manuel (SC-006)

À faire par l'auteur : la liste est T021 dans [tasks.md](tasks.md).
