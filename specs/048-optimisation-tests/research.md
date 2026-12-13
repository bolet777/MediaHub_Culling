# Research — slice 048 (profil et causes)

**Date** : 2026-12-11  
**Sources** : `.build/slice044-full-swift-test.log`, `.build/slice046-full-swift-test.log`, `Tests/`, `Package.swift`, [Tests/README.md](../../Tests/README.md).

## 1. Synthèse exécutive

| Constats | Chiffre |
|----------|---------|
| Exécution trois bundles en **série** | 488–534 s |
| Part des tests **≥ 1 s** | **317–361 s** (~65 % du temps case) malgré **6–7 %** du décompte |
| `Task.sleep` dans tests | **265** appels |
| Goulots nommés | fenêtres/hôtes, attentes 2 s sémantique, mesures/scripts, un test relocation modèle **22 s** |

Les objectifs **5–6 min** `full` et **60–90 s** `fast` sont atteignables en cumulant leviers à **faible risque** (horloge, opt-in mesures, parallélisme bundles) puis **risque moyen** (hôte partagé par classe, profils).

## 2. Profil d’exécution

Détail chiffré : [measures.md](measures.md).

### 2.1 Compilation

- Passe **fraîche** (044) : **~14,5 s** après ~88 étapes de compilation.
- Passe **incrémentale** (046) : **~8,5 s**.
- La compilation n’est le bottleneck principal vs **~8,9 min** d’exécution 046 ; une refonte de modules n’est justifiée que si mesure &gt; **60 s** gagnées à froid.

### 2.2 Bundles

SwiftPM enchaîne trois exécuteurs XCTest. Les durées `All tests` sont additives :

```
MediaHubCullingTests  ████████████████████████████████████████ 417 s
CullingMediaTests     ████████ 88 s
CullingCoreTests      ██ 29 s
```

**Levier** : exécuter Media + Core en parallèle du MediaHub (ou `swift test --parallel`) → gain théorique **~max(88+29) ≈ 116 s** si MediaHub reste le chemin critique (~**2 min**).

### 2.3 setUp / attentes / fenêtres / disque (preuves)

| Cause | Preuve dans le code / logs | Impact estimé |
|-------|----------------------------|---------------|
| **Sleep réel ~2 s** pour négatifs sémantique | Cases `SemanticAutoStartTests`, `SemanticPauseResumeTests`, `AppModelSemanticIndexingTests` cluster ~2,1 s ; prod utilise délais réels | **~40–60 s** sur full |
| **`waitUntil` + sleep 10 ms** | `SelectionTestHost`, `CapturePairTestHost` : boucle jusqu’à 8 s ; coût faible si condition immédiate | marginal sauf indexation lente |
| **Hôte fenêtre par test** | `*LayoutTests`, `InspectorTestHost`, `ContentSearchChromeTests` : montage `LibraryWindow` / `AppWindowRoot` répété ; `InspectorTestHost` sleep 200–250 ms | **~2–5 s** × dizaines de tests → **~120–180 s** agrégé |
| **Polling disposition** | Layout tests + `InspectorComparisonBench` : attentes rendu SwiftUI | inclus ci-dessus |
| **Catalogues SQLite recréés** | Modèle tests : nouveau dossier temporaire fréquent ; `KeywordCatalogTests` triggers lourds | Core reste **&lt; 30 s** bundle |
| **Jeux de données larges** | `ThumbnailLoaderTests` 800 vignettes ; `RelocationMeasureTests` 50k photos | **~5–15 s** chacun |
| **Tests de mesure par défaut** | `TechnicalScaleProbeTests`, `PeriodIndexMeasureTests`, `RelocationMeasureTests` ; durées non assertées mais exécutées | **~35 s** top tests |
| **Scripts build Release** | `InstallAppScriptTests` **14 s** ; `RunAppScriptTests` **~4 s** | **~18 s** |

### 2.4 Tests déjà opt-in (ne pas casser)

Exemples documentés dans Tests/README : `ContentSearchRealModelOptInTests`, `MEDIAHUB_*`, `CULLING_EXPORT_*`, `FilterPanelInteractionTests` feuille `CULLING_FILTER_PANEL_SHEET_TEST=1`, mesures perf slice 012, etc. Le script `test.sh` **doit** `unset` les variables `MEDIAHUB_*` sauf si l’appelant les repasse explicitement.

## 3. Leviers évalués (gain / risque)

| ID | Levier | Gain attendu (full) | Risque | Priorité |
|----|--------|---------------------|--------|----------|
| L1 | Horloge injectable (auto-start, pause, indexation modèle) | **1,0–1,5 min** | Faible si API test-only stable | **P0** |
| L2 | Opt-in mesures + scripts (`CULLING_SCRIPT_BUILD_TESTS`, tags) | **0,5–1,0 min** | Faible ; documenter checklist release | **P0** |
| L3 | Parallèle 3 bundles (script) | **~1,5–2,0 min** | Moyen : flake UI + charge CPU | **P1** |
| L4 | Profils `fast` / `ui` | Boucle **−70–85 %** | Faible si décompte validé | **P0** |
| L5 | Hôte / fixture **par classe** (layout, inspector) | **1,5–3,0 min** | Moyen : fuite d’état, `UserDefaults` | **P1** |
| L6 | Réduire données mesure (50k → 5k) **en opt-in only** | **~10–20 s** | Faible en opt-in | **P2** |
| L7 | `swift test --parallel` intra-bundle | **0–90 s** | **Élevé** (FileActivitySerializer, admission) | **P2** après L3 |
| L8 | Refonte modules build | inconnu | Élevé | **P3** sauf mesure |

**Retenus pour plan** : L1, L2, L4 d’abord (≈ **2,5–4 min** sur full + boucle rapide) ; puis L3, L5 ; L6–L8 sur preuve.

## 4. Risques

| Risque | Détail | Mitigation |
|--------|--------|------------|
| Flake parallèle | `FilterPanelInteractionTests` déjà instable fenêtre clé | Groupe **série** UI ; feuille reste opt-in |
| État global | `BackgroundWorkAdmission`, `FileActivitySerializer`, `UserDefaults`, `SemanticHeavyEncodingLimiter` | Pas de parallèle intra-bundle au début ; reset en `tearDown` |
| Ordre de tests | XCTest ordre non garanti si parallèle | Pas de dépendance inter-tests documentée ; auditer `static` |
| Collisions `/tmp` | Dossiers temporaires | UUID par classe ; pas de chemin fixe |
| Variables `MEDIAHUB_*` | Échecs fantômes si exportées dans le shell | `test.sh` nettoie l’environnement |
| Verrou `.build` | Deux `swift test` | Un seul driver : build puis xctest |

## 5. Profils proposés (filtres)

### `fast`

- Tous les tests **CullingCoreTests**.
- **CullingMediaTests** sauf : `*Measure*`, `*Probe*`, `InstallAppScriptTests`, `RunAppScriptTests`, exports opt-in, discovery relocation APFS longue (liste figée dans validation.md).
- **MediaHubCullingTests** sauf : `*Layout*`, `*Chrome*`, `*Interaction*`, `*Grid*`, `*Snapshot*`, `HeaderSnapshot*`, comparaison/viewer layout lourds, relocation modèle feuille.

### `ui`

- `fast` ∪ toutes les suites `*Layout*`, `*Chrome*`, `FilterPanel*`, grilles clavier hors écran, `ContentSearch*Layout*`, inspector, viewer/compare layout — exécution **série** recommandée.

### `full`

- Identique à `swift test` aujourd’hui (tous bundles, tous tests non ignorés XCTest), avec L1–L3 appliqués.

## 6. Injection horloge (justification Sources/)

Points d’usage prod identifiés : `AppModel+SemanticPause`, `AppModel+SemanticThroughput`, `SemanticIndexer`, `BackgroundWorkAdmission`, `SystemConditionMonitoring`. Pour les tests, il faut **avancer le temps** sans `Task.sleep(2s)` : protocole `Clock` / `DelayScheduler` injecté depuis l’initialisation modèle en tests ; production garde l’implémentation système.

## 7. Écarts avec données « de départ » utilisateur

| Indicateur | Historique cité | Re-mesure 046 |
|------------|-----------------|---------------|
| MediaHub bundle | 373 s / 958 tests | **417 s** / ~980 cases |
| Tests ≥ 1 s | 112 / 241 s | **149** / **361 s** |
| Tests &lt; 0,3 s | 715 / 59 s | **1856** / **85 s** |

L’écart vient surtout de **nouveaux tests** sémantique/recherche (slice 042–047) et du comptage **cases** vs métriques agrégées XCTest.