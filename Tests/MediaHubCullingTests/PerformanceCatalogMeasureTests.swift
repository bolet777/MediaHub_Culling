import AppKit
@testable import CullingCore
import CullingMedia
import CullingTestSupport
import Foundation
import GRDB
@testable import MediaHubCulling
import XCTest

/// Slice 012, T004 : mesures M-B, M-C et M-D de `specs/012-large-library-performance/measures.md`.
///
/// **Sur demande** (`CULLING_PERF_MEASURE=1`), **aucune assertion de durée**, données et dossiers **temporaires**.
/// Le fichier n'emploie que l'API qui existe déjà à `9c7918e` (`LibraryDiscovery(catalog:batchSize:)`,
/// `KeywordIndexer(catalog:reader:)`, `Catalog.upsertPhotos`, `AppModel`) : le même fichier mesure avant et après.
/// Le plan le plaçait dans `CullingMediaTests` ; il vit ici parce qu'il emploie le vrai `AppModel`
/// (écart consigné dans `measures-before.md`).
@MainActor
final class PerformanceCatalogMeasureTests: XCTestCase {
    private func skipUnlessAsked(_ scenario: String) throws {
        guard PerfConfig.enabled, PerfConfig.wants(scenario) else {
            throw XCTSkip("CULLING_PERF_MEASURE=1 (et CULLING_PERF_ONLY ⊇ \(scenario)). Aucune assertion de durée.")
        }
    }

    private var slowPassSeen: [String: Bool] = [:]

    /// Faut-il lancer une passe de plus ? Non si le budget est épuisé ou si la première passe a déjà dépassé le budget lent.
    private func shouldContinue(_ scenario: String, size: Int, variant: String) -> Bool {
        if PerfConfig.budgetExhausted {
            PerfReport.note(scenario, size: size, variant: variant, text: "budget-épuisé")
            return false
        }
        if slowPassSeen["\(scenario)|\(variant)"] == true {
            PerfReport.note(scenario, size: size, variant: variant, text: "passes suivantes non lancées (première passe > \(Int(PerfConfig.slowPassSeconds)) s)")
            return false
        }
        return true
    }

    private func noteSlow(_ scenario: String, variant: String, seconds: Double) {
        if seconds > PerfConfig.slowPassSeconds { slowPassSeen["\(scenario)|\(variant)"] = true }
    }

    // MARK: - M-B : redécouverte inchangée

    /// Les écritures de la redécouverte rejouées dans le catalogue, **sans** lire de fichier.
    private func replay(_ world: PerfWorld, count: Int, sizes: [Int]) throws -> Double {
        let discovered = PerfFixtures.discovered(count)
        var index = 0
        var sizeIndex = 0
        return try PerfClock.seconds {
            while index < discovered.count {
                let size = sizes[min(sizeIndex, sizes.count - 1)]
                try world.catalog.upsertPhotos(Array(discovered[index ..< min(index + size, discovered.count)]), inLibrary: world.libraryID)
                index += size
                sizeIndex += 1
            }
        }
    }

    private func constantSchedule(_ size: Int, count: Int) -> [Int] { [size] }

    private func growingSchedule(first: Int, maximum: Int) -> [Int] {
        var sizes: [Int] = []
        var current = first
        while current < maximum { sizes.append(current); current *= 2 }
        sizes.append(max(first, maximum))
        return sizes
    }

    func testMeasureUnchangedRediscoveryWhenAsked() async throws {
        try skipUnlessAsked("MB")
        PerfReport.conditions()
        let size = PerfConfig.catalogSize
        let world = try await PerfWorld.make(count: size, contents: try PerfFixtures.tinyJPEG())
        defer { world.tearDown() }
        let variants: [(String, Int, [Int])] = [
            ("rejeu lots de 20", size, constantSchedule(20, count: size)),
            ("rejeu lots croissants 20→500", size, growingSchedule(first: 20, maximum: 500)),
            ("rejeu lots de 20", size / 2, constantSchedule(20, count: size)),
            ("rejeu lots croissants 20→500", size / 2, growingSchedule(first: 20, maximum: 500)),
        ]
        for (variant, count, sizes) in variants {
            var times: [Double] = [], publications: [Double] = [], transactions: [Double] = []
            for pass in 0..<(PerfConfig.warmups + PerfConfig.passes) {
                guard shouldContinue("MB", size: count, variant: variant) else { break }
                await PerfModel.settle({ world.counter.photos })
                world.recorder.reset()
                world.counter.reset()
                let seconds = try replay(world, count: count, sizes: sizes)
                await PerfModel.settle({ world.counter.photos })
                if pass == 0 { noteSlow("MB", variant: variant, seconds: seconds) }
                if pass >= PerfConfig.warmups {
                    times.append(seconds)
                    publications.append(Double(world.counter.photos))
                    transactions.append(Double(world.recorder.snapshot.count))
                }
            }
            guard !times.isEmpty else { continue }
            PerfStats(times).emit("MB", size: count, variant: variant, metric: "catalogue", unit: "s")
            PerfStats(publications).emit("MB", size: count, variant: variant, metric: "publications de la liste", unit: "publications")
            PerfStats(transactions).emit("MB", size: count, variant: variant, metric: "transactions", unit: "transactions")
        }

        // Boucle de fichiers seule (même dossier, sans catalogue).
        var fileTimes: [Double] = []
        for pass in 0..<(PerfConfig.warmups + PerfConfig.passes) {
            guard shouldContinue("MB", size: size, variant: "fichiers seuls") else { break }
            let seconds = PerfClock.seconds { Self.fileLoop(root: world.library.root) }
            if pass == 0 { noteSlow("MB", variant: "fichiers seuls", seconds: seconds) }
            if pass >= PerfConfig.warmups { fileTimes.append(seconds) }
        }
        if !fileTimes.isEmpty { PerfStats(fileTimes).emit("MB", size: size, variant: "fichiers seuls", metric: "fichiers", unit: "s") }

        // Vraie découverte, observations actives du vrai modèle.
        var totals: [Double] = [], publications: [Double] = [], transactions: [Double] = []
        for pass in 0..<(PerfConfig.warmups + PerfConfig.passes) {
            guard shouldContinue("MB", size: size, variant: "découverte réelle") else { break }
            await PerfModel.settle({ world.counter.photos })
            world.recorder.reset()
            world.counter.reset()
            let seconds = await Self.discover(world)
            await PerfModel.settle({ world.counter.photos })
            if pass == 0 { noteSlow("MB", variant: "découverte réelle", seconds: seconds) }
            if pass >= PerfConfig.warmups {
                totals.append(seconds)
                publications.append(Double(world.counter.photos))
                transactions.append(Double(world.recorder.snapshot.count))
            }
        }
        if !totals.isEmpty {
            PerfStats(totals).emit("MB", size: size, variant: "découverte réelle", metric: "total", unit: "s")
            PerfStats(publications).emit("MB", size: size, variant: "découverte réelle", metric: "publications de la liste", unit: "publications")
            PerfStats(transactions).emit("MB", size: size, variant: "découverte réelle", metric: "transactions", unit: "transactions")
            if let fileMedian = fileTimes.isEmpty ? nil : PerfStats(fileTimes).median {
                // Écart d'attribution publié sans être interprété (mesures.md, § 3).
                let catalogMedian = PerfStats(totals).median
                PerfReport.emit("MB", size: size, variant: "découverte réelle", metric: "écart total − fichiers", value: catalogMedian - fileMedian, unit: "s")
            }
        }
    }

    private static func fileLoop(root: URL) {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else { return }
        while let next = enumerator.nextObject() {
            guard let url = next as? URL, let values = try? url.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else { continue }
            _ = ImageDecoder.isReadable(url)
        }
    }

    /// Une vraie découverte, hors du fil principal, avec les paramètres par défaut de la production.
    private static func discover(_ world: PerfWorld) async -> Double {
        let catalog = world.catalog, bibliotheque = world.bibliotheque, root = world.library.root
        let start = PerfClock.now()
        _ = await Task.detached {
            await LibraryDiscovery(catalog: catalog).run(library: bibliotheque, root: root) { _ in }
        }.value
        return PerfClock.seconds(from: start)
    }

    // MARK: - M-C : indexation au catalogue, observations actives

    private func prepareCollections(_ world: PerfWorld, set: PerfFixtures.KeywordSet) throws {
        let photos = try world.photos()
        for (index, share) in PerfFixtures.collectionShares(for: set).enumerated() {
            let collection = try world.catalog.createManualCollection(libraryID: world.libraryID, name: "\(set.rawValue) \(index)")
            let members = photos.prefix(Int(Double(photos.count) * share)).map(\.id)
            try world.catalog.addPhotos(Array(members), toCollection: collection.id)
        }
    }

    private struct IndexingRun {
        var seconds: Double
        var transactions: [TransactionRecorder.Commit]
        var progressCalls: Int
        var violations: Int
        var maximumExcess: Int
        var rowsAtEnd: Int
        var photoPublications: Int
        var allPublications: Int
        var outcome: KeywordIndexOutcome
    }

    private func indexOnce(_ world: PerfWorld, reader: any KeywordMetadataReading, driver: DecisionDriver? = nil) async throws -> IndexingRun {
        try world.catalog.clearKeywordIndex(inLibrary: world.libraryID)
        await PerfModel.settle({ world.counter.everything })
        world.recorder.reset()
        world.counter.reset()
        let catalog = world.catalog, bibliotheque = world.bibliotheque, root = world.library.root
        let recorder = world.recorder
        driver?.start()
        let start = PerfClock.now()
        let outcome = await Task.detached {
            await KeywordIndexer(catalog: catalog, reader: reader).run(
                library: bibliotheque, root: root, sidecarFiles: [], retryUnreadable: false
            ) { done, _ in recorder.noteProgress(done: done) }
        }.value
        let seconds = PerfClock.seconds(from: start)
        driver?.stop()
        await PerfModel.settle({ world.counter.everything })
        let rows = try await catalog.pool.read { try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM src_meta") ?? 0 }
        return IndexingRun(
            seconds: seconds, transactions: world.recorder.snapshot, progressCalls: world.recorder.progressCalls,
            violations: world.recorder.progressViolations, maximumExcess: world.recorder.maximumExcess, rowsAtEnd: rows,
            photoPublications: world.counter.photos, allPublications: world.counter.everything, outcome: outcome
        )
    }

    func testMeasureIndexingAndDecisionLatencyWhenAsked() async throws {
        try skipUnlessAsked("MC")
        PerfReport.conditions()
        let size = PerfConfig.catalogSize
        let world = try await PerfWorld.make(count: size, contents: Data())
        defer { world.tearDown() }
        let photoIDs = try world.photos().map(\.id)

        for set in [PerfFixtures.KeywordSet.varied, .uniform] {
            try prepareCollections(world, set: set)
            let reader = PerfFixtures.SyntheticReader(set)
            let variant = "jeu \(set.rawValue)"
            var runs: [IndexingRun] = []
            for pass in 0..<(PerfConfig.warmups + PerfConfig.passes) {
                guard shouldContinue("MC", size: size, variant: variant) else { break }
                let run = try await indexOnce(world, reader: reader)
                if pass == 0 { noteSlow("MC", variant: variant, seconds: run.seconds) }
                if pass >= PerfConfig.warmups { runs.append(run) }
            }
            report(runs, size: size, variant: variant)
            try removeCollections(world)

            // M-D1 : décisions pendant l'indexation, jeu varié seulement (celui des critères bloquants).
            guard set == .varied else { continue }
            try prepareCollections(world, set: set)
            try await measureDecisions(world, photoIDs: photoIDs, reader: reader, size: size)
            try removeCollections(world)
        }
    }

    private func removeCollections(_ world: PerfWorld) throws {
        try world.catalog.pool.write { db in try db.execute(sql: "DELETE FROM cull_collection WHERE library_id = ?", arguments: [world.libraryID]) }
    }

    private func report(_ runs: [IndexingRun], size: Int, variant: String) {
        guard !runs.isEmpty else { PerfReport.note("MC", size: size, variant: variant, text: "non mesuré"); return }
        PerfStats(runs.map(\.seconds)).emit("MC", size: size, variant: variant, metric: "catalogue", unit: "s")
        PerfStats(runs.map { Double($0.transactions.count) }).emit("MC", size: size, variant: variant, metric: "transactions", unit: "transactions")
        let longest = runs.map { $0.transactions.map(\.seconds).max() ?? 0 }
        PerfStats(longest).emit("MC", size: size, variant: variant, metric: "plus longue transaction", unit: "s")
        let medians = runs.map { PerfStats($0.transactions.map(\.seconds)).median }
        PerfStats(medians).emit("MC", size: size, variant: variant, metric: "transaction médiane", unit: "s")
        PerfStats(runs.map { Double($0.photoPublications) }).emit("MC", size: size, variant: variant, metric: "publications de la liste", unit: "publications")
        PerfStats(runs.map { Double($0.allPublications) }).emit("MC", size: size, variant: variant, metric: "publications du modèle (toutes)", unit: "publications")
        PerfStats(runs.map { Double($0.progressCalls) }).emit("MC", size: size, variant: variant, metric: "annonces de progression", unit: "appels")
        PerfReport.emit("MC", size: size, variant: variant, metric: "annonces au-delà des écritures validées (total)", value: Double(runs.map(\.violations).reduce(0, +)), unit: "annonces")
        PerfReport.emit("MC", size: size, variant: variant, metric: "excès maximal de la progression", value: Double(runs.map(\.maximumExcess).max() ?? 0), unit: "photos")
        PerfReport.emit("MC", size: size, variant: variant, metric: "lignes src_meta à la fin (min)", value: Double(runs.map(\.rowsAtEnd).min() ?? 0), unit: "photos")
        let outcomes = Set(runs.map { "\($0.outcome)" })
        PerfReport.note("MC", size: size, variant: variant, text: "issue : \(outcomes.sorted().joined(separator: " ; "))")
    }

    // MARK: - M-D : réactivité d'une décision

    private func measureDecisions(_ world: PerfWorld, photoIDs: [Int64], reader: PerfFixtures.SyntheticReader, size: Int) async throws {
        // Référence : 100 décisions sans écriture concurrente.
        let reference = DecisionDriver(catalog: world.catalog, photoIDs: Array(photoIDs.prefix(500)), interval: 0.02)
        reference.start()
        try await PerfModel.wait("100 décisions de référence", timeout: 60) { reference.emittedCount >= 100 }
        reference.stop()
        let stats = PerfStats(reference.latencies)
        PerfReport.emit("MD", size: size, variant: "référence sans écriture", metric: "décision.médiane", value: stats.median, unit: "s")
        PerfReport.emit("MD", size: size, variant: "référence sans écriture", metric: "décision.p95", value: stats.percentile(0.95), unit: "s")
        PerfReport.emit("MD", size: size, variant: "référence sans écriture", metric: "décision.max", value: stats.maximum, unit: "s")
        PerfReport.emit("MD", size: size, variant: "référence sans écriture", metric: "écart max du fil principal", value: reference.maximumGap, unit: "s")

        let passes = min(PerfConfig.passes, 3)
        var medians: [Double] = [], p95: [Double] = [], maxima: [Double] = [], gaps: [Double] = [], longest: [Double] = []
        var emitted = 0, mismatches = 0, failures = 0
        for pass in 0..<(PerfConfig.warmups + passes) {
            guard shouldContinue("MD1", size: size, variant: "pendant l'indexation") else { break }
            let driver = DecisionDriver(catalog: world.catalog, photoIDs: Array(photoIDs.prefix(500)), interval: 0.1)
            let run = try await indexOnce(world, reader: reader, driver: driver)
            if pass == 0 { noteSlow("MD1", variant: "pendant l'indexation", seconds: run.seconds) }
            guard pass >= PerfConfig.warmups else { continue }
            let latency = PerfStats(driver.latencies)
            medians.append(latency.median)
            p95.append(latency.percentile(0.95))
            maxima.append(latency.maximum)
            gaps.append(driver.maximumGap)
            longest.append(run.transactions.map(\.seconds).max() ?? 0)
            emitted += driver.emittedCount
            failures += driver.failures
            mismatches += try driver.mismatches()
        }
        guard !medians.isEmpty else { PerfReport.note("MD1", size: size, variant: "pendant l'indexation", text: "non mesuré"); return }
        let variant = "pendant l'indexation"
        PerfStats(medians).emit("MD1", size: size, variant: variant, metric: "décision médiane", unit: "s")
        PerfStats(p95).emit("MD1", size: size, variant: variant, metric: "décision p95", unit: "s")
        PerfStats(maxima).emit("MD1", size: size, variant: variant, metric: "décision max", unit: "s")
        PerfStats(gaps).emit("MD1", size: size, variant: variant, metric: "écart max du fil principal", unit: "s")
        PerfStats(longest).emit("MD1", size: size, variant: variant, metric: "plus longue transaction de lot", unit: "s")
        PerfReport.emit("MD1", size: size, variant: variant, metric: "décisions émises", value: Double(emitted), unit: "décisions")
        PerfReport.emit("MD1", size: size, variant: variant, metric: "décisions refusées", value: Double(failures), unit: "décisions")
        PerfReport.emit("MD1", size: size, variant: variant, metric: "décisions non relues identiques", value: Double(mismatches), unit: "décisions")
    }

    func testMeasureDecisionLatencyDuringDiscoveryWhenAsked() async throws {
        try skipUnlessAsked("MD")
        PerfReport.conditions()
        let size = PerfConfig.catalogSize
        let world = try await PerfWorld.make(count: size, contents: try PerfFixtures.tinyJPEG())
        defer { world.tearDown() }
        let photoIDs = try world.photos().map(\.id)
        let passes = min(PerfConfig.passes, 3)
        var medians: [Double] = [], p95: [Double] = [], maxima: [Double] = [], gaps: [Double] = [], longest: [Double] = []
        var emitted = 0, mismatches = 0, failures = 0
        for pass in 0..<(PerfConfig.warmups + passes) {
            guard shouldContinue("MD2", size: size, variant: "pendant la découverte") else { break }
            await PerfModel.settle({ world.counter.photos })
            world.recorder.reset()
            let driver = DecisionDriver(catalog: world.catalog, photoIDs: Array(photoIDs.prefix(500)), interval: 0.1)
            driver.start()
            let seconds = await Self.discover(world)
            driver.stop()
            if pass == 0 { noteSlow("MD2", variant: "pendant la découverte", seconds: seconds) }
            guard pass >= PerfConfig.warmups else { continue }
            let latency = PerfStats(driver.latencies)
            medians.append(latency.median)
            p95.append(latency.percentile(0.95))
            maxima.append(latency.maximum)
            gaps.append(driver.maximumGap)
            longest.append(world.recorder.snapshot.map(\.seconds).max() ?? 0)
            emitted += driver.emittedCount
            failures += driver.failures
            mismatches += try driver.mismatches()
        }
        guard !medians.isEmpty else { PerfReport.note("MD2", size: size, variant: "pendant la découverte", text: "non mesuré"); return }
        let variant = "pendant la découverte"
        PerfStats(medians).emit("MD2", size: size, variant: variant, metric: "décision médiane", unit: "s")
        PerfStats(p95).emit("MD2", size: size, variant: variant, metric: "décision p95", unit: "s")
        PerfStats(maxima).emit("MD2", size: size, variant: variant, metric: "décision max", unit: "s")
        PerfStats(gaps).emit("MD2", size: size, variant: variant, metric: "écart max du fil principal", unit: "s")
        PerfStats(longest).emit("MD2", size: size, variant: variant, metric: "plus longue transaction de lot", unit: "s")
        PerfReport.emit("MD2", size: size, variant: variant, metric: "décisions émises", value: Double(emitted), unit: "décisions")
        PerfReport.emit("MD2", size: size, variant: variant, metric: "décisions refusées", value: Double(failures), unit: "décisions")
        PerfReport.emit("MD2", size: size, variant: variant, metric: "décisions non relues identiques", value: Double(mismatches), unit: "décisions")
    }

    // MARK: - M-C, sous-mesure : lecture réelle des fichiers (échantillon, non extrapolé)

    func testMeasureRealMetadataReadingSampleWhenAsked() throws {
        try skipUnlessAsked("MC")
        let count = PerfConfig.readerSample
        let folder = try PerfFixtures.Folder(prefix: "culling-perf-reader")
        defer { folder.remove() }
        try folder.populate(count: count, contents: try PerfFixtures.tinyJPEG())
        let xmp = """
            <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"><rdf:Description xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:subject><rdf:Bag><rdf:li>Lieux</rdf:li></rdf:Bag></dc:subject></rdf:Description></rdf:RDF></x:xmpmeta>
            """
        for index in 0..<count {
            try Data(xmp.utf8).write(to: folder.root.appendingPathComponent(PerfFixtures.relativePath(index) + ".xmp"))
        }
        let reader = MetadataReader()
        var times: [Double] = []
        for pass in 0..<(PerfConfig.warmups + PerfConfig.passes) {
            guard !PerfConfig.budgetExhausted else { break }
            let seconds = PerfClock.seconds {
                for index in 0..<count {
                    let url = folder.root.appendingPathComponent(PerfFixtures.relativePath(index))
                    _ = reader.readImageWithPeople(at: url, fileExtension: "jpg")
                    _ = reader.readSidecarWithPeople(at: URL(fileURLWithPath: url.path + ".xmp"))
                }
            }
            if pass >= PerfConfig.warmups { times.append(seconds) }
        }
        guard !times.isEmpty else { return }
        PerfStats(times).emit("MC", size: count, variant: "lecture réelle (échantillon, non extrapolé)", metric: "fichiers", unit: "s")
    }
}
