# Vérification slice 042

**Statut** : recherche par contenu **implémentée** ; **clôture avec réserves le 2026-12-09** — pas une validation produit distribuable (modèle non embarqué, licences non closes, qualité « chien » non établie, Mac 8 Gio non mesuré). **Aucun commit** dans cette passe de clôture.

## T039 — `swift build` et `swift test` complet

| Passe | Journal | Résultat |
|---|---|---|
| Build | `.build/semantic-slice042-full-build.log` | **EXIT 0** (2026-12-09) |
| Tests | `.build/semantic-slice042-full-tests.log` | **2149** exécutés, **73** ignorés, **0** échec : MediaHub **963** (+17 skip), CullingMedia **715** (+56 skip), CullingCore **471** ; **EXIT 0** |

*Au début de clôture : un `xctest` opt-in diagnostic (PID 63947) tournait depuis >1 h en parallèle ; la passe complète a tout de même fini verte (autre processus `swift-test`). Ce diagnostic zombie bloque encore une relance SAMPLE=24.*

## Matrice FR-001 à FR-022

| ID | Preuve |
|---|---|
| FR-001 | `ContentSearchModeTests` ; `ContentSearchLayoutTests` ; `ContentSearchChromeTests` (géométrie en-tête) |
| FR-002 | `ContentSearchModeTests` ; `FilterBarModelTests` inchangé sur Nom |
| FR-003 | `ContentSearchModeTests` ; `ContentSearchModelTests` ; `ContentSearchRefreshTests` |
| FR-004 | `ContentSearchModelTests` ; `ContentRankingTests` ; `ContentSearchCharacterizationTests` |
| FR-005 | `ContentRankingTests` ; `ContentRankingCoupleTests` ; `ContentRankingStalenessTests` ; `ContentSearchDetailsFormattingTests` ; `SemanticHEICEncodingTests` |
| FR-006 | `ExactScanTests` ; `ContentRankingTests` |
| FR-007 | `ContentSearchTextTests` |
| FR-008 | `ContentSearchRefreshTests` ; `ContentSearchModelTests` ; `ContentSearchControllerTests` |
| FR-009 | `ContentSearchModelTests.testProximitySortNeverWritesLibrarySortDirection` ; `ContentSearchModeTests` (mutation M5) |
| FR-010 | `SemanticModelStoreTests` ; `SemanticTextBundleTests` ; `SemanticTextSelfCheckTests` ; opt-in `SemanticTextPackageImportOptInTests` |
| FR-011 | `ContentSearchNoNetworkSourceTests` ; `SemanticEntitlementTests` (hérité 041) |
| FR-012 | `ContentSearchTextTests` ; `ContentSearchLayoutTests` ; `ContentSearchModelAvailabilityTests` |
| FR-013 | `ContentSearchAnalysisTests` ; `AppModelSemanticIndexingTests` (file 041) |
| FR-014 | `ContentSearchLayoutTests` ; `ContentSearchHeaderLayoutTests` ; `ContentSearchLimitsLayoutTests` ; `ContentSearchDetailsFormattingTests` |
| FR-015 | `ContentSearchGridTests` |
| FR-016 | `ContentSearchModelTests.testSmartCollectionUnavailableDuringContentSearch` |
| FR-017 | `ContentSearchNoWriteTests` |
| FR-018 | `ContentSearchControllerTests` ; `ContentSearchCorpusCacheTests` |
| FR-019 | `SemanticSearchCorpusTests` ; `SemanticTextEncoderLifecycleTests` (déchargement 300 s, mock) ; plafond 130 000 — **RSS réel non mesuré** |
| FR-020 | `MSigLIPTokenizerEngineTests` ; `MSigLIPTokenizerGoldenTests` (219 cas) ; `ContentSearchTextTests` |
| FR-021 | Suites avec doubles ; opt-in `ContentSearchRealModelOptInTests` (vert 2026-12-09, paquet `.build/culling-042-paquet-demo`) |
| FR-022 | `SemanticHEICEncodingTests` ; `SemanticModelEncoderTests` (GIF refusé) ; diagnostic HEIC opt-in (64/64) — **orientation EXIF non corrigée en production** (réserve) |

## Matrice SC-1 à SC-10

| SC | Preuve |
|---|---|
| 1 | **Non vérifié** — essai manuel T034 non réalisé ([checklists/recherche.md](checklists/recherche.md)) |
| 2 | `ContentRankingTests` ; `ContentSearchModelTests` ; `ExactScanTests` |
| 3 | `ContentRankingStalenessTests` ; `SemanticSearchCorpusTests.testEquivalenceWithServedEmbeddingRecordOnMixedSet` |
| 4 | `ContentRankingCoupleTests` (cinq situations) |
| 5 | `ContentSearchNoWriteTests` |
| 6 | `ContentSearchTextTests` |
| 7 | `ContentSearchRefreshTests` |
| 8 | Porte **T008 passée** (`MSigLIPTokenizerGoldenTests`, 0 écart) ; repli **T009 actif** : `swift-transformers` 1.4.0 (`Package.swift`, vocabulaire) — documenté `plan.md` |
| 9 | Ce fichier (sections séparées ci-dessous) |
| 10 | `SemanticHEICEncodingTests` ; compteurs `E+Σ=T` dans tests couple + HEIC |

## (a) Tests automatisés avec doubles

Toutes les suites listées dans [tests/README.md](../../tests/README.md) § slice 042 **sans** variable opt-in : caractérisation T018, classement, contrôleur, modèle hors écran, textes, réseau, non-écriture, mutations M1–M5, cache corpus T042, dispositions T043–T045.

**Mutations M1–M5** (copie jetable, arbre restauré — voir T032) :

| Mutation | Test qui la détecte |
|---|---|
| M1 | `ContentSearchModelTests.testFilteredPhotoExcludedFromContentRanking` |
| M2 | `ContentRankingStalenessTests.testStaleBindingAfterFileReplacement` |
| M3 | `ContentRankingCoupleTests.testSeparatedDNGNeverCopiesJPEGRank` |
| M4 | `ContentSearchControllerTests.testSameGenerationDoesNotReplaceNewerPublishedRanking` |
| M5 | `ContentSearchModelTests.testSubmitContentSearchDoesNotWriteLibrarySortDirection` |

## (b) Essais avec le vrai paquet (opt-in)

| Essai | Variable(s) | Résultat clôture |
|---|---|---|
| Tokenizer golden étendu | corpus opt-in dans `MSigLIPTokenizerGoldenTests` | Non relancé en clôture (T008 déjà passée) |
| Import paquet texte + self-check | `MEDIAHUB_SEMANTIC_MODEL_ROOT` | Vert 2026-12-09 (T035) |
| Rangs 32 images Swift/Python | `MEDIAHUB_SEMANTIC_MODEL_ROOT`, `MEDIAHUB_SEMANTIC_CORPUS_IMAGES` | Vert 2026-12-09 (T033) |
| Diagnostic bibliothèque JPEG/PNG | `MEDIAHUB_REAL_LIBRARY_ROOT`, `MEDIAHUB_SEMANTIC_MODEL_ROOT`, `MEDIAHUB_REAL_LIBRARY_SAMPLE` | Rapport `.build/mediahub-real-library-diagnostic-report.txt` — voir § Diagnostic |
| Diagnostic HEIC | `MEDIAHUB_REAL_LIBRARY_HEIC_SAMPLE` (défaut 64) | Rapport `.build/mediahub-real-library-heic-diagnostic-report.txt` |
| Banc échelle | `MEDIAHUB_SEMANTIC_SCALE_BENCH=1` | **Non exécuté** en clôture (T041 implémenté, pas de journal `[bench]` archivé) |

**Correctif clôture** : défaut `MEDIAHUB_POC_PYTHON` → `/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2/venv/bin/python` (au lieu de `/usr/bin/python3`) ; script `outils/encoder-images-reference-diagnostic.py` charge les `.mlpackage` POC.

## (c) Essais graphiques par une personne (T034)

**L’essai manuel n’a pas été réalisé.** Aucun retour utilisateur n’a été collé pour la clôture ; [checklists/recherche.md](checklists/recherche.md) reste non remplie.

Géométrie hors écran uniquement (distinct de T034) : `ContentSearchChromeTests`, `ContentSearchLayoutTests`, `ContentSearchHeaderLayoutTests`, `ContentSearchLimitsLayoutTests` — dont correction du 2026-12-09 (fenêtre qui montait au clic « Contenu »).

## (d) Non vérifié

- Essai manuel bout-en-bout sans variable d’environnement (SC-1, T034).
- VoiceOver, souris/clavier physiques, rendu couleur, fenêtre sur très grande bibliothèque.
- Qualité de la requête « chien » et rappel sur photothèque réelle (couverture ~4 % lors d’un essai antérieur non documenté ici).
- **Comparaison Swift/Python des vecteurs image** sur bibliothèque réelle : échec Python sur `.mlmodelc` avant correctif ; reprise SAMPLE=24 en clôture (voir Diagnostic).
- NFR-001 à NFR-006 dans l’application : voir [measures.md](measures.md) — Mac **8 Gio** **non mesuré**.
- Modèle **embarqué** dans le `.app` ; **licences de diffusion** du paquet (non closes, hérité 041).
- NOTICE Pillow dans le bundle distribué (non constatée, T003).
- Débit analyse en **build Release** dans l’application (mesures clôture : **Debug**, test opt-in).
- DNG seul, TIFF, GIF, WebP pour l’analyse de contenu.
- `ContentSearchScaleBench` à 20k / 81k vecteurs.

## Diagnostic bibliothèque (T046 / T047)

### SAMPLE=24 (`TestMediaHubCulling`, 2026-12-09)

- **B1** : 24 indexées en 188,7 s (**7,86 s/photo** Debug). L’échantillon tiré parmi les **éligibles** (depuis FR-022, surtout **HEIC** — 22+ fichiers HEIC dans le top des classements, 1–2 JPEG dans l’échantillon).
- **B2 Swift/Python** : **aucune paire** — Python PIL ne lit pas le HEIC (`UnidentifiedImageError` sur `IMG_20250410_0106.HEIC` ; pas de `pillow_heif`). Cosinus min/médiane/sous 0,99 et recouvrement top-10 : **non calculables**.
- **Recouvrement top-10** : **0/10** sur les 11 requêtes (Python sans embeddings).
- Test opt-in : **XCTFail** sur la référence Python, mais rapport écrit ; empreinte dossier lecture seule OK.

### Rapport antérieur (128 JPEG/PNG, autre bibliothèque)

- **2,995 s/photo** ; Python en échec (ancien chargement `.mlmodelc` via coremltools) ; estimation **67,4 h** / 81 000 photos.

### HEIC (T052)

- 64/64 encodés ; **8,817 s/photo** ; cosinus moyen inter-photos 0,541.
- Orientations o1=33, o3=6, o6=25 ; cosinus brut/redressé (n=31) : min 0,617, médiane 0,893, 29 sous 0,95.
- Comparaison Python HEIC : **non faite** (`pillow_heif` absent dans le venv POC).

## Réserves (042 + 041 non levées)

### Slice 042

- **Orientation EXIF** : non appliquée au prétraitement production ; impact mesuré (HEIC 64 photos ; JPEG 16/128 orientation ≠ 1 dans un rapport). Correction = **nouvel espace d’image + réindexation** (slice **043** proposée).
- **Vitesse analyse** : ~3 s/photo JPEG et ~8,8 s/photo HEIC en **Debug**, sans parallélisme ; ~67 h pour 81 000 photos (estimation linéaire) — à remesurer en **Release** dans l’app.
- Qualité requête « chien » non établie ; couverture ~4 % d’une grande bibliothèque pendant un essai.
- Comparaison Swift/Python vecteurs image sur bibliothèque réelle : non obtenue avant correctif POC ; reprise clôture SAMPLE=24.
- Modèle **non embarqué** ; licence de diffusion **non close**.
- DNG seul, TIFF, GIF, WebP : non pris en charge (FR-022).
- Mac **8 Gio** : non mesuré.

### Héritées de la 041 (toujours valides)

T012, T017, T019, T021–T023, T033–T034, T038, T040 (checklist indexation), licences de diffusion, charge sur 8 Gio, HEIC/DNG réels en fenêtre hors opt-in, NOTICE non prouvée dans le `.app`.

## Décisions

| Sujet | Décision |
|---|---|
| Porte tokenizer **T008** | **Passée** (0 écart sur golden) |
| Repli **T009** | **Actif** si besoin : `swift-transformers` **1.4.0**, cible `CullingMedia` seulement |
| Manifeste image 041 | Inchangé SHA-256 `e1550aacc87b31798a70a557e03e0c6169c2294afd8169eb40307c0d591102dd` (T053) |
| Filtres / catalogue / Scripts | **Aucune** modification (contrainte slice) |

## Documentation modifiée (clôture)

- `specs/042-recherche-par-contenu/measures.md` (nouveau)
- `specs/042-recherche-par-contenu/verification.md` (ce fichier)
- `specs/042-recherche-par-contenu/tasks.md` (états T036, T039, T040, T046, T047, T034)
- `specs/README.md` (ligne 42)
- `docs/05-recherche-semantique/07-slices-possibles.md`
- `docs/05-recherche-semantique/README.md`
- `Tests/CullingMediaTests/ContentSearchRealLibraryDiagnosticOptInTests.swift` (défaut Python POC)
- `Tests/Support/RealLibraryDiagnosticSupport.swift` (`defaultPOCPython`)