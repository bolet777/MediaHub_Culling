# Tasks : Recette d’image v2

**Input** : [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/](contracts/), [measures.md](measures.md)

**Statut slice** : **Clôturée avec réserves (2026-12-09)** — M6 + B2 rejoués ; T012 essai manuel **à faire par l’utilisateur** ([verification.md](verification.md)).

**Format** : `[ID] [P?] [Story] Description — Exigences — Preuve`

## PORTE — Mesures M1–M5 (obligatoire avant Phase 2)

- [x] **T000** [P] Exécuter `ImageRecipeV2MeasuresOptInTests` en **Release** ; publier [measures.md](measures.md) — SC-002, SC-003, SC-004 — rapport `.build/image-recipe-v2-measures-release.log`
- [x] **T001** **PORTE** Valider avec Cyril : figer `thumb512-transform` + seuil invariance min **0,97** mesuré vs **0,99** cible ; confirmer que M1 prouve goulet **colorToRGB+resize** (pas Core ML) — research.md §0 et §8 (photo `IMG_E0743.JPG`, tag 6, brut 0,9687, pas un défaut de tag)

---

## Phase 1 : Setup

- [x] **T002** [P] Documenter commande mesures dans [quickstart.md](quickstart.md) §1 — FR-010 — commande déjà présente ; phrase « sans variables, test sauté / doubles »
- [x] **T003** [P] Ajouter NOTICE / mention recette v2 si libellé utilisateur visible — FR-005 — `Resources/NOTICE-SemanticIndexing.txt` (bicubique v2 ; l’interface dit « recette »)

---

## Phase 2 : Fondation espace v2

- [x] **T004** Déclarer `SemanticVectorSpace.msiglipImageFP16V2` — FR-002 — `SemanticVectorSpace+ImageV2.swift` ; `testV2IdentityMatchesTheContract` passé
- [x] **T005** Persister espace v2 à l’ouverture index ; `activeVectorSpaceID` = v2 — FR-004 — `testOpenExistingV1FileWithActiveV2KeepsTheRow` passé
- [x] **T006** [US3] Règle serve : refus vecteur v1 quand actif v2 — FR-004, SC-005 — `testV1VectorIsNotServedWhenV2IsActive` passé

---

## Phase 3 : US1 — Prétraitement v2 (P1)

**Goal** : Orientation + pipeline validé par M4.

- [x] **T007** [US1] Implémenter prétraitement v2 (`MSigLIPImagePreprocessorV2.swift`, contrat [pretraitement-image-v2.md](contracts/pretraitement-image-v2.md)) — FR-001, FR-003, FR-009
- [x] **T008** [US1] Brancher `CoreMLSemanticImageEncoder.encode` sur recette v2 ; `encodeHistoricalPillowV1` réservé aux tests de référence — FR-003
- [x] **T009** [P] [US1] Tests invariance EXIF synthétiques `ImageRecipeV2OrientationTests` — SC-001 — `testSyntheticEXIFOrientationInvarianceMeetsThreshold` passé (PNG, médiane et minimum)
- [x] **T010** [P] [US1] Golden cosinus orientation 1 vs v1 sur fixtures — SC-002 — `testOrientation1GoldenMatchesHistoricalRecipeOnSmallFixture` passé (≥ 0,995, seuil non abaissé)

---

## Phase 4 : US2 — Performance (P1)

**Goal** : Débit Release conforme budget **proposé** measures.md.

- [x] **T011** [US2] Parallélisme encodage (2–4 workers) si validé M3 — research §5 — `SemanticIndexerParallelTests` + opt-in `SemanticIndexerProductionThroughputOptInTests`
- [ ] **T012** [US2] Essai manuel Release in-app ([checklists/essai-manuel.md](checklists/essai-manuel.md) §4) — SC-004 — **utilisateur**

---

## Phase 5 : US3 — Réanalyse et paquet (P1)

- [x] **T013** [US3] Manifeste texte `pairedImageVectorSpaceID` v2 ; `SemanticTextBundle.load` — FR-007 — `testV1ImageCouplingRefusedWhenActiveSpaceIsV2` passé
- [x] **T014** [US3] Mettre à jour `specs/042-recherche-par-contenu/outils/ajouter-manifeste-texte.py` — FR-007 — manifeste v2 écrit sur copie ; SHA-256 image inchangé `e1550aac…`
- [x] **T015** [US3] `SemanticModelStore` : refus paquet paired v1 — `testStoreRefusesV1PairedPackageBeforeCoreML` passé (essai Core ML à 0)
- [x] **T016** [US3] Compteurs UI legacy + couverture v2 — FR-005, FR-006 — `testLegacyV1CountsAsOldRecipeAndKeepsTheSum` et `testLegacyVectorsDoNotStartAnalysis` passés
- [x] **T017** [US3] Textes [contracts/interface-reanalyse.md](contracts/interface-reanalyse.md) — SC-006 — `testDetailsAndHeaderNameTheOldRecipeAndKeepTheSum` et `testReimportMessageUsesPlainWords` passés

---

## Phase 6 : US4 — Qualité classement (P2)

- [x] **T018** [US4] Rejouer M5 en test non opt-in sur corpus synthétique réduit — `ImageRecipeV2QueryRankingStabilityTests` (référence M5 = opt-in 9,1/10)

---

## Phase 7 : Polish

- [x] **T019** [P] [verification.md](verification.md) matrice FR/SC
- [x] **T020** [P] Mettre à jour `tests/README.md` suites 043

---

## Dépendances

```text
T000 → T001 (PORTE) → T004–T008 → T011–T018 → T019
T013–T015 peut suivre T004 en parallèle
```

## MVP

Phases 2 + 3 + T006 + T016 : espace v2 encodable, v1 non servi, message réanalyse visible.