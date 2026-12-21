<p align="center">
  <img src="Resources/AppIcon/MediaHubCulling-diaphragme.png" width="112" alt="MediaHub Culling icon">
</p>

<h1 align="center">MediaHub Culling</h1>

<p align="center">
  <strong>Sort your photos. Keep the best. Find the rest.</strong><br>
  A native macOS application with on-device AI content search.
</p>

<p align="center">
  macOS 14+ · Swift · SwiftUI &amp; AppKit · French &amp; English
</p>

<p align="center">
  <a href="https://github.com/bolet777/MediaHub_Culling/releases/latest/download/MediaHubCulling-macos-arm64.dmg"><img src="https://img.shields.io/badge/Download-macOS%20Apple%20Silicon-2ea44f?style=for-the-badge&labelColor=2ea44f&logo=apple&logoColor=white" alt="Download MediaHub Culling for Mac"></a>
</p>

<p align="center">
  <a href="https://github.com/bolet777/MediaHub_Culling/releases/latest">All releases</a>
  · Apple Silicon · open the disk image and drag MediaHub Culling to Applications
</p>

---

MediaHub Culling helps you browse photo folders, compare shots, and decide which ones to keep. Ratings, keywords, collections, and filters help you organize your selection. Content search lets you find photos by describing what they show, without tagging them first.

The interface features a dark theme with terracotta accents. Your photos stay in their folders, and the application stores its catalog locally.

**Actively developed.** Features and validation limitations are documented in the [specifications](specs/README.md). Building the application with content search requires a model package prepared separately from the repository.

## Download

[Download the disk image](https://github.com/bolet777/MediaHub_Culling/releases/latest/download/MediaHubCulling-macos-arm64.dmg) for a Mac with Apple silicon and macOS 14 or later. Open it, drag MediaHubCulling to Applications, then open it from Applications. The application is signed and notarized by Apple. The content search model is included: nothing else to download.

## Features

| Goal | Features |
| :--- | :--- |
| Browse a photo library | Multiple folder-based libraries, grid and list views, ascending or descending sorting, and year/month navigation for folders organized as `YYYY/MM`. The **View** menu can hide file names under thumbnails and keep the inspector visible when nothing is selected. |
| Pick the best shots | **Keep**, **Review**, and **Reject** decisions, 1–5 star ratings, multiple selection, and batch actions. Giving a photo 1–5 stars marks it **Kept** unless it is already Kept or Rejected. |
| Inspect the details | Large photo viewer, zoom up to 100%, panning, and side-by-side comparison of two photos. |
| Organize your selection | Manual collections, drag-and-drop into collections, and filter-based smart collections. |
| Use existing metadata | Read star ratings, keywords, and people's names embedded in the images, and manage keywords in the inspector. `.xmp` sidecar files are ignored. |
| Refine results | Combine filters for decisions, ratings, keywords, filenames, and formats. |
| Find a scene | On-device content search, such as “dog on a beach,” with results ranked by similarity, and **Find Similar Photos** from a thumbnail's context menu. |
| Browse DNG + JPEG pairs | Group unambiguous pairs, inspect either file, or display them separately. |

**Rejecting a photo does not delete it.** Culling decisions and star ratings are separate pieces of information. Removing stars, rereading a file, or opening an already rated photo never changes its decision. To mark existing rated photos as Kept, use **Keep photos that already have a rating…**: it shows the count per library before changing anything, and only affects undecided photos.

## A simple workflow

1. **Add a folder** as a library. For year/month navigation, choose the parent folder containing the year folders.
2. **Browse and compare** photos using the keyboard or inspector controls.
3. **Decide and rate**, one photo at a time or across a selection.
4. **Filter and organize** your results into collections.
5. **Search by content** when the local model is available and photos have been analyzed.

Libraries, collections, and decisions persist across launches. After another tool changes your files, use **Refresh** (`⌘R`) to rescan the library and reread its metadata.

**The last change wins.** When a file's rating was changed by another application (for example digiKam set to store metadata in the file), the reread value replaces the one shown, unless a Culling write is still pending. Culling never writes over an older version of a file.

## Content search, on your Mac

**Name** mode filters files by filename. **Content** mode lets you describe what you are looking for and press **Return** to search.

The application uses an mSigLIP model converted to Core ML. Images and search descriptions are processed locally, without sending photos to a remote service. The index persists across launches, and background analysis includes progress reporting, pause, and resume mechanisms.

**Find Similar Photos**, from a thumbnail's context menu, uses that photo as the reference and shows up to 30 analyzed photos ranked by visual proximity.

Search respects the current view and active filters. Results are ranked by similarity; a match is a suggestion. When no clear match stands out, the application says so and lets you show the closest photos anyway.

- **Analyzed formats:** JPEG, PNG, HEIC, and HEIF.
- **DNG + JPEG pairs:** the JPEG is used to analyze the pair.
- **Coverage:** results depend on which photos have already been analyzed and which formats are supported.

The model is embedded when the application bundle is assembled, using a local package **not included in the Git repository**. See [model package preparation](specs/045-modele-embarque/quickstart.md) and the [semantic search study](docs/05-recherche-semantique/README.md).

## Catalog and original files

Decisions, ratings, and collections are stored in a private SQLite catalog. Creating a collection or adding a photo to one does not move any files.

Writing certain metadata back to images requires explicit authorization. Granting access to a folder does not, by itself, authorize metadata changes.

| Information | File writing support |
| :--- | :--- |
| Star ratings | JPEG, PNG, classic TIFF, HEIC, and HEIF, subject to file structure and metadata checks. |
| Culling decisions | `digiKam:PickLabel` synchronization for compatible JPEG files. |
| Keywords | Compatible JPEG, PNG, TIFF, and HEIC/HEIF files, subject to the application's checks. |
| DNG | Changes remain in the catalog; the DNG file is not modified. |
| Collections | Catalog only. |

Clicking a star updates the display immediately. The file write runs in the background, without a message; a message appears only if the write fails. Before each write, the original bytes are saved to a temporary backup that is deleted once the written file has been verified, or used to put the original back if verification fails.

If a file is unsupported or writing is refused, the change remains in the catalog with an explicit status. Compatibility with other software depends on the format and metadata field; see the limitations in the [specifications](specs/README.md).

### No `.xmp` sidecars

MediaHub Culling **neither reads nor writes `.xmp` sidecar files**. Ratings, keywords, and people's names come only from the metadata embedded in the image itself, and every authorized write goes into the image file. Existing sidecars next to your photos are left untouched and ignored; no new sidecar is ever created. If another application keeps its metadata only in sidecars, configure it to write to the file instead (in digiKam: store metadata in the image file).

## Build and run

### Requirements

- **macOS 14 or later**, the project's declared minimum deployment target.
- A Swift toolchain compatible with the **Swift tools 5.9** package manifest and Apple's development tools.
- Git and network access to fetch the repository and Swift dependencies during setup.
- For the application with content search: a complete, verified **v2 semantic model package**.

The minimum macOS target does not imply that every image variant and workflow has been validated on every system version. Feature-specific limitations are recorded in `specs/`.

```bash
git clone https://github.com/bolet777/MediaHub_Culling.git
cd MediaHub_Culling
swift build
```

### Prepare the local model

Follow the [preparation instructions](specs/045-modele-embarque/quickstart.md) to produce or copy a complete v2 package: image encoder, text encoder, tokenizer, and integrity manifests. The application does not download this package automatically.

The expected source directory is `.vendor/semantic-msiglip-paquet-v2/`. To use another location:

```bash
export MEDIAHUB_SEMANTIC_MODEL_SOURCE="/path/to/model-package-v2"
```

**Without a valid package, the normal launch and installation scripts stop before replacing the application.** Building the Swift code alone and running ordinary tests do not require the model weights.

### Launch the development application

```bash
./Scripts/run-app.sh
```

This command builds and opens `.build/app/MediaHubCulling.app`. It preserves that application's catalog and preferences and does not install anything in `/Applications`.

To assemble the bundle without opening it, or prepare the isolated bundle used for verification:

```bash
./Scripts/run-app.sh --build
./Scripts/run-app.sh --isolated
```

The `--isolated` mode produces `.build/app-test/MediaHubCulling.app`, without an embedded model or automatic launch. This bundle is separate from the regular development application.

### Install a Release build

```bash
./Scripts/install-app.sh

# Or choose another existing directory
./Scripts/install-app.sh --destination "/path/to/directory"
```

The script assembles and signs `MediaHubCulling.app`, then installs it in `/Applications` by default. It preserves the existing catalog, folder permissions, and preferences.

`./Scripts/assemble-app.sh` performs the same Release build and writes an unsigned `dist/MediaHubCulling.app` without installing anything.

### Publish a release

Releases are built and published by hand from the maintainer's Mac (Apple silicon only). The version lives in `Config/version.env`: `MARKETING_VERSION` (X.Y.Z, tag `vX.Y.Z`) and `BUILD_NUMBER` (raised for every release).

One-time setup:

- [GitHub CLI](https://cli.github.com), logged in: `gh auth login`.
- A **Developer ID Application** certificate in the login keychain (an Apple Development certificate cannot be notarized).
- A notarization profile stored in the keychain. Create an app-specific password at [appleid.apple.com](https://appleid.apple.com), then run the command below; it asks for the password. The team ID is the 10-character code in parentheses in the certificate name. Another profile name can be given with `MEDIAHUB_NOTARY_PROFILE`.

  ```bash
  xcrun notarytool store-credentials mediahub-notary --apple-id <Apple ID> --team-id <team ID>
  ```

- The v2 semantic model package (see [Prepare the local model](#prepare-the-local-model)).

Then, for each release:

```bash
# 1. Raise MARKETING_VERSION and BUILD_NUMBER in Config/version.env, then commit on main.
# 2. Rehearse: build, sign and package into dist/, no notarization, no push, no release.
./publish.sh --dry-run          # add --skip-tests to skip ./Scripts/test.sh full
# 3. Publish.
./publish.sh
```

`./publish.sh` refuses to run outside a clean `main`, with an existing tag, or with a version or build number that was not raised. It runs `./Scripts/test.sh full`, assembles the app, signs it with the Developer ID certificate (hardened runtime, timestamp), notarizes and staples it, then builds `dist/MediaHubCulling-<version>-macos-arm64.dmg` (the app and a shortcut to Applications), signs, notarizes and staples it. It asks for confirmation before `git push` and again before `gh release create`. The release carries the versioned disk image and a copy named `MediaHubCulling-macos-arm64.dmg`, the file behind the download link. Disk images and `dist/` are never committed. No credential is printed or stored outside the keychain.

## Keyboard shortcuts

These shortcuts apply when the grid or photo viewer has focus, outside text fields.

| Key | Action |
| :--- | :--- |
| `P` | Keep |
| `R` | Review |
| `X` | Reject |
| `U` | Clear the decision |
| `1`–`5` | Set a star rating |
| `0` | Clear the rating |
| `Space` / double-click | Open the photo viewer |
| `Esc` / `Space` | Return from the photo viewer |
| `←` / `→` | Browse photos |
| `Z` | Toggle between fit-to-view and 100% |
| `C`, then `C` on another photo | Compare two photos |
| `Tab` while comparing | Switch the active pane |
| `⌘A` | Select all displayed photos |
| `⌘R` | Refresh the library |

During comparison, decisions and zoom apply to the **active pane**. Automatic advance is disabled in this view.

## Development and verification

| Module | Responsibility |
| :--- | :--- |
| `CullingCore` | Domain model, SQLite catalog via GRDB, and folder access. |
| `CullingMedia` | Discovery, metadata, image handling, controlled file writes, and semantic search. |
| `CullingMediaBlas` | Vector computation using Accelerate. |
| `MediaHubCulling` | SwiftUI interface, AppKit grid, and workflow coordination. |
| `SemanticPackageTool` | Semantic package verification and integrity marker generation. |

```bash
swift test

# Available verification profiles
./Scripts/test.sh core
./Scripts/test.sh fast
./Scripts/test.sh integration
./Scripts/test.sh ui
./Scripts/test.sh full
```

Tests use temporary images and folders among other fixtures. Tests with real model weights, measurements, and certain system checks are opt-in and documented separately. Verification reports distinguish automated tests from hands-on checks in the application.

| Documentation | Contents |
| :--- | :--- |
| [Architecture](docs/README.md) | Study, technical decisions, and implementation plan. |
| [Features and progress](specs/README.md) | Specifications, walkthroughs, and verification reports. |
| [Semantic search](docs/05-recherche-semantique/README.md) | Local model, indexing, and search experience. |
| [Project rules](.specify/memory/constitution.md) | Development and validation principles. |

To report a problem, open an [issue](https://github.com/bolet777/MediaHub_Culling/issues) with your macOS version, the affected file format, steps to reproduce, and expected behavior.

## License

The project's source code is distributed under the [MIT License](LICENSE).

Dependencies and the semantic model have their own terms. The application embeds the multilingual SigLIP model (`google/siglip-base-patch16-256-multilingual`, Apache License 2.0), converted to Core ML with FP16 weights; that conversion is a modification of the original checkpoint. The license texts, the modification notice, the attribution and the licenses of the Swift dependencies ship inside the application, in `Contents/Resources/Licenses/`. See [Resources/Licenses](Resources/Licenses/NOTICE.txt) and the [third-party notices](Resources/NOTICE-SemanticIndexing.txt).
