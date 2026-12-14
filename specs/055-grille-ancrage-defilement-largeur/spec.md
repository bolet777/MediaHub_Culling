# Feature Specification: Ancrage du défilement quand la largeur de la grille change

**Feature Branch**: `055-grille-ancrage-defilement-largeur` (répertoire de la spécification ; cette commande n'a pas créé de branche git)

**Created**: 2026-12-14

**Status**: Draft

**Input**: Slice 055 — la grille garde la photo principale visible et centrée quand sa largeur change. Corriger le saut de contenu lorsque l'inspecteur latéral apparaît ou disparaît, que la fenêtre ou la barre latérale est redimensionnée, ou que le nombre de colonnes change, sans modifier la logique de sélection ni le défilement minimal déjà livré pour un simple clic ou les flèches lorsque la largeur est inchangée.

**Périmètre** : comportement de défilement de la zone photo (grille de vignettes et liste à une colonne) **après** un changement de largeur utile à la disposition des cellules. La slice s'arrête avant toute modification de la largeur de l'inspecteur, de l'algorithme qui calcule le nombre de colonnes, des animations de disposition, ou des règles qui choisissent quelle photo est principale.

**Constat (reproductible)** : sans photo sélectionnée, une personne parcourt une grande bibliothèque au milieu de la grille. Elle clique une vignette : l'inspecteur de droite apparaît (environ 340 pt de largeur), la zone photo se rétrécit et perd des colonnes (par exemple de sept à cinq). Le défilement vertical ne change pas alors que les positions des vignettes sont recalculées : la photo cliquée quitte souvent la zone visible ; seules les flèches la ramènent. Le même saut se produit au redimensionnement de la fenêtre ou de la barre latérale, ou quand l'inspecteur disparaît parce qu'il n'y a plus de photo sélectionnée.

**Lien** : l'inspecteur de droite n'existe que lorsqu'une photo est sélectionnée ([035-inspecteur-lateral-compact](../035-inspecteur-lateral-compact/spec.md), [040-inspecteur-droit-simplifie](../040-inspecteur-droit-simplifie/spec.md)). Le mode liste est livré par la [034-sort-display-modes](../034-sort-display-modes/spec.md). Le défilement minimal lors d'un changement de photo principale ou des flèches est couvert par les tests existants de défilement (slice 002, `GridScrollTests`). Cette slice complète ces règles pour les changements de **largeur** sans toucher aux règles de **sélection**.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Ouvrir l'inspecteur sans perdre la vignette cliquée (Priority: P1)

Une personne parcourt une grande bibliothèque sans sélection préalable, avec la grille défilée au milieu du résultat. Elle clique une vignette pour la sélectionner : l'inspecteur apparaît à droite, la grille se rétrécit et peut afficher moins de colonnes. La vignette qu'elle vient de choisir reste visible dans la zone photo ; si elle était entièrement visible juste avant le rétrécissement, elle reste entièrement visible après le recalcul, centrée verticalement dans la zone visible dans la mesure du possible (bornée par le début et la fin du contenu).

**Why this priority** : c'est le défaut le plus visible et le plus fréquent au quotidien (premier clic sur une photo en milieu de bibliothèque).

**Independent Test** : bibliothèque synthétique d'au moins plusieurs centaines de photos ; fenêtre à largeur fixe connue ; défilement manuel au milieu ; clic sur une vignette entièrement visible ; vérifier que la même photo reste dans la zone visible sans toucher aux flèches.

**Acceptance Scenarios**:

1. **Given** aucune photo sélectionnée et la grille défilée au milieu d'un grand résultat, **When** la personne clique une vignette entièrement visible, **Then** l'inspecteur apparaît, la largeur de la grille diminue, et la vignette cliquée reste entièrement visible dans la zone photo.
2. **Given** la photo principale entièrement visible avant le rétrécissement, **When** la largeur de la zone photo diminue d'une quantité équivalente à l'inspecteur (ordre de 340 pt) et la disposition est recalculée, **Then** le centre vertical de cette photo se trouve à moins d'une hauteur de ligne du centre vertical de la zone visible, si le contenu le permet.
3. **Given** le même parcours, **When** la personne n'utilise ni les flèches ni un second clic, **Then** elle peut continuer à travailler sur la photo choisie sans chercher où la grille a « sauté ».

---

### User Story 2 - Redimensionner la fenêtre ou la barre latérale (Priority: P1)

La personne travaille avec une photo principale déjà sélectionnée et visible, ou parcourt la grille sans regarder une photo précise. Elle agrandit ou réduit la fenêtre, ou modifie la largeur de la barre latérale. Le nombre de colonnes peut changer une ou plusieurs fois. La grille ne doit pas afficher un contenu arbitrairement différent : soit la photo principale reste visible et centrée verticalement (si elle l'était juste avant), soit la première photo visible en haut de la grille reste en haut avec le même décalage à l'intérieur de sa ligne (à une ligne près).

**Why this priority** : même mécanisme que l'inspecteur, mais déclenché par le redimensionnement courant de l'application.

**Independent Test** : fixer la sélection sur une photo au milieu d'une bibliothèque synthétique ; réduire la largeur de la zone photo en plusieurs étapes qui changent le nombre de colonnes ; mesurer visibilité et ancrage.

**Acceptance Scenarios**:

1. **Given** la photo principale visible avant le changement de largeur, **When** la fenêtre ou la barre latérale est redimensionnée et les colonnes changent, **Then** la photo principale reste visible et son centre vertical reste à moins d'une hauteur de ligne du centre de la zone visible, dans les bornes du contenu.
2. **Given** un redimensionnement qui fait passer la grille par au moins deux nombres de colonnes différents, **When** chaque recalcul de disposition se termine, **Then** les règles d'ancrage de l'histoire 1 s'appliquent à chaque étape sans effet de va-et-vient perceptible.
3. **Given** la photo principale n'était pas visible avant le changement de largeur, **When** la largeur change, **Then** la ligne du haut de la zone visible ne bouge pas de plus d'une hauteur de ligne par rapport à la même photo de référence en haut (même décalage dans la ligne).
4. **Given** une photo sélectionnée puis désélectionnée, **When** l'inspecteur disparaît et la grille s'élargit, **Then** les mêmes règles d'ancrage s'appliquent pour que le contenu regardé ne saute pas.

---

### User Story 3 - Ne pas changer le comportement actuel quand la largeur est stable (Priority: P1)

La personne clique une vignette, utilise les flèches, ou la photo principale change par le modèle, **sans** que la largeur utile à la disposition change entre-temps. Le défilement reste le **minimum** nécessaire pour rendre la cellule entièrement visible (comportement déjà livré). Aucun recentrage vertical supplémentaire n'est ajouté dans ces cas.

**Why this priority** : éviter une régression sur des parcours déjà validés (flèches, sélection du modèle, retour de la vue agrandie).

**Independent Test** : reprendre les scénarios existants de `GridScrollTests` après la correction ; largeur de grille inchangée entre deux actions.

**Acceptance Scenarios**:

1. **Given** une largeur de zone photo inchangée, **When** la personne utilise les flèches pour parcourir la grille, **Then** chaque photo sélectionnée reste entièrement visible avec le même comportement qu'avant cette slice.
2. **Given** une largeur inchangée, **When** le modèle impose une nouvelle photo principale loin de la zone visible, **Then** la grille défiler le minimum pour l'afficher entièrement, sans la centrer verticalement.
3. **Given** un défilement manuel en cours (la personne fait glisser la grille), **When** elle n'a pas relâché et que la largeur ne change pas, **Then** l'application n'impose pas un second défilement automatique.

---

### User Story 4 - Liste, limites du contenu et fluidité (Priority: P2)

La personne passe en mode liste (une colonne). Les mêmes règles d'ancrage s'appliquent : photo principale visible et centrée verticalement après un changement de largeur si elle l'était avant ; sinon ancrage sur la première ligne visible. Aux extrémités du résultat (première et dernière photo), le défilement respecte le début et la fin du contenu sans espace vide artificiel au-delà de ce que la disposition permet déjà.

**Why this priority** : le mode liste partage la même zone de défilement ; les bords évitent des corrections qui cassent le parcours en tête ou en queue de bibliothèque.

**Independent Test** : mode liste, bibliothèque synthétique ; sélection photo 0 et dernière photo ; changement de largeur ; absence de double saut visible.

**Acceptance Scenarios**:

1. **Given** le mode liste et une photo principale visible, **When** la largeur de la zone photo change, **Then** la photo principale reste visible et centrée verticalement dans la zone visible, dans les bornes du contenu.
2. **Given** la première photo du résultat affichée en haut, **When** un changement de largeur déclenche un ancrage, **Then** le défilement ne force pas un offset négatif ni un espace au-dessus du début du contenu.
3. **Given** la dernière photo du résultat, **When** un changement de largeur survient alors que la photo principale doit rester visible, **Then** le défilement ne dépasse pas la fin du contenu.
4. **Given** un changement de largeur, **When** la disposition est recalculée, **Then** un seul ajustement de défilement intervient après ce recalcul, sans scintillement ni enchaînement de corrections visibles.

---

### Edge Cases

- Changement de largeur nul ou négligeable (même nombre de colonnes après recalcul) : aucun défilement d'ancrage supplémentaire.
- Photo principale absente (sélection vide) : ancrage sur la première photo visible en haut et son décalage dans la ligne, pas de choix automatique d'une photo.
- File d'attente existante pour rendre visible une cellule après un changement de taille initiale (retour vue agrandie, première mise en page) : ce parcours garde la priorité sur l'ancrage largeur.
- Arrivée ou retrait de photos dans le résultat sans changement de largeur : le défilement ne bouge pas à cause du seul décalage d'indices (comportement déjà exigé ailleurs).
- Sélection multiple : la photo **principale** sert pour le recentrage ; les autres sélections hors écran ne forcent pas un défilement différent.
- Filtre ou recherche qui change le nombre de photos sans changer la largeur : hors de cette slice (pas un changement de largeur).
- Très petite fenêtre admise : les bornes de contenu restent respectées même si le centrage vertical ne peut pas être atteint.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** : Lorsque la largeur utile à la disposition des cellules de la zone photo **change** par rapport à la dernière disposition stabilisée, la grille restaure la vue selon l'état **immédiatement avant** ce changement :
  - si la photo principale était entièrement visible : elle reste entièrement visible après recalcul, avec son centre vertical à moins d'une hauteur de ligne du centre vertical de la zone visible, en respectant le début et la fin du contenu ;
  - sinon : la première photo qui était visible en haut de la zone visible reste en haut avec le même décalage vertical à l'intérieur de sa ligne (tolérance d'au plus une hauteur de ligne pour la position de cette ligne).
- **FR-002** : Un changement de largeur inclut, sans que cette liste soit limitative : apparition ou disparition de l'inspecteur de droite lorsque une photo est sélectionnée ou non, redimensionnement de la fenêtre, redimensionnement de la barre latérale, et tout recalcul qui modifie le nombre de colonnes en mode vignettes ou la largeur de ligne en mode liste.
- **FR-003** : Si la largeur utile **ne change pas**, un clic, un changement de photo principale par le modèle, ou une action aux flèches conserve le défilement minimal déjà livré (cellule entièrement visible, sans recentrage vertical imposé).
- **FR-004** : Pendant un défilement manuel actif par la personne, tant que la largeur ne change pas, l'application n'applique pas d'ajustement automatique concurrent.
- **FR-005** : Le mode **liste** (une colonne) suit les mêmes règles FR-001 à FR-004 que le mode vignettes.
- **FR-006** : Aux extrémités du contenu (première et dernière photo du résultat affiché), la restauration respecte les bornes : pas de défilement au-delà du début ou de la fin du contenu.
- **FR-007** : Après un changement de largeur, l'ajustement de défilement a lieu **une seule fois**, **après** le recalcul de disposition terminé, sans enchaînement perceptible de corrections (pas de scintillement).
- **FR-008** : Les règles de sélection (simple, multiple, photo principale) et le défilement des flèches **ne changent pas** dans leur intention ; seul le cas « largeur a changé » ajoute ou modifie la restauration décrite en FR-001.
- **FR-009** : Un parcours prioritaire déjà livré pour rendre visible une cellule après une première mise en page ou un retour de vue agrandie reste prioritaire sur l'ancrage largeur lorsqu'il est en cours pour la même photo.
- **FR-010** : Aucun nouveau texte visible n'est ajouté dans l'interface (constitution, principe VII).

### Vérification automatisée *(obligatoire pour la slice)*

Les tests s'exécutent sur données synthétiques ou temporaires ([Tests/README.md](../../Tests/README.md), constitution principe VI). Ils complètent `GridScrollTests` ou un fichier voisin. Les suites existantes (`GridScrollTests`, `GridKeyboardTests`, `GridReloadCharacterizationTests`, tests français) restent vertes.

| ID | Exigence |
|----|----------|
| **TV-001** | Environ 600 photos, zone photo d'environ 1 000 pt de large, photo n° 250 sélectionnée et visible ; réduction de largeur d'environ 341 pt puis recalcul de disposition forcé : l'item reste dans la zone visible et son centre vertical est à moins d'une hauteur de ligne du centre de la zone. |
| **TV-002** | Même scénario avec une réduction qui fait changer le nombre de colonnes **deux fois** successivement : les critères de TV-001 tiennent après chaque étape. |
| **TV-003** | Photo principale **non** visible avant le changement de largeur : la ligne du haut ne bouge pas de plus d'une hauteur de ligne (ancrage haut). |
| **TV-004** | Largeur inchangée entre deux mesures : aucun défilement d'ancrage supplémentaire. |
| **TV-005** | Bornes : photo d'indice 0 et dernière photo du résultat, avec changement de largeur, respectent le début et la fin du contenu. |
| **TV-006** | Mode liste : mêmes critères de visibilité et de centrage pour la photo principale visible. |
| **TV-007** | Au moins un test **échoue** sur le code d'avant correctif pour le scénario TV-001 (ou équivalent reproductible du constat), afin de prouver la cause. |

Les essais automatisés utilisent une fenêtre hors écran et des événements livrés au premier répondeur lorsque c'est la méthode déjà retenue pour la grille ; cela ne remplace pas un essai manuel dans la vraie fenêtre pour le clavier système.

### Key Entities

- **Largeur utile** : largeur de la zone de collection qui détermine le nombre de colonnes (vignettes) ou la largeur des lignes (liste), **après** recalcul de disposition.
- **Photo principale** : photo déjà suivie par l'inspecteur et la vue agrandie lors d'une sélection multiple ; inchangée par cette slice.
- **Ancre de vue** : soit « photo principale visible centrée », soit « première photo visible en haut + décalage dans la ligne », mémorisée au moment du dernier défilement stabilisé ou de la dernière disposition connue.
- **Zone visible** : partie de la grille effectivement visible dans la zone photo, hors en-tête de filtres.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** : Dans l'essai manuel du constat (grand résultat, milieu de grille, premier clic sur une vignette lorsque l'inspecteur apparaît), la vignette cliquée reste visible sans utiliser les flèches.
- **SC-002** : Dans les scénarios TV-001 à TV-006, les assertions automatisées passent après correctif ; TV-007 échoue sur le code précédent et passe après correctif.
- **SC-003** : Après `./Scripts/test.sh fast`, les tests existants de grille et de défilement (`GridScrollTests`, `GridKeyboardTests`, `GridReloadCharacterizationTests`, etc.), les scénarios **TV-001** à **TV-006**, et les tests français de non-régression de libellés restent verts.
- **SC-004** : Lors d'un redimensionnement de fenêtre qui change le nombre de colonnes au moins une fois, une personne garde le même repère visuel (photo principale ou ligne du haut) sans « double saut » perceptible.
- **SC-005** : Aucune chaîne utilisateur nouvelle n'apparaît dans l'interface.

## Assumptions

- La cause du défaut est l'absence de restauration du défilement après recalcul de disposition lorsque la largeur change, alors que le défilement vers la photo principale n'est déclenché que lors d'un changement de photo, avec la géométrie d'avant le changement de largeur. Le plan pourra vérifier cette hypothèse et proposer une mémorisation d'ancre à chaque défilement stabilisé ; ce mécanisme n'est pas imposé par la présente spécification.
- La largeur de l'inspecteur (~340 pt lorsque présent) reste celle déjà livrée ; cette slice ne la modifie pas.
- « Une hauteur de ligne » pour les tolérances de centrage et d'ancrage haut désigne la hauteur d'une rangée de cellules après recalcul (vignette ou ligne de liste).
- Le plan et les tâches documenteront les fichiers touchés (grille AppKit, fenêtre bibliothèque) ; la vérification de slice consignera `./Scripts/test.sh fast`, les essais manuels de Cyril, et une phrase dans [docs/README.md](../../docs/README.md) si la grille y est décrite.
- Aucun amendement constitutionnel n'est requis.

## Hors périmètre

- Largeur fixe de l'inspecteur, formule du nombre de colonnes, algorithme de métriques de grille, animation de la disposition.
- Modification des règles de sélection, du comportement des flèches lorsque la largeur est stable, ou du chargement / filtrage des photos.
- Essais sur bibliothèques personnelles ou photothèques réelles (données synthétiques seulement en automatisé).