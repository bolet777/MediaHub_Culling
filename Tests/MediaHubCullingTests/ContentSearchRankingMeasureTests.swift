import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
import SwiftUI
@testable import MediaHubCulling
import XCTest

/// Slice 094 : **mesure**, jamais assertion de durée. Recherche par contenu, fenêtre de l'application affichée,
/// sur N photos synthétiques (sans fichier) dont chacune a un vecteur dans l'index. Une photo sur trois porte
/// « garder ».
///
/// Par tour : une recherche validée (délai jusqu'au résultat, plus long blocage du fil principal, temps occupé),
/// puis le filtre « garder » posé et retiré (reclassement immédiat sous le budget, en tâche de fond au-dessus).
/// `MEDIAHUB_MEASURE_SEARCH_N=…` remplace les deux tailles (10 000 sous le budget, 30 000 au-dessus) ;
/// `MEDIAHUB_MEASURE_SEARCH_BUDGET=…` règle le budget du classement immédiat (slice 095). Le filtre est aussi
/// mesuré sans recherche, pour isoler le coût de la grille.
/// Seul `CULLING_MEASURE_TESTS=1` l'exécute.
@MainActor
final class ContentSearchRankingMeasureTests: XCTestCase {
    private final class PassThroughTokenizer: ContentQueryTokenizing {
        func encode(_ text: String) throws -> TokenizedQuery {
            TokenizedQuery(ids: Array(repeating: Int32(3), count: 64), truncated: false, isEmpty: false)
        }
    }

    override func setUpWithError() throws {
        try super.setUpWithError()
        guard ProcessInfo.processInfo.environment["CULLING_MEASURE_TESTS"] == "1" else {
            throw XCTSkip("CULLING_MEASURE_TESTS=1 pour exécuter cette mesure.")
        }
    }

    func testContentSearchWithTheWindowShown() async throws {
        let sizes = ProcessInfo.processInfo.environment["MEDIAHUB_MEASURE_SEARCH_N"].flatMap(Int.init).map { [$0] }
            ?? [10_000, 30_000]
        for size in sizes { try await measure(syntheticPhotos: size) }
    }

    private func measure(syntheticPhotos count: Int) async throws {
        let library = try TemporaryLibrary(prefix: "culling-094-measure-lib")
        let support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-094-measure-\(UUID().uuidString)")
        let preferences = "culling-094-measure-\(UUID().uuidString)"
        defer {
            library.remove()
            try? FileManager.default.removeItem(at: support)
            UserDefaults().removePersistentDomain(forName: preferences)
        }
        try library.addImage("seed.jpg", format: .jpeg, shade: 0.4)
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(),
            preferences: UserDefaults(suiteName: preferences)!,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: .testMock(encoder: { _ in DeterministicSemanticImageEncoder() }),
            chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true }
        )
        defer { model.shutDown() }
        await model.start()?.value
        await model.add(folder: library.root)
        try await waitFor(seconds: 60) { model.photos.count == 1 && model.libraryRun.activeRun == nil }

        let catalog = try XCTUnwrap(model.catalog)
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        let synthetic = (0..<count).map { index in
            DiscoveredPhoto(
                relativePath: "bench/\(index / 1_000)/p\(index).jpg", fileExtension: "jpg", byteSize: 4_000_000,
                modifiedAt: Date(timeIntervalSince1970: 1_600_000_000 + Double(index)), state: .present
            )
        }
        _ = try catalog.upsertPhotos(synthetic, inLibrary: libraryID)
        try await waitFor(seconds: 300) { model.photos.count == count + 1 }
        let seedStart = DispatchTime.now().uptimeNanoseconds
        try Self.seedVectors(catalog: catalog, photos: model.photos)
        let seedMs = Self.ms(since: seedStart)
        try catalog.setDecisions(
            model.photos.enumerated().compactMap { offset, photo in
                offset % 3 == 0 ? DecisionChange(photoID: photo.id, decision: .keep) : nil
            }
        )
        let kept = (count + 1 + 2) / 3
        try await waitFor(seconds: 120) { model.decisionState.decisions.count == kept }

        attachSearch(to: model)
        if let budget = ProcessInfo.processInfo.environment["MEDIAHUB_MEASURE_SEARCH_BUDGET"].flatMap(Int.init) {
            model.contentSearchState.contentSearchRanking.synchronousEntryBudget = budget
        }
        let window = Self.hostWindow(model)
        defer { window.orderOut(nil) }
        try await Task.sleep(nanoseconds: 3_000_000_000)

        // Tour d'échauffement : corpus construit et mis en cache.
        model.validateContentSearch(description: "échauffement")
        try await waitForResult(model)
        try await Task.sleep(nanoseconds: 500_000_000)

        var searchMs: [Double] = [], searchStall: [Double] = [], searchBusy: [Double] = []
        // Indice 0 : filtre posé (moins d'entrées) ; indice 1 : filtre retiré.
        var toggles = [FilterSamples(), FilterSamples()]
        for round in 0..<6 {
            var ticker = MainStallTicker()
            ticker.start()
            try await Task.sleep(nanoseconds: 20_000_000)
            var start = DispatchTime.now().uptimeNanoseconds
            model.validateContentSearch(description: "requête \(round)")
            window.contentView?.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            try await waitForResult(model)
            searchMs.append(Self.ms(since: start))
            try await Task.sleep(nanoseconds: 300_000_000)
            searchStall.append(ticker.stop())
            searchBusy.append(ticker.busyMs)

            for direction in 0..<2 {
                toggles[direction].append(try await measureToggle(model, window: window, waitResult: true))
            }
        }
        // Classement immédiat seul, selon le nombre d'entrées (choix du budget, slice 095).
        if let vector = model.contentSearchController?.cachedQueryVector {
            let entries = try model.buildBrowseSnapshotForContentSearch().entries
            var line: [String] = []
            for size in [100, 250, 500, 1_000, 2_000, 4_000] where size <= entries.count {
                var samples: [Double] = []
                for _ in 0..<7 {
                    let start = DispatchTime.now().uptimeNanoseconds
                    _ = try model.rankContentSearchSynchronously(entries: Array(entries.prefix(size)), vector: vector)
                    samples.append(Self.ms(since: start))
                }
                line.append(String(format: "%d → %.1f", size, Self.median(samples)))
            }
            print("[094-measure] n=\(count) classement immédiat, méd ms par nombre d'entrées : " + line.joined(separator: " ; "))
        }
        // Sans recherche : coût du filtre seul (grille et fenêtre).
        model.removeContentSearchChip()
        try await Task.sleep(nanoseconds: 500_000_000)
        var plain = [FilterSamples(), FilterSamples()]
        for _ in 0..<6 {
            for direction in 0..<2 {
                plain[direction].append(try await measureToggle(model, window: window, waitResult: false))
            }
        }
        print(String(
            format: "[094-measure] n=%d fenêtre (vecteurs posés en %.0f ms) : recherche méd %.0f / p90 %.0f ms ; "
                + "plus long blocage méd %.0f / max %.0f ms ; occupé méd %.0f ms",
            count, seedMs, Self.median(searchMs), Self.p90(searchMs), Self.median(searchStall),
            searchStall.max() ?? 0, Self.median(searchBusy)
        ))
        let budget = model.contentSearchState.contentSearchRanking.synchronousEntryBudget
        for (label, samples) in [("recherche", toggles), ("sans recherche", plain)] {
            for (direction, name) in ["posé", "retiré"].enumerated() {
                let sample = samples[direction]
                print(String(
                    format: "[094-measure] n=%d budget %d filtre %@ (%@) : modèle méd %.0f ms ; dessin méd %.0f ms ; "
                        + "résultat méd %.0f ms ; plus long blocage méd %.0f / max %.0f ms ; occupé méd %.0f ms",
                    count, budget, name, label, Self.median(sample.model), Self.median(sample.draw),
                    Self.median(sample.result), Self.median(sample.stall), sample.stall.max() ?? 0,
                    Self.median(sample.busy)
                ))
            }
        }
    }

    private struct FilterSamples {
        var model: [Double] = [], draw: [Double] = [], result: [Double] = [], stall: [Double] = [], busy: [Double] = []

        mutating func append(_ one: (model: Double, draw: Double, result: Double, stall: Double, busy: Double)) {
            model.append(one.model)
            draw.append(one.draw)
            result.append(one.result)
            stall.append(one.stall)
            busy.append(one.busy)
        }
    }

    /// Un changement du filtre « garder » : temps dans le modèle, puis premier dessin, puis résultat de recherche.
    private func measureToggle(
        _ model: AppModel, window: NSWindow, waitResult: Bool
    ) async throws -> (model: Double, draw: Double, result: Double, stall: Double, busy: Double) {
        var ticker = MainStallTicker()
        ticker.start()
        try await Task.sleep(nanoseconds: 20_000_000)
        let start = DispatchTime.now().uptimeNanoseconds
        model.toggleDecisionFilter(.keep)
        let modelMs = Self.ms(since: start)
        window.contentView?.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        let drawMs = Self.ms(since: start) - modelMs
        if waitResult { try await waitForResult(model) }
        let resultMs = Self.ms(since: start)
        try await Task.sleep(nanoseconds: 300_000_000)
        let stall = ticker.stop()
        return (modelMs, drawMs, resultMs, stall, ticker.busyMs)
    }

    private func attachSearch(to model: AppModel) {
        let controller = ContentSearchController(
            dependencies: .init(
                tokenizer: PassThroughTokenizer(),
                textEncoder: MockSemanticTextEncoder(),
                vectorSpace: .testMockV1,
                prepareTextEncoder: {},
                rank: { [weak model] input in
                    guard let model else { throw CancellationError() }
                    return try await Task { @MainActor in
                        try await model.rankContentSearch(input: input)
                    }.value
                }
            )
        )
        model.replaceContentSearchControllerForTests(controller)
        model.applySemanticModelReadiness(.ready)
        model.applyContentSearchModelAvailability(.ready)
    }

    private static func seedVectors(catalog: Catalog, photos: [Photo]) throws {
        let space = SemanticVectorSpace.testMockV1
        let index = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: space)
        defer { try? index.shutDown() }
        let catalogID = try catalog.catalogInstanceID()
        let session = UUID()
        for photo in photos {
            let vector = try SemanticTestSupport.mockValidVector(space: space, seed: UInt8(truncatingIfNeeded: photo.id))
            let capture = try index.beginEncoding(
                photo: photo, vectorSpaceID: space.id, catalogInstanceID: catalogID, encodingSessionID: session
            )
            _ = try index.commitValid(
                capture: capture, vector: vector, expectedVectorByteCount: space.vectorByteLength,
                currentPhoto: photo, isCancelled: false
            )
        }
    }

    private static func hostWindow(_ model: AppModel) -> NSWindow {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 80, y: 60, width: 1_500, height: 950),
            styleMask: [.titled, .resizable, .closable, .fullSizeContentView], backing: .buffered, defer: false
        )
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.contentView = NSHostingView(rootView: AnyView(AppWindowRoot(model: model)))
        window.makeKeyAndOrderFront(nil)
        return window
    }

    private func waitForResult(_ model: AppModel) async throws {
        let deadline = Date().addingTimeInterval(120)
        while Date() < deadline {
            if case .result = model.contentSearch { return }
            try await Task.sleep(nanoseconds: 250_000)
        }
        XCTFail("résultat de recherche attendu")
    }

    private func waitFor(seconds: Double, _ condition: @MainActor () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition(), Date() < deadline { try await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertTrue(condition(), "condition non atteinte en \(seconds) s")
    }

    private static func ms(since start: UInt64) -> Double {
        Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
    }

    private static func median(_ values: [Double]) -> Double { values.sorted()[values.count / 2] }
    private static func p90(_ values: [Double]) -> Double {
        values.sorted()[Int(Double(values.count - 1) * 0.9)]
    }
}

/// Plus long intervalle entre deux réveils d'une tâche du fil principal qui dort 1 ms.
@MainActor
private struct MainStallTicker {
    private final class State {
        var longest: Double = 0
        var busy: Double = 0
    }

    private var task: Task<Void, Never>?
    private let state = State()
    var busyMs: Double { state.busy }

    mutating func start() {
        let state = state
        task = Task { @MainActor in
            var last = DispatchTime.now().uptimeNanoseconds
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000)
                let now = DispatchTime.now().uptimeNanoseconds
                let gap = Double(now - last) / 1e6
                state.longest = max(state.longest, gap)
                state.busy += max(0, gap - 1.2)
                last = now
            }
        }
    }

    mutating func stop() -> Double {
        task?.cancel()
        task = nil
        return state.longest
    }
}
