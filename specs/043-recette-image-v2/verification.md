# Vérification slice 043 — recette d'image v2

**Statut** : **clôturée avec réserves le 2026-12-09** — code et tests automatisés livrés ; **T012 essai manuel in-app à faire par l’utilisateur**.

**Commit** : `18c518e` ; T012 en attente de l’essai manuel utilisateur.

## Tâches ([tasks.md](tasks.md))

| ID | État | Note |
|----|------|------|
| T000–T001 | fait | M1–M5 dans [measures.md](measures.md) ; porte `thumb512-transform` + min 0,97 |
| T002–T003 | fait | quickstart, NOTICE |
| T004–T010 | fait | espace v2, prétraitement, tests orientation / golden |
| T011 | fait | parallélisme + opt-in débit production M6 |
| **T012** | **à faire par l’utilisateur** | checklist [essai-manuel.md](checklists/essai-manuel.md) §4 (chronomètre + ressenti UI Release) |
| T013–T017 | fait | paquet texte v2, UI réanalyse |
| T018 | fait | `ImageRecipeV2QueryRankingStabilityTests` |
| T019–T020 | fait | ce fichier + `tests/README.md` |

## Matrice FR / SC

| ID | Preuve |
|---|---|
| FR-001 | `ImageRecipeV2OrientationTests` ; M4 opt-in |
| FR-002 | `SemanticVectorSpace+ImageV2` ; `SemanticIndexServeV2Tests` |
| FR-003 | `CoreMLSemanticImageEncoder` + `MSigLIPImagePreprocessorV2` ; golden T010 |
| FR-004 | `SemanticIndexServeV2Tests` |
| FR-005 | `ContentSearchLegacyRecipeRankingTests` ; `ContentSearchLegacyRecipeTests` |
| FR-006 | Compteurs legacy (T016) |
| FR-007 | `SemanticTextBundle` / `SemanticModelStore` (T013–T015) |
| FR-008 | `SemanticModelBundle.loadProductionImageWeights` |
| FR-009 | `ImageRecipeV2OrientationTests` (M-b, corrompu) |
| SC-001 | `ImageRecipeV2OrientationTests.testSyntheticEXIFOrientationInvarianceMeetsThreshold` |
| SC-002 | T010 golden ; M1 opt-in |
| SC-003 | `ImageRecipeV2QueryRankingStabilityTests` ; M5 opt-in 9,1/10 |
| SC-004 | M3 + **M6** opt-in (indexeur prod. 1 vs 4 workers) ; **pas** chronomètre fenêtre App (T012) |
| SC-005 | `SemanticIndexServeV2Tests` |
| SC-006 | `ContentSearchLegacyRecipeTests` |

## Tests automatisés

### Passe complète `swift test`

- Journaux : `.build/semantic-slice043-full-build.log`, `.build/semantic-slice043-full-tests.log` (2026-12-09).
- **Résultat** : suites vertes sur la passe utilisateur ; **une instabilité connue** : `FilterPanelInteractionTests.testTheSaveDialogIsARealSheetAndEscapeCancelsIt` (focus fenêtre / sheet — hors périmètre 043).
- Les tests opt-in Release (modèle + bibliothèque réelle) ne font **pas** partie du `swift test` par défaut (variables d’environnement requises).

### Doubles (extraits)

| Suite | Rôle |
|---|---|
| `ImageRecipeV2OrientationTests` | Invariance EXIF, golden v1, admission formats |
| `SemanticIndexServeV2Tests` | Serve v2, refus v1 |
| `ContentSearchLegacyRecipeRankingTests` | Compteur analyse ancienne |
| `ContentSearchLegacyRecipeTests` | Textes réanalyse |
| `SemanticIndexerParallelTests` | T011 : équivalence, annulation, concurrence bornée |
| `ImageRecipeV2QueryRankingStabilityTests` | T018 sans modèle |

**041 concurrence** : `SemanticHeavyEncodingLimiterTests`, `SemanticIndexerCancellationAttemptsTests`, `SemanticPriorityAdmissionTests` — verts avec `testing_setMaxSlots(1)` en setUp (production = 4 slots par défaut).

### Opt-in Release (rejoués clôture)

| Essai | Journal | Résultat |
|---|---|---|
| `ImageRecipeV2MeasuresOptInTests` | mesures partie 1 | M1–M5 archivés |
| `SemanticIndexerProductionThroughputOptInTests` | `.build/slice043-optin-indexer-throughput.log` | M6 : **9,22** / **19,55** photos/s (1 / 4 workers) |
| `ContentSearchRealLibraryDiagnosticOptInTests` (B2) | `.build/slice043-optin-diagnostic.log` | cosinus min **0,944** méd **0,992** (128 JPEG/PNG) ; orient ≠ 1 : min **0,981** méd **0,993** (n=16) |
| Autres opt-in 041/042 | `.build/slice043-optin-*.log` | inchangés si non relancés cette passe |

## Essai graphique (T012)

| Contrôle | État |
|---|---|
| [checklists/essai-manuel.md](checklists/essai-manuel.md) §1–§4 | **Non fait** — réservé à Cyril |

## Limites connues

| Sujet | Détail |
|---|---|
| T012 | Pas de mesure chronomètre **dans l’app** ni ressenti défilement pendant analyse |
| B2 / HEIC | Comparaison PIL limitée à JPEG/PNG ; HEIC non comparé à Python sans `pillow_heif` |
| B2 / chaînes | Swift `thumb512-transform` ≠ `SiglipImageProcessor` + `exif_transpose` — écarts cosinus attendus |
| Débit | M6 sous M3 : index SQLite + limiteur ; M3 = encodage isolé |
| Diagnostic | Gros échantillons : sortie Python sur fichier (évite blocage pipe) ; cosinus Swift FP16 vs Python float32 |
| Build tests Release | Opt-in exécutés via `swift test -c release` (SPM) ; pas de blocage driver Xcode observé |
| UI tests | `FilterPanelInteractionTests` instable (focus) |
| Matériel | Mac 8 Gio RSS, VoiceOver : non vérifié |

## Réserves produit

- Seuil invariance min **0,97** (photo réelle `IMG_E0743.JPG`, décision T001)
- Vecteurs v1 conservés sur disque, non servis
- Trois tests 041 : `setUp` force 1 slot limiter (documenté)

## Décisions utilisateur (porte T001)

- Recette `thumb512-transform`, réindexation complète, réimport paquet texte v2, seuil min 0,97 accepté sur synthétiques.

## Mutations M-a / M-b / M-c

| Mutation | Détection |
|---|---|
| M-a serve v1 sous actif v2 | `SemanticIndexServeV2Tests` |
| M-b sans orientation v2 | `ImageRecipeV2OrientationTests` |
| M-c compteur / classement v1 | `ContentSearchLegacyRecipeRankingTests` |