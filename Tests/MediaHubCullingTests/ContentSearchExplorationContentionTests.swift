import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Mesure Release : la recherche par contenu pendant une exploration simulée.
/// Opt-in : `MEDIAHUB_SEARCH_CONTENTION=1`. Doubles seulement, aucun modèle réel.
@MainActor
final class ContentSearchExplorationContentionTests: XCTestCase {
    private let photoCount = 12_048
    private let vectorCount = 64

    func testMeasureSearchDuringSimulatedExploration() async throws {
        guard ProcessInfo.processInfo.environment["MEDIAHUB_SEARCH_CONTENTION"] == "1" else {
            throw XCTSkip("MEDIAHUB_SEARCH_CONTENTION=1")
        }
        let host = try await Host.make()
        defer { host.close() }
        var lines: [String] = []
        func note(_ line: String) {
            lines.append(line)
            print("[contention] \(line)")
        }

        let insertStart = CFAbsoluteTimeGetCurrent()
        try host.insertPhotos(count: photoCount)
        try await Host.waitUntil { host.model.photos.count == photoCount }
        note(String(format: "insertion %d photos %.0f ms", photoCount, ms(since: insertStart)))

        let indexStart = CFAbsoluteTimeGetCurrent()
        try host.indexFirstPhotos(count: vectorCount)
        note(String(format: "index %d vecteurs %.0f ms", vectorCount, ms(since: indexStart)))

        let vector = try await MockSemanticTextEncoder().encode(ids: Array(repeating: Int32(3), count: 64))
        let input = ContentSearchRankingInput(queryVector: vector, generation: 1)

        let idleRank = try await timed { try await host.model.rankContentSearch(input: input) }
        note(String(format: "classement seul, exploration arrêtée : %.0f ms", idleRank))

        let held = Hold()
        let catalog = try XCTUnwrap(host.model.catalog)
        let libraryID = host.libraryID
        let exploration = Task.detached {
            await FileActivitySerializer.shared.run {
                held.markHeld()
                let until = Date().addingTimeInterval(1.6)
                var tick = 0
                while Date() < until {
                    tick += 1
                    try? writeContentionTouch(catalog: catalog, libraryID: libraryID, tick: tick)
                    Thread.sleep(forTimeInterval: 0.04)
                }
            }
            held.markReleased()
        }
        await held.waitUntilHeld()
        let duringRank = try await timed { try await host.model.rankContentSearch(input: input) }
        note(String(format: "classement pendant verrou d'exploration + écritures catalogue : %.0f ms", duringRank))
        let lagDuring = await mainActorLagMilliseconds()
        note(String(format: "délai pour reprendre le fil principal pendant l'exploration : %.0f ms", lagDuring))
        await exploration.value
        let afterRank = try await timed { try await host.model.rankContentSearch(input: input) }
        note(String(format: "classement après exploration : %.0f ms", afterRank))

        host.attachSearch()
        let quiet = await host.observeSearch(seconds: 2.0, churn: false)
        note(quiet.line(prefix: "interface sans exploration"))

        host.model.removeContentSearchChip()
        let busy = Task.detached {
            let until = Date().addingTimeInterval(2.2)
            var tick = 0
            while Date() < until {
                tick += 1
                try? writeContentionTouch(catalog: catalog, libraryID: libraryID, tick: tick + 10_000)
                try? await Task.sleep(nanoseconds: 30_000_000)
            }
        }
        try await Task.sleep(nanoseconds: 80_000_000)
        let duringUI = await host.observeSearch(seconds: 2.0, churn: true)
        note(duringUI.line(prefix: "interface pendant exploration (liste republée)"))
        await busy.value

        host.model.removeContentSearchChip()
        let settled = await host.observeSearch(seconds: 2.0, churn: false)
        note(settled.line(prefix: "interface après exploration"))

        let report = lines.joined(separator: "\n") + "\n"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("mediahub-search-contention.txt")
        try report.write(to: url, atomically: true, encoding: .utf8)
        note("rapport \(url.path)")
        XCTAssertGreaterThan(idleRank, 0)
    }

    private func ms(since start: CFAbsoluteTime) -> Double {
        (CFAbsoluteTimeGetCurrent() - start) * 1000
    }

    private func timed(_ body: () async throws -> Void) async rethrows -> Double {
        let start = CFAbsoluteTimeGetCurrent()
        try await body()
        return ms(since: start)
    }

    private func mainActorLagMilliseconds() async -> Double {
        await Task.detached {
            let start = CFAbsoluteTimeGetCurrent()
            await MainActor.run { }
            return (CFAbsoluteTimeGetCurrent() - start) * 1000
        }.value
    }
}

private func writeContentionTouch(catalog: Catalog, libraryID: Int64, tick: Int) throws {
    let photo = DiscoveredPhoto(
        relativePath: String(format: "2024/01/img-%05d.jpg", (tick % 40) + 1),
        fileExtension: "jpg",
        byteSize: 10_000 + Int64(tick),
        modifiedAt: Date(timeIntervalSince1970: Double(tick) + 80_000),
        state: .present
    )
    try catalog.upsertPhotos([photo], inLibrary: libraryID)
}

private final class Hold: @unchecked Sendable {
    private let lock = NSLock()
    private var held = false
    private var released = false

    func markHeld() {
        lock.lock()
        held = true
        lock.unlock()
    }

    func markReleased() {
        lock.lock()
        released = true
        lock.unlock()
    }

    func waitUntilHeld() async {
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            lock.lock()
            let ready = held
            lock.unlock()
            if ready { return }
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }
}

private struct SearchObservation: Sendable {
    var firstResultMs: Double?
    var stableResultMs: Double?
    var searchingAfterResult: Int
    var attenuatedSamples: Int
    var samples: Int

    func line(prefix: String) -> String {
        let first = firstResultMs.map { String(format: "%.0f ms", $0) } ?? "jamais"
        let stable = stableResultMs.map { String(format: "%.0f ms", $0) } ?? "jamais"
        return "\(prefix) : premier résultat \(first), résultat stable \(stable), retours à « en cours » après un résultat \(searchingAfterResult), grisé \(attenuatedSamples)/\(samples)"
    }
}

@MainActor
private struct Host {
    let support: URL
    let library: TemporaryLibrary
    let model: AppModel
    let preferences: UserDefaults
    let libraryID: Int64

    static func make() async throws -> Host {
        let support = FileManager.default.temporaryDirectory
            .appendingPathComponent("content-search-contention-\(UUID().uuidString)")
        let library = try TemporaryLibrary(prefix: "content-search-contention-lib")
        let preferencesName = "content-search-contention-\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: preferencesName)!
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(),
            preferences: preferences,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: .testMock(encoder: { _ in DeterministicSemanticImageEncoder() }),
            chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true }
        )
        await model.start()?.value
        await model.add(folder: library.root)
        try await waitUntil {
            model.photosLoaded && model.libraryRun.activeRun == nil && model.selectedLibraryID != nil
        }
        guard let libraryID = model.selectedLibraryID else {
            throw XCTSkip("bibliothèque absente")
        }
        return Host(
            support: support, library: library, model: model, preferences: preferences, libraryID: libraryID
        )
    }

    func close() {
        model.shutDown()
        library.remove()
        try? FileManager.default.removeItem(at: support)
        preferences.removePersistentDomain(forName: preferences.dictionaryRepresentation().keys.first ?? "")
    }

    func insertPhotos(count: Int) throws {
        guard let catalog = model.catalog else { throw CancellationError() }
        for batchStart in stride(from: 0, to: count, by: 2_000) {
            let end = min(batchStart + 2_000, count)
            let batch = (batchStart..<end).map { index in
                DiscoveredPhoto(
                    relativePath: String(format: "2024/01/img-%05d.jpg", index + 1),
                    fileExtension: "jpg",
                    byteSize: 10_000 + Int64(index),
                    modifiedAt: Date(timeIntervalSince1970: Double(index + 1)),
                    state: .present
                )
            }
            try catalog.upsertPhotos(batch, inLibrary: libraryID)
        }
    }

    func indexFirstPhotos(count: Int) throws {
        guard let catalog = model.catalog else { throw CancellationError() }
        let space = SemanticVectorSpace.testMockV1
        let index = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: space)
        defer { try? index.shutDown() }
        let catalogID = try catalog.catalogInstanceID()
        let session = UUID()
        for photo in model.photos.prefix(count) {
            let vector = try SemanticTestSupport.mockValidVector(space: space, seed: UInt8(truncatingIfNeeded: photo.id))
            let capture = try index.beginEncoding(
                photo: photo, vectorSpaceID: space.id, catalogInstanceID: catalogID, encodingSessionID: session
            )
            _ = try index.commitValid(
                capture: capture,
                vector: vector,
                expectedVectorByteCount: space.vectorByteLength,
                currentPhoto: photo,
                isCancelled: false
            )
        }
    }

    func attachSearch() {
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

    func observeSearch(seconds: Double, churn: Bool) async -> SearchObservation {
        let start = CFAbsoluteTimeGetCurrent()
        model.validateContentSearch(description: "chien")
        var firstResult: Double?
        var stableSince: CFAbsoluteTime?
        var stableResult: Double?
        var sawResult = false
        var searchingAfterResult = 0
        var wasSearching = false
        var attenuated = 0
        var samples = 0
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            samples += 1
            let now = CFAbsoluteTimeGetCurrent()
            let searching: Bool
            switch model.contentSearch {
            case .preparing, .searching:
                searching = true
            case .result:
                searching = false
                if firstResult == nil { firstResult = (now - start) * 1000 }
                sawResult = true
            default:
                searching = false
            }
            if sawResult, searching, !wasSearching { searchingAfterResult += 1 }
            wasSearching = searching
            if model.contentSearchGridIsAttenuated { attenuated += 1 }
            if case .result = model.contentSearch {
                if stableSince == nil { stableSince = now }
                if stableResult == nil, let stableSince, now - stableSince >= 0.4 {
                    stableResult = (stableSince - start) * 1000
                }
            } else {
                stableSince = nil
                stableResult = nil
            }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        _ = churn
        return SearchObservation(
            firstResultMs: firstResult,
            stableResultMs: stableResult,
            searchingAfterResult: searchingAfterResult,
            attenuatedSamples: attenuated,
            samples: samples
        )
    }

    static func waitUntil(_ condition: () -> Bool, timeout: TimeInterval = 20) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await Task.yield()
        }
        XCTAssertTrue(condition())
    }
}

@MainActor
final class ContentSearchExplorationBehaviorTests: XCTestCase {
    func testGridExplanationClearsAndSearchStaysWhenRerankWouldHaveLooped() async throws {
        let host = try await SmallHost.make(photoCount: 4)
        defer { host.close() }
        host.model.startSemanticIndexing()
        try await SmallHost.waitUntil { host.model.semanticIndexingStatus.phase == .idle }
        let ranks = RankCounter()
        host.attachSearch(counter: ranks)
        host.model.contentSearchState.contentSearchRanking.synchronousEntryBudget = 0
        host.model.validateContentSearch(description: "chien")
        try await SmallHost.waitUntil {
            if case .searching = host.model.contentSearch { return true }
            if case .preparing = host.model.contentSearch { return true }
            return false
        }
        let explanation = try XCTUnwrap(host.model.contentSearchGridExplanation)
        XCTAssertTrue(
            explanation == ContentSearchText.rankingInProgress || explanation == ContentSearchText.preparingModel,
            explanation
        )
        XCTAssertTrue(host.model.contentSearchGridIsAttenuated)
        try await SmallHost.waitUntil {
            if case .result = host.model.contentSearch { return true }
            return false
        }
        let generation = host.model.contentSearchController?.latestGeneration
        try await Task.sleep(nanoseconds: 450_000_000)
        guard case .result = host.model.contentSearch else {
            return XCTFail("le classement est revenu en cours")
        }
        XCTAssertNil(host.model.contentSearchGridExplanation)
        let weakDim = host.model.contentSearchWeakMatchPresentation?.gridDimmedForWeakMatch == true
        XCTAssertEqual(host.model.contentSearchGridIsAttenuated, weakDim)
        XCTAssertEqual(host.model.contentSearchController?.latestGeneration, generation)
        XCTAssertEqual(ranks.count, 1)
        XCTAssertEqual(host.model.contentSearchAnalysisStatusText, ContentSearchText.Analysis.completeInView)
        let headerLabel = host.model.contentSearchHeaderAccessibilityLabel()
        XCTAssertTrue(
            headerLabel.contains(ContentSearchText.Analysis.finished)
                || headerLabel.contains(ContentSearchText.Analysis.completeInView),
            headerLabel
        )
    }

    func testExplorationWritesDoNotRestartADisplayedSearch() async throws {
        let host = try await SmallHost.make(photoCount: 3)
        defer { host.close() }
        host.model.startSemanticIndexing()
        try await SmallHost.waitUntil { host.model.semanticIndexingStatus.phase == .idle }
        host.attachSearch(counter: RankCounter())
        host.model.contentSearchState.contentSearchRanking.synchronousEntryBudget = 0
        host.model.validateContentSearch(description: "chien")
        try await SmallHost.waitUntil {
            if case .result = host.model.contentSearch { return true }
            return false
        }
        let generation = host.model.contentSearchController?.latestGeneration
        let hold = BehaviorHold()
        let exploration = Task.detached {
            await FileActivitySerializer.shared.run {
                hold.markHeld()
                while !hold.isReleased {
                    Thread.sleep(forTimeInterval: 0.01)
                }
            }
        }
        await hold.waitUntilHeld()
        defer { hold.release() }
        host.model.refresh()
        try await SmallHost.waitUntil {
            if case .running = host.model.libraryRun.discovery { return true }
            return false
        }
        guard let catalog = host.model.catalog, let libraryID = host.model.selectedLibraryID else {
            return XCTFail("catalogue absent")
        }
        try catalog.upsertPhotos([
            DiscoveredPhoto(
                relativePath: "2024/01/ajoutee.jpg",
                fileExtension: "jpg",
                byteSize: 20_000,
                modifiedAt: Date(),
                state: .present
            )
        ], inLibrary: libraryID)
        try await SmallHost.waitUntil { host.model.photos.count == 4 }
        guard case .result = host.model.contentSearch else {
            return XCTFail("l'exploration a relancé le classement")
        }
        XCTAssertEqual(host.model.contentSearchController?.latestGeneration, generation)
        XCTAssertNil(host.model.contentSearchGridExplanation)
        hold.release()
        _ = await exploration.value
        try await SmallHost.waitUntil { host.model.libraryRun.activeRun == nil }
    }
}

private final class RankCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
    func increment() {
        lock.lock()
        value += 1
        lock.unlock()
    }
}

private final class BehaviorHold: @unchecked Sendable {
    private let lock = NSLock()
    private var held = false
    private var released = false
    var isReleased: Bool {
        lock.lock()
        defer { lock.unlock() }
        return released
    }
    func markHeld() {
        lock.lock()
        held = true
        lock.unlock()
    }
    func release() {
        lock.lock()
        released = true
        lock.unlock()
    }
    func waitUntilHeld() async {
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            lock.lock()
            let ready = held
            lock.unlock()
            if ready { return }
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }
}

@MainActor
private struct SmallHost {
    let support: URL
    let library: TemporaryLibrary
    let model: AppModel

    static func make(photoCount: Int) async throws -> SmallHost {
        let support = FileManager.default.temporaryDirectory
            .appendingPathComponent("content-search-behavior-\(UUID().uuidString)")
        let library = try TemporaryLibrary(prefix: "content-search-behavior-lib")
        let preferences = UserDefaults(suiteName: "content-search-behavior-\(UUID().uuidString)")!
        for index in 0..<photoCount {
            try library.addImage(
                String(format: "2024/01/img-%02d.jpg", index + 1),
                format: .jpeg,
                shade: Double(index) / 10
            )
        }
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(),
            preferences: preferences,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: .testMock(encoder: { _ in DeterministicSemanticImageEncoder() }),
            chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true }
        )
        await model.start()?.value
        await model.add(folder: library.root)
        try await waitUntil { model.photos.count == photoCount && model.libraryRun.activeRun == nil }
        return SmallHost(support: support, library: library, model: model)
    }

    func close() {
        model.shutDown()
        library.remove()
        try? FileManager.default.removeItem(at: support)
    }

    func attachSearch(counter: RankCounter) {
        let controller = ContentSearchController(
            dependencies: .init(
                tokenizer: PassThroughTokenizer(),
                textEncoder: MockSemanticTextEncoder(),
                vectorSpace: .testMockV1,
                prepareTextEncoder: {},
                rank: { [weak model] input in
                    counter.increment()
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

    static func waitUntil(_ condition: () -> Bool, timeout: TimeInterval = 8) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await Task.yield()
        }
        XCTAssertTrue(condition())
    }
}

private final class PassThroughTokenizer: ContentQueryTokenizing {
    func encode(_ text: String) throws -> TokenizedQuery {
        TokenizedQuery(ids: Array(repeating: Int32(3), count: 64), truncated: false, isEmpty: false)
    }
}
