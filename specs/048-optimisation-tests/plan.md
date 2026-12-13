# Plan d'implémentation : optimisation suite de tests

**Branch** : `048-optimisation-tests`  
**Spec** : [spec.md](spec.md)  
**Date** : 2026-12-11

## Résumé technique

Accélérer la boucle développeur **sans** retirer de tests : horloge injectable pour attentes sémantiques, opt-in explicites pour mesures/scripts, script `Scripts/test.sh` (`fast` | `ui` | `full`) avec nettoyage d’environnement, parallélisation **inter-bundles**, puis partage d’hôtes fenêtre par classe. `swift test` seul = profil `full` équivalent.

## Contexte technique

| Élément | Choix |
|---------|--------|
| Toucher `Sources/` | Protocole horloge / planificateur de délai minimal (voir research §6) |
| Toucher `Tests/` | Hôtes partagés, `XCTSkip`/`opt-in` mesures, filtres profils |
| Toucher `Scripts/` | Nouveau `test.sh` |
| Docs | `Tests/README.md`, [measures.md](measures.md) APRÈS |
| Hors périmètre | Qualité requêtes (049), comportement produit |

## Phases

### Phase 0 — Mesure & contrat (fait en spec)

- Baseline [measures.md](measures.md), [research.md](research.md).
- [contracts/validation.md](contracts/validation.md) verrouille décomptes.

### Phase 1 — Gains rapides, faible risque (P0)

1. **Horloge injectable** — brancher faux temps dans tests sémantique ; supprimer sleeps 2 s ; objectif &lt; 0,5 s/case pour `SemanticAutoStartTests` / `SemanticPauseResumeTests` / `AppModelSemanticIndexingTests`.
2. **Opt-in mesures** — `TechnicalScaleProbeTests`, `RelocationMeasureTests`, `PeriodIndexMeasureTests`, scripts `*AppScriptTests` : variable `CULLING_MEASURE_TESTS=1` ou `CULLING_SCRIPT_BUILD_TESTS=1`.
3. **`Scripts/test.sh`** — `fast`, `ui`, `full` ; `unset` `MEDIAHUB_*` par défaut ; tee vers `.build/test-profile-048-*.log`.

### Phase 2 — Parallélisme & profils (P1)

4. **Full parallèle bundles** — `swift build --build-tests` puis lancer les 3 `.xctest` en parallèle (max 3 jobs) ; groupe UI MediaHub en série **à l’intérieur** du worker MediaHub.
5. **Hôte partagé** — `InspectorTestHost`, layout `LibraryWindow` : `class setUp` / `class tearDown` où isolation par test n’est pas requise (audit test par test).
6. Mettre à jour **measures APRÈS** après chaque levier.

### Phase 3 — Consolidation (P2)

7. **`swift test --parallel`** expérimental derrière `CULLING_TEST_PARALLEL=1` si L4 stable.
8. Réduction jeux mesure **uniquement** sous opt-in.
9. Tests/README + quickstart.

## Critères de sortie phase

- SC-048-01 à 05 ([spec.md](spec.md)).
- Validation [contracts/validation.md](contracts/validation.md).

## Risques (rappel)

Voir [research.md](research.md) §4 ; tests série UI non parallélisés au premier lot.