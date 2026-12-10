import CullingCore
import CullingMedia
import CullingTestSupport
import Darwin
import Foundation
import XCTest

/// Mesures slice 044 M7–M10 — `MEDIAHUB_BACKGROUND_ANALYSIS_MEASURES=1`
final class BackgroundAnalysisMeasuresOptInTests: XCTestCase {
    private static let phaseSampleCount = 120
    private static let throughputSampleCount = 500

    func testBackgroundAnalysisPipelineMeasuresOptIn() async throws {
        guard ProcessInfo.processInfo.environment["MEDIAHUB_BACKGROUND_ANALYSIS_MEASURES"] == "1" else {
            throw XCTSkip("MEDIAHUB_BACKGROUND_ANALYSIS_MEASURES=1")
        }
        guard let libraryRoot = Self.testLibraryRoot() else {
            throw XCTSkip("bibliothèque test introuvable (MEDIAHUB_REAL_LIBRARY_ROOT)")
        }
        guard let packageRoot = Self.semanticPackageRoot() else {
            throw XCTSkip("paquet sémantique introuvable (MEDIAHUB_SEMANTIC_MODEL_ROOT ou embarqué)")
        }

        let snapshotBefore = try RealLibraryFolderSnapshot.capture(root: libraryRoot)
        let workRoot = try Self.makeWorkRoot()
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
        XCTAssertGreaterThanOrEqual(eligible.count, Self.throughputSampleCount)

        var rng = SplitMix64RNG(seed: 0x0440_BA44)
        let shuffled = eligible.shuffled(using: &rng)
        let phaseIDs = Array(shuffled.prefix(Self.phaseSampleCount).map(\.id))
        let throughputIDs = Array(shuffled.prefix(Self.throughputSampleCount).map(\.id))

        let makeEncoder: @Sendable () throws -> any SemanticImageEncoding = {
            try CoreMLSemanticImageEncoder(bundle: bundle)
        }

        await SemanticHeavyEncodingLimiter.shared.testing_reset()

        let phaseCollector = SemanticIndexerPipelineMeasureCollector()
        var phaseIndexer = SemanticIndexer()
        phaseIndexer.testingWorkerCount = SemanticEncodingConcurrency.productionWorkerCount()
        phaseIndexer.pipelineMeasureCollector = phaseCollector
        let phaseStart = CFAbsoluteTimeGetCurrent()
        let phaseOutcome = await phaseIndexer.run(
            catalog: catalog,
            library: library,
            libraryRoot: libraryRoot,
            vectorSpace: vectorSpace,
            encoder: try makeEncoder(),
            assetIDs: phaseIDs,
            progress: { _, _ in },
            makeSupplementalEncoder: makeEncoder
        )
        let phaseSeconds = CFAbsoluteTimeGetCurrent() - phaseStart
        let phaseEncoded: Int = switch phaseOutcome {
        case let .completed(n, _), let .cancelled(n, _), let .indexFailed(n, _): n
        }
        XCTAssertGreaterThan(phaseEncoded, Self.phaseSampleCount / 2)

        let phaseAggregate = await phaseCollector.aggregate()
        XCTAssertNotNil(phaseAggregate)

        func throughput(workers: Int, assetIDs: [Int64]) async throws -> (encoded: Int, seconds: Double, rssMB: Double) {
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
                assetIDs: assetIDs,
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

        let workerCap = SemanticEncodingConcurrency.productionWorkerCount()
        let oneWorker = try await throughput(workers: 1, assetIDs: throughputIDs)
        let fourWorkers = try await throughput(workers: workerCap, assetIDs: throughputIDs)

        var lines: [String] = []
        lines.append("slice=044-background-analysis-measures")
        lines.append("release=true")
        lines.append("library=\(libraryRoot.path)")
        lines.append("package=\(packageRoot.path)")
        lines.append("vectorSpace=\(vectorSpace.id)")
        lines.append("phaseWorkers=\(workerCap) phasePhotos=\(phaseEncoded) phaseSeconds=\(String(format: "%.2f", phaseSeconds))")

        if let agg = phaseAggregate {
            let shares = agg.shareOfTotal
            lines.append("M7_admission_median_ms=\(fmt(agg.admissionWait.median)) p90=\(fmt(agg.admissionWait.p90))")
            lines.append(
                "M7_fileSerializerWait_median_ms=\(fmt(agg.fileSerializerWait.median)) "
                    + "p90=\(fmt(agg.fileSerializerWait.p90)) share=\(fmtPct(shares.fileSerializerWait))"
            )
            lines.append(
                "M7_decodePreprocess_median_ms=\(fmt(agg.decodePreprocess.median)) "
                    + "p90=\(fmt(agg.decodePreprocess.p90)) share=\(fmtPct(shares.decodePreprocess))"
            )
            lines.append(
                "M7_decodeImageIO_median_ms=\(fmt(agg.decodeImageIO.median)) "
                    + "p90=\(fmt(agg.decodeImageIO.p90)) share=\(fmtPct(shares.decodeImageIO))"
            )
            lines.append(
                "M7_bicubicPath_median_ms=\(fmt(agg.bicubicPath.median)) "
                    + "p90=\(fmt(agg.bicubicPath.p90)) share=\(fmtPct(shares.bicubicPath))"
            )
            if let jpeg = await phaseCollector.aggregate(format: .jpeg) {
                lines.append(
                    "M7_jpeg_decodeIO_median_ms=\(fmt(jpeg.decodeImageIO.median)) "
                        + "bicubic_median_ms=\(fmt(jpeg.bicubicPath.median))"
                )
            }
            if let heic = await phaseCollector.aggregate(format: .heic) {
                lines.append(
                    "M7_heic_decodeIO_median_ms=\(fmt(heic.decodeImageIO.median)) "
                        + "bicubic_median_ms=\(fmt(heic.bicubicPath.median))"
                )
            }
            lines.append("M7_coreML_median_ms=\(fmt(agg.coreML.median)) p90=\(fmt(agg.coreML.p90)) share=\(fmtPct(shares.coreML))")
            lines.append(
                "M7_indexWrite_median_ms=\(fmt(agg.indexWrite.median)) p90=\(fmt(agg.indexWrite.p90)) "
                    + "share=\(fmtPct(shares.indexWrite))"
            )
            lines.append(
                "M7_limiterWait_median_ms=\(fmt(agg.limiterWait.median)) p90=\(fmt(agg.limiterWait.p90)) "
                    + "share=\(fmtPct(shares.limiterWait))"
            )
            lines.append("M7_total_median_ms=\(fmt(agg.total.median)) p90=\(fmt(agg.total.p90))")
        }

        for (label, row) in [("1", oneWorker), ("\(workerCap)", fourWorkers)] {
            let rate = Double(row.encoded) / max(row.seconds, 0.001)
            lines.append(
                "M8_workers=\(label) encoded=\(row.encoded) s=\(String(format: "%.2f", row.seconds)) "
                    + "rate=\(String(format: "%.2f", rate)) photos/s rssMB=\(String(format: "%.0f", row.rssMB))"
            )
        }
        lines.append("M10=essai_manuel_scroll_requis_pas_de_sonde_grille_sous_charge_indexation")

        let logBody = lines.joined(separator: "\n") + "\n"
        print(logBody)

        let logURL = Self.workspaceBuildLogURL(name: "slice044-background-analysis-measures.log")
        try FileManager.default.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try logBody.write(to: logURL, atomically: true, encoding: .utf8)

        let snapshotAfter = try RealLibraryFolderSnapshot.capture(root: libraryRoot)
        XCTAssertEqual(
            RealLibraryFolderSnapshot.digest(snapshotBefore),
            RealLibraryFolderSnapshot.digest(snapshotAfter)
        )
    }

    private static func testLibraryRoot() -> URL? {
        let env = ProcessInfo.processInfo.environment["MEDIAHUB_REAL_LIBRARY_ROOT"]
        let path = (env?.isEmpty == false) ? env! : "/Users/cyril/Pictures/TestMediaHubCulling"
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else { return nil }
        return URL(fileURLWithPath: path)
    }

    private static func semanticPackageRoot() -> URL? {
        if let fromEnv = SemanticModelBundleLocator.bundleRootFromEnvironment() {
            return fromEnv
        }
        return SemanticModelBundleLocator.embeddedBundleRootURL()
    }

    private static func makeWorkRoot() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("slice044-measures-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func workspaceBuildLogURL(name: String) -> URL {
        let fileURL = URL(fileURLWithPath: #filePath)
        var dir = fileURL.deletingLastPathComponent()
        while dir.path != "/" {
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent("Package.swift").path) {
                return dir.appendingPathComponent(".build/\(name)")
            }
            dir = dir.deletingLastPathComponent()
        }
        return FileManager.default.temporaryDirectory.appendingPathComponent(name)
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

    private func fmt(_ value: Double) -> String { String(format: "%.3f", value) }
    private func fmtPct(_ value: Double) -> String { String(format: "%.1f%%", value * 100) }
}