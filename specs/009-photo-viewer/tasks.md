---
description: "Task list for the photo-viewer slice (viewer and 100 % zoom; comparison is the next slice)"
---

# Tasks: Examiner une photo en grand

**Input**: Design documents from `/specs/009-photo-viewer/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/vue-agrandie.md, quickstart.md

**Statut** : **slice close le 2026-12-02 (T001 à T033)** ; cinq contrôles manuels réalisés et réussis par l'utilisateur le même jour, consignés **à part des tests** (verification.md, § 8) ; commit local dédié, aucun push. Résultats, mesures, mutations et limites : [verification.md](verification.md). **Écarts déclarés** : la surface de dessin est une vue AppKit propre (`ViewerCanvas.swift`) et non `NSScrollView` + `ViewerScrollView.swift` (T016, T019, T020 : même contrat, calcul pur de la géométrie comme seule source de vérité) ; extraction de `PhotoArea` dans `LibraryWindow.swift` ; deux tests de survivantes ajoutés après T027 (V02, V03).

**Tests** : demandés par la spec et **proportionnés aux risques** (constitution, principe VI) : tests **ciblés** pendant le développement (le fichier touché et ses dépendances) ; **une** passe complète et **une** compilation à la fin (T029), répétées seulement si une modification ou un échec le justifie ; **six mutations ciblées au plus** (T027), sur **copie jetable** ; toute attente asynchrone **bornée**, échec **explicite**, aucune pause arbitraire ; **tests existants conservés, jamais affaiblis**.

**Organization** : tâches groupées par user story, après une préparation (T001 à T004) et des fondations (T005 à T010).

**Périmètre rappelé** : vue agrandie au centre à la place de la grille ; ajusté / 100 % (pleine résolution, un pixel d'image = un pixel physique) ; déplacement ; décisions et avance depuis la vue ; états d'échec ; mémoire bornée. **Hors périmètre** : comparaison (slice suivante), zoom libre, sélection multiple, recadrage, retouche, métadonnées, mesure de netteté, similarité, IA.

**Limites déclarées d'avance** : écrans à échelle non entière, VoiceOver, couleur, plein écran macOS, temps de décodage réels (T004), comportement d'ImageIO sur un JPEG tronqué (observé puis consigné).

## Format: `[ID] [P?] [Story] Description`

- **[P]** : fichier distinct, sans dépendance envers une tâche inachevée de la même phase
- **[Story]** : user story concernée
- Chaque tâche cite un chemin de fichier ; une tâche qui implémente un champ contraint cite `data-model.md`

## Phase 1: Préparation (aucun code de production)

**Purpose** : fixtures, filet de sécurité, démonstration et **mesure qui conditionne la suite**.

- [x] T001 [P] Écrire `Tests/Support/ViewerFixtures.swift` : les fixtures de `research.md`, section 12 (mire avec carré « 200 × 200 px », net / flou, orientations 1 à 8 avec EXIF, minuscule, panorama, portrait, grande 48 Mpx, formats avec **saut dit** si l'encodeur manque, échecs : 0 octet, texte déguisé, tronquée, à supprimer) ; fonctions d'**empreinte du dossier** (chemins et contenus) et de lecture d'un pixel repère. Dossiers temporaires, jamais une vraie image.
- [x] T002 [P] **Caractérisation du code actuel**, sans toucher à la production : lancer et noter verts `GridKeyboardTests`, `DecisionShortcutTests`, `DecisionGridTests`, `DecisionSelectionTests`, `AppModelFocusTests` ; écrire `Tests/MediaHubCullingTests/ViewerCharacterizationTests.swift` qui épingle ce que la slice va côtoyer : Espace et double-clic **sans effet** dans la grille, `selectPhoto(after:)` (suivante de la grille **affichée**, jamais une photo masquée, rien sur la dernière), `requestGridFocus` après une décision par bouton. **Checkpoint** : ces tests passent sur le code inchangé ; sinon c'est le test qui est faux.
- [x] T003 [P] Écrire l'étape `--viewer [dossier]`, `--viewer-move <dossier> disparition|grande` de `Scripts/demo-library.sh` (mêmes refus que les démonstrations précédentes : marqueur, lien symbolique, hors temporaire, non vide ; une seule application ; **aucun `rm -rf`**) et `Tests/CullingMediaTests/ViewerDemoFixturesTests.swift` (refus, une seule application). La très grande image n'est écrite **que** par `grande` et par un test **sur demande** (variable d'environnement).
- [x] T004 **Mesure et décision** (aucune assertion de temps dans la suite) : `Tests/CullingMediaTests/ViewerDecodeMeasureTests.swift`, **sur demande** : (1) `maxPixel` = grand côté donne-t-il l'image **entière**, orientée, pour JPEG, HEIC, PNG, TIFF, GIF, WebP ? (2) temps et mémoire résidente d'un décodage de 24, 48 et 100 Mpx en 8 et 16 bits ; (3) coût d'un 100 % demandé juste après l'annulation d'un gros décodage (ImageIO non interruptible). Consigner les chiffres dans `research.md`, section 4. **Point de décision** : si le plafond de 100 Mpx n'est pas tenable, **ou** si le décodage entier est inacceptable, **arrêter et informer l'utilisateur** (plafond plus bas ou repli par tuiles) **avant** T017.

**Checkpoint** : T001 à T003 faits, T004 consigné ; T002 vert sur le code inchangé.

---

## Phase 2: Foundational (pur, hors fenêtre)

**Purpose** : tout ce dont les quatre stories dépendent, testable sans interface.

### Tests (d'abord ; ils échouent avant l'implémentation)

- [x] T005 [P] Écrire `Tests/CullingMediaTests/ViewerGeometryTests.swift` : `fitZoom ≤ 1` ; taille en points à `b` ∈ {1 ; 1,5 ; 2 ; 3} (6 000 × 4 000 à `b` = 2 : 3 000 × 2 000 points) ; `percentLabel` (« 100 % » **seulement** pour un zoom exactement 1, jamais arrondi vers le haut) ; `clampedOffset` (aucun vide, centrage sur l'axe où l'image tient) ; `offset(forAim:)` ; invariants I6 et I7 de `data-model.md` sur jeux fixes **et** aléatoires (graine fixe).
- [x] T006 [P] Écrire `Tests/CullingMediaTests/ViewerDrawingTests.swift` : dessin d'une grille de lignes d'un pixel dans un `CGContext` à `b` = 1, 2, 3 : **identique à la source pixel pour pixel** à z = 1 sans interpolation ; origine alignée sur la grille physique ; aucun flou d'un demi-pixel.

### Implementation

- [x] T007 Écrire `Sources/CullingMedia/ViewerGeometry.swift` (pur) et le dessin pur de `Sources/CullingMedia/ViewerDrawing.swift`, selon `data-model.md`, section 2. Faire passer T005 et T006.
- [x] T008 [P] Écrire les tests `Tests/CullingMediaTests/ViewerImageLoaderTests.swift` : lecture d'**en-tête** sans décodage (dimensions, orientation, profondeur) ; orientations 1 à 8 (pixels repères) ; dimensions décodées = dimensions de l'en-tête ; **aperçu embarqué jamais utilisé** ; formats ; plafond **injecté** (1 Mpx) : refus chiffré, **zéro décodage** ; poids 16 bits ; échecs (0 octet, texte déguisé : illisible ; tronquée : **comportement observé** consigné) ; annulation d'une demande remplacée ; **une** pleine résolution vivante (compteur du décodeur) ; **aucun fichier créé** dans le dossier (empreinte).
- [x] T009 Étendre `Sources/CullingMedia/ImageDecoder.swift` (lecture d'en-tête, décodage à `maxPixel` donné) et écrire `Sources/CullingMedia/ViewerImageLoader.swift` : deux voies, génération et identifiant sur chaque résultat, plafond **avant** décodage, limiteur à 1, décodeur **injectable**. Faire passer T008. **Ne pas modifier `PreviewCoordinator` ni `ThumbnailLoader`.**
- [x] T010 [P] Écrire `Sources/MediaHubCulling/ViewerText.swift` (pur) selon `contracts/vue-agrandie.md`, section 3, et son test (libellés, accessibilité, **aucun** mot interdit : « net », « flou », « netteté vérifiée », « HD », « qualité »).

**Checkpoint** : `swift test --filter 'Viewer(Geometry|Drawing|ImageLoader|Text)'` vert ; **les tests existants n'ont pas changé**.

---

## Phase 3: User Story 1 - Ouvrir la photo en grand et revenir à la grille (Priority: P1) 🎯 MVP

**Goal** : Espace ou double-clic ouvre la photo sélectionnée à la place de la grille ; ← / → naviguent ; Échap, Espace ou « Retour » ferment ; sélection et focus cohérents.

**Independent Test** : démonstration de `quickstart.md`, contrôle 1.

### Tests for User Story 1

- [x] T011 [P] [US1] Écrire `Tests/MediaHubCullingTests/ViewerModelTests.swift` (partie ouverture) : modèle réel, catalogue et dossiers temporaires, fenêtre hors écran comme `GridKeyboardTests` ; ouverture sous garde (feuille, champ de saisie, fenêtre non principale, panneau modal, répétition, sans sélection : **aucun effet**) ; fermeture par Échap, Espace, bouton : **photo vue en dernier sélectionnée et défilée**, **clavier rendu à la grille** ; navigation ← / → dans la grille **affichée** (filtre : photos masquées jamais atteintes), arrêt aux extrémités, ↑ / ↓ sans effet ; **fermeture forcée** à chaque changement de bibliothèque, période, collection, personne, filtre et à la sélection vidée (règles existantes de sélection inchangées) ; `ViewScope` **inchangé**.
- [x] T012 [P] [US1] Écrire `Tests/MediaHubCullingTests/ViewerControllerTests.swift` (partie ajustée) : vignette provisoire **seulement si en mémoire** (jamais de disque) puis image ajustée ; **génération** : vingt navigations, décodeur retardé dans le désordre, journal de **publication** (SC-003) ; niveau affiché véridique (« Ajusté : n % », jamais « 100 % ») ; libération à la fermeture (référence faible).

### Implementation for User Story 1

- [x] T013 [US1] Écrire `Sources/MediaHubCulling/ViewerController.swift` (`@MainActor`, calque de `PreviewController`) : `show`, génération, `publish` gardé, niveau dérivé, libération (I1, I4). Faire passer T012.
- [x] T014 [US1] Étendre `Sources/MediaHubCulling/DecisionShortcut.swift` : la garde parle de « la vue qui porte le clavier » **sans renommer ni changer le comportement** des champs existants (la vue agrandie fournit sa propre valeur) ; ajouter Espace, Échap, Z à la correspondance **sans toucher** à `P` `R` `X` `U`. Relancer T002 : **vert, sans assertion modifiée**.
- [x] T015 [US1] Dans `Sources/MediaHubCulling/PhotoGrid.swift` : rappels Espace et double-clic (**rien d'autre**). Dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` : `openViewer()`, `closeViewer()`, `stepViewer(_:)` (via `displayedPhotos`), fermeture forcée aux points de changement de vue **déjà existants** ; **aucun état de rendu** dans l'`AppModel`. Faire passer T011.
- [x] T016 [US1] Écrire `Sources/MediaHubCulling/PhotoViewer.swift` (barre : nom, position, niveau, dimensions, « Retour à la grille » ; indication) et modifier `Sources/MediaHubCulling/LibraryWindow.swift` : le centre montre la grille **ou** la vue agrandie, le panneau de droite et la barre latérale **inchangés**. Version minimale de `ViewerScrollView.swift` (image ajustée, clavier) pour le jalon.

**Checkpoint** : `swift test --filter 'ViewerModelTests|ViewerControllerTests|GridKeyboardTests|DecisionShortcutTests'` vert ; **US1 essayable seule** (contrôle 1).

---

## Phase 4: User Story 2 - Vérifier la netteté à 100 % (Priority: P2)

**Goal** : Z / double-clic bascule ajusté ↔ 100 % (pleine résolution, un pixel d'image = un pixel physique), déplacement borné, refus de taille expliqué.

**Independent Test** : contrôle 2 et 3 de `quickstart.md`.

### Tests for User Story 2

- [x] T017 [P] [US2] Étendre `Tests/MediaHubCullingTests/ViewerControllerTests.swift` : « Chargement de la pleine résolution… » **sans agrandir** l'image ajustée ; « 100 % » **seulement** pour une image non réduite à z = 1 ; refus de taille chiffré (plafond injecté), **rien décodé** ; **une** pleine résolution vivante ; changement de photo : retour en mode ajusté, position oubliée ; fenêtre qui change d'écran (facteur différent) : taille en points recalculée, toujours 100 % ; image plus petite que la zone : « déjà à 100 % ».
- [x] T018 [P] [US2] Écrire `Tests/MediaHubCullingTests/ViewerLayoutTests.swift` (partie zoom) : la vue de dessin a la **taille en points** de `data-model.md` ; déplacement borné (glisser, défilement, Maj + flèches de 64 points) ; panorama et portrait : un seul axe ; fenêtre redimensionnée : point visible conservé à 100 %.

### Implementation for User Story 2

- [x] T019 [US2] Compléter `Sources/MediaHubCulling/ViewerScrollView.swift` : `NSScrollView` **sans agrandissement**, vue de dessin à taille calculée, interpolation **none** à 100 %, origine alignée, glisser, défilement, Maj + flèches, Z, double-clic ; `didChangeBackingProperties` recalcule. Faire passer T017 et T018.
- [x] T020 [US2] Brancher la demande de **pleine résolution à la demande seulement** (jamais à l'ouverture), le refus de taille, l'indication « 100 % » véridique et l'aide d'échelle dans `PhotoViewer.swift` et `ViewerController.swift`. Si T004 a imposé un repli par tuiles, **l'implémenter ici** (décision déjà prise avec l'utilisateur).

**Checkpoint** : `swift test --filter 'Viewer'` vert ; **US2 essayable** (contrôles 2 et 3).

---

## Phase 5: User Story 3 - Trier depuis la vue agrandie (Priority: P3)

**Goal** : `P` `R` `X` `U` sur la photo visée uniquement (identifiant capturé), avance selon la règle de la 002.

**Independent Test** : contrôle 4 de `quickstart.md`.

### Tests for User Story 3

- [x] T021 [P] [US3] Étendre `Tests/MediaHubCullingTests/ViewerModelTests.swift` : décision sur la photo **affichée à la frappe** ; touches **enchaînées plus vite que l'écriture** (« X », flèche droite, « P ») : chaque décision sur **sa** photo (SC-004) ; avance après `P` `R` `X` seulement après écriture réussie, jamais pour `U`, jamais sur la dernière, jamais en cas d'erreur d'écriture (message comme dans la grille) ; photo suivante ouverte en mode ajusté ; décision sur une photo **illisible** ou **indisponible** possible ; garde (champ de saisie, feuille) ; **aucune écriture du catalogue hors `setDecision`** ; **empreinte du dossier identique** (SC-005).

### Implementation for User Story 3

- [x] T022 [US3] Brancher `P` `R` `X` `U` de la vue agrandie sur `AppModel.decide(_:)` **sans le modifier** (identifiant capturé, même gestion d'erreur) ; la barre affiche la décision ; l'avance passe par `stepViewer` après l'écriture réussie.
- [x] T023 [US3] Vérifier que les boutons du panneau de droite et l'option d'avance **rendent le clavier** à la vue qui l'avait ; test dans `ViewerModelTests`.

**Checkpoint** : `swift test --filter 'ViewerModelTests|DecisionGridTests|DecisionSelectionTests'` vert.

---

## Phase 6: User Story 4 - Rester juste quand le fichier ou l'utilisateur change vite (Priority: P4)

**Goal** : états d'échec clairs, sans alerte ni écriture ; annulation et libération vérifiées.

**Independent Test** : contrôle 5 de `quickstart.md`.

- [x] T024 [P] [US4] Étendre `Tests/MediaHubCullingTests/ViewerControllerTests.swift` : photo illisible, indisponible (vignette atténuée, **jamais l'original**), disparue depuis la liste, 0 octet, texte déguisé, tronquée (**comportement observé**) : textes de `contracts/vue-agrandie.md`, section 4 ; **aucune alerte**, **aucune écriture**, Z inactif **et dit**, navigation et décisions possibles ; **le catalogue n'est pas corrigé** par la vue.
- [x] T025 [US4] Compléter `ViewerController.swift` et `PhotoViewer.swift` : états d'échec, annulation à chaque changement de photo, de niveau et à la fermeture, libération totale ; faire passer T024. Aucune fenêtre d'alerte.
- [x] T026 [P] [US4] Test de **disposition** `ViewerLayoutTests` : taille minimale de la fenêtre avec la vue agrandie, le panneau de droite et une barre au nom très long (tronqué au milieu) ; photo active, état et niveau lisibles **sans la couleur seule** (texte + symbole). **Le rendu graphique n'est pas vérifié par ce test.**

**Checkpoint** : `swift test --filter 'Viewer'` vert ; **toutes les stories essayables**.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [x] T027 **Mutations ciblées, six au plus**, sur une **copie jetable** du dépôt (jamais le dossier de travail) : V01 le 100 % ignore le facteur d'échelle ; V02 interpolation active à 100 % ; V03 un résultat d'une génération précédente est accepté ; V04 la décision suit la sélection à l'arrivée et non l'identifiant capturé ; V05 l'ouverture ignore la garde ; V06 le plafond n'est pas appliqué avant décodage. Une mutation qui survit reçoit **un test** (on ne retire pas la mutation). **Contrôle d'intégrité** : SHA-256 du dossier de travail avant et après. **Aucune autre mutation** sans l'accord de l'utilisateur.
- [x] T028 [P] Documents : `specs/009-photo-viewer/verification.md` (résultats par test, mesure T004, mutations, limites, **essais graphiques distingués**, tests existants touchés s'il y en a), `Tests/README.md`, `README.md`, `docs/README.md` (dont l'**écart signalé** sur l'aperçu de 2 048 px et l'agrandissement du `NSScrollView`), `specs/README.md`.
- [x] T029 **Une** passe complète et **une** compilation : `swift build` puis `swift test` ; consigner les comptes. Les répéter seulement si une modification ou un échec le justifie.
- [x] T030 Reconstruire **explicitement** `.build/app-test/MediaHubCulling.app` avec `CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh --build` (**non lancée**, rien dans `/Applications`) ; vérifier l'identifiant et que la copie contient la vue agrandie (textes du binaire).
- [x] T031 `swift build`, relecture du `git diff` : aucun build, cache, catalogue ni donnée personnelle ; **aucun commit, aucun push**.

---

## Point d'arrêt et clôture

- [x] T032 **ARRÊT** : fournir à l'utilisateur la checklist de `quickstart.md` (cinq contrôles, préparatifs prêts à copier) ; **attendre sa validation** ; ne pas clôturer ; ne pas commencer la comparaison.
- [x] T033 Seulement **après validation** : consigner le résultat **comme validation manuelle de l'utilisateur**, avec la date, **séparément des tests** ; actualiser les statuts ; relire le diff ; commit local dédié à la slice ; **aucun push**. Les réserves restent (écrans à échelle non entière, VoiceOver, couleur, plein écran, performances non mesurées de bout en bout, rendu graphique non vérifié par les tests).

---

## Dependencies & Execution Order

### Phase Dependencies

- **Préparation (Phase 1)** : aucune dépendance ; **T004 conditionne T017** (plafond ou tuiles).
- **Foundational (Phase 2)** : après la préparation ; **bloque** toutes les stories.
- **User Stories (Phases 3 à 6)** : après les fondations ; **US2 dépend d'US1** (même vue), **US3 dépend d'US1**, **US4 dépend d'US1 et d'US2**.
- **Polish (Phase 7)** : après les stories ; T027 **après** T029 de la dernière modification de code (ne pas modifier source ni tests pendant une campagne de mutations).

### Within Each Story

- Tests d'abord (ils échouent), puis l'implémentation ; **tests ciblés** à chaque tâche, passe complète **une fois** à la fin.

### Parallel Opportunities

- T001, T002, T003 ; T005, T006, T008, T010 ; les tests de chaque story entre eux. **Ne pas lancer deux suites lourdes concurrentes** si elles se perturbent (une seule passe complète à la fois).

## Implementation Strategy

1. **MVP = US1** (T011 à T016) : ouvrir, naviguer, fermer. S'arrêter, essayer.
2. US2 seulement **après** la décision de T004.
3. US3 puis US4.
4. Mutations et passe complète **une fois**.

### Coupes possibles (si la mesure ou la charge l'exigent)

- Le **déplacement au clavier** (Maj + flèches) et le **double-clic sur l'image** pourraient être reportés ; `Z` et le glisser suffisent à juger.
- Le **provisoire** (vignette en mémoire) pourrait être reporté si le changement de photo est déjà fluide sans lui.
- **Ne jamais couper** : le niveau affiché véridique, le refus de taille, l'annulation, la garde de focus, l'identifiant capturé.

## Notes

- Aucune bibliothèque réelle, aucune image réelle, aucun sidecar, aucune application installée, aucun `/Applications`, aucune touche système synthétique.
- Aucun commit ni push avant la validation de l'utilisateur ; un commit **par slice**, après validation.
- La **comparaison** n'est ni commencée ni préparée au-delà de `research.md`, section 10.
