# MediaHubCulling
Trier et retrouver ses photos, avec une assistance IA facultative

## Status

Architecture study, Spec Kit working frame, thirteen closed slices.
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
[004-smart-collections](specs/004-smart-collections/spec.md): a keyword filter can be
saved as a smart collection of the displayed library ("Enregistrer comme collection…"),
listed in the sidebar with its rule and count, shown in one click (exactly the filter's photos),
renamed and deleted with a confirmation. A collection stores a rule, never photos; deleting one
touches no file and no sorting decision. Closed on 2026-12-01: covered by 397 automated tests (2 skipped by design) and by five manual
checks the user performed and passed the same day (add the demo folder, create the collection
with 8 photos, reopen it with navigation and `P`, keep it after quit and relaunch, rename then
delete without losing photos or decisions), kept separate in
[verification](specs/004-smart-collections/verification.md). The optional refresh trial (8 to 7 photos)
was **not** done by hand. `Scripts/demo-library.sh`
prepares a throwaway demo folder under `/tmp`.
[005-manual-collections](specs/005-manual-collections/spec.md): a photo can be put, one at a time,
into manual collections of its library (a "Collections" block in the right panel, a "COLLECTIONS" sidebar
section above the smart ones), shown in one click (exactly its members), removed (the neighbor photo is
selected), renamed and deleted with a confirmation. A membership moves no file and changes no decision.
Photos that vanish from the folder stay listed as missing, with their old path, and can be forgotten after
a confirmation; nothing is matched automatically (a renamed file is a new photo), and a file replaced in
place keeps its memberships (declared limit). **Closed on 2026-12-01: covered by 486 automated tests
(3 skipped by design) and by seven manual checks the user performed and passed the same day
(create and add three photos, keyboard after the menu, open and leave, remove with the neighbor
selected, persistence after relaunch, rename, delete without losing photos or decisions)**, kept
separate in [verification](specs/005-manual-collections/verification.md). The optional missing-photo
scenario was **not** tried by hand. `Scripts/demo-library.sh --vanish`
changes three named photos of a demo folder it created, to try the missing-photo case.
[006-people-from-metadata](specs/006-people-from-metadata/spec.md): the names of people already written in
the files (MWG and Microsoft face regions, IPTC "person shown") are read in the background with the keywords,
from the image and from its `.xmp` sidecar, with their source. A "PERSONNES" sidebar section lists them with
counters, one click shows exactly their photos, and a "Personnes" block in the right panel shows the names of
the selected photo. A keyword is never a person; no recognition is done, no file is written, and no face
geometry is stored. JPEG, TIFF and PNG are read fully; HEIC loses the MWG names (reported as "Lecture des noms
de personnes potentiellement incomplète", never as "no person"); GIF and WebP are read through their sidecars
only. **Closed on 2026-12-02: covered by 606 automated tests (5 skipped by design), checked by 16 mutations,
and by five manual checks the user performed and passed the same day**, kept separate in
[verification](specs/006-people-from-metadata/verification.md). The people refresh was **not** tried by hand;
compatibility with real digiKam files is **not** verified (synthetic fixtures only); HEIF is only tested
through an adapted fixture. `Scripts/demo-library.sh --people` prepares the demo folder (`--people-refresh`
changes two named files, once).
[007-year-month-navigation](specs/007-year-month-navigation/spec.md): a collapsible tree under the
displayed library lists the **years** (most recent first) and, inside each year, the **months** (January first)
of a library stored as `YYYY/MM` folders; one click shows exactly the photos of a year, a month, "Sans mois"
(in a year folder, outside a valid month folder) or "Hors structure" (everything else), and the counters add up
to the library total. **Select the parent folder that contains the years** (`Photos/` holding `2023/`, `2024/`):
the year is never guessed from the name of the chosen folder, so choosing `Photos/2024` puts everything under
"Hors structure". A year is exactly four ASCII digits from `0001` to `9999` and a month two digits from `01` to
`12`, read from the **folder names only**: this is a folder classification, never the shooting date. No table, no
migration, no file read or written. The people, collection and filter views now share one view-switching path
(`ViewScope`), checked by characterisation tests run before the refactor. **Closed on 2026-12-02: 694 automated tests
(7 skipped by design), 16 of 16 mutations detected, a 50,000-path measure of the index with its conditions, and
five manual checks the user performed and passed the same day** (tree and counters, period selection, selection
and decisions, view exclusivity, refresh and relaunch), kept separate in [verification](specs/007-year-month-navigation/verification.md). VoiceOver was **not** verified and a real
volume unmount was **not** tried. `Scripts/demo-library.sh --years` prepares the
demo folder (`--years-refresh` adds four files, once).
[008-photo-relocation](specs/008-photo-relocation/spec.md): when a photo file is renamed or moved inside
a library, its decisions and collections follow it, without reading file contents. **Delivery 1 was validated manually
by the user on 2026-12-02 (scenario details not recorded); delivery 2 (proposals to confirm, remembered refusals,
manual attachment) was validated by four manual checks the user performed on 2026-12-02. The slice is closed and committed locally.** Matching is **automatic only on APFS**
(file identifier + size + modification time to the nanosecond, a single link, a known volume, a valid earlier
observation, complete discovery, no ambiguity or conflict); a file replaced at the same path (new identifier), or a
file that disappeared, is **set aside** with its decisions kept, never applied to another image. A "Rapprochements"
sheet lists what was found, with an explanation, and can undo a match without moving any file (it refuses rather
than overwrite a later change). The suspect-folder guard is a heuristic added to, not replacing, the complete-discovery
checks. Delivery 2 shows a **proposal** (same size and modification time, or same path) for cases that are not
automatic, never as proof of identity; nothing is applied until the user confirms on a screen that lists both
photos, their decisions and what would happen, with **no preselected choice**; two different decisions require an
explicit choice, a refusal is remembered, an undo refuses rather than overwrite a later change, and a set-aside photo
can be attached by hand. 830 automated tests (10 skipped by design), 17 + 31 + 24 mutations detected (the last 24 cover a correction made after delivery 2: "Forget" can no longer silently remove the collections of a set-aside photo, and truncated lists now show exact totals and "Show more"); **delivery 2 validated by four manual checks the
user performed on 2026-12-02 (kept separate from the tests)**; reserves kept: pagination not checked graphically, VoiceOver, file systems other than APFS, really unmounted volumes, content-detection limits and end-to-end performance not measured; same-identifier content changes and editor safe-saves are documented
limits ([verification](specs/008-photo-relocation/verification.md)). `Scripts/demo-library.sh --relocation` prepares the
demo folder (`--relocation-move … rangement|remplacement|copie|retouche` changes it, once per step).
[009-photo-viewer](specs/009-photo-viewer/spec.md): open a photo large in place of the grid (Space or double-click;
← / → move through the displayed grid, Esc or Space come back), switch between **fitted** and **100 %** with `Z` (one image pixel =
one physical screen pixel, full resolution decoded on demand and never an enlarged thumbnail; 100 % is refused with
figures above 100 megapixels), pan, and keep deciding with `P` `R` `X` `U` on the photo shown. **Implemented and tested on 2026-12-02: 944 automated tests
(17 skipped by design), six mutations detected; the user performed five manual checks and passed them the same day (open and return, navigation, zoom and panning, small images and orientations, decisions and unreadable files; no further detail given, kept separate from the tests). The slice is closed and committed locally.**
Reserves kept: Retina zoom exactness not measured by hand, memory use, colour (the sidebar look is not validated), non-integer display scales, VoiceOver, macOS full screen, real photos, end-to-end performance;
a truncated JPEG is shown without a warning ([verification](specs/009-photo-viewer/verification.md)). `Scripts/demo-library.sh --viewer` prepares the demo folder (`--viewer-move … disparition|grande`
changes it, once per step).
[010-photo-comparison](specs/010-photo-comparison/spec.md): compare two shots side by side. `C` marks the selected photo (Esc cancels the mark),
`C` on another photo opens two panes; one pane is **active** (border and the word "Active") and it is the selected photo: `P` `R` `X` `U`, `Z`, panning and the
arrows act on it only, Tab or a click switches the active pane (the click moves and zooms nothing), the arrows replace the active photo skipping the other one.
No automatic advance while comparing (the option keeps its value and is greyed). Both panes share a memory budget of 100 megapixels: a second 100 % that would exceed it is refused
with figures, before any decoding. **Implemented and tested automatically on 2026-12-02: 1,041 tests (26 skipped by design), four mutations detected, memory measured on a
64 GB machine (peaks of about 730 to 950 MB for two 48-megapixel images; the pixel budget is not a guarantee of real memory). The user performed five manual checks and passed them the same day (open and leave, zoom and pane activation, decisions without automatic advance, independence of the valid pane, layout at the minimum width; no further detail given, kept separate from the tests; the disappearance and large-image steps are not claimed as tried by hand). The slice is closed and committed locally.** Not verified: real rendering, colour, non-integer display scales, VoiceOver, narrow panes, real photos
([verification](specs/010-photo-comparison/verification.md)). `Scripts/demo-library.sh --compare` prepares the demo folder (`--compare-move … disparition|grandes` changes it, once per step).
[011-multi-selection](specs/011-multi-selection/spec.md): select several photos (click, ⌘-click, ⇧-click, ⌘A), then apply one decision or add them to a manual collection in one transaction. The primary photo stays the one the preview shows. Grouped removal, shift+arrows and "new collection from the selection" are deferred. **Implemented and tested on 2026-12-02: 1,128 automated tests (30 skipped by design), three mutations detected. The user performed five manual checks and passed them the same day (multiple selection, grouped decisions and undo, adding to collections without duplicates, view transitions, a vanished photo; no further detail given, kept separate from the tests). The slice is closed and committed locally.** Not verified: the 20,000-photo measurement (not run), VoiceOver, non-integer display scales, real photos. Undo with ⌘Z works while the grid is first responder; a text field keeps its own undo, and the Annuler button is the explicit control ([verification](specs/011-multi-selection/verification.md)). `Scripts/demo-library.sh --selection` prepares the demo folder (`--selection-move … disparition` deletes `vue-37-a-supprimer.jpg`, once).
[012-large-library-performance](specs/012-large-library-performance/spec.md): no new feature; large libraries cost less. The grid decides in linear time what to update (full reload only past a bound or when the order changes, keeping the selection, the primary photo and the scroll position), the photo list is published only when it differs, discovery writes in growing batches and keyword reading writes in batches (one transaction per batch, one savepoint per photo, so a photo is still whole or absent). Progress now counts validated writes, and cancelling a reading abandons the unsaved batch (read again next time). **Closed on 2026-12-02: 1,214 automated tests (37 skipped by design), three mutations detected, before / after measurements on synthetic data (rediscovery at 20,000 photos: 1,000 transactions and 1,000 publications → 44 and 0). A decision made during a batch write waits longer than before (p95 2.5 → 17.9 ms at 5,000 photos; published, still under the threshold). The indexing comparison was reduced to 5,000 photos; the 20,000-photo reference was interrupted past 120 seconds. The user performed four manual checks and passed them the same day (refresh in the same view, open and refresh, library change during indexing, decisions during reading; kept separate from the tests and the measurements). No trial on a real photo library. The slice is closed and committed locally** ([verification](specs/012-large-library-performance/verification.md), [measures](specs/012-large-library-performance/measures-after.md)). `Scripts/demo-library.sh --performance` prepares a large demo folder.
[013-technical-reading](specs/013-technical-reading/spec.md): technical indicators on one to twelve selected photos (Laplacian variance, mean luminance, dark and light tone proportions). Native Swift calculations, not a Facet run and not an AI analysis, and not a sorting decision. JPEG and PNG only. **Closed on 2026-12-03: 1,242 automated tests on 2026-12-02 (37 skipped by design), targeted tests for the compact panel on 2026-12-03. The user accepted the panel and passed the five manual checks the same day, kept separate from the tests. Replacing a file and seeing the old numbers drop is not claimed as tried by hand. No trial on a real photo library** ([verification](specs/013-technical-reading/verification.md)).
The study is in [docs/README.md](docs/README.md) (in French).

## Build, test and try (macOS 14+, Xcode command line tools)

```bash
swift test               # automated tests, synthetic images in temporary folders
./Scripts/run-app.sh     # builds and opens the development app
./Scripts/install-app.sh # Release build, installs the .app (default: /Applications)
./Scripts/install-app.sh --destination <dossier>
```

`./Scripts/run-app.sh` is the habitual development launch. It rebuilds
`.build/app/MediaHubCulling.app` (`com.mediahub.MediaHubCulling`), asks the
running instance of that copy to quit when it is not writing, then opens the
rebuilt bundle. The catalog, folder permissions, libraries, collections and
decisions stay in that bundle's sandbox container. This command installs
nothing in `/Applications`. `.build/app-test/` remains available for automated
checks (`./Scripts/run-app.sh --isolated` builds it and does not launch it); it
is not the everyday app.

`./Scripts/install-app.sh` is the separate Release install. It compiles with
`-c release`, builds the icon, and assembles `MediaHubCulling.app` (binary,
`Info.plist`, `MediaHubCulling.icns`, sandbox entitlements and signature).
The default folder is `/Applications`; `--destination <dossier>` chooses
another existing folder and writes `<dossier>/MediaHubCulling.app`. An existing
bundle is moved aside to `MediaHubCulling.app.previous` in that same folder and
removed only after the new bundle is in place; if the replacement fails, the
previous bundle is put back. A running copy of that installed bundle is asked
to quit, then sent `SIGTERM`, and never force-stopped. If it is writing its
catalog, or does not exit, the script stops and leaves the installed bundle
unchanged. The sandbox container, catalog, bookmarks and preferences are not
deleted or reset. The development app in `.build/app` is neither quit nor
replaced. A failed compile quits nothing and replaces nothing.

The application icon keeps the transparent copper diaphragm in
[Resources/AppIcon/MediaHubCulling-diaphragme.png](Resources/AppIcon/MediaHubCulling-diaphragme.png),
a byte copy of `MediaHub_Culling-diaphragme-1024.png`. A transparent icon was
previously filled by macOS with its light gray plate. `./Scripts/build-icon.sh`
leaves that PNG unchanged, paints a separate opaque dark bronze ground behind
it (full square, no rounded mask and no border), and writes
`Resources/AppIcon/MediaHubCulling.icns`. `./Scripts/run-app.sh` and
`./Scripts/install-app.sh` run that step and copy the `.icns` into the bundle
(`CFBundleIconFile`). To replace the
drawing, put the new transparent PNG at both the source path and the resource
path, then run `./Scripts/build-icon.sh`.

The manual walkthroughs are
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
