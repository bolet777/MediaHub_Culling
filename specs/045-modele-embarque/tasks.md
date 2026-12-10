# Tasks : 045 — modèle embarqué

**Input** : [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/](contracts/)

**Tests** : exigés sauf mention ; opt-in pour paquet réel / mesures temps.

## Format

`- [ ] Txxx [P?] [USn] Description avec chemin fichier`

---

## Phase 1 — Setup

- [x] T001 [P] Ajouter `.vendor/semantic-msiglip-paquet-v2/` (ou `.vendor/`) à `.gitignore` — FR-003
- [x] T002 Documenter préparation paquet dans `specs/045-modele-embarque/quickstart.md` § A (relecture après embed) — FR-003
- [x] T003 [P] Écrire `Scripts/embed-semantic-model.sh` selon [contracts/build-embed.md](contracts/build-embed.md) : resolve source `data-model.md` `EmbeddedSemanticPackage` / variable `MEDIAHUB_SEMANTIC_MODEL_SOURCE`, double SHA, `SemanticModelBundle.integrity.json` — FR-002, FR-006

## Phase 2 — Fondation (bloquant)

- [x] T004 Intégrer appel `Scripts/embed-semantic-model.sh` dans `Scripts/run-app.sh` avant `codesign` (staging `Contents/Resources/SemanticModelBundle/`) — FR-002
- [x] T005 Intégrer le même appel dans `Scripts/install-app.sh` avant `codesign` — FR-002
- [x] T006 `Tests/CullingMediaTests/EmbedSemanticModelScriptTests.swift` : source absente → échec ; présence hook dans sources run-app/install ; pas de régression `RunAppScriptTests` / `InstallAppScriptTests` — FR-002, NFR-003
- [x] T007 `Sources/CullingMedia/EmbeddedSemanticPackageGuard.swift` + cache `semantic-integrity-cache.json` (`data-model.md` `SemanticIntegrityCache`) — stratégie [research.md](research.md) §4, FR-006
- [x] T008 Étendre `Sources/CullingMedia/SemanticModelBundle.swift` (`SemanticModelBundleLocator`) : `embeddedBundleRootURL()`, résolution [contracts/resolution-paquet.md](contracts/resolution-paquet.md) — FR-004
- [x] T009 Adapter `Sources/CullingMedia/SemanticModelLaunch.swift` : ordre dev → import → embarqué ; intégrer guard — FR-004, FR-005
- [x] T010 Adapter `Sources/CullingMedia/SemanticIndexingServices.swift` : production utilise racine résolue (plus `productionUnconfigured` seul si embarqué présent) — FR-004, [US1]
- [x] T011 Brancher résolution au démarrage dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` / `AppModel+ContentSearchModel.swift` — [US1]

## Phase 3 — User Story 1 (P1) : prêt sans import

- [x] T012 [US1] UI Contenu : retirer « Importer un modèle… » du chemin nominal ; états `ContentSearchModelAvailability` quand embarqué prêt — `Sources/MediaHubCulling/AppModel+ContentSearchModel.swift`, vues associées — FR-008
- [x] T013 [US1] `Tests/MediaHubCullingTests/ContentSearchModelAvailabilityTests.swift` : hôte mock avec racine injectée → `ready` sans `SemanticModel/` — FR-010, [US1]
- [x] T014 [US1] `Tests/MediaHubCullingTests/ContentSearchAnalysisTests.swift` : ajuster attentes « pas d'import au démarrage » si nécessaire — FR-008

## Phase 4 — User Story 3 (P1) : migration

- [x] T015 [US3] Implémenter règles [contracts/migration.md](contracts/migration.md) dans le chemin launch (comparaison `packageID` import vs embarqué) — FR-007
- [x] T016 [US3] `Tests/CullingCoreTests/EmbeddedSemanticMigrationTests.swift` (nouveau) : vecteurs v2 + même `packageID` → servis ; import v1 → `reimportRequired` — FR-007, [US3]

## Phase 5 — User Story 4 (P2) : remplacement avancé

- [x] T017 [US4] Réglages : « Remplacer le modèle… » (flux 042) + « Rétablir le modèle fourni avec l'application » — UI + `AppModel+ContentSearchModel.swift` — FR-008, Q1
- [x] T018 [US4] `Tests/CullingMediaTests/SemanticModelStoreTests.swift` ou tests modèle : import puis rétablissement → source embarquée active — [US4]

## Phase 6 — User Story 2 / 5 — build & intégrité

- [x] T019 [US2] Outil SHA partagé (shell ou Swift CLI dans `Scripts/` ou `Sources/`) réutilisable par embed et tests — FR-002
- [x] T020 [US5] `Tests/CullingMediaTests/EmbeddedSemanticPackageGuardTests.swift` : fixture mini-paquet `Tests/Support/` — cache hit/miss — FR-006, [US5]
- [x] T021 [P] Test opt-in mesures : `EmbeddedSemanticPackageMeasuresOptInTests.swift` (sauté sans env) — remplir [measures.md](measures.md) M2–M5 — NFR-001

## Phase 7 — Licence & NOTICE

- [x] T022 Mettre à jour `Resources/NOTICE-SemanticIndexing.txt` : embarquage, révision 8952a4e, redistribution (sous réserve **BLOQUANT-L1/L2**) — FR-009
- [x] T023 [P] Si BLOQUANT-L2 clos : ajouter texte licence Apache-2.0 (ou fichier dédié `Resources/`) + lien Réglages — FR-009

## Phase 8 — Polish & mesures

- [x] T024 Exécuter Release install ; remplir [measures.md](measures.md) M1–M6 — NFR-001, SC-005
- [x] T025 [P] `specs/045-modele-embarque/verification.md` : scénarios quickstart + réserves L1/L2 — clôture future
- [x] T026 [P] Mettre à jour `docs/05-recherche-semantique/07-slices-possibles.md` statut 045 (après implémentation)

---

## Dépendances

```text
T001–T003 → T004–T005 → T007–T011 → US1 (T012–T014) / US3 (T015–T016) / US4 (T017–T018)
T007 → T020 ; T004–T005 → T024
```

## MVP

T001–T011 + T012–T014 : build embed + résolution + UI sans import.

## Parallèle

T001, T002, T003, T022, T023 peuvent avancer en parallèle après T003 décrit l'interface embed.