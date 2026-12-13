# Quickstart — slice 048 (optimisation tests)

**Statut** : phase 2 profils livrée (2026-12-11).

## Au quotidien

```bash
./Scripts/test.sh core          # ~16 s — catalogue / SQLite
./Scripts/test.sh fast          # ~70 s — logique + présentation pure
./Scripts/test.sh integration   # ~5 min — modèle app sans layout
./Scripts/test.sh ui            # layout / chrome
./Scripts/test.sh full            # ~6 min — tout (2191 cases)
```

`swift test` = même décompte que **full** (série + plus lent que `test.sh full`).

## Opt-in

```bash
CULLING_MEASURE_TESTS=1 ./Scripts/test.sh fast
CULLING_SCRIPT_BUILD_TESTS=1 ./Scripts/test.sh ui
```

Voir [Tests/README.md](../../Tests/README.md).

## Mesures

[measures.md](measures.md) — journaux `.build/test-profile-048-<profil>-*.log`.