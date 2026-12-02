---
description: "Task list for the multi-selection slice (select several photos, grouped decisions, add to a manual collection; grouped removal deferred)"
---

# Tasks: Sélection multiple et actions groupées

**Input**: Design documents from `/specs/011-multi-selection/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/selection-groupee.md, quickstart.md

**Statut** : **close le 2026-12-02**. T001 à T033 faites. Les cinq contrôles manuels ont été réalisés et rapportés comme réussis par l'utilisateur le 2026-12-02 (sans détail), séparément des tests automatisés. Commit local dédié, aucun push. Limites non vérifiées conservées dans `verification.md` (dont la mesure à 20 000 photos, non faite).

**Tests** : demandés par la spec et **proportionnés aux risques** (constitution, principe VI) : tests **ciblés** pendant le développement (le fichier touché et ses dépendances) ; **une** passe complète et **une** compilation à la fin (T031), répétées seulement si une modification ou un échec le justifie ; **trois** mutations ciblées sur copie jetable (T029), jamais sur le dossier de travail ; attentes asynchrones **bornées** avec échec explicite, aucune pause arbitraire ; tout est temporaire (catalogues et dossiers créés par les tests) ; **aucune bibliothèque, image, sidecar ni application installée réels** ; **aucune touche système synthétique** (les `NSEvent` sont remis directement à la vue) ; **aucune installation dans `/Applications`**.

**Organization** : tâches groupées par user story, après une préparation (T001 à T005) et des fondations (T006 à T011).

**Périmètre rappelé** : clic, ⌘-clic, ⇧-clic, ⌘A, compteur, Échap ; décisions groupées `P R X U` et boutons, état mixte, une transaction, « Annuler » (bloc isolé) ; ajout groupé à une collection manuelle sans doublon ; transitions (vue agrandie, comparaison, vue, filtre, bibliothèque, actualisation) ; photo disparue. **Hors périmètre** : retrait groupé (D1), ⇧ + flèches (D2), nouvelle collection avec la sélection (D3), glisser-déposer, suppression, déplacement, export, métadonnées.

**Limites déclarées d'avance** : VoiceOver, sélections de plus de 20 000 photos, écrans à échelle non entière, vraies photos, ⌘Z quand le focus est dans un autre contrôle.

## Format: `[ID] [P?] [Story] Description`

- **[P]** : fichier distinct, sans dépendance envers une tâche inachevée de la même phase
- **[Story]** : user story concernée (US1 à US4)
- Chaque tâche cite un chemin de fichier ; une tâche qui implémente un champ contraint cite `data-model.md` (`Entité.champ`)

## Phase 1: Préparation (aucun code de production)

**Purpose** : fixtures, filet de sécurité, vérifications des deux hypothèses AppKit, mesure, démonstration.

- [x] T001 [P] Écrire `Tests/Support/SelectionFixtures.swift` : catalogue **temporaire** de N photos (N paramétrable, jusqu'à 20 000), décisions de départ variées, collections manuelles, dossier temporaire de fichiers synthétiques ; fonction d'**empreinte** du dossier (SHA-256 de chaque fichier) et de **relevé complet** des lignes `cull_decision` et `cull_member` avant / après. Réutilise `Tests/Support/CompareFixtures.swift` et les aides de `ManualCollectionModelTests` sans les modifier.
- [x] T002 [P] **Caractérisation du code actuel**, sans toucher à la production : (a) **inventorier** chaque lecture de `selectionIndexPaths.first` et de `selectedPhotoID` dans `Sources/MediaHubCulling/PhotoGrid.swift` et `MediaHubCullingApp.swift`, le consigner dans `research.md`, section 3 ; (b) lancer et noter verts `GridKeyboardTests`, `DecisionShortcutTests`, `DecisionGridTests`, `DecisionSelectionTests`, `AppModelFocusTests`, `GridScrollTests`, `ViewerModelTests`, `ViewerShortcutTests`, `ViewerCharacterizationTests`, `CompareModelTests`, `CompareShortcutTests`, `CompareCharacterizationTests`, `ManualCollectionModelTests`, `ManualCollectionGridTests`, `ScopeTransitionTests`, `DecisionTests`, `ManualCollectionCatalogTests` ; (c) écrire `Tests/MediaHubCullingTests/SelectionCharacterizationTests.swift` : **une** photo sélectionnée par clic, flèches, avance après décision, double-clic, Échap sans marque, effacement de la sélection par une zone vide, vue agrandie, comparaison, retrait de collection (voisine), **verts sur le code inchangé**.
- [x] T003 [P] **Vérifier les deux hypothèses AppKit** (`research.md`, sections 3 et 8), par un test jetable `Tests/MediaHubCullingTests/SelectionSpikeTests.swift` dont la conclusion est **consignée** dans `research.md` avant d'être convertie en tests permanents (T013, T023) : (a) avec `allowsMultipleSelection = true`, `NSCollectionView.selectAll(_:)` contourne-t-il le modèle, et un `keyDown` ⌘A est-il reçu par la vue ou pris avant par le menu ? ; (b) une surcharge de `undoManager` sur la vue rend-elle Édition > Annuler utilisable, et que devient-elle quand le focus quitte la grille ? Si (a) ou (b) est faux, **ajuster `research.md` et `plan.md` avant T013 / T023**.
- [x] T004 [P] **Mesure et décision** (aucune assertion de temps dans la suite) : `Tests/CullingMediaTests/SelectionMeasureTests.swift`, **sur demande** (`CULLING_SELECTION_MEASURE=1`) : **M1** `SelectionRules.apply(.selectAll)` et `GroupDecisionSummary.make` à 20 000 photos ; **M2** (après T009) `Catalog.setDecisions` de 20 000 décisions, `Catalog.addPhotos` de 20 000 ajouts, sur catalogue temporaire ; **M3** (après T013) temps d'une sélection de 20 000 index dans `NSCollectionView`. Consigner les résultats et la **décision** (≤ 100 ms : écriture synchrone ; sinon sur la file du catalogue, cible déjà copiée) dans `research.md`, section 6.
- [x] T005 [P] Écrire l'étape `--selection [dossier]` et `--selection-move <dossier> disparition` de `Scripts/demo-library.sh` (36 photos `vue-01` à `vue-36` à numéro et couleur dessinés, plus `vue-37-a-supprimer.jpg` ; mêmes refus que les démonstrations précédentes : marqueur, lien symbolique, hors temporaire, non vide ; une seule application ; **aucun `rm -rf`**) et `Tests/CullingMediaTests/SelectionDemoFixturesTests.swift` (refus, génération, une seule application de l'étape de disparition, aucune écriture hors du dossier temporaire).

**Checkpoint** : T001 à T003 et T005 faits, T004 consigné ; T002 vert sur le code **inchangé**.

---

## Phase 2: Foundational (pur, hors fenêtre)

**Purpose** : règles, résumé, textes, catalogue, garde. **Aucune fenêtre** n'est nécessaire ; tout se teste sans AppKit (sauf T011).

**⚠️ CRITICAL** : aucune histoire ne commence avant T006 à T011.

- [x] T006 [P] Écrire `Sources/CullingMedia/SelectionRules.swift` (`SelectionState.order`, `SelectionState.anchor` de `data-model.md`, section 1 ; `SelectionGesture` ; `apply`, `afterViewChange`, `afterRefresh`, `target` de la section 2) et `Tests/CullingMediaTests/SelectionRulesTests.swift` : la **table** des gestes ; plages **dans les deux sens** et sur une grille **filtrée** ; ⌘⇧ ; sans ancre valide ; ⌘-clic de retrait (nouvelle principale, ancre) ; vidage ; ⌘A (principale conservée, sinon première, grille vide) ; `afterViewChange` ; `afterRefresh` ; identifiant hors grille ignoré ; **500 séquences pseudo-aléatoires à graine fixe** comparées à un **modèle de référence indépendant** (SC-001, SC-002) vérifiant S1 à S4.
- [x] T007 [P] Écrire `Sources/CullingMedia/GroupDecisionSummary.swift` (`GroupDecisionSummary.counts`, `.isUniform`, `.uniformDecision`, `data-model.md`, section 3) et `Tests/CullingMediaTests/GroupDecisionSummaryTests.swift` : tout identique, mixte, absente du dictionnaire = sans décision, un seul état « sans décision », comptes non nuls.
- [x] T008 [P] Écrire `Sources/MediaHubCulling/GroupActionText.swift` (textes **exacts** de `contracts/selection-groupee.md`, sections 3 et 4 : pluriels, accords « conservées / à revoir / rejetées », « l'étaient déjà », « n'existent plus : ignorées », compteur, état du groupe) et `Tests/MediaHubCullingTests/GroupActionTextTests.swift` (singulier à 1, pluriel au-delà, aucun mot technique).
- [x] T009 Écrire `Sources/CullingCore/CatalogDecisionsGroup.swift` : extraire de `Sources/CullingCore/Catalog.swift` le corps de `setDecision` en fonction **statique** partagée (signatures et comportement de `setDecision` **inchangés**), puis `setDecisions(_:at:)`, `DecisionChange`, `GroupDecisionResult.changed / .unchanged / .missing / .previous` (`data-model.md`, section 4), contrats K1 à K6, K8, K9. Écrire `Tests/CullingCoreTests/GroupDecisionTests.swift` : **atomicité avec déclencheur SQL `RAISE(ABORT)` au milieu** (aucune ligne ni `updated_at` modifié), non-réécriture, absente, doublons écartés, entrée vide, « Sans décision » ne retire que des décisions (appartenances, mots-clés, photos relevés avant / après), `previous` relevé dans la transaction et **aller-retour** exact, équivalence avec `setDecision` d'une photo, empreinte du dossier. Lancer **d'abord** `DecisionTests` (verts sur le corps extrait).
- [x] T010 [P] Ajouter à `Sources/CullingCore/CatalogMembers.swift` `addPhotos(_:toCollection:at:)` et `GroupMemberAddResult.added / .alreadyMember / .missing` (K2, K7, K8) ; écrire `Tests/CullingCoreTests/GroupMembershipTests.swift` : sans doublon, date et chemin des membres existants **intacts**, collection absente / non manuelle (rien d'ajouté), photo d'une autre bibliothèque (**tout annulé**), absente (`missing`), déclencheur SQL au milieu (tout annulé), équivalence avec `addPhoto`. Lancer **d'abord** `ManualCollectionCatalogTests` et `CollectionCatalogTests`.
- [x] T011 Ajouter à `Sources/MediaHubCulling/DecisionShortcut.swift` `selectAllKey(keyCode:characters:modifiers:isRepeat:environment:)` (**⌘ seul**, même `Environment`, **sans** exigence de sélection ; `isAllowed` **inchangée**) et écrire `Tests/MediaHubCullingTests/GroupShortcutTests.swift` : ⌘A accepté ; refusé avec ⌘⇧, ⌘⌥, ⌘⌃, sans ⌘, répétition, grille non premier répondeur, fenêtre inactive, feuille, panneau modal ; `P R X U` inchangés (cas de `DecisionShortcutTests`). Lancer **d'abord** `DecisionShortcutTests` et `CompareShortcutTests`.

**Checkpoint** : T006 à T011 verts ; aucun test existant modifié.

---

## Phase 3: User Story 1 - Sélectionner plusieurs photos, voir combien, revenir à une seule (Priority: P1) 🎯 MVP

**Goal** : sélection par clic, ⌘, ⇧, ⌘A ; compteur ; Échap ; principale distincte ; réductions (flèches, Espace, double-clic, `C`) ; vue changée et actualisation. **Aucune écriture.**

**Independent Test** : `quickstart.md`, contrôle 1 ; relevé `cull_decision` / `cull_member` et empreinte du dossier identiques avant / après.

- [x] T012 [US1] Dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` : `selection` publiée, `applySelection` (**porte unique**), `selectedPhotoIDs`, `selectionCount`, `applySelectionGesture(_:)`, `selectAllDisplayed()`, `reduceSelectionToPrimary()`, et le **repli** : toute écriture directe de `selectedPhotoID` hors de `applySelection` ramène à `{id}` (S5, `SelectionState.order`, `data-model.md`). Écrire `Tests/MediaHubCullingTests/SelectionModelTests.swift` (S5, S6, gestes via le modèle, **aucune écriture au catalogue**, S8). **Si T003 ou T002 contredit le plan, s'arrêter et ajuster les documents.**
- [x] T013 [US1] Dans `Sources/MediaHubCulling/PhotoGrid.swift` : `allowsMultipleSelection = true`, `GridCollectionView.mouseDown` qui lit `modifierFlags` et appelle `onSelectionGesture`, **suppression de chaque lecture de `selectionIndexPaths.first`** (inventaire de T002 : `selectedID`, `moveSelection` depuis la **principale**, `applySelection`), `selectAll(_:)` surchargée (même garde, même chemin que ⌘A ; `validateUserInterfaceItem`), cellule avec **cadre épais (principale)** ou **pastille cochée** et texte d'accessibilité (`contracts/selection-groupee.md`, section 5), `isDraggable` reste faux. Écrire `Tests/MediaHubCullingTests/SelectionGridTests.swift` : gestes de souris par `NSEvent` remis à la vue, double-clic sans modificateur ouvre la vue agrandie et avec ⌘ ou ⇧ n'ouvre rien, `selectAll(_:)` passe par le modèle, flèches depuis la principale, indices relus, **mesure M3 de T004** si demandée. Lancer **à chaque étape** `GridKeyboardTests`, `GridScrollTests`, `DecisionGridTests`.
- [x] T014 [US1] Dans `Sources/MediaHubCulling/PhotoGrid.swift` et `DecisionShortcut.swift` : ⌘A (`selectAllKey` → `onSelectAll`), Échap en chaîne (**marque d'abord**, puis réduction ; sinon non pris), flèches sans modificateur qui ramènent à `{voisine}` (⇧ tenu : **même effet**). Compléter `SelectionGridTests` et `GroupShortcutTests` (priorité marque / sélection ; ⇧ + flèche = flèche).
- [x] T015 [P] [US1] Dans `Sources/MediaHubCulling/GroupActionPanel.swift` et `LibraryWindow.swift` : **bandeau compteur** « n photos sélectionnées sur N affichées » (visible à partir de deux photos, valeur d'accessibilité, aide « Échap : revenir à une seule photo »). Écrire `Tests/MediaHubCullingTests/SelectionLayoutTests.swift` (fenêtre à la largeur minimale, grand nombre, ni chevauchement ni troncature du compteur ; **le rendu n'est pas vérifié**).
- [x] T016 [US1] Dans `Sources/MediaHubCulling/PhotoPreview.swift` : titre « **Photo principale : nom** » au-dessus des panneaux de photo quand la sélection compte plusieurs photos ; aucun changement visuel avec 0 ou 1 photo. Tests dans `SelectionLayoutTests`.
- [x] T017 [US1] Dans `MediaHubCullingApp.swift` : drapeau `pendingViewChange` posé par `replaceScope` et `select(libraryID:)` **avant** `recomputeDisplayedPhotos`, qui appelle `SelectionRules.afterViewChange` ou `afterRefresh` (`research.md`, section 5). Compléter `SelectionModelTests` : bibliothèque, période, collection, personne, filtre de mot-clé → principale seule ou vide ; actualisation → intersection, principale remplacée par la **dernière ajoutée encore présente**, **jamais d'ajout** ; S1 après chaque événement. Lancer **à chaque étape** `ScopeTransitionTests`, `ScopeTransitionPeriodTests`.
- [x] T018 [US1] Dans `MediaHubCullingApp.swift` et `PhotoGrid.swift` : Espace / double-clic → vue agrandie sur la principale avec **sélection `{principale}`** (D4) ; `C` ne pose ni ne retire la marque si `selectionCount ≥ 2` ; ouverture de la comparaison fixe `{active}` (C2). Écrire `Tests/MediaHubCullingTests/SelectionTransitionTests.swift` (S6 ; `C` sans effet avec plusieurs ; marque inchangée ; retours). Lancer **à chaque étape** `ViewerModelTests`, `CompareModelTests`, `CompareShortcutTests`, `CompareCharacterizationTests`.

**Checkpoint (jalon)** : US1 **essayable seule** (contrôle manuel 1) ; `SelectionCharacterizationTests` et suites de T002 **toujours vertes sans changement d'assertion**.

---

## Phase 4: User Story 2 - Décider pour toutes les photos sélectionnées (Priority: P2)

**Goal** : décisions groupées en une transaction, cible fixée, état mixte, message de résultat, aucune avance, erreurs et photos disparues dites.

**Independent Test** : `quickstart.md`, contrôle 2 ; lignes de **toutes** les photos relues ; compteurs d'écritures.

- [x] T019 [US2] Dans `MediaHubCullingApp.swift` : `GroupTarget.ids` (cible **copiée**, ordre de la grille ; `data-model.md`, section 3), `decideGroup(_:)`, branche `if selectionCount >= 2 { decideGroup(action); return }` **avant** le corps actuel de `decide` (qui reste **tel quel**), `beforeGroupWrite` (test seulement), `groupResult`, erreur → bannière non modale existante (`decisionError`) avec texte du contrat, **aucune avance**, la valeur de l'option intacte, retour du focus à la grille, `decisionRevision` (+1 à toute écriture de décision réussie, une photo comprise). Écrire `Tests/MediaHubCullingTests/GroupActionModelTests.swift` : **cible fixée** (la sélection est modifiée dans `beforeGroupWrite`), indépendance des non sélectionnées (relevé avant / après), « Sans décision » seul, photo disparue (**dite**, les autres écrites), cible entièrement absente, **erreur injectée** (déclencheur SQL) → rien de modifié et message, aucune avance même option active, une photo → chemin de la 002 **identique**. Lancer **d'abord** `DecisionSelectionTests`.
- [x] T020 [P] [US2] Dans `Sources/MediaHubCulling/GroupActionPanel.swift` : **panneau de groupe** (titre, état « Toutes : … » ou « Décisions variées : … », quatre boutons `focusable(false)`, aucun actif en état mixte, ligne d'aide d'avance) ; dans `PhotoPreview.swift` : il **remplace** `DecisionPanel` et `CollectionMembershipPanel` si `selectionCount ≥ 2` ; dans `DecisionPanel.swift` : case d'avance grisée avec explication. Tests : `GroupActionModelTests` (état affiché, bouton actif), `SelectionLayoutTests` (quatre comptes à la largeur minimale).
- [x] T021 [P] [US2] Dans `GroupActionPanel.swift` et `LibraryWindow.swift` : **bandeau de résultat** non modal, ne vole pas le focus, bouton de fermeture, texte annoncé à l'accessibilité ; fermé par une bibliothèque nouvelle, remplacé par l'action suivante. Tests dans `GroupActionModelTests` et `SelectionLayoutTests`.
- [x] T022 [US2] Vérifier les **gardes** de bout en bout : `P R X U` et boutons n'agissent ni dans un champ de saisie, ni avec une feuille ou un panneau modal, ni fenêtre inactive, ni en répétition ; le clavier revient à la grille après un bouton. Compléter `GroupShortcutTests` et `GroupActionModelTests` (premier répondeur relu, comme `AppModelFocusTests`).

### Bloc isolé « Annuler » (D5, retirable sans toucher le reste)

- [x] T023 [US2] Dans `MediaHubCullingApp.swift` : `undoManager` (un niveau), enregistrement après une décision groupée **réussie qui a changé** au moins une photo, avec `GroupDecisionResult.previous` (relevé **dans** la transaction), `undoGroupDecision()` qui appelle `Catalog.setDecisions(previous)`, péremption par `decisionRevision` (`removeAllActions()` à toute autre écriture de décision, à un changement de bibliothèque, à la fermeture du message). **S'appuie sur la conclusion de T003 (b).**
- [x] T024 [US2] Dans `PhotoGrid.swift` : `GridCollectionView.undoManager` renvoie celui du modèle ; bouton « Annuler » du message de résultat (même `undo()`) ; titre « Annuler Rejeter 12 photos ».
- [x] T025 [US2] Écrire `Tests/MediaHubCullingTests/GroupUndoTests.swift` : rétablissement **exact** (états mixtes d'avant), un niveau, **péremption** par une décision d'une photo, par un autre groupe, par un changement de bibliothèque et par la fermeture ; photo disparue entre-temps (ignorée et dite) ; la cible est **celle de l'action**, pas la sélection actuelle ; ⌘Z reçu par `undoManager`.

**Checkpoint (point de coupe)** : US1 + US2 forment la première livraison **utile**. Contrôle manuel 2 faisable.

---

## Phase 5: User Story 3 - Ajouter les photos sélectionnées à une collection manuelle (Priority: P3)

**Goal** : ajout groupé sans doublon, une transaction, message ; aucun retrait.

**Independent Test** : `quickstart.md`, contrôle 3 ; membres et dates relus ; décisions et fichiers inchangés.

- [x] T026 [US3] Dans `MediaHubCullingApp.swift` : `addSelection(toCollection:)` (cible **copiée** ; `Catalog.addPhotos` ; `GroupMemberAddResult` → message ; erreur → « Rien n'a été ajouté. » ; **aucun** changement de sélection ni de vue ; focus rendu à la grille) ; dans `GroupActionPanel.swift` : menu « Ajouter la sélection à une collection… » (collections manuelles de la bibliothèque, **sans** « Nouvelle collection… »). Écrire `Tests/MediaHubCullingTests/GroupCollectionModelTests.swift` : 8 photos dont 2 membres (6 ajoutées, **0 doublon**, dates **intactes**), toutes déjà membres (rien d'écrit), collection supprimée ou non manuelle entre l'ouverture du menu et le choix (rien d'ajouté), photo disparue (dite), erreur injectée (tout annulé), décisions et empreinte du dossier inchangées. Lancer **d'abord** `ManualCollectionModelTests`.
- [x] T027 [US3] **Aucun contrôle de photo ne vise la seule principale** : croix « Retirer » absentes (le panneau de groupe remplace `CollectionMembershipPanel`) ; « Retirer de la collection » de la barre (`LibraryWindow.swift`) **grisé** avec l'infobulle du contrat quand `selectionCount ≥ 2`, inchangé sinon. Tests dans `GroupCollectionModelTests` et `SelectionLayoutTests` ; lancer `ManualCollectionGridTests` et `ManualCollectionLayoutTests`.

**Checkpoint** : US3 essayable (contrôle manuel 3).

---

## Phase 6: User Story 4 - Rester correct quand la vue, les photos ou les écrans changent (Priority: P4)

**Goal** : garanties de bout en bout, en séquences ; aucune régression.

- [x] T028 [US4] Compléter `Tests/MediaHubCullingTests/SelectionTransitionTests.swift` en **séquences de gestes** : sélection de 5 photos → filtre → action ; sélection → rescan qui retire la principale → action ; sélection → vue agrandie → retour → action ; sélection → `C` sans effet → marque intacte ; sélection → bibliothèque différente (message fermé, « Annuler » retiré) ; le message reste après un changement de vue et « Annuler » vise toujours la cible fixée ; **aucune photo masquée** n'est jamais écrite. Lancer **les suites de T002** : vertes **sans changement d'assertion**.

---

## Phase 7: Mutations, documents, passe complète, copie isolée

- [x] T029 **Mutations ciblées (trois au plus), sur une copie jetable du dépôt** (jamais sur le dossier de travail ; somme SHA-256 de la copie avant et après ; dossier de travail intact) : **G01** la cible est relue **après** `beforeGroupWrite` ; **G02** `setDecisions` sans transaction commune (une erreur laisse un succès partiel) ; **G03** `afterViewChange` conserve les photos non affichées. Chacune doit être **détectée** par un test **nommé** ; sinon renforcer le test, pas la mutation. Consigner dans `verification.md`.
- [x] T030 Écrire `specs/011-multi-selection/verification.md` : tests automatisés (comptes, passe complète), mutations, mesure T004, **séparément** des essais graphiques de la personne (aucun avant la validation), limites **non vérifiées**, écarts au plan ; mettre à jour `README.md`, `docs/README.md`, `specs/README.md` et `Tests/README.md` (ligne 011).
- [x] T031 **Une** passe complète (`swift test`) et **une** compilation ; **reconstruire explicitement** `.build/app-test/MediaHubCulling.app` avec l'identifiant `com.mediahub.MediaHubCulling.test` (jamais d'installation dans `/Applications`) ; régénérer la démonstration `--selection` dans un dossier temporaire neuf.

---

## Phase 8: Point d'arrêt et clôture

- [x] T032 **Point d'arrêt** : présenter la checklist de `quickstart.md` (cinq contrôles) à l'utilisateur ; **ne pas** clore ni committer avant sa réponse ; consigner **sa** validation comme **manuelle et faite par lui**, séparée des tests. *Fait : l'utilisateur a rapporté les cinq contrôles réussis le 2026-12-02 ; consigné dans `verification.md`, sans détail ajouté.*
- [x] T033 Après validation : statuts à jour (`spec.md`, `plan.md`, `tasks.md`, `quickstart.md`, `checklists/requirements.md`, `specs/README.md`), inspection du diff (ni build, ni cache, ni catalogue, ni donnée personnelle), commit local dédié, **aucun push**.

---

## Dependencies & Execution Order

- **Phase 1** : T001 à T005 indépendantes entre elles ; T004 se complète après T009 et T013 ; T003 conditionne T013 et T023.
- **Phase 2** : T006, T007, T008, T010 en parallèle ; T009 **avant** T019 et T023 ; T011 avant T014.
- **US1** (T012 à T018) : T012 avant T013 à T018 ; T013 avant T014 ; T017 et T018 après T012 ; T015 et T016 en parallèle de T013.
- **US2** (T019 à T022, puis T023 à T025) : dépend de l'US1 (T012, T013) et de T009 ; **T023 à T025 forment un bloc isolé**.
- **US3** (T026, T027) : dépend de T010, T012 et du panneau de T020 ; **indépendante** du bloc « Annuler ».
- **US4** (T028) : après l'US1 à l'US3.
- **Phase 7** : T029 après T028 ; T030 et T031 après T029.
- **T032, T033** : seulement après T031 et la réponse de l'utilisateur.

### Parallel Opportunities

- Fondations : `SelectionRulesTests`, `GroupDecisionSummaryTests`, `GroupActionTextTests`, `GroupMembershipTests` (fichiers distincts).
- US1 : T015 et T016 pendant T013.
- US2 : T020 et T021 (fichiers distincts de `GroupActionPanel.swift` seulement s'ils sont séparés par vue ; sinon séquentiel).

## Implementation Strategy

1. **MVP = US1** : sélection sûre **sans aucune écriture** ; arrêt possible ici si la grille s'avère plus fragile que prévu (`research.md`, section 11, repli).
2. **Première livraison utile = US1 + US2** (+ bloc « Annuler »).
3. **US3** s'ajoute **sans toucher** à ce qui précède.
4. Les trois mutations et l'unique passe complète viennent **à la fin** ; pendant le développement, **tests ciblés** sur le fichier modifié et ses dépendances.
5. **Aucune implémentation** avant la relecture de `research.md`, section 10 (D1 à D6) ; les **défauts** s'appliquent sans réponse.

**Total** : 33 tâches (Préparation 5, Fondations 6, US1 7, US2 7 dont le bloc « Annuler » 3, US3 2, US4 1, Mutations / documents / passe 3, Arrêt et clôture 2).
