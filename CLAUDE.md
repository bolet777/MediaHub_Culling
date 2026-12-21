# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build and run

```bash
swift build
./Scripts/run-app.sh          # build + open dev app (.build/app/)
./Scripts/run-app.sh --build  # build only, no launch
./Scripts/run-app.sh --isolated  # isolated bundle for verification (.build/app-test/)
./Scripts/install-app.sh      # release build → /Applications
./Scripts/assemble-app.sh     # release build → dist/MediaHubCulling.app (unsigned, no install)
./publish.sh --dry-run        # release rehearsal: sign + DMG in dist/, no notarization/push/release
./publish.sh                  # notarized DMG + GitHub Release (version: Config/version.env)
```

## Tests

```bash
swift test                    # all tests
./Scripts/test.sh core        # catalog, model, rules — fast, no UI
./Scripts/test.sh fast        # logic + presentation, no heavy model/app integration
./Scripts/test.sh integration # all non-UI, no heavy measures
./Scripts/test.sh ui          # UI layout and interaction (AppKit/SwiftUI)
./Scripts/test.sh full        # everything
```

Run a single test class: `swift test --filter MyTestClass`

The semantic model (`.vendor/semantic-msiglip-paquet-v2/`) is **not required** for `swift build` or `swift test`. Override path: `MEDIAHUB_SEMANTIC_MODEL_SOURCE=/path/to/model`.

## Module responsibilities

| Target | Owns |
|---|---|
| `CullingCore` | Domain model, SQLite catalog (GRDB), folder security bookmarks |
| `CullingMedia` | File discovery, metadata (ImageIO), image thumbnails, controlled writes, semantic indexing |
| `CullingMediaBlas` | C shim for `cblas_sgemv` via Accelerate (ExactScan) |
| `MediaHubCulling` | SwiftUI structure, AppKit grid/viewer/keyboard, workflow coordination |
| `CullingTestSupport` | Synthetic images and temp-folder fixtures (tests only) |
| `SemanticPackageTool` | CLI: verify and stamp semantic model package integrity |

**Code must stay in its target.** Views (`MediaHubCulling`) transmit intents; they never write the catalog or process media. `CullingCore` and `CullingMedia` produce codes/enums, never localised strings.

## Architecture invariants (from `.specify/memory/constitution.md`)

**SwiftUI vs AppKit split (Principle II):** SwiftUI for structure and navigation; AppKit for the photo grid, the viewer canvas, zoom, and keyboard handling where fine-grained event control is needed. See `docs/02-architecture.md` §5.

**Four data families (Principle IV):** `src_` (image file reads; no `.xmp` sidecar is read), `dk_` (optional digiKam snapshot), `ai_` (analysis results), `cull_` (Culling decisions/collections/ratings). These are never silently merged. A file re-read does not overwrite a manual decision.

**Originals are immutable by default (Principle III).** The only authorised writes are:
- Star rating (`xmp:Rating`) in JPEG, PNG, TIFF, HEIC — after explicit per-library write activation
- `digiKam:PickLabel` in qualifying JPEG — after separate activation
- Keywords in supported formats (slice 036) — after separate activation

Each write type uses an independent stored setting. Activating one does not activate the others. No new sidecars are ever created.

**Two bookmarks:** a read-only browse bookmark + a separate read-write write bookmark (created only when write access is needed). The app is sandboxed.

**Main thread rule (Principle V):** Any blocking disk access is "heavy work" and must run off the main thread. Long operations must report progress and support cancellation. `@MainActor` marks UI state; it must not receive heavy work.

**File-size discipline (Principle VIII):** Hand-written source files should stay under 500 lines; above 800 lines the change must justify keeping or splitting. Do not add an independent responsibility to `AppModel` without written justification. `docs/06-audit-complexite-et-slices.md` lists known hotspots (not a mandate to fix them).

## Localisation (Principle VII)

All visible text goes through `L10n` (which reads `Localizable.xcstrings`). Never add French string literals to UI code. Numbers, dates, and sizes go through `AppLocale`. Plurals use catalogue variants, not concatenated fragments.

Shipped languages are exactly `AppLanguage.shippedLanguages` (fr + en). Force a language in DEBUG: `CULLING_FORCE_LANGUAGE=en`.

## Slices and commits

Each slice (feature unit under `specs/`) gets one local commit after the author validates it manually. No commit while work is in progress; no push without an explicit request. Spec files live in `specs/<NNN>-slug/`.

## Visual reference

`Maquette/maquette2.png` — dark Mac style, copper/peach accents. `Theme.swift` holds the design tokens. `Maquette/maquette1.png` is the superseded first mock.
