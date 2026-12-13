# Contrat : validation — slice 048

## 1. Décompte tests (critère merge)

| Métrique | Baseline (046) | Après `full` | Tolérance |
|----------|----------------|--------------|-----------|
| Cases exécutées (`passed` + `failed`) | **2159** | **2159** | **0** |
| Tests ignorés/skipped XCTest | voir journal | identique | sauf opt-in **nouveaux** documentés |
| Assertions affaiblies | — | **0** | revue humaine obligatoire |

**Note** : si mesures/scripts passent en opt-in pur, le décompte `full` **sans variables** baisse du nombre exact de cases opt-in ; le **même nombre** doit rester exécutable avec `CULLING_MEASURE_TESTS=1` et `CULLING_SCRIPT_BUILD_TESTS=1`. Documenter la somme dans measures APRÈS.

## 2. Temps (machine référence, build incrémentale typique)

| Profil | Cible | Mesure |
|--------|-------|--------|
| `full` | ≤ **360 s** mural | 3 runs consécutifs, médiane |
| `fast` | ≤ **90 s** mural | 3 runs consécutifs, médiane |
| `ui` | ≤ **240 s** (objectif intermédiaire) | 1 run documenté |

Archiver : `.build/test-profile-048-{full,fast,ui}-*.log`.

## 3. Stabilité parallèle

- **3** passes `./Scripts/test.sh full` avec parallèle bundles **0 échec**.
- Suites **série obligatoire** (ne pas lancer en parallèle avec autre test fenêtre) :

| Suite | Raison |
|-------|--------|
| `FilterPanelInteractionTests` | feuille / fenêtre clé |
| `ContentSearchChromeTests` | clic NSEvent + géométrie fenêtre |
| `HeaderSnapshotTests` | capture fenêtre |
| `FilterPanelInteractionTests` | événements réels |
| Toute suite marquée `série` dans Tests/README après audit | — |

## 4. Profil `fast` — inclusion / exclusion

**Inclure** (non exhaustif) : tout `CullingCoreTests` ; tests purs nommés `*Rules*`, `*Catalog*`, `*Tests` sans Layout/Chrome/Grid/Snapshot ; `ContentSearchStatusLinePresentationTests`, `ContentSearchControllerTests`, etc.

**Exclure** : `*Layout*`, `*Chrome*`, `*Interaction*`, `*Grid*`, `*Snapshot*`, `InstallAppScriptTests`, `RunAppScriptTests`, `*Measure*`, `TechnicalScaleProbeTests`, opt-in déjà existants sans variable.

**Exclure sauf variable** :

| Variable | Suites |
|----------|--------|
| `CULLING_MEASURE_TESTS=1` | `RelocationMeasureTests`, `PeriodIndexMeasureTests`, `TechnicalScaleProbeTests`, … |
| `CULLING_SCRIPT_BUILD_TESTS=1` | `InstallAppScriptTests`, `RunAppScriptTests` |
| `CULLING_FILTER_PANEL_SHEET_TEST=1` | feuille filtre (existant) |

Liste finale figée en T031 dans `Scripts/test.sh` et Tests/README.

## 5. Horloge (L1)

Pour chaque test listé dans research §2.3 (sémantique ~2 s) :

- Durée case **&lt; 0,5 s** après levier.
- Même assertions (grep `XCTAssert` inchangé ou renforcé, jamais supprimé).

## 6. Non-régression fonctionnelle

Aucun changement attendu dans `Sources/` hors injection temps. Smoke :

```bash
swift build
./Scripts/test.sh fast   # après livraison
```

## 7. Environnement

`Scripts/test.sh` **doit** au démarrage :

```bash
unset $(env | sed -n 's/^\(MEDIAHUB_[^=]*\)=.*/\1/p')
# Conserver uniquement les variables passées explicitement après le script
```

(Implémentation exacte à valider ; objectif : pas d’échec fantôme opt-in.)