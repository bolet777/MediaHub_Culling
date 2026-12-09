# Mesures slice 042 (T036)

**Date** : 2026-12-09. **Machine disponible** : Apple Silicon (macOS 26.7.3), **64 Gio RAM** (journal 041 ; non re-mesuré pour la 042). **Mac 8 Gio** : **non mesuré**.

Les budgets de [spec.md](spec.md) (NFR-001 à NFR-006) restent **proposés**, jamais assertés par la suite de tests.

## Limites de lecture

| Source | Ce qu’elle mesure | Ce qu’elle ne mesure pas |
|---|---|---|
| `ContentSearchRealLibraryDiagnosticOptInTests` | Débit encodage image Core ML (debug, une photo à la fois, sans parallélisme), cosinus Swift/Python si le script POC réussit | Release `.app`, RSS processus, fil d’interface pendant la recherche |
| `.build/mediahub-real-library-heic-diagnostic-report.txt` | HEIC : débit, orientations, cosinus brut/redressé (test uniquement) | Python HEIC (sans `pillow_heif`) |
| `ContentSearchScaleBenchTests` (`MEDIAHUB_SEMANTIC_SCALE_BENCH=1`) | Corpus synthétique 81 000 lignes catalogue, vecteurs mock, durées `SemanticSearchCorpus.build` / `ContentRanking.rank` | Modèle de texte chargé, RSS, Mac 8 Gio |
| `ContentSearchDebugTrace` | Étapes `prepareTextEncoder`, `tokenize`, `encodeText`, `corpus`, `rank` en **journaux debug** | Écart maximal du fil principal (NFR-006) sans instrumentation Instruments |
| Indications POC / spec | 3 600 vecteurs, balayage 100 000 synthétique | Application avec bibliothèque réelle |

## NFR-001 — Requête à chaud (texte déjà chargé)

| Valeur mesurée | Conditions |
|---|---|
| **Non mesuré** dans l’application (grille après validation) | Budget proposé : ≤ 150 ms à 30 000 entrées |
| Indication spec : **4,6 ms** à 3 600 vecteurs (POC) ; **`ExactScanTests`** : balayage synthétique **~10 ms** à 100 000 (tests unitaires, pas UI) |
| Banc opt-in **non exécuté** en clôture | `ContentSearchScaleBenchTests` — dernières durées `[bench]` absentes des journaux `.build/` |

## NFR-002 — Première requête (chargement modèle de texte)

| Valeur mesurée | Conditions |
|---|---|
| **Non mesuré** (délai jusqu’à grille + affichage « Préparation du modèle… ») | UI réelle |
| Indication spec : **~1,8 s** à 3 600 vecteurs avec compilation (POC) | Hors app |
| `SemanticTextEncoderLifecycleTests` | Déchargement programmé 300 s (mock / synthétique), pas de chronomètre UI |

## NFR-003 — Matrice résidente (RSS)

| Valeur mesurée | Conditions |
|---|---|
| **Non mesuré** (RSS processus) | 130 000 vecteurs FP16 |
| Taille **théorique** FP16 : **768 × 2 × n** octets (+ métadonnées catalogue) | `SemanticSearchCorpus` plafond 130 000 |
| Indication spec : **154 Mio** à 100 000 vecteurs (calcul, pas RSS) | — |
| Mac **8 Gio** | **non mesuré** |

## NFR-004 — Pic mémoire texte + matrice

| Valeur mesurée | Conditions |
|---|---|
| **Non mesuré** dans l’application | — |
| Indication étude / spec : **~1,06 Go** (POC isolé, 3 600 vecteurs) | Ne pas extrapoler au processus `swift test` |

## NFR-005 — Déchargement modèle de texte (300 s)

| Valeur mesurée | Conditions |
|---|---|
| **Non mesuré** (baisse RSS après inactivité) | Pas de profil Instruments en clôture |
| Politique codée : **300 s** après dernière requête | `CoreMLSemanticTextEncoder` + `SemanticTextEncoderLifecycleTests` |

## NFR-006 — Fil d’interface

| Valeur mesurée | Conditions |
|---|---|
| **Non mesuré** (écart maximal fil principal) | Comparable slice 012 : non établi |
| QoS **`.utility`** sur encodage image analyse | `SemanticIndexer` (T044) |
| Trace debug uniquement | `ContentSearchDebugTrace` — pas de seuil ni agrégat en clôture |

## Débit analyse image (hors NFR, réserve clôture)

Mesures **build Debug**, **sans parallélisme**, diagnostic opt-in :

| Format | Échantillon | s/photo | Conditions |
|---|---|---:|---|
| JPEG/PNG | 128 (bibliothèque laboratoire, rapport antérieur) | **2,995** | `.build/mediahub-real-library-diagnostic-report.txt` — comparaison Python **échouée** (`.mlmodelc` + coremltools) avant correctif POC |
| MIXTE (éligibles FR-022, surtout HEIC) | 24 (`TestMediaHubCulling`) | **7,86** | Rapport 2026-12-09 ; comparatif Swift/Python **absent** (PIL sans HEIC) |
| HEIC | 64 | **8,817** | `.build/mediahub-real-library-heic-diagnostic-report.txt` — 100 % encodage |
| Estimation 81 000 photos | débit diagnostic JPEG | **~67,4 h** | Même rapport B5 (linéaire, non release) |

**Réindexation release dans l’application** : non mesurée (autre slice).