# Tasks : Recherche par contenu dans l’interface

**Input** : [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/](contracts/)

**Statut slice** : **Clôture documentaire 2026-12-09** (T036, T039, T040, T046–T047) ; **réserves** — pas commit dans cette passe. Fonctionnellement en place (FR-022 HEIC). Essai manuel T034 **non fait**.

**Format** : `- [ ] Txxx [P?] [USn?] Description avec chemin — Exigences — Preuve`. `[P]` = parallélisable (fichiers distincts, sans dépendance).

**Règles de la slice** : aucune modification de `FilterCriteria`, de `catalog.sqlite`, du schéma `ai_`, du manifeste d’image de la 041 ni de `Scripts/`. Aucun poids dans Git. Aucun réseau. Tests avec doubles ; vrai paquet **opt-in** seulement. Avant de modifier `recomputeDisplayedPhotos()`, les tests de caractérisation (T018) doivent passer **inchangés** avant et après.

**Numéros figés par la spec** : **T008** = porte du tokenizer ; **T009** = repli (conditionnel).

---

## Phase 1 : Fondation (Setup)

- [x] **T001** Artefacts de spécification : `spec.md`, `research.md`, `data-model.md`, `contracts/*`, `plan.md`, `quickstart.md`, `checklists/*`, `tasks.md` — toutes FR — relecture croisée
- [x] **T002** [P] Types et constantes `Sources/CullingCore/SemanticSearchTypes.swift` : `SearchCut.limit = 200`, `SearchCorpusLimit.rows = 130_000`, `IneligibleReason`, `CoverageReport` (invariant `E + Σ = T`), `ContentQuery`, `ContentSearchState` — FR-005, FR-006, FR-014, FR-019 — `SemanticSearchTypesTests` : 5 tests, 0 échec
- [x] **T003** [P] Mettre à jour `NOTICE` : tour de texte du même modèle, tokenizer, aucun poids dans le dépôt — FR-011 — `Resources/NOTICE-SemanticIndexing.txt` relu ; présence dans le `.app` **non constatée** (inchangé)
- [x] **T004** [P] Références du tokenizer `specs/042-recherche-par-contenu/fixtures/tokenizer-golden.json` (219 cas FR/EN, 60 Ko) et `fixtures/README.md` — régénération via `preparer-references-tokenizer.py` — `MSigLIPTokenizerGoldenTests.testGoldenFixtureShape`

---

## Phase 2 : Fondation bloquante (avant toute story)

### Tokenizer

- [x] **T005** `Sources/CullingMedia/MSigLIPTokenizer.swift` (+ repli T009 `swift-transformers` pour le vocabulaire réel) — FR-020 — pad/troncature 64, retrait `/ < >`
- [x] **T006** [P] `Tests/CullingMediaTests/MSigLIPTokenizerEngineTests.swift` — 8 tests, 0 échec — V-01
- [x] **T007** [P] `Tests/CullingMediaTests/MSigLIPTokenizerGoldenTests.swift` — 219 cas + corpus opt-in — V-02
- [x] **T008** **PORTE** : **passe** (0 écart) — journal `research.md` R3
- [x] **T009** Repli `swift-transformers` 1.4.0 (`Package.swift`, `CullingMedia` seulement) — `swift build` OK ; `plan.md` § Complexity Tracking

### Tour de texte et import

- [x] **T010** [P] `Sources/CullingMedia/SemanticTextBundle.swift` : manifeste `msiglip-text-fp16-bundle-manifest.json`, couplage (`pairedImageVectorSpaceID`, révision, dimension, normalisation), précision fp16, empreintes de tous les artefacts, confinement des chemins, E/S attendues — FR-010, FR-011 — `SemanticTextBundleTests` : **7 tests, 0 échec** (2026-12-09, filtre Phase 2)
- [x] **T011** [P] `Sources/CullingMedia/SemanticTextEncoding.swift` (protocole `encode(ids:) async throws -> [Float]`, vérification norme 1 ± 10⁻³, dimension 768) et `MockSemanticTextEncoder` — FR-018, FR-021 — `SemanticTextEncodingTests` : **2 tests, 0 échec**
- [x] **T012** `Sources/CullingMedia/CoreMLSemanticTextEncoder.swift` : `cpuOnly`, une requête à la fois, chargement à la première requête, déchargement après 300 s d’inactivité (horloge injectée), libération au retrait, sortie `embedding_normalise` ou `embedding` — FR-019 — `SemanticTextEncoderLifecycleTests` (V-26) : **3 tests, 0 échec** (double + `releaseResources` sans crash sur paquet synthétique) ; vrai Core ML : **non exécuté** (T033)
- [x] **T013** [P] Contrôle de fidélité `SemanticTextSelfCheck` : 3 phrases du manifeste, cosinus ≥ 0,99 avec les vecteurs attendus — FR-010 — `SemanticTextSelfCheckTests` : **3 tests, 0 échec**
- [x] **T014** `Sources/CullingMedia/SemanticModelStore.swift` : import en 10 étapes de [contracts/modele-texte.md](contracts/modele-texte.md), copie dans `.staging-<uuid>/`, re-vérification des empreintes après copie, essai de chargement, promotion atomique, annulation, nettoyage au lancement, retrait ; **l’état précédent reste intact en cas de refus** — FR-010, FR-011 — `SemanticModelStoreTests` : **6 tests, 0 échec**

### Corpus et classement

- [x] **T015** `Sources/CullingCore/SemanticSearchCorpus.swift` : lecture par pages de 4096 de `ai_embedding` (`state = valid`), matrice FP16 résidente, jeton `(vectorSpaceID, encodingEpoch, validCount, maxUpdatedAt)`, plafond 130 000 — FR-005, FR-019 — `SemanticSearchCorpusTests` : **3 tests, 0 échec** dont `testEquivalenceWithServedEmbeddingRecordOnMixedSet`
- [x] **T016** [P] `Sources/CullingMedia/ExactScan.swift` : blocs de 4096 lignes, `vImageConvert_Planar16FtoPlanarF`, `cblas_sgemv`, tas borné, départage par chemin — FR-006 — `ExactScanTests` : **4 tests, 0 échec** (référence scalaire = même pipeline `vImage` + `cblas_sgemv` que la prod, tolérance 5·10⁻⁴)
- [x] **T017** `Sources/CullingMedia/ContentRanking.swift` : éligibilité des **entrées présentées**, classement, coupe à 200, `CoverageReport`, cinq situations de couple — FR-004, FR-005, FR-006 — `ContentRankingTests` (2), `ContentRankingCoupleTests` (3), `ContentRankingStalenessTests` (3) : **8 tests, 0 échec**

**Point de contrôle** : fin de la Phase 2 → tout le cœur se teste **sans interface** avec des doubles.

---

## Phase 3 : US1 — Décrire et obtenir une grille classée (P1) 🎯 MVP

**Objectif** : en mode Contenu, valider une description et voir la grille classée dans la vue courante, avec les filtres.

- [x] **T018** [US1] **Caractérisation avant modification** : `Tests/MediaHubCullingTests/ContentSearchCharacterizationTests.swift` fige le comportement actuel de `recomputeDisplayedPhotos()` (vue, filtres, tri, entrées, sélection) — FR-004, FR-009 — **preuve** : `ContentSearchCharacterizationTests` 6/6 (`swift test --filter ContentSearch|ExactScan|ContentRanking`, 2026-12-09)
- [x] **T019** [US1] `Sources/MediaHubCulling/ContentSearchController.swift` : `@MainActor`, génération monotone, tâche annulable, tokenisation puis encodage puis balayage hors fil principal, vecteur de requête mis en cache, publication gardée — FR-018 — **preuve** : `ContentSearchControllerTests` 4/4 (V-16)
- [x] **T020** [US1] Branchement dans `recomputeDisplayedPhotos()` (`MediaHubCullingApp.swift`, pas de fichier `AppModel+ContentSearch` séparé — accès `private`) : vue, filtres, entrées, puis classement ; changement de vue ou de filtre = même vecteur, aucun réencodage ; **sans** modifier `FilterCriteria` — FR-003, FR-004, FR-008 — **preuve** : `ContentSearchModelTests` 3/3 (V-17) + T018 inchangé 6/6
- [x] **T021** [P] [US1] `Sources/MediaHubCulling/ContentSearchText.swift` : tous les textes (invites, en-tête, panneaux, limites, accessibilité) — FR-007, FR-012 — **preuve** : `ContentSearchTextTests` 3/3 (V-21)
- [x] **T022** [US1] Champ à deux modes et pastille dans `FilterBar.swift` : « Nom | Contenu », Nom par défaut, Entrée valide, Échap conserve, pastille « Contenu : … », garde clavier du champ — FR-001, FR-002, FR-003 — **preuve** : `ContentSearchModeTests` 7/7 + `FilterBarModelTests` inchangé 21/21 ; `swift test --filter ContentSearch|FilterBar|ExactScan|ContentRanking|Browse` (2026-12-09)
- [x] **T023** [US1] Entrée « Proximité » dans « Trier », `sortOrder` de session, `librarySortDirection` **jamais écrit** — FR-009 — **preuve** : `ContentSearchModelTests.testProximitySortNeverWritesLibrarySortDirection` + `ContentSearchModeTests.testSortMenuIncludesProximityOnlyWhileActive` ; mutation M5 (T032)
- [x] **T024** [US1] En-tête du résultat (couverture, non analysées, tronquée, « Préparation du modèle… ») et note « Ce que la recherche par contenu ne fait pas » — FR-014, FR-020 — **preuve** : `ContentSearchLayoutTests` 1/1 à 1 020 × 640 (V-20)
- [x] **T025** [US1] Comportement de la grille classée : flèches bornées, `P R X U`, avance bornée, ⌘A, glisser, aperçu — FR-015 — **preuve** : `ContentSearchGridTests` 8/8 (V-19) : offre de glissement sur le classement ; vue agrandie sur le classement (hors dépôt collection réel ; voir `validation.md` V-19)

**Point de contrôle** : US1 testable avec un encodeur de texte **double** et un corpus synthétique.

---

## Phase 4 : US2 — Fournir le modèle, sans réseau (P1)

- [x] **T026** [US2] Disponibilité du modèle dans `AppModel` : `absent / importing / invalid / ready / damaged`, relue au lancement ; état du panneau — FR-010, FR-012 — **preuve** : `ContentSearchModelAvailabilityTests` 4/4 ; `SemanticModelLaunch.swift`, `AppModel+ContentSearchModel.swift`
- [x] **T027** [US2] Panneau d’état, import par sélecteur de dossier (`NSOpenPanel`), progression, annulation, refus en mots simples, ligne « Recherche par contenu » dans Réglages avec retrait confirmé — FR-010, FR-012 — **preuve** : `ContentSearchLayoutTests` (+2) ; `ContentSearchStatePanel.swift`, `ContentSearchSettingsRow.swift` ; Analyser désactivé (Phase 5) ; essai manuel T034 **non fait**
- [x] **T028** [P] [US2] `Tests/ContentSearchNoNetworkSourceTests.swift` : aucune occurrence de `URLSession`, `NWConnection`, `NWPathMonitor`, `URLRequest` dans les sources ajoutées ; entitlements inchangés — FR-011 — **preuve** : `ContentSearchNoNetworkSourceTests` 2/2 (V-08)

---

## Phase 5 : US3 — Lancer l’analyse, rafraîchir (P1)

- [x] **T029** [US3] Bouton « Analyser le contenu des photos de cette bibliothèque » → `startSemanticIndexing()` ; progression ; « Annuler l’analyse » → `cancelSemanticIndexing()` ; **aucun** démarrage automatique ; recherche possible dès les premiers vecteurs — FR-013 — **preuve** : `ContentSearchAnalysisTests` 4/4 (V-24) ; `AppModel+ContentSearchAnalysis.swift`, `ContentSearchStatePanel.swift`
- [x] **T030** [US3] Résultat **figé** ; mention « n photos analysées depuis · Actualiser » ; « Actualiser » rejoue le classement ; sélection inchangée ; changement de bibliothèque arrête la recherche — FR-008 — **preuve** : `ContentSearchRefreshTests` 2/2 (V-25) ; jeton figé + `FilterBar` « Actualiser »

---

## Phase 6 : US4 et US5 — Honnêteté et grille ordinaire (P2)

- [x] **T031** [US4] Panneau « Détails » des non-analysées (raisons comptées) et ligne d’inspecteur « Proximité calculée sur le JPEG » pour un couple regroupé — FR-005, FR-014 — **preuve** : `ContentRankingCoupleTests` (+3 : filtre DNG seul, JPEG indisponible, DNG ne copie pas le JPEG ; 6/6) ; `ContentSearchDetailsFormattingTests` (1/1, somme E+Σ) ; `ContentSearchInspectorLineTests` (2/2) ; `ContentSearchLayoutTests/testDetailsRowsAlignWithCoverage` ; correctif `SemanticIndex.servedEmbeddingRecord` sert aussi `.unavailable` (défaut prouvé par le test couple indisponible)
- [x] **T032** [US5] « Collection intelligente… » indisponible pendant la recherche (V-22) ; `ContentSearchNoWriteTests` (V-23) ; mutations **M1–M5** sur copie jetable, SHA-256 arbre de travail `b0b1a04b…5220f` avant/après identique — **preuve** : `ContentSearchModelTests/testSmartCollectionUnavailableDuringContentSearch`, `testFilteredPhotoExcludedFromContentRanking` (M1) ; `ContentSearchNoWriteTests/testSearchRefreshAndChipRemovalLeavePhotosAndCatalogUnchanged` ; mutations : **M1** → `testFilteredPhotoExcludedFromContentRanking` ; **M2** → `ContentRankingStalenessTests/testStaleBindingAfterFileReplacement` ; **M3** → `ContentRankingCoupleTests/testSeparatedDNGNeverCopiesJPEGRank` ; **M4** → `ContentSearchControllerTests/testSameGenerationDoesNotReplaceNewerPublishedRanking` (+ garde `generation > publishedGeneration`) ; **M5** → `ContentSearchModelTests/testSubmitContentSearchDoesNotWriteLibrarySortDirection` (mutation `setSortDirection` dans `submitContentSearchFromField`) — FR-004, FR-005, FR-009, FR-016, FR-017, FR-018

---

## Phase 7 : US6 — Qualification sur modèle réel (P3, hors suite par défaut)

- [x] **T033** [US6] `Tests/CullingMediaTests/ContentSearchRealModelOptInTests.swift` (sauté sans `MEDIAHUB_SEMANTIC_MODEL_ROOT` et `MEDIAHUB_SEMANTIC_CORPUS_IMAGES`) : tokenizer + encodeur de texte réel + 32 images ; rangs conformes à la référence Python ; chargement et déchargement du modèle — V-18, FR-021 — **preuve** : opt-in vert le 2026-12-09 (`MEDIAHUB_SEMANTIC_MODEL_ROOT=.build/culling-042-paquet-demo`, corpus étape-1)
- [ ] **T034** [US6] Essai manuel sur dossier de laboratoire : [checklists/recherche.md](checklists/recherche.md) — **non réalisé** ; consigné dans [verification.md](verification.md) § (c)
- [x] **T035** [P] Script de paquet `specs/042-recherche-par-contenu/outils/ajouter-manifeste-texte.py` (ne touche pas à `Scripts/`) : produit le manifeste de texte, les trois phrases de contrôle et les empreintes à partir du paquet du POC ; documenté dans [quickstart.md](quickstart.md) § B — FR-010 — **preuve** : exécution sur copie `.build/culling-042-paquet-demo` (manifeste image inchangé, SHA `e1550aac…`) ; `SemanticTextPackageImportOptInTests/testTextBundleAndSelfCheckOptIn` vert avec `MEDIAHUB_SEMANTIC_MODEL_ROOT` pointant sur ce paquet
- [x] **T036** `specs/042-recherche-par-contenu/measures.md` : NFR-001 à NFR-006 — **preuve** : [measures.md](measures.md) (2026-12-09) ; Mac 8 Gio **non mesuré** ; banc T041 non exécuté en clôture

---

## Phase 8 : Clôture

- [x] **T037** [P] `tests/README.md` : lignes pour chaque nouvelle suite ; `docs/README.md` si une ligne change — **preuve** : lignes 042 ajoutées dans `tests/README.md` ; `docs/README.md` inchangé (aucune ligne 042 requise)
- [x] **T038** [P] Mettre à jour `specs/README.md` (ligne 42), `docs/05-recherche-semantique/07-slices-possibles.md` (ligne 1b), `docs/05-recherche-semantique/README.md` — **preuve** : relecture après diff minimal (Phases 1–6 slice 042 implémentées, tests ciblés verts au 2026-12-09)
- [x] **T039** `swift build` + `swift test` complet — **preuve** : `.build/semantic-slice042-full-build.log` (EXIT 0) ; `.build/semantic-slice042-full-tests.log` — **2149** exécutés, **73** ignorés, **0** échec (MediaHub **963** +17 skip ; CullingMedia **715** +56 skip ; CullingCore **471**) ; 2026-12-09
- [x] **T040** `verification.md` — **preuve** : [verification.md](verification.md) (2026-12-09)

### Phase 9 : Performance recherche active + analyse (slice 042 bis)

- [x] **T041** Banc opt-in `MEDIAHUB_SEMANTIC_SCALE_BENCH=1` : catalogue 81 000 photos, vecteurs 3k/20k/81k — mesures corpus, classement, jeton — `ContentSearchScaleBenchTests` — NFR-001, NFR-006
- [x] **T042** Cache `ContentSearchCorpusCache` + jeton throttlé + reclassement sans reconstruction — `ContentSearchCorpusCacheTests` — FR-018, FR-019, R4, R7
- [x] **T043** En-tête résultat : ligne couverture non tronquée à 1 020×640 — `ContentSearchHeaderLayoutTests` — FR-014
- [x] **T044** Trace debug `ContentSearchDebugTrace` + QoS `.utility` sur encodage image — `SemanticIndexer` — NFR-006

### Phase 10 : Limites + diagnostic bibliothèque réelle (slice 042 ter)

- [x] **T045** Défaut « Limites » : feuille au lieu du `DisclosureGroup` inline ; retrait du `fixedSize` vertical sur la ligne de couverture ; `ContentSearchLimitsLayoutTests` (caractérisation + géométrie) ; `ContentSearchHeaderLayoutTests` géométrie T043 — **preuve** : `swift test --filter 'ContentSearchLimitsLayoutTests|ContentSearchHeaderLayoutTests'` vert (2026-12-09)
- [ ] **T046** Diagnostic opt-in — **partiel** : défaut Python POC corrigé ; SAMPLE=24 exécuté (7,86 s/photo) mais échantillon **HEIC-majoritaire** ; B2 **sans paire** (PIL + HEIC) ; comparatif orientation **non chiffré**
- [x] **T047** `tests/README.md` mis à jour (défaut `MEDIAHUB_POC_PYTHON`, script `.mlpackage`) ; rapports `.build/mediahub-real-library-*.txt`

### Phase 11 : HEIC dans l’analyse de contenu (extension 042)

- [x] **T048** Spécification FR-022, critère SC-10, réserve orientation ; `research.md`, `plan.md`, `07-slices-possibles.md` ligne 3 — FR-022
- [x] **T049** `SemanticImageEncodingFormats` : HEIC/HEIF admis ; `SemanticIndexer` remet en jeu `unsupported` `encoder-refuses-heic|heif` — FR-022, SC-10
- [x] **T050** `SemanticHEICEncodingTests` : encodage synthétique, casse, corrompu, ancien `unsupported`, DNG+HEIC non regroupé, compteurs `E+Σ=T` — FR-022, FR-005, FR-014
- [x] **T051** `SemanticModelEncoderTests` : format refusé stable sur **GIF** (plus HEIC) — alignement FR-022
- [x] **T052** Diagnostic opt-in HEIC `MEDIAHUB_REAL_LIBRARY_HEIC_SAMPLE` (défaut 64) : réussite 100 % (64/64), ~8,82 s/photo, cosinus moyen 0,541, orientation (31 cosinus brut/redressé, 29 sous 0,95) ; rapport `.build/mediahub-real-library-heic-diagnostic-report.txt` ; Python non faite (venv etape-2 absent)
- [x] **T053** Empreinte SHA-256 manifeste image 041 inchangée après T049 — `e1550aacc87b31798a70a557e03e0c6169c2294afd8169eb40307c0d591102dd` (identique à la référence T035)
- [x] **T054** `tests/README.md` : lignes T048–T052

---

## Dépendances et ordre

```text
T001 ─ T002, T003, T004 [P]
T004 ─ T007 ─ T008 (porte) ─┬─ (T009 si échec)
T005 ─ T006, T007            │
T008 passée ────────────────┴─ T010..T017 (T010, T011, T013, T016 en parallèle)
T010 ─ T014 ; T011 ─ T012 ; T015 + T016 ─ T017
T017 ─ T019 ─ T020 ; T018 avant T020 ; T021, T022 parallèles ; T022 ─ T023 ─ T024 ─ T025
T026 ─ T027 ; T029 ─ T030 ; T020 ─ T031 ─ T032
T012 + T035 ─ T033 ─ T034 ─ T036 ─ T037..T040
```

- **Parallèle possible** : T002, T003, T004 ; T006 et T007 ; T010, T011, T013, T016 ; T021 et T022 ; T028 ; T035 ; T037 et T038.
- **MVP** : Phases 1 à 3 avec doubles. Livrable seul : inutilisable par un utilisateur sans import (US2), donc **pas** de clôture avant les Phases 4 et 5.
- **Ne pas commencer la Phase 3 avant T008** : si la porte échoue, T009 change la structure de `CullingMedia`.
