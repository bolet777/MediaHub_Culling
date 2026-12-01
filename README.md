# MediaHubCulling
Trier et retrouver ses photos, avec une assistance IA facultative

## Status

Architecture study, Spec Kit working frame, and two slices.
[001-browse-library](specs/001-browse-library/spec.md): choose a folder, browse
its photos in a grid, preview one, find the library again after a relaunch.
[002-photo-decisions](specs/002-photo-decisions/spec.md): keep, review or reject a
photo (buttons or `P` `R` `X` `U`), see it on the grid, find it after a relaunch,
optional "go to next photo". Closed on 2026-12-01: covered by 143 automated tests and
by the user's own manual trials, kept separate in
[verification](specs/002-photo-decisions/verification.md). Open limits: real rendering
of the write-error banner, VoiceOver, and photo identity, which is path-based and not
durable yet.
[003-photo-keywords](specs/003-photo-keywords/spec.md), milestone 1, stories 2 and 3 (read-only):
keywords of images and `.xmp` sidecars are read in the background after discovery,
stored in the private catalog and shown for the selected photo, with their source
(image, sidecar or both). A keyword list with search and counters filters the grid by
one keyword (children included), with a visible, removable filter bar. No metadata is
ever written. "Actualiser" (⌘R) re-reads keywords after another tool changed the files, keeping the grid, the selection, the active filter and every sorting decision; it says when the displayed data may be old. The slice was closed on 2026-12-01. Covered by
331 automated tests in total (2 skipped by design). The user validated milestone 1 and story 2 by hand on 2026-12-01
(the first trial of story 2 had failed on a layout defect, since fixed). The refresh (story 3) was accepted by the user on the basis of the automated tests; its manual
procedure ([quickstart](specs/003-photo-keywords/quickstart.md), section 5) was **not run**, so it is not claimed as manually validated.
The study is in [docs/README.md](docs/README.md) (in French).

## Build, test and try (macOS 14+, Xcode command line tools)

```bash
swift test               # automated tests, synthetic images in temporary folders
Scripts/run-app.sh       # builds a sandboxed .app in .build/app/ and opens it
```

Nothing is installed in `/Applications`. The manual walkthroughs are
[specs/001-browse-library/quickstart.md](specs/001-browse-library/quickstart.md) and
[specs/002-photo-decisions/quickstart.md](specs/002-photo-decisions/quickstart.md).

## Working frame

| Role | Location |
|---|---|
| Architecture study | [docs/README.md](docs/README.md) |
| Durable rules | [.specify/memory/constitution.md](.specify/memory/constitution.md) |
| Slices | [specs/README.md](specs/README.md) |
| Reference mockup | [Maquette/maquette2.png](Maquette/maquette2.png) |

Spec Kit commands are invoked in the Cursor chat, not in the terminal:
`/speckit-constitution`, `/speckit-specify`, `/speckit-plan`, `/speckit-tasks`,
`/speckit-analyze`, `/speckit-implement`.

Each finished, tested and manually validated slice gets its own dedicated local
commit before the next one starts (builds, caches, catalogs and personal data
excluded; no push without an explicit request).
