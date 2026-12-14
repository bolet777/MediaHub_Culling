# Feature Specification: Options du menu Présentation

**Feature Branch**: `058-options-menu-presentation` (répertoire de la spécification ; cette commande n'a pas créé de branche git)

**Created**: 2026-12-14

**Status**: Done

**Input**: Ajouter au menu macOS **Présentation** (menu système View) deux cases à cocher, sans second menu ni duplication dans la barre de filtres. Catalogue fr/en. Préférences d'application hors catalogue.

**Lien** : tri et mode d'affichage [034](../034-sort-display-modes/spec.md) ; ancrage au changement de largeur [055](../055-grille-ancrage-defilement-largeur/spec.md) ; inspecteur [040](../040-inspecteur-droit-simplifie/spec.md).

## User Scenarios & Testing *(mandatory)*

### User Story 1 — Masquer les noms sous les vignettes (Priority: P1)

**Independent Test** : grille au milieu d'un long résultat ; décocher « Afficher les noms de fichier sous les vignettes » ; les noms disparaissent, la hauteur des cellules diminue sans réduire l'image ni la bande d'étoiles ni l'icône de décision ; l'ancrage 055 tient ; mode Liste inchangé ; VoiceOver des vignettes garde le nom de fichier.

**Acceptance Scenarios**:

1. **Given** le réglage absent ou coché, **When** la grille s'affiche, **Then** chaque vignette montre le nom sous l'image comme aujourd'hui.
2. **Given** une grille défilée au milieu du résultat, **When** la personne décoche l'option, **Then** les noms se masquent, la photo principale visible reste visible (sinon la rangée du haut sert de repère), sans retour au début.
3. **Given** le mode Liste, **When** l'option est cochée ou décochée, **Then** les lignes, le défilement et la sélection ne changent pas ; seule la préférence pour le retour en Vignettes est mémorisée.
4. **Given** une vignette en mode grille, **When** un lecteur d'écran lit la cellule, **Then** le nom de fichier reste dans le libellé d'accessibilité.

### User Story 2 — Ne pas cacher l'inspecteur (Priority: P1)

**Independent Test** : option cochée par défaut ; sans sélection, colonne 340 pt avec message d'attente ; sélection remplit l'inspecteur ; désélection laisse la colonne visible ; décocher « Ne pas cacher l'inspecteur » retire volet et séparateur même avec sélection, sans changer la sélection ; recocher réaffiche la photo courante ; ancrage 055 au changement de largeur.

**Acceptance Scenarios**:

1. **Given** l'option cochée ou absente, **When** aucune photo n'est sélectionnée, **Then** le volet droit (340 pt) et son séparateur restent visibles avec un état vide explicite.
2. **Given** l'option cochée, **When** la personne sélectionne puis désélectionne, **Then** la colonne reste visible ; le contenu suit la sélection réelle.
3. **Given** une sélection active, **When** la personne décoche l'option, **Then** le volet disparaît, la sélection reste, une autre photo choisie ne rouvre pas le volet.
4. **Given** l'option décochée et une photo sélectionnée, **When** la personne recoche, **Then** l'inspecteur de cette photo s'affiche.
5. **Given** une grille défilée, **When** l'inspecteur est masqué ou réaffiché, **Then** l'ancrage de la slice 055 tient.

### User Story 3 — Persistance (Priority: P2)

Les deux options sont mémorisées pour toute l'application. Une valeur absente garde le comportement actuel (les deux cochées).

## Requirements *(mandatory)*

- **FR-001** : Deux entrées à case à cocher dans le menu **Présentation** du système, libellées au catalogue (`Afficher les noms de fichier sous les vignettes`, `Ne pas cacher l'inspecteur` et équivalents anglais). Aucune entrée nouvelle dans la barre de filtres.
- **FR-002** : Clés `libraryThumbnailFileNames` et `libraryShowInspector`, portée application, défaut `true` si absentes.
- **FR-003** : Noms sous vignettes : effet immédiat en grille ; masquer retire la ligne et sa hauteur ; image, étoiles et décision inchangées ; liste et accessibilité inchangées.
- **FR-004** : Inspecteur : coché = colonne toujours visible (vide sans sélection) ; décoché = pas de volet ni séparateur, même avec sélection ; réactivation montre la photo sélectionnée.
- **FR-005** : Changements de présentation de la grille qui modifient la hauteur des cellules ou la largeur utile respectent l'ancrage [055](../055-grille-ancrage-defilement-largeur/spec.md).

## Success Criteria

- Tests ciblés : défauts, persistance, liste, sélection et métriques de grille.
- `quickstart.md` : vérification manuelle des deux cases depuis le menu Présentation, au milieu d'une galerie défilée, puis après relance.