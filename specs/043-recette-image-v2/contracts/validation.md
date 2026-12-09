# Matrice validation : recette image v2

| ID | Exigence | Preuve automatisée (cible) | Essai manuel |
|----|----------|---------------------------|--------------|
| FR-001 | Orientation avant resize | `ImageRecipeV2OrientationTests` (synthétique) | Quickstart §2 |
| FR-002 | Nouvel id espace | `SemanticVectorSpaceTests` / index | — |
| FR-003 | Poids inchangés | Empreinte manifeste image | — |
| FR-004 | v1 non servi | `SemanticIndexServeV2Tests` mutation | — |
| FR-005 | Textes réanalyse | `ContentSearchLegacyRecipeTests` | Checklist essai |
| FR-006 | Pas d’auto-start | `AppModelSemanticIndexingTests` extension | Quickstart §3 |
| FR-007 | pairedImageVectorSpaceID | `SemanticTextBundleTests` | — |
| FR-008 | Couples DNG+JPEG | `SemanticCapturePairResolutionTests` (non régression) | — |
| FR-009 | cpuOnly | Revue `CoreMLSemanticImageEncoder` | — |
| SC-001 | Invariance ≥0,99 | M4 test + unit | — |
| SC-002 | Fidélité o=1 | M2 opt-in / test golden sous-seuil | — |
| SC-003 | Top-10 | M5 opt-in | — |
| SC-004 | Perf Release | measures.md + essai manuel | Quickstart §4 |
| SC-005 | v1 jamais servi | Mutation copie jetable | — |
| SC-006 | Mots interdits | `ContentSearchTextTests` | — |