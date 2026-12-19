# Feature Specification: Barre d'outils macOS native

**Feature Branch**: `096-barre-outils-native` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-19

**Status**: Spécification et tests de caractérisation écrits. Code de production en attente de l'accord de l'auteur.

**Input**: demande de l'auteur du 2026-12-19. La zone du haut devient la barre d'outils unifiée native de macOS : barre de titre et barre d'outils fusionnées. Les commandes existantes sont déplacées. Aucune commande n'est ajoutée à la barre (pas de bouton d'information).

**Décisions de l'auteur** (2026-12-19) :

- **D1** : le champ de recherche reste le champ maison, posé dans un `ToolbarItem`. Pas de `.searchable`.
- **D2** : dans la visionneuse et la comparaison, la barre ne garde que le titre.
- **D3** : « Collection intelligente… » passe dans la rangée des pastilles.
- **D4** : `openMenu` et `togglePresentationMenu`, devenus morts, sont retirés.
- **D5** : l'intention des tests d'interface touchés ne s'affaiblit pas. Pour Trier et Affichage en menus natifs, il faut au minimum vérifier que choisir une option change le tri ou l'affichage. Chaque test modifié figure dans [verification.md](verification.md), avec ce qu'il vérifiait avant et ce qu'il vérifie après.
- **D6** : le test de régression de `ContentSearchChromeTests` doit échouer sur un sabotage qui reproduit l'ancien bug.
- **D7** (2026-12-19) : changement de comportement accepté. Le brouillon de filtres est abandonné au **choix** d'une option de Trier ou d'Affichage, et non plus à l'ouverture du menu. Ouvrir puis fermer un menu sans rien choisir laisse le brouillon ouvert (FR-009).

## Constat avant (2026-12-19, lu dans le code)

- **Fenêtre.** `MediaHubCullingApp` utilise `.windowStyle(.hiddenTitleBar)`. `AppWindowRoot` masque la barre (`.toolbar(.hidden, for: .windowToolbar)`). `TitleBarSpace` force `window.toolbar = nil`, une barre de titre transparente et `fullSizeContentView`. Le contenu réserve 28 pt (`TitleBarChrome.contentTopInset`) sous les boutons de fenêtre. Le bouton natif de la barre latérale est donc absent.
- **Titre et compteur.** La première ligne de l'en-tête de `LibraryContent` (marqueurs `header-title` et `header-counter`) porte le titre et le compteur. Le texte du compteur vient déjà de `AppModel.headerCountText` (`FilterBarText.headerCount`). Pendant une découverte, le compteur affiche une roue et `LibraryActivityText.exploring`.
- **Recherche.** `FilterSearchField` contient le sélecteur Nom/Contenu, le bouton « limites » (mode Contenu) et l'effacement. Entrée valide (Contenu) ou rend le clavier (Nom). Échap appelle `leaveFilterSearch`. Le focus est synchronisé avec `filterBar.isFilterSearchFocused`, que la grille lit.
- **Filtres, Trier, Affichage.** `FilterSearchRow` (`FilterBar.swift`) les pose sur la deuxième ligne de l'en-tête. Trier et Affichage sont des **menus maison en superposition** (`HeaderMenuButton`), dont l'état est `presentation.openMenu`. Ouvrir l'un d'eux abandonne un brouillon de filtres sans rendre le focus à « Filtres » (`togglePresentationMenu`).
- **Panneau Filtres.** Il est ancré sur les bords de l'en-tête (`FilterPanelAnchorKey`) : sous l'en-tête, aligné sur son bord droit. Le voile couvre la grille, la barre latérale et l'aperçu, mais pas l'en-tête.
- **Collection intelligente.** Le bouton est dans la ligne du titre, à droite, quand `offersSmartCollectionSave`.
- **Visionneuse et comparaison.** Tout l'en-tête disparaît (`ViewerLayoutTests`).
- **⌘F** n'existe pas. `CommandGroup(replacing: .textEditing)` a retiré le sous-menu Rechercher du menu Édition.
- **AppModel.swift** : 3 999 lignes, pour un plafond de 4 000 (`AppModelLineCeilingTests`).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Une barre d'outils Mac standard (Priority: P1)

En haut de la fenêtre, une seule bande native réunit, de gauche à droite :

1. les boutons de fenêtre et le bouton de la barre latérale ;
2. le nom de la bibliothèque et, dessous, le compteur ;
3. la recherche, Nom/Contenu, Filtres, Trier et Affichage.

Les pastilles de filtres restent sous la barre, dans le contenu.

**Independent Test**: `LibraryToolbarChromeTests` (nouveau). Monte `AppWindowRoot` avec le pont des scènes. Vérifie `window.toolbar`, `window.title` et `window.subtitle`, puis l'ordre des éléments et leur présence dans la bande de la barre.

**Acceptance Scenarios**:

1. **Given** une bibliothèque choisie, **When** la fenêtre s'affiche, **Then** le titre de la fenêtre est le nom de la bibliothèque et le sous-titre est le texte de `headerCountText` (par exemple « 10 016 prises de vue · 12 374 fichiers »).
2. **Given** la même fenêtre, **Then** la barre contient, dans cet ordre, la recherche, Nom/Contenu, Filtres, Trier et Affichage, et rien d'autre en dehors des éléments du système (barre latérale).
3. **Given** un filtre appliqué, **Then** le sous-titre suit (« 42 photos sur 3 336 ») et les pastilles sont sous la barre, dans le contenu.
4. **Given** une découverte en cours, **Then** le sous-titre est « Exploration… N photos trouvées » (texte existant), sans roue.
5. **Given** aucune bibliothèque choisie (accueil, catalogue indisponible), **Then** le titre est celui de la fenêtre (« MediaHubCulling »), sans sous-titre ni commande de recherche.

### User Story 2 - Les commandes déplacées font la même chose (Priority: P1)

Les commandes déplacées gardent leur effet, leur accessibilité et leurs textes.

**Independent Test**: `LibraryToolbarCharacterizationTests` (écrit **avant** le code, vert sur le code d'avant et sur le code d'après), puis les tests d'interface adaptés (voir [verification.md](verification.md)).

**Acceptance Scenarios**:

1. **Recherche, mode Nom** : la frappe filtre aussitôt. Entrée et Échap gardent le critère et rendent le clavier à la grille. L'effacement retire le critère.
2. **Recherche, mode Contenu** : la frappe ne lance rien. Entrée lance la recherche. Le bouton « limites » reste dans le champ.
3. **Nom/Contenu** : un contrôle segmenté natif. Le choix change le mode, comme avant.
4. **Filtres** : le bouton ouvre ou abandonne le panneau. Le badge compte les conditions appliquées. La valeur accessible reste « N filtres appliqués ».
5. **Trier** : un menu natif dont l'option courante porte la coche du système. Choisir une option change l'ordre affiché. En recherche par contenu, l'option « Proximité » est présente, comme avant.
6. **Affichage** : un menu natif (Vignettes, Liste) avec la coche du système. Choisir une option change le mode de la grille.
7. **Given** le panneau Filtres ouvert avec un brouillon, **When** on choisit une option de Trier ou d'Affichage, **Then** le brouillon est abandonné sans rendre le focus à « Filtres », et le choix s'applique (voir FR-009 : l'abandon passe de l'ouverture du menu au choix).
8. **Given** le panneau Filtres ouvert, **Then** il est sous le haut de la colonne centrale (pastilles comprises). Le voile couvre la grille, la barre latérale et l'aperçu, mais pas les pastilles. La barre d'outils reste cliquable.

### User Story 3 - Visionneuse et comparaison : le titre seul (Priority: P1)

**Independent Test**: `ViewerLayoutTests` adapté, et `LibraryToolbarChromeTests`.

**Acceptance Scenarios**:

1. **Given** la visionneuse ouverte, **Then** la barre montre le nom de la bibliothèque, sans sous-titre, sans recherche, Filtres, Trier ni Affichage. La barre de la photo reste en haut du contenu.
2. **Given** une comparaison, **Then** même chose.
3. **When** on revient à la grille, **Then** le sous-titre et les commandes reviennent.

### User Story 4 - ⌘F donne le focus à la recherche (Priority: P2)

**Independent Test**: `LibraryToolbarChromeTests` : l'élément de menu existe et a son raccourci. Son action place le premier répondeur dans le champ de la barre, et `filterBar.isFilterSearchFocused` devient vrai.

**Acceptance Scenarios**:

1. **Given** la grille a le clavier, **When** on tape ⌘F, **Then** le champ de recherche a le focus. Un brouillon de filtres ouvert est abandonné, comme pour un clic dans le champ (règle existante de `setFilterSearchFocused`).
2. **Given** la visionneuse ou une comparaison, **Then** Édition › Rechercher… est grisé et ⌘F ne fait rien.
3. **Given** aucune bibliothèque, **Then** l'élément est grisé.

### User Story 5 - Fenêtre étroite et plein écran (Priority: P2)

**Acceptance Scenarios**:

1. **Given** la fenêtre à sa taille minimale (1 020 × 640), **Then** la barre ne déborde pas de la fenêtre. Ce qui ne tient pas passe dans le menu » du système, avec un libellé lisible en français et en anglais. Le champ de recherche garde au moins 150 pt.
2. **Given** le plein écran, **Then** la barre suit le comportement du système (elle se montre au survol du haut). Le panneau Filtres et son voile restent sous le haut du contenu.

### User Story 6 - VoiceOver, mode sombre, français et anglais (Priority: P2)

**Acceptance Scenarios**:

1. VoiceOver lit le titre et le sous-titre de la fenêtre, puis chaque commande avec son libellé et sa valeur d'avant : « Filtres, 2 filtres appliqués », « Trier, Croissant », « Affichage, Vignettes ».
2. Le mode sombre est forcé par l'application. Le fond de la barre unifiée est le matériau du système, sans bande claire ni couture visible avec la colonne d'aperçu.
3. Tous les textes visibles passent par `L10n`. En anglais : « Filters », « Sort », « View », « Ascending », « Thumbnails », « 12,374 photos ».

## Requirements *(mandatory)*

### Fenêtre et titre

- **FR-001** : la fenêtre utilise la barre unifiée native : `.windowToolbarStyle(.unified)`. `.windowStyle(.hiddenTitleBar)`, `.toolbar(.hidden, for: .windowToolbar)`, `TitleBarSpace`, `TitleBarChrome.contentTopInset` et la marge `safeAreaInset` sont retirés. Aucune barre n'est dessinée à la main.
- **FR-002** : `.navigationTitle(library.name)` et `.navigationSubtitle(model.headerCountText)` sont posés sur la colonne de détail quand une bibliothèque est choisie. Pendant une découverte, le sous-titre est `LibraryActivityText.exploring(found:)`. Sans bibliothèque, aucun titre de navigation n'est posé : la fenêtre garde le nom de la scène.
- **FR-003** : le bouton de la barre latérale est celui de `NavigationSplitView`. Il n'est ni retiré ni redessiné.

### Éléments de la barre

- **FR-004** : un seul `ToolbarItemGroup(placement: .primaryAction)` dans un nouveau fichier `LibraryToolbar.swift`, dans l'ordre : recherche, Nom/Contenu, Filtres, Trier, Affichage. La barre n'est pas personnalisable (pas de `toolbar(id:)`).
- **FR-005** : la recherche est `FilterSearchField` sans son sélecteur de mode, avec le même comportement : deux modes, Entrée, Échap, effacement, bouton « limites », synchronisation du focus. Largeur : 170 pt au minimum, idéalement 220 pt. Le marqueur `filter-search-field` est conservé.
- **FR-006** : Nom/Contenu est un `Picker` à style segmenté, lié au mode par `setFilterSearchMode`. Libellés et valeurs accessibles inchangés. Marqueurs `search-mode-name` et `search-mode-content` conservés sur chaque segment, ou sur le contrôle avec la valeur du mode si SwiftUI ne permet pas de marquer un segment (à consigner dans verification.md).
- **FR-007** : Filtres garde son libellé, son badge, sa valeur accessible, son indication et son aide. Le jeton `filtersButtonFocusToken` rend toujours le focus au bouton quand le clavier complet le permet. Marqueurs `filters-button` et `filters-badge` conservés.
- **FR-008** : Trier est un `Menu` natif contenant un `Picker(.inline)` des options `sortMenuChoices` (Proximité en recherche par contenu, Croissant, Décroissant). Affichage est un `Menu` natif contenant un `Picker(.inline)` de Vignettes et Liste. L'icône d'Affichage suit le mode. Libellé, valeur accessible et aide restent ceux d'avant. Les options passent par les mêmes intentions du modèle.
- **FR-009** : choisir une option de Trier ou d'Affichage pendant qu'un brouillon de filtres est ouvert abandonne ce brouillon sans rendre le focus à « Filtres ». Un menu natif ne signale pas son ouverture, donc l'abandon passe de l'ouverture au choix. Ouvrir puis fermer un menu sans rien choisir laisse le brouillon ouvert. Changement accepté par l'auteur (D7).
- **FR-010** : `HeaderMenuButton`, `FilterSearchRow`, `LibraryPresentationModel.openMenu`, `open(_:)`, `closeMenu()`, `AppModel.togglePresentationMenu`, `AppModel.closePresentationMenu`, `LibraryPresentationMenu` (CullingCore) et les `zIndex` qui dépendaient de `openMenu` sont retirés (D4). Le plafond d'`AppModelLineCeilingTests` descend au nouveau nombre de lignes.

### Contenu sous la barre

- **FR-011** : sous la barre, l'en-tête de la colonne centrale garde, dans cet ordre : la ligne d'état, la progression de l'actualisation, le panneau d'état de la recherche par contenu, la rangée des pastilles et l'en-tête des résultats. Chaque bloc ne paraît que lorsqu'il a quelque chose à dire, comme avant. Sans aucun de ces blocs, l'en-tête n'occupe aucune hauteur.
- **FR-012** : « Collection intelligente… » suit la dernière pastille, dans la rangée qui passe à la ligne (D3) : il n'élargit pas la fenêtre minimale. « Tout effacer » reste au bout. Le bouton garde les mêmes conditions (`offersSmartCollectionSave`, `canSaveCollection`), la même aide et le même marqueur `save-smart-collection`. Si le bouton est offert sans pastille, la rangée existe pour lui seul.
- **FR-013** : le panneau Filtres est ancré sur le haut de la colonne centrale, sous l'en-tête restant (pastilles comprises). Il est aligné sur le bord droit de la colonne. Le voile ne couvre ni les pastilles ni la barre d'outils.

### Visionneuse, raccourci, cas limites

- **FR-014** : visionneuse ou comparaison ouverte : titre seul (D2). Pas de sous-titre, pas d'éléments de recherche, Filtres, Trier ni Affichage. L'en-tête de contenu reste masqué comme avant.
- **FR-015** : Édition › « Rechercher… » / « Find… », avec le raccourci ⌘F, dans le groupe qui remplace `.textEditing`. L'action passe par un jeton de focus dans `FilterBarModel`. Le champ l'observe, prend le focus et appelle `setFilterSearchFocused(true)`. L'élément est grisé sans bibliothèque, dans la visionneuse et dans la comparaison.
- **FR-016** : fenêtre minimale 1 020 × 640, inchangée. Chaque élément de la barre a un libellé texte, pour que le menu » du système soit lisible.
- **FR-017** : plein écran : comportement natif, sans code dédié.
- **FR-018** : mode sombre forcé, inchangé. Pas de `toolbarBackground` maison, sauf si le contrôle visuel montre une couture. L'écart et sa correction seraient alors consignés.

### Contraintes du projet

- **FR-019** : localisation. Deux clés sont nouvelles : `AppShellText.findMenu` (« Rechercher… » / « Find… ») et `LibraryToolbar.searchModeLabel` (« Mode de recherche » / « Search mode », libellé du contrôle segmenté Nom/Contenu pour VoiceOver). `HeaderMenuButton.choisi`, propre au menu maison retiré, sort du catalogue. Les autres libellés de la barre réutilisent les clés existantes, par `L10n`.
- **FR-020** : aucune ligne nouvelle dans `AppModel.swift`, qui ne fait que diminuer. Le nouveau code va dans `LibraryToolbar.swift`, `FilterBarModel.swift` (jeton ⌘F) et `AppModel+FilterHeader.swift` (choix d'Affichage, abandon du brouillon au choix).
- **FR-021** : les fichiers touchés restent sous 500 lignes. `LibraryToolbar.swift` est estimé entre 150 et 200 lignes. `FilterBar.swift`, `LibraryContent.swift` et `MediaHubCullingApp.swift` diminuent.

## Tests

- **Caractérisation, écrite avant le code** : `LibraryToolbarCharacterizationTests`. Elle fixe, au niveau du modèle et des textes, ce qui doit survivre au déplacement :
  - le texte du sous-titre en français et en anglais ;
  - le choix de Trier (ordre affiché, option cochée, valeur accessible) et d'Affichage (mode, jeton de révélation, préférence écrite) ;
  - les intentions du champ : frappe, Entrée, Échap, effacement, mode Contenu sans requête ;
  - le focus du champ, qui abandonne un brouillon ;
  - le compte et la valeur accessible de Filtres ;
  - les libellés de la barre en français et en anglais.

  Elle doit être verte sur le code d'avant et sur le code d'après.
- **Sonde du pont SwiftUI → AppKit** : `ToolbarBridgingChromeTests`, avec du code de test seulement. Elle vérifie avant tout code que la stratégie de test tient :
  - un `NSHostingView` avec `sceneBridgingOptions` publie la barre, le titre et le sous-titre dans un `NSWindow` de test ;
  - les marqueurs posés dans la barre sont trouvés depuis le cadre de la fenêtre ;
  - un vrai clic les atteint ;
  - un `Menu` natif de la barre expose un `NSMenu` dont l'élément choisi déclenche l'action et dont l'option courante porte `state == .on`.
- **Après accord, rouge d'abord** :
  - `LibraryToolbarChromeTests` (US1, US3, US4, US5) ;
  - l'abandon du brouillon au choix (FR-009) ;
  - la régression de `ContentSearchChromeTests` réécrite (D6).
- **Tests d'interface adaptés** : la liste, et ce que chaque test vérifiait avant et après, sont dans [verification.md](verification.md).

## Success Criteria *(mandatory)*

- **SC-001** : `LibraryToolbarCharacterizationTests` est vert avant le code et après, sans modification de ses assertions.
- **SC-002** : `ContentSearchChromeTests` échoue quand on remet `.fixedSize(horizontal: false, vertical: true)` sur le texte de `ContentSearchStatePanel` (le bug du 2026-12-09), et passe sans ce sabotage.
- **SC-003** : aucun test d'interface modifié ne perd une intention. verification.md le montre, test par test.
- **SC-004** : `./Scripts/test.sh full` vert.
- **SC-005** : `AppModel.swift` diminue et son plafond descend. Aucun fichier touché ne dépasse 500 lignes.
- **SC-006** : contrôle manuel de l'auteur, en français et en anglais :
  - fenêtre minimale et menu » ;
  - plein écran ;
  - ⌘F depuis la grille ;
  - VoiceOver sur la barre ;
  - visionneuse et comparaison ;
  - panneau Filtres ouvert pendant qu'on clique dans la barre.

## Risques

1. **Pont des scènes dans les tests.** Si `sceneBridgingOptions` ne publie pas la barre dans une fenêtre de test, les tests d'interface devront monter la scène autrement. La sonde le dit avant le code.
2. **Menus natifs.** On ne lit plus un menu ouvert par marqueurs. Les tests passent par le `NSMenu` de l'élément de barre (choix, coche). Si SwiftUI n'expose pas ce `NSMenu`, il faudra un autre chemin, cherché avant d'adapter `FilterBarLayoutTests`.
3. **Focus de « Filtres » dans la barre.** Les boutons de barre n'entrent dans la boucle du clavier qu'avec le clavier complet. Le jeton de focus peut ne rien faire sans ce réglage. À vérifier au contrôle manuel et à consigner.
4. **Badge.** Le libellé maison du bouton dans la barre peut être aplati par le style de la barre sur macOS 14. Le rendu est à vérifier ; la valeur accessible ne dépend pas du dessin.
5. **Menu ».** Le libellé d'un élément maison (le champ) dans le menu de débordement est à vérifier en français et en anglais.
6. **Ré-ancrage du panneau.** Quand l'en-tête restant est vide, l'ancre est le haut de la colonne. La géométrie du panneau et du voile est vérifiée de nouveau dans `FilterBarLayoutTests`.

## Hors champ

- Barre personnalisable, inspecteur natif (`.inspector`), nouveau bouton d'information.
- Tout changement d'effet des commandes. Seul l'abandon du brouillon passe de l'ouverture du menu au choix (FR-009).
