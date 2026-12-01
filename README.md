# MediaHubCulling
Trier et retrouver ses photos, avec une assistance IA facultative

## Status

Architecture study, Spec Kit working frame, and the first slice
([001-browse-library](specs/001-browse-library/spec.md)): choose a folder, browse
its photos in a grid, preview one, find the library again after a relaunch.
The study is in [docs/README.md](docs/README.md) (in French).

## Build, test and try (macOS 14+, Xcode command line tools)

```bash
swift test               # automated tests, synthetic images in temporary folders
Scripts/run-app.sh       # builds a sandboxed .app in .build/app/ and opens it
```

Nothing is installed in `/Applications`. The manual walkthrough is
[specs/001-browse-library/quickstart.md](specs/001-browse-library/quickstart.md).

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
