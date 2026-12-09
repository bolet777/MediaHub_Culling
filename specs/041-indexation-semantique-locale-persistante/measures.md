# Mesures slice 041 (T037 / T038)

**Date** : 2026-12-08. **Machine** : Apple M5 Pro, 64 Gio RAM, macOS 26.7.3. **Encodeur** : mock déterministe (`DeterministicSemanticImageEncoder`) sauf section opt-in réel.

## Limites de lecture

| Source | Ce qu’elle mesure | Ce qu’elle ne mesure pas |
|---|---|---|
| `SEMANTIC_MOCK_MEASURE …` (test opt-in) | Durée **first pass** `SemanticIndexer.run`, taille SQLite sémantique (`.sqlite` + `-wal` + `-shm`), second passage 0 encode | RSS processus, débit disque catalogue, concurrence réelle |
| `/usr/bin/time -l swift test --filter …` | Pic RSS **du processus xctest** (build + liaison + autres suites du filtre) | Index seul, modèle seul, plafond mémoire produit |
| `SemanticRealModelOptInTests` | 3 références POC cosine ≥ 0,99, SHA JPEG/PNG inchangés | 20 k images réelles, HEIC/DNG fenêtre |

Comparer au slice 012 : données **synthétiques** (métadonnées catalogue sans fichiers image lourds) ; le mock n’encode pas de pixels réels.

## T037 — Mock 5 000 / 20 000 (métriques internes)

Protocole :

```bash
export MEDIAHUB_SEMANTIC_MOCK_SCALE_MEASURES=1
export MEDIAHUB_SEMANTIC_MOCK_SCALE_COUNT=5000   # ou 20000
swift test --filter SemanticMockScaleMeasuresTests/testMockScaleMeasureOptIn
```

| Échelle | `firstPassSeconds` | `semanticSQLiteBytes` | `secondPassEncodeCalls` |
|---:|---:|---:|---:|
| 5 000 | 4,281 | 13 397 960 | 0 |
| 20 000 | 15,573 | 46 116 600 | 0 |

Échantillon CI (200 photos) : `SemanticMockScaleMeasuresTests.testMockThroughputSample200Photos` (< 120 s).

## T038 — Mémoire encodeur réel (partiel)

**Non réalisé** : protocole « processus d’inférence neuf » avec RSS avant / pendant / après **unload** explicite du modèle Core ML. Le test opt-in charge le bundle dans le même processus xctest ; le pic `time -l` (~330 Mo sur une passe filtrée) mélange harnais, copie locale `.mlmodelc` et inférence 3 images — **ne pas** l’interpréter comme budget produit ni validation Mac 8 Go.

Rejeu opt-in (manifeste durci, staging copie sous racine bundle) :

```bash
export MEDIAHUB_SEMANTIC_MODEL_COMPILE="…/etape-2/controle-image/compile"
export MEDIAHUB_SEMANTIC_CORPUS_IMAGES="…/etape-1/corpus/images"
swift test --filter SemanticRealModelOptInTests
```

Résultat 2026-12-08 : **vert** (1,2 s test ; pic harnais ~330 Mo sur passe filtrée précédente — voir limite ci-dessus).