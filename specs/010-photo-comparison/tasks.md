---
description: "Task list for the photo-comparison slice (two shots side by side; synchronized zoom is out of scope)"
---

# Tasks: Comparer deux prises

**Input**: Design documents from `/specs/010-photo-comparison/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/comparaison.md, quickstart.md

**Statut** : **implémentée le 2026-12-02 (T001 à T029)** ; tests, mesure T004 et quatre mutations : `verification.md`. **T030 à T032 faites le 2026-12-02** (validation manuelle de l'utilisateur consignée à part, commit local, aucun push).

**Tests** : demandés par la spec et **proportionnés aux risques** (constitution, principe VI) : tests **ciblés** pendant le développement (le fichier touché et ses dépendances) ; **une** passe complète et **une** compilation à la fin (T027), répétées seulement si une modification ou un échec le justifie ; **quatre mutations ciblées au plus** (T025), sur **copie jetable** ; toute attente asynchrone **bornée**, échec **explicite**, aucune pause arbitraire ; **tests existants conservés, jamais affaiblis** (la seule règle qui change est l'avance automatique, FR-016, **consignée**). Une clôture **uniquement documentaire** réutilise les résultats verts existants.

**Organization** : tâches groupées par user story, après une préparation (T001 à T004) et des fondations (T005 à T010).

**Périmètre rappelé** : choisir deux photos (`C`, une marque en mémoire) ; deux volets côte à côte, une photo **active** qui est la photo sélectionnée ; ajusté / 100 % / déplacement par volet (réutilise la 009) ; décisions sur l'active seulement, **sans avance** ; remplacement par flèches en sautant l'autre ; sortie vers la grille avec l'active sélectionnée ; budget mémoire partagé ; états d'échec par volet. **Hors périmètre** : zoom synchronisé, sélection multiple générale, trois photos ou plus, détection de prises proches, similarité, mesure de netteté, IA, retouche, recadrage, métadonnées, nouveaux formats.

**Limites déclarées d'avance** : mémoire réelle à deux volets (T004), écrans à échelle non entière, VoiceOver, couleur, plein écran macOS, fenêtre étroite (rendu), vraies photos.

## Format: `[ID] [P?] [Story] Description`

- **[P]** : fichier distinct, sans dépendance envers une tâche inachevée de la même phase
- **[Story]** : user story concernée
- Chaque tâche cite un chemin de fichier ; une tâche qui implémente un champ contraint cite `data-model.md`

## Phase 1: Préparation (aucun code de production)

**Purpose** : fixtures, filet de sécurité, démonstration et **mesure qui conditionne l'US2**.

- [x] T001 [P] Écrire `Tests/Support/CompareFixtures.swift` (réutilise `ViewerFixtures`) : les fixtures de `research.md`, section 9 (prises proches nette / adoucie, tailles différentes, orientation EXIF 6, voisines `prise-4a` à `4e`, échecs 0 octet et à supprimer, grandes 48 et 56 Mpx **écrites sur demande seulement**) ; fonctions d'**empreinte du dossier** et de lecture d'un pixel repère. Dossiers temporaires, jamais une vraie image.
- [x] T002 [P] **Caractérisation du code actuel**, sans toucher à la production : lancer et noter verts `ViewerModelTests`, `ViewerShortcutTests`, `ViewerCharacterizationTests`, `GridKeyboardTests`, `DecisionShortcutTests`, `DecisionGridTests`, `DecisionSelectionTests`, `AppModelFocusTests` ; écrire `Tests/MediaHubCullingTests/CompareCharacterizationTests.swift` qui épingle ce que la slice va côtoyer : `C` et Échap **sans effet** dans la grille et la vue agrandie, `decide` **avance** quand l'option est active (puis ne bouge pas pour `U` ni sur la dernière), `selectedPhotoID` ferme la vue agrandie quand il devient vide, `requestGridFocus` après un bouton. **Checkpoint** : ces tests passent sur le code inchangé ; sinon c'est le test qui est faux.
- [x] T003 [P] Écrire l'étape `--compare [dossier]`, `--compare-move <dossier> disparition|grandes` de `Scripts/demo-library.sh` (mêmes refus que les démonstrations précédentes : marqueur, lien symbolique, hors temporaire, non vide ; une seule application ; **aucun `rm -rf`**) et `Tests/CullingMediaTests/CompareDemoFixturesTests.swift` (refus, une seule application). Les grandes images ne sont écrites **que** par `grandes` et par un test **sur demande**.
- [x] T004 **Mesure et décision** (aucune assertion de temps dans la suite) : `Tests/CullingMediaTests/CompareMeasureTests.swift`, **sur demande** (`CULLING_COMPARE_MEASURE=1`) : **M1** crête du processus avec une image de 48 Mpx 8 bits résidente pendant le décodage d'une seconde ; **M2** crête avec deux décodages d'images **ajustées** de PNG 48 Mpx pendant un décodage de pleine résolution ; **M3** attente d'une nouvelle image ajustée quand l'autre volet décode en pleine résolution. Consigner les chiffres dans `research.md`, section 3. **Point de décision** (critères de la section 3) : M1 > 1,2 Go **et** le budget de 64 Mpx ne suffit pas → **arrêter et informer l'utilisateur** (budget plus bas, ou un seul volet à 100 % à la fois) **avant** T017 ; M2 > 1,5 Go → les images ajustées passent par le limiteur commun ; M3 > 1 s → voie rapide propre à l'ajustée.

**Checkpoint** : T001 à T003 faits, T004 consigné ; T002 vert sur le code inchangé.

---

## Phase 2: Foundational (pur, hors fenêtre)

**Purpose** : tout ce dont les quatre stories dépendent, testable sans interface.

### Tests (d'abord ; ils échouent avant l'implémentation)

- [x] T005 [P] Écrire `Tests/CullingMediaTests/ComparePairRulesTests.swift` : `markAction` (aucune marque, marque sur la photo, marque ailleurs) ; `neighbour` (sauter l'autre photo, extrémités, photo active absente de la grille, jamais l'une des deux) ; `afterExternalSelection` (inactive → activer, autre → remplacer, `nil` → fermer) ; invariant C1 sur jeux fixes **et** aléatoires (graine fixe).
- [x] T006 [P] Écrire `Tests/CullingMediaTests/ViewerMemoryBudgetTests.swift` : réservation accordée / refusée **avec chiffres**, remplacement de la réservation d'un volet, libération, `inUse`, annulée **avant** le limiteur (rendue tout de suite), annulée **pendant** le décodage (rendue à la fin réelle), registre vide à la fin.

### Implementation

- [x] T007 Écrire `Sources/CullingMedia/ComparePairRules.swift` (pur) selon `data-model.md`, section 2. Faire passer T005.
- [x] T008 Écrire `Sources/CullingMedia/ViewerMemoryBudget.swift` (acteur et `ViewerSharedResources`) selon `data-model.md`, section 3. Faire passer T006.
- [x] T009 [P] Écrire `Tests/CullingMediaTests/CompareLoaderTests.swift` puis adapter `Sources/CullingMedia/ViewerImageLoader.swift` : ressources partagées **optionnelles**, réservation **avant** le limiteur, refus de budget sans décodage, rendu de la réservation à la fin réelle d'un décodage annulé ; **un** décodage de pleine résolution à la fois **à travers deux chargeurs** (compteur de concurrence du décodeur injecté) ; **sans ressources partagées, comportement identique à la 009 : `ViewerImageLoaderTests` passent sans changement**.
- [x] T010 [P] Écrire `Sources/MediaHubCulling/CompareText.swift` (pur) selon `contracts/comparaison.md`, section 2, et son test `CompareTextTests.swift` (libellés, accessibilité, arrondis du refus de budget, **aucun mot interdit** : « meilleure », « gagnante », « recommandée », « net », « flou », « netteté vérifiée », « qualité », « HD »).

**Checkpoint** : `swift test --filter 'Compare(PairRules|Loader|Text)|ViewerMemoryBudget|ViewerImageLoader'` vert ; **les tests existants n'ont pas changé**.

---

## Phase 3: User Story 1 - Choisir deux photos, les voir côte à côte, revenir à la grille (Priority: P1) 🎯 MVP

**Goal** : `C` marque puis ouvre ; deux volets avec en-têtes et active ; Échap, Espace ou « Retour » ferment avec l'active sélectionnée et visible ; marque effacée aux changements de vue.

**Independent Test** : démonstration de `quickstart.md`, contrôle 1.

### Tests for User Story 1

- [x] T011 [P] [US1] Écrire `Tests/MediaHubCullingTests/CompareModelTests.swift` (partie ouverture) : modèle réel dans la vraie `LibraryWindow` hors écran, comme `ViewerModelTests` ; `C` marque / retire / ouvre (grille **et** vue agrandie) ; **garde** (champ de saisie, feuille, panneau modal, fenêtre non principale, répétition, sans sélection : **aucun effet**) ; active = **sélectionnée** (C2) ; sortie par Échap, Espace, bouton : **active sélectionnée et visible**, clavier à la grille, marque absente ; Échap dans la grille retire la marque ; marque effacée par chaque changement de bibliothèque, période, collection, personne, filtre et par le retrait de la photo de la grille ; `ViewScope` **inchangé** ; `C` sans effet dans la comparaison.
- [x] T012 [P] [US1] Écrire `Tests/MediaHubCullingTests/CompareShortcutTests.swift` : `C`, Tab, `Maj + Tab` ajoutés **sans toucher** `P` `R` `X` `U`, Espace, Échap, Z ; **même garde** que `ViewerShortcutTests`.

### Implementation for User Story 1

- [x] T013 [US1] Étendre `Sources/MediaHubCulling/DecisionShortcut.swift` : touches `C` et Tab (même garde, sans répétition). Relancer T002 : **vert, sans assertion modifiée**.
- [x] T014 [US1] Écrire `Sources/MediaHubCulling/CompareController.swift` (deux `ViewerController`, côté actif, session, `open`, `activate`, `replaceActive`, `close`) et dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` : la marque, `markOrCompare()`, `closeComparison()`, effacement dans `replaceScope`, `shutDown` et au retrait de la photo ; règle de sélection extérieure ; **aucun état de rendu** dans l'`AppModel`. Faire passer T011 (partie ouverture).
- [x] T015 [US1] Dans `Sources/MediaHubCulling/PhotoGrid.swift` : rappels `C` et Échap (**rien d'autre**) ; dans `Sources/MediaHubCulling/ViewerCanvas.swift` : `C` de la vue agrandie.
- [x] T016 [US1] Écrire `Sources/MediaHubCulling/PhotoComparison.swift` (barre, deux volets avec en-tête et cadre « Active », bandeau de marque de la grille et de la vue agrandie) et modifier `PhotoArea` dans `Sources/MediaHubCulling/LibraryWindow.swift` : le centre montre la grille, la vue agrandie **ou** la comparaison ; panneau de droite et barre latérale **inchangés**. Version minimale : volets ajustés, clavier.

**Checkpoint** : `swift test --filter 'Compare(Model|Shortcut)|ViewerModelTests|GridKeyboardTests|DecisionShortcutTests'` vert ; **US1 essayable seule** (contrôle 1).

---

## Phase 4: User Story 2 - Examiner les détails : ajusté, 100 %, déplacement, par volet (Priority: P2)

**Goal** : `Z` par volet actif, activation par Tab ou clic sans autre effet, déplacement par volet, refus de budget par volet. **Commence après la décision de T004.**

**Independent Test** : contrôles 2 et 3 de `quickstart.md`.

### Tests for User Story 2

- [x] T017 [P] [US2] Écrire `Tests/MediaHubCullingTests/CompareControllerTests.swift` (partie niveaux) : décodeurs **injectés** ; chaque volet a **son** pourcentage ajusté et ses dimensions orientées ; `Z` d'un volet **ne change rien** à l'autre (niveau, position, image) ; « Chargement… » **sans agrandir** ; « 100 % » seulement pour la pleine résolution à z = 1 ; **refus de budget** chiffré, **rien décodé**, ajustée **non agrandie** ; refus de taille d'une photo seule (009) ; **un** décodage à la fois à travers les deux volets ; activation : aucune publication, aucune image qui bouge ; remplacement d'un volet à 100 % : ce volet repart ajusté, l'autre intact ; changement d'échelle d'écran.
- [x] T018 [P] [US2] Écrire `Tests/MediaHubCullingTests/CompareLayoutTests.swift` : zone et taille en points **de chaque volet** ; déplacement borné par volet (glisser, molette **sous le pointeur**, Maj + flèches du volet **actif** seulement) ; **le clic d'activation ne déplace rien** ; panorama et portrait : un axe ; fenêtre redimensionnée : point visible conservé à 100 % ; fenêtre au **minimum** 1 020 × 640 avec deux volets, noms très longs tronqués, aucune superposition ; **le rendu graphique n'est pas vérifié par ce test**.

### Implementation for User Story 2

- [x] T019 [US2] Compléter `Sources/MediaHubCulling/ViewerCanvas.swift` (volet actif ou non, premier clic = activation **sans** glisser ni zoom, `Tab`, rappels de volet) et `PhotoComparison.swift` : `Z`, double-clic, déplacement par volet, indications par volet, refus de budget affiché dans **son** volet. Si T004 a imposé la voie rapide ou le limiteur commun pour l'ajustée, **l'implémenter ici** (décision déjà prise). Faire passer T017 et T018.

**Checkpoint** : `swift test --filter 'Compare|Viewer'` vert ; **US2 essayable** (contrôles 2 et 3).

---

## Phase 5: User Story 3 - Décider sur la photo active, remplacer l'une des deux (Priority: P3)

**Goal** : `P` `R` `X` `U` sur l'active seulement (identifiant capturé), **aucune avance**, case d'avance grisée, flèches qui remplacent en sautant l'autre.

**Independent Test** : contrôle 4 de `quickstart.md`.

### Tests for User Story 3

- [x] T020 [P] [US3] Étendre `CompareModelTests.swift` : décision sur la photo **active à la frappe**, **celle de l'autre volet relue : inchangée** (SC-002) ; touches **enchaînées plus vite que l'écriture** (`X`, `→`, `P`, Tab) : chaque décision sur **sa** photo ; **option d'avance activée : aucune photo ne change de place** (SC-003), valeur enregistrée **inchangée**, case grisée avec « Inactif pendant la comparaison », **retrouvée** au retour ; `U` et dernière photo inchangés ; erreur d'écriture : message de la grille, rien ne bouge ; décision sur photo **illisible** ou **indisponible** possible ; flèches : remplacement **en sautant** l'autre photo, extrémités, autre volet **intact** (niveau, position, image) ; **aucune écriture du catalogue hors `setDecision`** ; **empreinte du dossier identique** (SC-008).

### Implementation for User Story 3

- [x] T021 [US3] Dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` : **une seule** modification de `decide` (`!isComparing` dans la condition d'avance) ; `CompareController.replaceActive` branché sur `ComparePairRules.neighbour` et la sélection ; dans `Sources/MediaHubCulling/DecisionPanel.swift` : case d'avance grisée avec l'explication, **valeur non modifiée**. Relancer T002 : **vert, sans assertion modifiée** (le cas « avance » de la grille est inchangé).
- [x] T022 [US3] Vérifier que les boutons du panneau de droite et la case **rendent le clavier** au volet actif ; test dans `CompareModelTests`.

**Checkpoint** : `swift test --filter 'CompareModelTests|DecisionGridTests|DecisionSelectionTests|ViewerModelTests'` vert.

---

## Phase 6: User Story 4 - Rester juste quand une photo manque, échoue ou change vite (Priority: P4)

**Goal** : états d'échec **par volet**, résultats périmés par volet, libération totale, réservations rendues.

**Independent Test** : contrôle 5 de `quickstart.md`.

- [x] T023 [P] [US4] Étendre `CompareControllerTests.swift` : photo illisible, indisponible (vignette atténuée, **jamais l'original**), disparue, **retirée de la liste (inactive)** : textes de `contracts/comparaison.md`, section 3 ; **aucune alerte**, aucune écriture ; l'autre volet **intégralement** utilisable (SC-007) ; deux volets en échec : remplacer, décider, sortir ; **vingt remplacements rapides** d'un volet, décodeur retardé dans le désordre : journal de **publication** (SC-004), l'autre volet sans nouvelle publication ; résultats périmés (autre volet, génération précédente, session précédente) présentés **directement** à la publication et **rejetés** ; fermeture : références faibles, **registre du budget vide** (SC-006).
- [x] T024 [US4] Compléter `CompareController.swift` et `PhotoComparison.swift` : états d'échec par volet, annulation à chaque remplacement, changement de niveau et fermeture, libération totale, réservations rendues ; faire passer T023. Aucune fenêtre d'alerte.

**Checkpoint** : `swift test --filter 'Compare|Viewer'` vert ; **toutes les stories essayables**.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [x] T025 **Mutations ciblées, quatre au plus**, sur une **copie jetable** du dépôt (jamais le dossier de travail) : **C01** la sélection ne suit pas l'activation ; **C02** l'avance automatique n'est pas supprimée pendant la comparaison ; **C03** le budget partagé n'est pas appliqué ; **C04** un résultat d'un autre volet ou d'une génération précédente est accepté. Une mutation qui survit reçoit **un test** (on ne retire pas la mutation). **Contrôle d'intégrité** : SHA-256 du dossier de travail avant et après. **Aucune autre mutation** sans l'accord de l'utilisateur.
- [x] T026 [P] Documents : `specs/010-photo-comparison/verification.md` (résultats par test, mesure T004, mutations, limites, **essais graphiques distingués**, tests existants touchés : **seule la règle d'avance**), `Tests/README.md`, `README.md`, `docs/README.md`, `specs/README.md`.
- [x] T027 **Une** passe complète et **une** compilation : `swift build` puis `swift test` ; consigner les comptes. Les répéter seulement si une modification ou un échec le justifie.
- [x] T028 Reconstruire **explicitement** `.build/app-test/MediaHubCulling.app` avec `CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh --build` (**non lancée**, rien dans `/Applications`) ; vérifier l'identifiant et que la copie contient la comparaison (textes du binaire).
- [x] T029 `swift build`, relecture du `git diff` : aucun build, cache, catalogue ni donnée personnelle ; **aucun commit, aucun push**.

---

## Point d'arrêt et clôture

- [x] T030 **ARRÊT** : fournir à l'utilisateur la checklist de `quickstart.md` (cinq contrôles, préparatifs prêts à copier) ; **attendre sa validation** ; ne pas clôturer ; ne pas préparer une autre slice.
- [x] T031 Seulement **après validation** : consigner le résultat **comme validation manuelle de l'utilisateur**, avec la date, **séparément des tests**, **sans inventer de mesure ni de détail** ; actualiser les statuts ; garder les réserves (mémoire réelle à deux volets, couleur, VoiceOver, échelles non entières, plein écran, fenêtre étroite).
- [x] T032 Relire le diff ; commit local dédié à la slice ; **aucun push**. Une clôture **uniquement documentaire** ne relance pas les tests déjà verts.

---

## Dependencies & Execution Order

- **T001 à T004** : sans dépendance ; T004 **conditionne T017 à T019**.
- **T005 → T007**, **T006 → T008**, **T008 → T009**, **T010** indépendante ; T013 après T012 ; T014 après T007 et T009 ; T016 après T014.
- **US1 (T011 à T016)** avant US2 ; **US3** après US1 (la sélection et la sortie existent) ; **US4** après US2 et US3.
- **T025 à T029** après toutes les stories ; **T030** après T029.

## Implementation Strategy

1. Préparation et mesure (T001 à T004), **puis revue du résultat de T004 par l'utilisateur si un point de décision est franchi**.
2. Fondations pures (T005 à T010).
3. **MVP = US1** (T011 à T016) : essayable seule.
4. US2, US3, US4 dans l'ordre ; tests ciblés à chaque étape.
5. Mutations, documents, **une** passe complète, copie isolée, relecture du diff, **arrêt**.
