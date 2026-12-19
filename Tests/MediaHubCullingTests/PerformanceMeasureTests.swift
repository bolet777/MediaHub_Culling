import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 012, T004 : mesures M-A (grille) et M-A′ (modèle) de `specs/012-large-library-performance/measures.md`.
///
/// **Sur demande** (`CULLING_PERF_MEASURE=1`), **aucune assertion de durée**. N'emploie que l'API qui existe déjà
/// à `9c7918e` (`PhotoGridView.apply`, `AppModel`) : le même fichier mesure avant et après. Rien d'ordinaire n'est
/// asserté ici : les garanties de la grille sont dans `GridUpdateTests` et `GridReloadCharacterizationTests`.
@MainActor
final class PerformanceMeasureTests: XCTestCase {
    private var window: NSWindow!
    private var grid: PhotoGridView!
    private var thumbnails: ThumbnailLoader!
    private var cache: URL!

    override func setUp() async throws {
        guard PerfConfig.enabled else { return }
        _ = NSApplication.shared
        cache = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-perf-grid-\(UUID().uuidString)")
        thumbnails = ThumbnailLoader(cacheDirectory: cache)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        grid = PhotoGridView(frame: NSRect(x: 0, y: 0, width: 1200, height: 800))
        grid.collectionView.windowIsMainAndActive = { _ in true }
        grid.onSelectionGesture = { _ in .empty }
        window.contentView = grid
        window.makeKeyAndOrderFront(nil)
    }

    override func tearDown() async throws {
        window?.orderOut(nil)
        window = nil
        grid = nil
        if let cache { try? FileManager.default.removeItem(at: cache) }
    }

    // MARK: - M-A : changement de vue (temps d'interface)

    private var libraryCounter: Int64 = 100

    private func apply(_ list: [Photo], library: Int64, state: SelectionState) -> Double {
        PerfClock.seconds {
            grid.apply(
                photos: list, libraryID: library, rootURL: nil, thumbnails: thumbnails,
                selectedID: state.primary, selection: state, focusToken: 0, decisions: [:]
            )
        }
    }

    private func layout() -> Double {
        PerfClock.seconds { grid.layoutSubtreeIfNeeded() }
    }

    func testMeasureGridTransitionsWhenAsked() throws {
        guard PerfConfig.enabled, PerfConfig.wants("MA") else {
            throw XCTSkip("CULLING_PERF_MEASURE=1 pour M-A. Aucune assertion de durée.")
        }
        PerfReport.conditions()
        let t4Maximum = ProcessInfo.processInfo.environment["CULLING_PERF_T4_MAX"].flatMap { Int($0) } ?? Int.max

        for size in PerfConfig.gridSizes {
            if PerfConfig.budgetExhausted { PerfReport.note("MA", size: size, variant: "-", text: "budget-épuisé"); continue }
            let base = PerfFixtures.photos(size)
            let onePercent = base.enumerated().filter { $0.offset % 100 == 0 }.map(\.element)
            let half = base.enumerated().filter { $0.offset % 2 == 0 }.map(\.element)
            let selected = Array(onePercent.prefix(100)).map(\.id)
            let state = SelectionState(order: selected, anchor: selected.first)
            let reversed = Array(base.reversed())
            var modified = base
            for index in stride(from: 3, to: size, by: max(1, size / 100)).prefix(100) {
                modified[index].state = .unreadable
            }
            var grown = base
            let extra = PerfFixtures.photos(500, firstID: Int64(size) + 1_000_000)
            grown.insert(contentsOf: extra, at: size / 2)

            struct Step {
                let name: String
                let list: [Photo]
                let expectedSelected: Int
            }
            let steps: [Step] = [
                Step(name: "T1", list: onePercent, expectedSelected: selected.count),
                Step(name: "T2", list: base, expectedSelected: selected.count),
                Step(name: "T3", list: half, expectedSelected: selected.count),
                Step(name: "T4", list: reversed, expectedSelected: selected.count),
                Step(name: "T5", list: modified, expectedSelected: selected.count),
                Step(name: "T6", list: grown, expectedSelected: selected.count),
            ]
            var applyTimes: [String: [Double]] = [:]
            var layoutTimes: [String: [Double]] = [:]
            var correct: [String: Int] = [:]
            var originShift: [String: Double] = [:]
            var passesDone = 0

            for pass in 0..<(PerfConfig.warmups + PerfConfig.passes) {
                if PerfConfig.budgetExhausted { PerfReport.note("MA", size: size, variant: "-", text: "budget-épuisé après \(passesDone) passes"); break }
                let measured = pass >= PerfConfig.warmups
                func reset() {
                    libraryCounter += 1
                    _ = apply(base, library: libraryCounter, state: state)
                    grid.layoutSubtreeIfNeeded()
                    RunLoop.main.run(until: Date().addingTimeInterval(0.01))
                }
                func record(_ step: Step, afterReset: Bool) {
                    let originBefore = grid.contentView.bounds.origin.y
                    let applied = apply(step.list, library: libraryCounter, state: state)
                    let laidOut = layout()
                    let originAfter = grid.contentView.bounds.origin.y
                    let selectionOK = grid.collectionView.selectionIndexPaths.count == step.expectedSelected
                        && grid.selectedID == state.primary
                    if measured {
                        applyTimes[step.name, default: []].append(applied)
                        layoutTimes[step.name, default: []].append(applied + laidOut)
                        correct[step.name, default: 0] += selectionOK ? 1 : 0
                        originShift[step.name] = max(originShift[step.name] ?? 0, abs(originAfter - originBefore))
                    }
                }
                reset()
                // Le défilement part d'une position qui reste valable pour toutes les transitions.
                grid.contentView.scroll(to: NSPoint(x: 0, y: 600))
                grid.reflectScrolledClipView(grid.contentView)
                record(steps[0], afterReset: true)   // T1 : 100 % -> 1 %
                record(steps[1], afterReset: false)  // T2 : retour au tout
                record(steps[2], afterReset: false)  // T3 : -> 50 %
                reset()
                if size <= t4Maximum {
                    record(steps[3], afterReset: true) // T4 : ordre inversé (rechargement attendu)
                    reset()
                }
                record(steps[4], afterReset: true)     // T5 : 100 états modifiés
                reset()
                record(steps[5], afterReset: true)     // T6 : +500 photos au milieu
                passesDone += 1
            }

            for step in steps {
                guard let times = applyTimes[step.name], !times.isEmpty else {
                    PerfReport.note("MA", size: size, variant: step.name, text: "non mesuré")
                    continue
                }
                PerfStats(times).emit("MA", size: size, variant: step.name, metric: "apply", unit: "s")
                PerfStats(layoutTimes[step.name] ?? []).emit("MA", size: size, variant: step.name, metric: "apply+mise en page", unit: "s")
                PerfReport.emit("MA", size: size, variant: step.name, metric: "sélection exacte (passes)", value: Double(correct[step.name] ?? 0), unit: "sur \(times.count)")
                PerfReport.emit("MA", size: size, variant: step.name, metric: "déplacement max de l'origine", value: originShift[step.name] ?? 0, unit: "pt")
            }
        }
    }

    // MARK: - M-A′ : temps de modèle (changement de vue à 50 000 photos)

    func testMeasureModelViewChangeWhenAsked() async throws {
        guard PerfConfig.enabled, PerfConfig.wants("MA") else {
            throw XCTSkip("CULLING_PERF_MEASURE=1 pour M-A′. Aucune assertion de durée.")
        }
        let size = PerfConfig.gridSizes.max() ?? 50_000
        let support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-perf-model-\(UUID().uuidString)")
        let library = try TemporaryLibrary(prefix: "culling-perf-model-lib")
        let preferences = "culling-perf-model-\(UUID().uuidString)"
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferences)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil }
        )
        defer {
            model.shutDown()
            library.remove()
            try? FileManager.default.removeItem(at: support)
            UserDefaults().removePersistentDomain(forName: preferences)
        }
        await model.start()?.value
        await model.add(folder: library.root)
        try await PerfModel.wait("dossier vide découvert", timeout: 30) { model.libraryRun.activeRun == nil && model.photosLoaded }
        let catalog = try XCTUnwrap(PerfModel.catalog(of: model))
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        // Ajoute les photos après la découverte du dossier vide : la découverte ne les retire donc pas.
        let discovered = PerfFixtures.discovered(size)
        for chunk in stride(from: 0, to: size, by: 5_000) {
            try catalog.upsertPhotos(Array(discovered[chunk ..< min(chunk + 5_000, size)]), inLibrary: libraryID)
        }
        try await PerfModel.wait("\(size) photos publiées", timeout: 120) { model.photos.count == size }
        let all = try catalog.photos(inLibrary: libraryID)
        let members = stride(from: 0, to: all.count, by: 100).map { all[$0].id }
        let collection = try catalog.createManualCollection(libraryID: libraryID, name: "Mesure")
        try catalog.addPhotos(members, toCollection: collection.id)
        try await PerfModel.wait("collection publiée", timeout: 60) { model.collectionLists.manualCollections.contains { $0.id == collection.id } }

        var enter: [Double] = [], leave: [Double] = []
        for pass in 0..<(PerfConfig.warmups + PerfConfig.passes) {
            if PerfConfig.budgetExhausted { PerfReport.note("MA2", size: size, variant: "-", text: "budget-épuisé"); break }
            let start = PerfClock.now()
            model.selectManualCollection(id: collection.id)
            let entering = PerfClock.seconds(from: start)
            XCTAssertEqual(model.displayedPhotos.count, members.count)
            let back = PerfClock.now()
            model.leaveCollection()
            let leaving = PerfClock.seconds(from: back)
            XCTAssertEqual(model.displayedPhotos.count, size)
            if pass >= PerfConfig.warmups { enter.append(entering); leave.append(leaving) }
        }
        PerfStats(enter).emit("MA2", size: size, variant: "bibliothèque → collection de \(members.count)", metric: "modèle", unit: "s")
        PerfStats(leave).emit("MA2", size: size, variant: "collection → bibliothèque", metric: "modèle", unit: "s")
    }
}
