import CullingCore
import CullingMedia
import CullingTestSupport
import Darwin
import Foundation
import XCTest

/// Débit indexeur production v2 — `MEDIAHUB_IMAGE_RECIPE_V2_INDEXER_THROUGHPUT=1`
final class SemanticIndexerProductionThroughputOptInTests: XCTestCase {
    func testProductionIndexerThroughputOptIn() async throws {
        guard ProcessInfo.processInfo.environment["MEDIAHUB_IMAGE_RECIPE_V2_INDEXER_THROUGHPUT"] == "1" else {
            throw XCTSkip("MEDIAHUB_IMAGE_RECIPE_V2_INDEXER_THROUGHPUT=1")
        }
        guard let libraryRoot = realLibraryRoot() else {
            throw XCTSkip("MEDIAHUB_REAL_LIBRARY_ROOT absent")
        }
        guard let packageRoot = SemanticModelBundleLocator.bundleRootFromEnvironment() else {
            throw XCTSkip("MEDIAHUB_SEMANTIC_MODEL_ROOT absent")
        }

        let snapshotBefore = try RealLibraryFolderSnapshot.capture(root: libraryRoot)
        let workRoot = try makeWorkRoot()
        defer { try? FileManager.default.removeItem(at: workRoot) }

        let bundle = try SemanticModelBundle.loadProductionImageWeights(from: packageRoot)
        let vectorSpace = bundle.vectorSpace
        let catalogDir = workRoot.appendingPathComponent("catalog", isDirectory: true)
        let catalog = try Catalog(directory: catalogDir)
        let library = try LibraryAccess(catalog: catalog).add(folder: libraryRoot)
        _ = await LibraryDiscovery(catalog: catalog, batchSize: 500).run(library: library, root: libraryRoot) { _ in }

        let eligible = try catalog.photos(inLibrary: library.id).filter {
            SemanticImageEncodingFormats.admits(extension: $0.fileExtension)
        }
        var rng = SplitMix64RNG(seed: 0x0431_1E00)
        let sample = Array(eligible.shuffled(using: &rng).prefix(100))
        let ids = sample.map(\.id)

        let makeEncoder: @Sendable () throws -> any SemanticImageEncoding = {
            try CoreMLSemanticImageEncoder(bundle: bundle)
        }
        let encoder = try makeEncoder()

        func measure(workers: Int) async throws -> (encoded: Int, seconds: Double, rssMB: Double) {
            if let index = try? SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: vectorSpace) {
                _ = try SemanticIndexErasure.erase(catalog: catalog, closing: index)
            }
            _ = try SemanticIndex.create(catalog: catalog, activeVectorSpace: vectorSpace)
            await SemanticHeavyEncodingLimiter.shared.testing_reset()
            var indexer = SemanticIndexer()
            indexer.testingWorkerCount = workers
            let rssBefore = Self.processRSSMegabytes()
            let t0 = CFAbsoluteTimeGetCurrent()
            let outcome = await indexer.run(
                catalog: catalog,
                library: library,
                libraryRoot: libraryRoot,
                vectorSpace: vectorSpace,
                encoder: try makeEncoder(),
                assetIDs: ids,
                progress: { _, _ in },
                makeSupplementalEncoder: makeEncoder
            )
            let seconds = CFAbsoluteTimeGetCurrent() - t0
            let rssAfter = Self.processRSSMegabytes()
            let encoded: Int = switch outcome {
            case let .completed(n, _), let .cancelled(n, _), let .indexFailed(n, _): n
            }
            return (encoded, seconds, max(rssBefore, rssAfter))
        }

        let one = try await measure(workers: 1)
        let two = try await measure(workers: 2)
        let workerN = SemanticEncodingConcurrency.productionWorkerCount()
        let many = try await measure(workers: workerN)

        let log = workRoot.appendingPathComponent("indexer-throughput.txt")
        var lines: [String] = []
        for (label, row) in [("1", one), ("2", two), ("\(workerN)", many)] {
            let rate = Double(row.encoded) / max(row.seconds, 0.001)
            lines.append(
                "workers=\(label) encoded=\(row.encoded) s=\(String(format: "%.2f", row.seconds)) "
                    + "rate=\(String(format: "%.2f", rate)) photos/s rssMB=\(String(format: "%.0f", row.rssMB))"
            )
        }
        let rateN = Double(many.encoded) / max(many.seconds, 0.001)
        lines.append("estimate_3300_s=\(String(format: "%.0f", 3300 / max(rateN, 0.001)))")
        lines.append("estimate_81000_s=\(String(format: "%.0f", 81_000 / max(rateN, 0.001)))")
        try lines.joined(separator: "\n").write(to: log, atomically: true, encoding: .utf8)
        print(lines.joined(separator: "\n"))

        let snapshotAfter = try RealLibraryFolderSnapshot.capture(root: libraryRoot)
        XCTAssertEqual(
            RealLibraryFolderSnapshot.digest(snapshotBefore),
            RealLibraryFolderSnapshot.digest(snapshotAfter)
        )
    }

    private func realLibraryRoot() -> URL? {
        guard let raw = ProcessInfo.processInfo.environment["MEDIAHUB_REAL_LIBRARY_ROOT"], !raw.isEmpty else {
            return nil
        }
        return URL(fileURLWithPath: raw)
    }

    private func makeWorkRoot() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("indexer-throughput-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func processRSSMegabytes() -> Double {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return 0 }
        return Double(info.resident_size) / (1024 * 1024)
    }
}