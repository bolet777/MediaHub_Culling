# Feature Specification: Réduire le contrat et le couplage de la grille de photos

**Feature Branch**: `064-contrat-grille-photos` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-15

**Status**: Close le 2026-12-15

**Input**: Remplacer la liste d'arguments de `PhotoGridView.apply` par une valeur immuable `PhotoGridSnapshot`. Sortir de `PhotoGridView` l'état de restauration du défilement et donner aux interactions de `GridCollectionView` une interface interne étroite. Partager le comportement commun des cellules grille et liste sans fusionner leurs dispositions. Aucun changement visuel, aucun nouvel algorithme de diff, aucun changement de cache de vignettes.

**Références** : [audit de complexité](../../docs/06-audit-complexite-et-slices.md), constat F2 et slice 064 ; [constitution](../../.specify/memory/constitution.md).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Retrouver exactement la même grille (Priority: P1)

En vignettes comme en liste, la personne sélectionne au clic, à ⌘ et ⇧, aux flèches et à ⌘A. Elle note au clic d'étoile, décide au clavier, glisse vers une collection, ouvre le menu « Photos semblables », redimensionne la fenêtre et fait défiler. Tout se comporte comme avant : même sélection multiple, même photo principale, même focus, même ancrage à la largeur, même défilement manuel conservé, mêmes vignettes.

**Why this priority**: la grille est l'écran de tri ; toute différence est une régression.

**Independent Test**: toute la famille `Grid*` et les suites de grille par portée passent. Leurs assertions ne changent pas.

**Acceptance Scenarios**:

1. **Given** une sélection multiple et une principale, **When** la fenêtre change de largeur, **Then** la sélection entière et la principale restent, et la principale reste à l'écran.
2. **Given** une grille défilée à la main, **When** une photo est ajoutée ou une décision change, **Then** le défilement est conservé.
3. **Given** un changement de décision ou de note, **When** la grille est mise à jour, **Then** aucune vignette n'est rechargée ; seule la pastille ou la bande change.
4. **Given** une cellule qui sort de l'écran, **When** sa miniature est en cours, **Then** la demande est annulée.
5. **Given** un clic droit sur une cellule en mode liste après un changement de largeur, **When** la commande est choisie, **Then** la cible est la cellule cliquée.

---

### User Story 2 - Un état appliqué explicite (Priority: P1)

La grille reçoit une seule valeur cohérente : photos, bibliothèque, racine, sélection, décisions, notes, couples, mode, noms, jetons de focus et de révélation. Le pont SwiftUI construit cette valeur ; `apply` la consomme par étapes nommées.

**Why this priority**: c'est le bénéfice demandé par l'audit (F2) : un contrat court, sans arguments facultatifs qui changent le comportement en silence.

**Independent Test**: tests purs du snapshot (sélection résolue, effet des noms selon le mode) et suites hébergées qui passent la grille par `PhotoGrid` dans un `NSHostingView`.

**Acceptance Scenarios**:

1. **Given** le pont `PhotoGrid`, **When** SwiftUI met à jour la vue, **Then** `apply` reçoit un `PhotoGridSnapshot` et rien d'autre.
2. **Given** un snapshot sans sélection explicite, **When** il est construit, **Then** sa sélection est celle de la seule photo principale, comme aujourd'hui.

---

### User Story 3 - Des composants séparés, testables (Priority: P2)

La restauration du défilement, les interactions de la collection et le comportement commun des cellules sont des composants distincts, derrière des interfaces internes étroites. Aucun ne lit `AppModel`.

**Why this priority**: réduire la charge de raisonnement sur le fichier le plus gros de l'interface (2 347 lignes).

**Independent Test**: tests ciblés du gardien de défilement (gel de la capture pendant une transition de largeur, abandon sans ancre) et des intentions de la collection.

**Acceptance Scenarios**:

1. **Given** une transition de largeur, **When** AppKit reclampe le défilement, **Then** l'ancre figée au début n'est pas écrasée.
2. **Given** une transition de largeur sans ancre, **When** la disposition est prête, **Then** la capture n'est jamais laissée gelée.
3. **Given** `GridCollectionView`, **When** une touche ou un clic produit une action, **Then** elle passe par une seule intention adressée à son propriétaire.

### Edge Cases

- Grille encore sans taille : la révélation de la principale attend la première disposition.
- Bibliothèque ou mode changés : rechargement complet, la sélection est reposée.
- Plus de 2 000 cellules à insérer ou retirer : rechargement complet, sélection et principale reposées.
- Accès au dossier ouvert ou fermé : les cellules refont leur demande de vignette.
- Noms sous les vignettes activés en mode liste : sans effet sur la disposition.
- `C` et Échap sans fermeture de comparaison branchée : la touche n'est pas prise, comme aujourd'hui.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** : La sélection multiple, la principale, l'ancre ⇧, le focus, l'ancrage de largeur, le défilement manuel, le clic d'étoile, le menu contextuel, le glissement et l'annulation des miniatures DOIVENT rester identiques.
- **FR-002** : `PhotoGridView.apply` DOIT recevoir un `PhotoGridSnapshot` immuable. Aucun autre point d'entrée de production ne pose les données de la grille.
- **FR-003** : `PhotoGrid` (le pont SwiftUI) DOIT construire le snapshot à partir de ses propriétés, sans changer la liste de paramètres vue par ses appelants.
- **FR-004** : L'état de restauration du défilement DOIT vivre dans un composant à part, qui parle à la grille par un protocole étroit. Les opérations AppKit (cadres, défilement) restent dans la grille.
- **FR-005** : `GridCollectionView` DOIT adresser ses actions à un propriétaire unique, par une intention, au lieu d'une quinzaine de fermetures. La garde des raccourcis ne change pas.
- **FR-006** : Le comportement commun des cellules (demande de miniature, chargement, annulation, remise à zéro, voile de décision, libellé accessible) DOIT être partagé. Les dispositions `NoteCellView` et `ListRowView` restent séparées. Les différences existantes restent : marque « indécodable » en vignettes seulement, comptes de chargement en liste seulement.
- **FR-007** : Un changement de décision ou de note NE DOIT toujours PAS recharger de vignette.
- **FR-008** : Aucun nouvel algorithme de diff ; `GridUpdatePlan` et la borne de 2 000 changements restent.
- **FR-009** : Aucun changement de cache de vignettes, aucun texte visible nouveau, aucun changement visuel.
- **FR-010** : Les composants extraits NE DOIVENT PAS lire `AppModel`.
- **FR-011** : Les assertions des suites de grille existantes DOIVENT être préservées. Seule la façon d'appeler `apply` et l'accès direct aux fermetures internes de la collection peuvent changer dans les harnais.
- **FR-012** : Les trois chemins de mise à jour (rien, cellules, rechargement) DOIVENT être couverts dans l'hôte SwiftUI réel, ainsi que le changement simultané de mode, de données et d'ancre, et le menu « Semblables » en liste après un changement de largeur.

### Key Entities

- **PhotoGridSnapshot** : photos, bibliothèque, racine, chargeur de vignettes, sélection résolue, décisions, clés de note, identités de couple, mode, préférence des noms, jetons de focus et de révélation.
- **GridScrollKeeper** : ancre courante, dernière ancre stable, ancre figée de transition, gel de la capture, disposition stabilisée.
- **GridIntent** : action adressée par la collection à son propriétaire.
- **GridCellContent** : sous-vues, photo, demande et chargement de miniature communs aux deux cellules.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** : 100 % des suites citées dans `quickstart.md` passent sans modification d'assertion.
- **SC-002** : `apply` a un seul paramètre ; `GridCollectionView` n'expose plus de fermeture d'action.
- **SC-003** : aucun fichier de la grille ne dépasse 800 lignes. Seul `PhotoGridView.swift` dépasse 500 lignes : une seule classe AppKit (données, sélection reflétée, opérations de défilement) dont le découpage demanderait d'élargir ses accès privés.
- **SC-004** : Nouvelles caractérisations hébergées : trois chemins de diff, mode + données + ancre, menu en liste après largeur.
- **SC-005** : La compilation de clôture et la passe complète réussissent.

## Assumptions

- Les fermetures publiques de `PhotoGridView` (`onDecision`, `onSelectionGesture`, …) restent : le pont et une cinquantaine de harnais les posent une à une. Les regrouper ne réduirait pas le couplage.
- Les harnais qui appelaient `apply(photos:…)` passent par une extension de test qui construit le snapshot. Elle ne fait que transmettre.
- Le déplacement de déclarations en fichiers accompagne les extractions ; il ne les remplace pas.
