import AppKit
import Combine
import CullingCore
@testable import CullingMedia
import CullingTestSupport
import QuartzCore
import SwiftUI
@testable import MediaHubCulling
import XCTest

/// Slice 099 : **banc**, jamais assertion de durée. Fluidité de la galerie, fenêtre de l'application affichée
/// (1 445 × 752 pt), en mode « Nom » et sur un résultat « Contenu » stabilisé, à 10 000, 100 000 et 500 000 entrées.
///
/// Deux populations, rapportées séparément :
/// - `a1/…` et `a2/…` : photos réelles (JPEG fabriqués, écrits sans cache du système de fichiers). Ce sont les
///   seules demandes de miniatures mesurées. « Nom » parcourt `a1` ; « Contenu » ne trouve que `a2` (seules ces
///   photos ont un vecteur). Les deux parcours ont la même longueur et commencent donc tous deux à froid.
/// - `z/…` : entrées volontairement sans fichier, qui donnent au catalogue sa taille ; placées après, jamais
///   parcourues. Le banc vérifie qu'aucune n'est affichée.
///
/// Trois caches nommés séparément : mémoire de l'application (`ThumbnailDiskIndex`), vignettes sur disque (dossier
/// de cache du banc), système de fichiers (pages des originaux, mesurées par `mincore`).
///
/// Lancement et lecture : `specs/099-banc-fluidite-galerie/quickstart.md`, `Scripts/gallery-bench.sh`.
@MainActor
final class GalleryFluidityMeasureTests: XCTestCase {
    private final class PassThroughTokenizer: ContentQueryTokenizing {
        func encode(_ text: String) throws -> TokenizedQuery {
            TokenizedQuery(ids: Array(repeating: Int32(3), count: 64), truncated: false, isEmpty: false)
        }
    }

    private struct Fixture {
        let model: AppModel
        let window: NSWindow
        let grid: PhotoGridView
        let nameFiles: [URL]
        let contentFiles: [URL]
        let fsResidency: [String: Double]
        let fileless: Set<Int64>
        let contentIDs: Set<Int64>
    }

    private var settings = GalleryBenchSettings.fromEnvironment()
    private var output: BenchOutput!
    private var publishes = 0
    private var publishSink: AnyCancellable?

    override func setUpWithError() throws {
        try super.setUpWithError()
        guard ProcessInfo.processInfo.environment["CULLING_MEASURE_TESTS"] == "1" else {
            throw XCTSkip("CULLING_MEASURE_TESTS=1 pour exécuter ce banc.")
        }
        output = BenchOutput(url: settings.output)
    }

    func testGalleryFluidity() async throws {
        print("[099-bench] sortie : \(settings.output.path)")
        for size in settings.sizes {
            try await bench(entries: size)
        }
    }

    // MARK: - Une taille

    private func bench(entries: Int) async throws {
        let workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-099-bench-\(UUID().uuidString)")
        let preferences = "culling-099-bench-\(UUID().uuidString)"
        defer {
            try? FileManager.default.removeItem(at: workspace)
            UserDefaults().removePersistentDomain(forName: preferences)
        }
        let memoryAtStart = ProcessMemory.footprintMB()
        let setupStart = DispatchTime.now().uptimeNanoseconds
        let fixture = try await makeFixture(entries: entries, workspace: workspace, preferences: preferences)
        defer {
            fixture.window.orderOut(nil)
            fixture.model.shutDown()
        }
        let setupSeconds = Double(DispatchTime.now().uptimeNanoseconds - setupStart) / 1e9
        let model = fixture.model
        publishSink = model.objectWillChange.sink { [weak self] _ in self?.publishes += 1 }
        defer { publishSink = nil }

        let columns = GridMetrics.columns(forWidth: fixture.grid.bounds.width)
        let stride = GridMetrics.rowStride(
            forWidth: fixture.grid.bounds.width, displayMode: .thumbnails,
            showsFileNames: model.presentation.showThumbnailFileNames
        )
        // Même longueur dans les deux modes : 200 cellules (une page « Contenu »), moins la hauteur visible.
        let rows = (200 + columns - 1) / columns
        let visible = fixture.grid.contentView.bounds.height
        let distance = max(stride, CGFloat(rows) * stride - visible - stride)
        let context: [String: Any] = [
            "run": settings.runLabel, "entries": entries, "realPerRegion": settings.realPhotosPerRegion,
            "gridWidth": fixture.grid.bounds.width, "gridHeight": visible, "columns": columns,
            "rowStride": stride, "distance": distance, "speed": settings.speed,
            "progressInterval": fixture.model.semanticSession.progressThrottle.interval,
            "variant": settings.variant ?? "",
            "trace": GalleryTrace.isEnabled,
        ]
        output.append(context.merging([
            "kind": "setup", "setupSeconds": setupSeconds, "memoryAtStartMB": memoryAtStart,
            "memoryAfterSetupMB": ProcessMemory.footprintMB(),
            "conditions": BenchConditions.snapshot(window: fixture.window),
            "fsResidency": fixture.fsResidency,
        ]) { $1 })
        try await waitForGoSignal()

        var passIndex = 0
        func pass(_ phase: String, mode: String, cache: String) async throws {
            passIndex += 1
            let record = try await measurePass(fixture, distance: distance)
            let line = context.merging(record) { $1 }.merging([
                "kind": "pass", "phase": phase, "mode": mode, "cache": cache, "pass": passIndex,
            ]) { $1 }
            output.append(line)
            print("[099-bench] " + Self.describe(line))
        }

        // 1. « Nom », originaux hors du cache du système, aucune vignette.
        if settings.runs("name-cold") {
            FileSystemCache.evict(fixture.nameFiles)
            output.append(context.merging(["kind": "fs", "phase": "name-cold",
                                           "fsResident": FileSystemCache.residentFraction(fixture.nameFiles)]) { $1 })
            try await pass("name-cold", mode: "name", cache: "cold")
        }
        if settings.runs("name-warm") {
            for _ in 0..<3 { try await pass("name-warm", mode: "name", cache: "memory") }
        }
        // 1 bis. Sans défilement : plancher du relevé de reprise du fil principal, sans puis avec publications.
        if settings.runs("idle") {
            output.append(context.merging(try await measureIdle(phase: "idle")) { $1 })
            let idleAnalysis = AnalysisPublisher()
            idleAnalysis.start(model: model, total: entries, photosPerSecond: settings.analysisPhotosPerSecond)
            output.append(context.merging(try await measureIdle(phase: "idle-analysis")) { $1 })
            idleAnalysis.stop(model: model)
        }
        // 2. « Contenu », même distance ; les photos trouvées n'ont jamais été lues.
        try await enterContent(model, fixture: fixture)
        if settings.runs("content-cold") {
            FileSystemCache.evict(fixture.contentFiles)
            output.append(context.merging(["kind": "fs", "phase": "content-cold",
                                           "fsResident": FileSystemCache.residentFraction(fixture.contentFiles)]) { $1 })
            try await pass("content-cold", mode: "content", cache: "cold")
        }
        if settings.runs("content-warm") {
            for _ in 0..<3 { try await pass("content-warm", mode: "content", cache: "memory") }
        }
        // 2 bis. Sans défilement en « Contenu », sans puis avec publications de l'analyse (101).
        if settings.runs("content-idle") {
            output.append(context.merging(try await measureIdle(phase: "content-idle")) { $1 })
            let idleAnalysis = AnalysisPublisher()
            idleAnalysis.start(model: model, total: entries, photosPerSecond: settings.analysisPhotosPerSecond)
            output.append(context.merging(try await measureIdle(phase: "content-idle-analysis")) { $1 })
            idleAnalysis.stop(model: model)
        }
        // 3. Mémoire de l'application vidée, vignettes sur disque gardées.
        if settings.runs("content-disk") {
            model.thumbnails.discardDecodedImages()
            try await pass("content-disk", mode: "content", cache: "disk")
        }
        try await leaveContent(model)
        if settings.runs("name-disk") {
            model.thumbnails.discardDecodedImages()
            try await pass("name-disk", mode: "name", cache: "disk")
        }
        // 4. Analyse sémantique en cours (publications simulées à la cadence de l'indexeur).
        let analysis = AnalysisPublisher()
        if settings.runs("name-analysis") {
            analysis.start(model: model, total: entries, photosPerSecond: settings.analysisPhotosPerSecond)
            for _ in 0..<2 { try await pass("name-analysis", mode: "name", cache: "memory") }
            analysis.stop(model: model)
        }
        if settings.runs("content-analysis") {
            try await enterContent(model, fixture: fixture)
            analysis.start(model: model, total: entries, photosPerSecond: settings.analysisPhotosPerSecond)
            for _ in 0..<2 { try await pass("content-analysis", mode: "content", cache: "memory") }
            try await recordStatusText(model, phase: "content-analysis", context: context)
            analysis.stop(model: model)
            try await leaveContent(model)
        }
        // 4 bis. Même cadence de publications, avancement figé : le texte de la ligne d'état ne change plus.
        if settings.runs("content-analysis-frozen") {
            try await enterContent(model, fixture: fixture)
            analysis.start(model: model, total: entries, photosPerSecond: settings.analysisPhotosPerSecond,
                           frozenProgress: true)
            for _ in 0..<2 { try await pass("content-analysis-frozen", mode: "content", cache: "memory") }
            try await recordStatusText(model, phase: "content-analysis-frozen", context: context)
            analysis.stop(model: model)
            try await leaveContent(model)
        }
        // 5. Série prolongée : un passage par mode, en alternance, avec changement de mode à chaque fois.
        if settings.runs("endurance") {
            for index in 0..<settings.endurancePasses {
                if index % 2 == 0 {
                    try await pass("endurance", mode: "name", cache: "memory")
                } else {
                    try await enterContent(model, fixture: fixture)
                    try await pass("endurance", mode: "content", cache: "memory")
                    try await leaveContent(model)
                }
            }
        }
        output.append(context.merging([
            "kind": "end", "memoryAtEndMB": ProcessMemory.footprintMB(),
            "conditions": BenchConditions.snapshot(window: fixture.window),
            "accountedDecodedMB": Double(model.thumbnails.accountedDecodedBytes) / 1_048_576,
        ]) { $1 })
    }

    // MARK: - Un passage

    /// Fenêtre affichée, aucun défilement, même durée qu'un passage : relevé de reprise du fil principal seul.
    private func measureIdle(phase: String) async throws -> [String: Any] {
        try await Task.sleep(nanoseconds: 800_000_000)
        publishes = 0
        CountingHostingView.reset()
        let ticker = BenchStallTicker()
        ticker.start()
        try await Task.sleep(nanoseconds: 11_000_000_000)
        ticker.stop()
        let record: [String: Any] = [
            "kind": "idle", "phase": phase, "publishes": publishes,
            "main": ["longestStallMs": ticker.longest, "busyMs": ticker.busy,
                     "over17ms": ticker.over17, "over32ms": ticker.over32],
            "hosting": ["layouts": CountingHostingView.layouts,
                        "totalMs": Double(CountingHostingView.layoutNanoseconds) / 1e6],
        ]
        print("[099-bench] \(phase) : reprise max \(Int(ticker.longest)) ms, > 32 ms \(ticker.over32) ; publications \(publishes)")
        return record
    }

    private func measurePass(_ fixture: Fixture, distance: CGFloat) async throws -> [String: Any] {
        let grid = fixture.grid
        grid.contentView.scroll(to: .zero)
        grid.reflectScrolledClipView(grid.contentView)
        try await Task.sleep(nanoseconds: 800_000_000)
        GalleryTrace.reset()
        CountingHostingView.reset()
        publishes = 0
        let memoryBefore = ProcessMemory.footprintMB()
        let watch = ThumbnailWatch(fileless: fixture.fileless)
        let ticker = BenchStallTicker()
        ticker.start()
        let driver = ScrollDriver(grid: grid, distance: distance, speed: settings.speed) { now in
            watch.observe(grid, now: now)
        }
        let started = DispatchTime.now().uptimeNanoseconds
        await driver.run()
        let seconds = Double(DispatchTime.now().uptimeNanoseconds - started) / 1e9
        ticker.stop()
        let trace = TraceSummary.make()
        let hostingLayouts = CountingHostingView.layouts
        return [
            "seconds": seconds,
            "frames": driver.summary(),
            "main": ["longestStallMs": ticker.longest, "busyMs": ticker.busy,
                     "over17ms": ticker.over17, "over32ms": ticker.over32],
            "hosting": [
                "layouts": hostingLayouts,
                "totalMs": Double(CountingHostingView.layoutNanoseconds) / 1e6,
                "maxMs": Double(CountingHostingView.longestLayoutNanoseconds) / 1e6,
            ],
            "thumbs": watch.summary(),
            "publishes": publishes,
            "memoryBeforeMB": memoryBefore,
            "memoryAfterMB": ProcessMemory.footprintMB(),
            "accountedDecodedMB": Double(fixture.model.thumbnails.accountedDecodedBytes) / 1_048_576,
            "trace": trace,
        ]
    }

    // MARK: - Bibliothèque, modèle, fenêtre

    private func makeFixture(entries: Int, workspace: URL, preferences: String) async throws -> Fixture {
        let root = workspace.appendingPathComponent("library", isDirectory: true)
        let perRegion = settings.realPhotosPerRegion
        // Quelques images différentes (taille de 3,8 à 4,3 Mpx), réécrites chacune dans des fichiers distincts.
        var variants: [Data] = []
        for index in 0..<6 {
            variants.append(try NoteWriteMeasureTests.noisyJPEG(width: 2_400 + 40 * index, height: 1_600 + 24 * index))
        }
        var nameFiles: [URL] = [], contentFiles: [URL] = []
        var contents: [URL: Data] = [:]
        for index in 0..<perRegion {
            let name = root.appendingPathComponent(String(format: "a1/r%04d.jpg", index))
            contents[name] = variants[index % variants.count]
            nameFiles.append(name)
            let content = root.appendingPathComponent(String(format: "a2/r%04d.jpg", index))
            contents[content] = variants[(index + 3) % variants.count]
            contentFiles.append(content)
        }
        for (url, data) in contents { try FileSystemCache.writeUncached(data, to: url) }
        var residency: [String: Double] = [
            "afterWrite": FileSystemCache.residentFraction(nameFiles + contentFiles),
        ]

        let model = AppModel(
            catalogDirectory: workspace.appendingPathComponent("catalog"),
            cacheDirectory: workspace.appendingPathComponent("cache"),
            folders: OpenFolderAccess(),
            preferences: UserDefaults(suiteName: preferences)!,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: .testMock(encoder: { _ in DeterministicSemanticImageEncoder() }),
            chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true }
        )
        // L'analyse automatique lirait les originaux et réchaufferait le cache du système : jamais pendant le banc.
        model.semanticSession.testingAutoStartDelay = 86_400 * 365
        if let interval = settings.progressInterval {
            model.semanticSession.progressThrottle.interval = interval
        }
        await model.start()?.value
        await model.add(folder: root)
        try await waitFor(seconds: 120) { model.photos.count == 2 * perRegion && model.libraryRun.activeRun == nil }
        try await Task.sleep(nanoseconds: 1_000_000_000)
        residency["afterDiscovery"] = FileSystemCache.residentFraction(nameFiles + contentFiles)
        // La découverte a lu les originaux : leurs pages sont retirées du cache du système (sans `sudo`).
        FileSystemCache.evict(nameFiles + contentFiles)
        residency["afterEvict"] = FileSystemCache.residentFraction(nameFiles + contentFiles)

        let catalog = try XCTUnwrap(model.catalog)
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        let filelessCount = max(0, entries - 2 * perRegion)
        var batch: [DiscoveredPhoto] = []
        batch.reserveCapacity(50_000)
        for index in 0..<filelessCount {
            batch.append(DiscoveredPhoto(
                relativePath: "z/\(index / 1_000)/p\(index).jpg", fileExtension: "jpg", byteSize: 4_000_000,
                modifiedAt: Date(timeIntervalSince1970: 1_600_000_000 + Double(index)), state: .present
            ))
            if batch.count == 50_000 {
                _ = try catalog.upsertPhotos(batch, inLibrary: libraryID)
                batch.removeAll(keepingCapacity: true)
            }
        }
        if !batch.isEmpty { _ = try catalog.upsertPhotos(batch, inLibrary: libraryID) }
        try await waitFor(seconds: 900) { model.photos.count == 2 * perRegion + filelessCount }
        let fileless = Set(model.photos.filter { $0.relativePath.hasPrefix("z/") }.map(\.id))
        let contentPhotos = model.photos.filter { $0.relativePath.hasPrefix("a2/") }
        try Self.seedVectors(catalog: catalog, photos: contentPhotos)
        attachSearch(to: model)
        model.setSortDirection(.ascending)

        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 60, y: 60, width: 1_445, height: 752),
            styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false
        )
        window.contentView = CountingHostingView(rootView: AnyView(AppWindowRoot(model: model)))
        window.makeKeyAndOrderFront(nil)
        var grid: PhotoGridView?
        try await waitFor(seconds: 30) {
            grid = window.contentView?.firstDescendant(of: PhotoGridView.self)
            return grid.map { !$0.collectionView.indexPathsForVisibleItems().isEmpty } ?? false
        }
        try await Task.sleep(nanoseconds: 2_000_000_000)
        residency["afterWindow"] = FileSystemCache.residentFraction(nameFiles + contentFiles)
        return Fixture(
            model: model, window: window, grid: try XCTUnwrap(grid), nameFiles: nameFiles,
            contentFiles: contentFiles, fsResidency: residency, fileless: fileless,
            contentIDs: Set(contentPhotos.map(\.id))
        )
    }

    private func enterContent(_ model: AppModel, fixture: Fixture) async throws {
        model.validateContentSearch(description: "bench")
        let deadline = Date().addingTimeInterval(120)
        while Date() < deadline {
            if case .result = model.contentSearch, !model.displayedPhotos.isEmpty { break }
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        try await Task.sleep(nanoseconds: 1_000_000_000)
        guard case let .result(_, coverage, strength, _, showDespite) = model.contentSearch else {
            XCTFail("résultat « Contenu » attendu")
            return
        }
        let shown = model.displayedPhotos.map(\.id)
        XCTAssertTrue(shown.allSatisfy(fixture.contentIDs.contains), "le résultat ne doit contenir que des photos réelles")
        output.append([
            "kind": "content", "run": settings.runLabel, "entries": model.photos.count, "shown": shown.count,
            "strength": String(describing: strength), "showDespite": showDespite,
            "eligible": coverage.eligible, "entriesInView": coverage.entriesInView,
            "attenuated": model.contentSearchGridIsAttenuated,
            "statusLine": model.contentSearchStatusLineModel.map { String(describing: $0.surface) } ?? "none",
        ])
    }

    /// Texte de la ligne d'état à deux instants, une seconde d'écart : montre s'il change pendant l'analyse.
    private func recordStatusText(_ model: AppModel, phase: String, context: [String: Any]) async throws {
        func text() -> String {
            guard let line = model.contentSearchStatusLineModel else { return "" }
            return [line.primarySegment, line.secondarySegment ?? ""].joined(separator: " | ")
        }
        let first = text()
        try await Task.sleep(nanoseconds: 1_000_000_000)
        output.append(context.merging([
            "kind": "status", "phase": phase, "first": first, "second": text(),
        ]) { $1 })
    }

    private func leaveContent(_ model: AppModel) async throws {
        model.removeContentSearchChip()
        try await waitFor(seconds: 60) { !model.isContentSearchActive && model.displayedPhotos.count == model.photos.count }
        try await Task.sleep(nanoseconds: 500_000_000)
    }

    /// Enregistrement Instruments ciblé : pid écrit, puis attente du signal du script.
    private func waitForGoSignal() async throws {
        guard let marker = settings.marker else { return }
        try "\(getpid())".write(to: marker, atomically: true, encoding: .utf8)
        let go = URL(fileURLWithPath: marker.path + ".go")
        let deadline = Date().addingTimeInterval(180)
        while !FileManager.default.fileExists(atPath: go.path), Date() < deadline {
            try await Task.sleep(nanoseconds: 100_000_000)
        }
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

    private func waitFor(seconds: Double, _ condition: @MainActor () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition(), Date() < deadline { try await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertTrue(condition(), "condition non atteinte en \(seconds) s")
        if !condition() { throw XCTSkip("préparation du banc incomplète") }
    }

    private static func describe(_ line: [String: Any]) -> String {
        let frames = line["frames"] as? [String: Any] ?? [:]
        let thumbs = line["thumbs"] as? [String: Any] ?? [:]
        let main = line["main"] as? [String: Any] ?? [:]
        let hosting = line["hosting"] as? [String: Any] ?? [:]
        func number(_ dict: [String: Any], _ key: String) -> Double { (dict[key] as? NSNumber)?.doubleValue ?? 0 }
        return String(
            format: "n=%d %@ #%d : pilote >2P %d, >32ms %d, p95 %.1f, max %.1f ms ; reprise max %.1f ms ; hôte %d mises en page "
                + "%.1f ms (max %.1f) ; image à l'apparition %.0f %%, délai p95 %.0f ms ; publications %d ; mémoire %.0f Mio",
            line["entries"] as? Int ?? 0, line["phase"] as? String ?? "", line["pass"] as? Int ?? 0,
            Int(number(frames, "over2P")), Int(number(frames, "over32ms")), number(frames, "gapP95ms"),
            number(frames, "gapMaxms"), number(main, "longestStallMs"), Int(number(hosting, "layouts")),
            number(hosting, "totalMs"), number(hosting, "maxMs"), number(thumbs, "imageAtAppearPct"),
            number(thumbs, "latencyP95ms"), line["publishes"] as? Int ?? 0, line["memoryAfterMB"] as? Double ?? 0
        )
    }
}
