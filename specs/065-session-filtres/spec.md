# Feature Specification: Donner une frontière à la session de filtres

**Feature Branch**: `065-session-filtres` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-15

**Status**: Close le 2026-12-15

**Input**: La session du panneau « Filtres » (brouillon, couverture par une surface, jetons de focus, abandon) est aujourd'hui portée par `AppModel`, et la présentation de l'en-tête (menu Trier, textes d'analyse du mode Contenu) est une extension d'`AppModel` dans `FilterBar.swift`. Donner à la session un sous-modèle observé, et à la présentation de l'en-tête des constructeurs purs. `FilterCriteria`, son format persistant et les règles d'application ne changent pas.

**Références** : [audit de complexité](../../docs/06-audit-complexite-et-slices.md), constat F3 et slice 065 ; [slice 026](../026-compact-filter-header/spec.md) (session du panneau) ; [constitution](../../.specify/memory/constitution.md).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Retrouver exactement les mêmes filtres (Priority: P1)

La personne ouvre « Filtres », coche des décisions, des étoiles, un mot-clé, des formats, puis applique ou abandonne (Fermer, Échap, voile, second clic). Elle enregistre une collection intelligente depuis le panneau ou l'en-tête, annule la feuille, passe en mode Contenu, trie par proximité, retire des pastilles. Tout se comporte comme avant, y compris le focus rendu au panneau, au bouton « Filtres » ou à la grille.

**Why this priority**: les filtres sont utilisés à chaque séance de tri ; toute différence est une régression.

**Independent Test**: les suites de filtres et d'en-tête passent sans modification d'assertion.

**Acceptance Scenarios**:

1. **Given** un brouillon non appliqué, **When** la personne ferme le panneau, **Then** aucun critère ne change et le focus revient à « Filtres ».
2. **Given** un brouillon sous la feuille de nom, **When** la feuille est annulée, **Then** le panneau revient avec le même brouillon et reprend le focus.
3. **Given** une recherche par contenu triée par proximité, **When** un brouillon est appliqué, **Then** le tri de proximité reste et la préférence de tri n'est pas écrite.
4. **Given** le panneau ouvert, **When** une pastille est retirée, **Then** l'effet est immédiat, la session prend fin et le clavier revient à la grille.
5. **Given** la vue agrandie ouverte puis fermée, **When** le panneau était ouvert, **Then** il revient avec son brouillon.

---

### User Story 2 - Une session observable à part (Priority: P1)

Le brouillon, la couverture, les jetons de focus et les commandes d'abandon vivent dans `FilterPanelModel`, un sous-modèle observé. Le panneau, son voile et le bouton « Filtres » lisent leur état de session dans ce sous-modèle.

**Why this priority**: c'est le bénéfice demandé par l'audit (F3) : une frontière nette entre session d'interface et critères appliqués.

**Independent Test**: tests du sous-modèle sans `AppModel` ni vue.

**Acceptance Scenarios**:

1. **Given** le sous-modèle, **When** on ouvre, édite, abandonne, tient sous une surface, demande un enregistrement, **Then** phase, brouillon et jetons de focus suivent les règles de la slice 026.
2. **Given** les vues du panneau, **When** on lit leur état de session, **Then** il vient du sous-modèle, pas d'`AppModel`.

---

### User Story 3 - Un en-tête présenté par des valeurs (Priority: P2)

Le menu Trier (proximité, croissant, décroissant, choix sélectionné, valeur accessible) et les textes d'analyse du mode Contenu (progression, unité de couverture, offre « nouvellement analysées ») sont calculés par des fonctions pures, à partir des contrôleurs existants.

**Why this priority**: `FilterBar.swift` ne doit plus contenir de logique d'`AppModel`.

**Independent Test**: tests purs des constructeurs ; les tests existants du menu Trier passent.

**Acceptance Scenarios**:

1. **Given** une recherche de proximité active, **When** le menu est construit, **Then** il propose proximité puis croissant et décroissant, avec le même choix sélectionné qu'avant.
2. **Given** aucune recherche active, **When** le menu est construit, **Then** il propose croissant et décroissant selon la préférence.

### Edge Cases

- Panneau ouvert, puis menu Trier ou Affichage : brouillon abandonné, focus non rendu à « Filtres ».
- Entrée dans le champ de recherche pendant que le panneau est ouvert : session terminée ; une session tenue ne l'est pas.
- « Appliquer puis enregistrer » avec un mot-clé non résolu : rien d'écrit, le panneau revient.
- Feuille qui ne peut pas s'ouvrir (combinaison non enregistrable) : le panneau revient.
- Recherche de proximité : jamais enregistrable comme collection intelligente.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** : Comportement, textes, focus et accessibilité des filtres, du panneau et de l'en-tête DOIVENT rester identiques.
- **FR-002** : `FilterCriteria`, son format persistant, les collections intelligentes et les règles d'application NE DOIVENT PAS changer.
- **FR-003** : `FilterPanelModel` (`ObservableObject`) DOIT posséder la session (`FilterPanelSession`), le jeton de focus du panneau et celui du bouton « Filtres », et exposer ouverture, édition du brouillon, abandon, fin après geste immédiat, application, tenue sous une surface, demandes d'enregistrement et issues du dialogue et de la feuille.
- **FR-004** : Les effets (critères appliqués, résolution du mot-clé, recalcul de la grille, feuille de collection, focus de la grille) RESTENT dans `AppModel`. Le sous-modèle ne lit ni catalogue, ni fichier, ni `AppModel`.
- **FR-005** : `FilterPanelView`, `FilterPanelOverlay`, `FilterVeil` et `FiltersButton` DOIVENT lire leur état de session (brouillon, ouverture, jetons) dans le sous-modèle.
- **FR-006** : La fermeture de la feuille de nom sans enregistrement DOIT rendre le panneau tenu dessous par une seule opération du sous-modèle.
- **FR-007** : `FilterBar.swift` NE DOIT PLUS contenir d'extension d'`AppModel`. Le menu Trier et les textes d'analyse du mode Contenu DOIVENT être construits par des fonctions pures.
- **FR-008** : Le tri de proximité reste distinct de la préférence de tri.
- **FR-009** : L'API d'`AppModel` utilisée par les vues et les tests (`filterPanel`, `isFilterPanelOpen`, jetons, `toggleDraftDecision`, …) reste disponible comme façade.
- **FR-010** : Aucun texte nouveau, aucune clé de traduction ajoutée ou retirée.
- **FR-011** : Une caractérisation bout en bout DOIT couvrir panneau ouvert, mode Contenu, tri de proximité, pastilles et retour du focus.

### Key Entities

- **FilterPanelModel** : session, jeton de focus du panneau, jeton de focus du bouton « Filtres ».
- **SortMenuPresentation** : entrées du menu Trier (identité, titre, sélection) et valeur accessible.
- **ContentSearchHeaderText** : suffixe de progression, unité de couverture, libellé « nouvellement analysées ».

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** : 100 % des suites citées dans `quickstart.md` passent sans modification d'assertion.
- **SC-002** : `FilterBar.swift` ne contient aucune `extension AppModel`.
- **SC-003** : Les vues du panneau n'accèdent plus à `model.filterPanel` ni aux jetons de focus d'`AppModel`.
- **SC-004** : Tests du sous-modèle, des constructeurs de l'en-tête et un parcours bout en bout ajoutés.
- **SC-005** : La compilation de clôture et la passe complète réussissent.

## Assumptions

- `FilterPanelSession` (slice 026) reste le type pur des règles ; le sous-modèle l'héberge, il ne le réécrit pas.
- Le champ de recherche, son mode et ses brouillons (`filterSearchMode`, `filterSearchText`, `contentSearchDraftText`, `isFilterSearchFocused`) restent dans `AppModel` : ils sont liés à la recherche immédiate, au contrôleur de recherche par contenu et au focus de la grille. Les déplacer est une étape distincte.
- `AppModel` relaie les changements du sous-modèle (comme pour le contrôleur de recherche par contenu), pour que les vues qui l'observent encore restent à jour.
