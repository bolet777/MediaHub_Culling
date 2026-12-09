import CullingCore
import CullingMedia
import CullingTestSupport
import Foundation
import XCTest

/// Opt-in slice 042 T045–T047 : diagnostic lecture seule sur la bibliothèque réelle de l'utilisateur.
final class ContentSearchRealLibraryDiagnosticOptInTests: XCTestCase {
    private static let queries = [
        "chien", "un chien", "une photo d'un chien", "a dog", "a photo of a dog",
        "chat", "mer", "montagne", "enfant", "voiture", "un canoë rouge",
    ]

    func testRealLibraryReadOnlyDiagnosticOptIn() async throws {
        guard let libraryRoot = realLibraryRoot() else {
            throw XCTSkip("MEDIAHUB_REAL_LIBRARY_ROOT absent")
        }
        guard let packageRoot = SemanticModelBundleLocator.bundleRootFromEnvironment() else {
            throw XCTSkip("MEDIAHUB_SEMANTIC_MODEL_ROOT absent")
        }
        guard FileManager.default.isReadableFile(atPath: libraryRoot.path) else {
            throw XCTSkip("bibliothèque illisible")
        }

        let sampleCount = sampleSize()
        let workRoot = try makeWorkRoot()
        defer { try? FileManager.default.removeItem(at: workRoot) }

        let snapshotBefore = try RealLibraryFolderSnapshot.capture(root: libraryRoot)
        let catalogDir = workRoot.appendingPathComponent("catalog", isDirectory: true)
        let catalog = try Catalog(directory: catalogDir)
        let library = try LibraryAccess(catalog: catalog).add(folder: libraryRoot)

        let discoveryStart = CFAbsoluteTimeGetCurrent()
        _ = await LibraryDiscovery(catalog: catalog, batchSize: 500).run(library: library, root: libraryRoot) { _ in }
        let discoverySeconds = CFAbsoluteTimeGetCurrent() - discoveryStart

        let allPhotos = try catalog.photos(inLibrary: library.id)
        let eligible = allPhotos.filter {
            SemanticImageEncodingFormats.admits(extension: $0.fileExtension)
        }
        var formatCounts: [String: Int] = [:]
        var nonDefaultOrientation = 0
        for photo in eligible {
            let ext = photo.fileExtension.lowercased()
            formatCounts[ext, default: 0] += 1
            let url = libraryRoot.appendingPathComponent(photo.relativePath)
            if RealLibraryEXIFOrientation.read(from: url) != 1 { nonDefaultOrientation += 1 }
        }

        var rng = SplitMix64RNG(seed: RealLibraryDiagnosticSeed.sampleSeed)
        let pilEligible = eligible.filter { Self.isPILComparableRaster(extension: $0.fileExtension) }
        // Échantillon B2 : assez de JPEG/PNG pour cosinus / recouvrement Python (PIL ne lit pas le HEIC).
        let sample: [Photo]
        if pilEligible.count >= sampleCount {
            sample = Array(pilEligible.shuffled(using: &rng).prefix(sampleCount))
        } else {
            sample = Array(eligible.shuffled(using: &rng).prefix(sampleCount))
        }

        let bundle = try SemanticModelBundle.loadProductionImageWeights(from: packageRoot)
        let encoder = try CoreMLSemanticImageEncoder(bundle: bundle)
        let vectorSpace = bundle.vectorSpace

        var indexer = SemanticIndexer()
        indexer.testingRetryPolicy = SemanticIndexingRetryPolicy(maxAttempts: 1, minBackoffSeconds: 0)
        let indexStart = CFAbsoluteTimeGetCurrent()
        let makeEncoder: @Sendable () throws -> any SemanticImageEncoding = {
            try CoreMLSemanticImageEncoder(bundle: bundle)
        }
        let indexOutcome = await indexer.run(
            catalog: catalog,
            library: library,
            libraryRoot: libraryRoot,
            vectorSpace: vectorSpace,
            encoder: encoder,
            assetIDs: sample.map(\.id),
            progress: { _, _ in },
            makeSupplementalEncoder: makeEncoder
        )
        let indexSeconds = CFAbsoluteTimeGetCurrent() - indexStart
        let encodedCount: Int = {
            switch indexOutcome {
            case let .completed(encoded, _), let .cancelled(encoded, _): return encoded
            case let .indexFailed(encoded, _): return encoded
            }
        }()
        let perPhotoSeconds = encodedCount > 0 ? indexSeconds / Double(encodedCount) : 0

        let index = try SemanticIndex.openOrCreate(catalog: catalog)
        var swiftVectors: [String: Data] = [:]
        var orientByRel: [String: Int] = [:]
        for photo in sample {
            let url = libraryRoot.appendingPathComponent(photo.relativePath)
            orientByRel[photo.relativePath] = RealLibraryEXIFOrientation.read(from: url)
            guard let stored = try index.storedEmbedding(assetID: photo.id, vectorSpaceID: bundle.vectorSpace.id),
                  stored.state == .valid,
                  let vector = stored.vector
            else { continue }
            swiftVectors[photo.relativePath] = vector
        }

        let pilComparable = sample.filter { Self.isPILComparableRaster(extension: $0.fileExtension) }
        let heicInSample = sample.count - pilComparable.count
        let python = try runPythonReference(
            packageRoot: packageRoot,
            workRoot: workRoot,
            sample: pilComparable,
            libraryRoot: libraryRoot,
            queries: Self.queries
        )

        let swiftForPython = swiftVectors.filter { pilComparable.map(\.relativePath).contains($0.key) }
        let cosineStats = cosineReport(
            swift: swiftForPython,
            python: python.embeddings,
            dimension: vectorSpace.dimension,
            orientByRel: orientByRel
        )

        let textBundle = try SemanticTextBundle.load(from: packageRoot, pairedImageSpace: vectorSpace)
        let textEncoder = try CoreMLSemanticTextEncoder(bundle: textBundle, clock: SteppingSemanticTextEncoderClock())
        let tokenizer = try await MSigLIPTokenizer.load(from: textBundle)
        let corpus = try buildCorpus(
            photos: sample,
            swiftVectors: swiftVectors,
            space: vectorSpace,
            library: library
        )
        var swiftRankings: [String: [String]] = [:]
        var swiftRankings50: [String: [String]] = [:]
        var reportLines: [String] = []
        reportLines.append("=== B3 — classement Swift (échantillon indexé) ===")
        reportLines.append("photos analysées dans ce diagnostic : \(swiftVectors.count)")
        for query in Self.queries {
            let ids = try tokenizer.encode(query).ids
            let queryVector = try await textEncoder.encode(ids: ids)
            let top50scan = ExactScan.topK(corpus: corpus, query: queryVector, allowedRows: nil, k: 50)
            let paths50 = top50scan.map { corpus.bindings[$0.row].relativePath }
            swiftRankings50[query] = paths50
            let paths = Array(paths50.prefix(10))
            swiftRankings[query] = paths
            reportLines.append("Requête : \(query)")
            for (rank, path) in paths.enumerated() {
                reportLines.append("  \(rank + 1). \(path)")
            }
        }

        var overlapLines: [String] = []
        overlapLines.append("=== B2 — recouvrement top-10 Swift vs Python ===")
        for query in Self.queries {
            let swiftTop = Set(swiftRankings[query] ?? [])
            let pythonTop = Set(python.rankings[query] ?? [])
            let overlap = swiftTop.intersection(pythonTop).count
            overlapLines.append("« \(query) » : \(overlap)/10")
        }

        let diversity = diversityReport(vectors: Array(swiftVectors.values), dimension: bundle.vectorSpace.dimension)
        let photosPerMinute = perPhotoSeconds > 0 ? 60.0 / perPhotoSeconds : 0
        let estimate81kHours = photosPerMinute > 0 ? (81_000.0 / photosPerMinute) / 60.0 : 0

        let labelsRecall = labelsRecallIfPresent(
            swiftRankings10: swiftRankings,
            swiftRankings50: swiftRankings50,
            corpusSize: swiftVectors.count
        )

        let snapshotAfter = try RealLibraryFolderSnapshot.capture(root: libraryRoot)
        XCTAssertEqual(
            RealLibraryFolderSnapshot.digest(snapshotBefore),
            RealLibraryFolderSnapshot.digest(snapshotAfter),
            "empreinte du dossier de photos modifiée"
        )

        let reportURL = workRoot.appendingPathComponent("rapport-diagnostic.txt")
        var full = [String]()
        full.append("=== B1 ===")
        full.append("découverte : \(allPhotos.count) entrées, \(String(format: "%.2f", discoverySeconds)) s")
        full.append("éligibles formats : \(eligible.count)")
        full.append("comparaison Python : JPEG/PNG seulement (\(pilComparable.count) photos ; HEIC/autres non comparables : \(heicInSample))")
        full.append("format : \(formatCounts.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ", "))")
        full.append("orientation EXIF ≠ 1 : \(nonDefaultOrientation)")
        full.append("indexées (échantillon \(sample.count)) : \(encodedCount) en \(String(format: "%.2f", indexSeconds)) s")
        full.append("durée par photo : \(String(format: "%.4f", perPhotoSeconds)) s")
        full.append("")
        full.append("=== B2 — cosinus Swift vs Python (échantillon) ===")
        full.append(cosineStats.summary)
        full.append("orientation = 1 : \(cosineStats.orient1.summary)")
        full.append("orientation ≠ 1 : \(cosineStats.orientOther.summary)")
        if let deps = python.dependenciesDescription {
            full.append("référence Python : \(deps)")
        }
        full.append("")
        full.append(contentsOf: overlapLines)
        full.append("")
        full.append(contentsOf: reportLines)
        full.append("")
        full.append("=== B4 ===")
        full.append(diversity.summary)
        full.append("")
        full.append("=== B5 ===")
        full.append("débit mesuré : \(String(format: "%.1f", photosPerMinute)) photos/min (échantillon \(encodedCount))")
        full.append("estimation 81 000 photos : \(String(format: "%.1f", estimate81kHours)) h")
        if let labelsRecall { full.append(""); full.append(labelsRecall) }
        let body = full.joined(separator: "\n")
        try body.write(to: reportURL, atomically: true, encoding: .utf8)

        let published = repoBuildDir().appendingPathComponent("mediahub-real-library-diagnostic-report.txt")
        try? FileManager.default.createDirectory(at: repoBuildDir(), withIntermediateDirectories: true)
        try body.write(to: published, atomically: true, encoding: .utf8)

        print(body)
        print("Rapport : \(published.path)")
    }

    func testRealLibraryHEICEncodingDiagnosticOptIn() async throws {
        guard let libraryRoot = realLibraryRoot() else {
            throw XCTSkip("MEDIAHUB_REAL_LIBRARY_ROOT absent")
        }
        guard let packageRoot = SemanticModelBundleLocator.bundleRootFromEnvironment() else {
            throw XCTSkip("MEDIAHUB_SEMANTIC_MODEL_ROOT absent")
        }
        guard FileManager.default.isReadableFile(atPath: libraryRoot.path) else {
            throw XCTSkip("bibliothèque illisible")
        }

        let heicSampleCount = heicSampleSize()
        let workRoot = try makeWorkRoot()
        defer { try? FileManager.default.removeItem(at: workRoot) }

        let snapshotBefore = try RealLibraryFolderSnapshot.capture(root: libraryRoot)
        let catalogDir = workRoot.appendingPathComponent("catalog-heic", isDirectory: true)
        let catalog = try Catalog(directory: catalogDir)
        let library = try LibraryAccess(catalog: catalog).add(folder: libraryRoot)
        _ = await LibraryDiscovery(catalog: catalog, batchSize: 500).run(library: library, root: libraryRoot) { _ in }

        let allPhotos = try catalog.photos(inLibrary: library.id)
        let heicPhotos = allPhotos.filter {
            let ext = $0.fileExtension.lowercased()
            return ext == "heic" || ext == "heif"
        }
        let jpegPhotos = allPhotos.filter {
            let ext = $0.fileExtension.lowercased()
            return ext == "jpg" || ext == "jpeg"
        }
        guard !heicPhotos.isEmpty else {
            throw XCTSkip("aucun HEIC/HEIF dans la bibliothèque")
        }

        var rngHeic = SplitMix64RNG(seed: RealLibraryDiagnosticSeed.heicSampleSeed)
        let heicSample = Array(heicPhotos.shuffled(using: &rngHeic).prefix(heicSampleCount))
        var rngJpeg = SplitMix64RNG(seed: RealLibraryDiagnosticSeed.sampleSeed &+ 1)
        let jpegSample = Array(jpegPhotos.shuffled(using: &rngJpeg).prefix(min(32, jpegPhotos.count)))

        let bundle = try SemanticModelBundle.loadProductionImageWeights(from: packageRoot)
        let encoder = try CoreMLSemanticImageEncoder(bundle: bundle)
        let vectorSpace = bundle.vectorSpace
        var indexer = SemanticIndexer()
        indexer.testingRetryPolicy = SemanticIndexingRetryPolicy(maxAttempts: 1, minBackoffSeconds: 0)

        let indexStart = CFAbsoluteTimeGetCurrent()
        let indexOutcome = await indexer.run(
            catalog: catalog,
            library: library,
            libraryRoot: libraryRoot,
            vectorSpace: bundle.vectorSpace,
            encoder: encoder,
            assetIDs: heicSample.map(\.id),
            progress: { _, _ in }
        )
        let indexSeconds = CFAbsoluteTimeGetCurrent() - indexStart
        let encodedCount: Int = {
            switch indexOutcome {
            case let .completed(encoded, _), let .cancelled(encoded, _): return encoded
            case let .indexFailed(encoded, _): return encoded
            }
        }()
        let successRate = heicSample.isEmpty ? 0 : Double(encodedCount) / Double(heicSample.count)
        let perPhotoSeconds = encodedCount > 0 ? indexSeconds / Double(encodedCount) : 0

        let index = try SemanticIndex.openOrCreate(catalog: catalog)
        var failureReasons: [String: Int] = [:]
        var swiftVectors: [String: Data] = [:]
        var orientByRel: [String: Int] = [:]
        var orientCosines: [Double] = []
        let orientedDir = workRoot.appendingPathComponent("oriented", isDirectory: true)
        try FileManager.default.createDirectory(at: orientedDir, withIntermediateDirectories: true)

        for photo in heicSample {
            let url = libraryRoot.appendingPathComponent(photo.relativePath)
            let orient = RealLibraryEXIFOrientation.read(from: url)
            orientByRel[photo.relativePath] = orient
            guard let stored = try index.storedEmbedding(assetID: photo.id, vectorSpaceID: bundle.vectorSpace.id) else {
                failureReasons["notIndexed", default: 0] += 1
                continue
            }
            switch stored.state {
            case .valid:
                if let vector = stored.vector { swiftVectors[photo.relativePath] = vector }
            case .failed:
                let reason = stored.failureReason ?? "failed"
                failureReasons[reason, default: 0] += 1
            case .unsupported:
                failureReasons[stored.failureReason ?? "unsupported", default: 0] += 1
            default:
                failureReasons[stored.state.rawValue, default: 0] += 1
            }
            guard stored.state == .valid,
                  let rawVector = stored.vector,
                  orient != 1,
                  let uprightURL = RealLibraryOrientedThumbnail.writeUprightPNG(source: url, in: orientedDir)
            else { continue }
            do {
                // Comparaison à la référence Python v1 : prétraitement historique, seuil du rapport inchangé.
                let uprightVector = try encoder.encodeHistoricalPillowV1(
                    photo: photo,
                    sourceFileURL: uprightURL,
                    fingerprint: stored.sourceBinding.fingerprint
                )
                if let cosine = try? SemanticVectorFP16.cosineSimilarity(
                    rawVector, uprightVector, dimension: bundle.vectorSpace.dimension
                ) {
                    orientCosines.append(cosine)
                }
            } catch {
                failureReasons["oriented-encode:\(error)", default: 0] += 1
            }
        }

        let heicOrientHist = orientationHistogram(for: heicSample, libraryRoot: libraryRoot)
        let jpegOrientHist = orientationHistogram(for: jpegSample, libraryRoot: libraryRoot)
        let orientStats = orientationCosineStats(orientCosines)

        let pythonHEIC = pythonHEICComparisonIfAvailable(
            packageRoot: packageRoot,
            workRoot: workRoot,
            sample: heicSample,
            libraryRoot: libraryRoot,
            swiftVectors: swiftVectors
        )

        let diversity = diversityReport(vectors: Array(swiftVectors.values), dimension: bundle.vectorSpace.dimension)
        let snapshotAfter = try RealLibraryFolderSnapshot.capture(root: libraryRoot)
        XCTAssertEqual(
            RealLibraryFolderSnapshot.digest(snapshotBefore),
            RealLibraryFolderSnapshot.digest(snapshotAfter)
        )

        var lines: [String] = []
        lines.append("=== HEIC diagnostic (slice 042 extension) ===")
        lines.append("échantillon HEIC demandé : \(heicSampleCount), obtenu : \(heicSample.count)")
        lines.append("taux de réussite encodage : \(String(format: "%.1f", successRate * 100)) % (\(encodedCount)/\(heicSample.count))")
        lines.append("durée totale : \(String(format: "%.2f", indexSeconds)) s · par photo : \(String(format: "%.4f", perPhotoSeconds)) s")
        lines.append("échecs : \(failureReasons.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ", "))")
        lines.append("")
        lines.append("=== vecteurs ===")
        lines.append(diversity.summary)
        lines.append("")
        lines.append("=== orientation EXIF (échantillon) ===")
        lines.append("HEIC : \(heicOrientHist)")
        lines.append("JPEG (référence \(jpegSample.count)) : \(jpegOrientHist)")
        lines.append("Réserve : recette v2 applique l’orientation EXIF ; la référence Python utilise SiglipImageProcessor + exif_transpose (≠ thumb512-transform).")
        lines.append("cosinus brut vs redressé (test seulement, orientation ≠ 1) : \(orientStats)")
        lines.append("")
        lines.append("=== comparaison Python HEIC ===")
        lines.append(pythonHEIC.summary)

        let body = lines.joined(separator: "\n")
        let published = repoBuildDir().appendingPathComponent("mediahub-real-library-heic-diagnostic-report.txt")
        try? FileManager.default.createDirectory(at: repoBuildDir(), withIntermediateDirectories: true)
        try body.write(to: published, atomically: true, encoding: .utf8)
        print(body)
        print("Rapport HEIC : \(published.path)")
    }

    // MARK: - Python

    private struct PythonReference {
        var embeddings: [String: Data]
        var rankings: [String: [String]]
        var dependenciesDescription: String?
    }

    private func runPythonReference(
        packageRoot: URL,
        workRoot: URL,
        sample: [Photo],
        libraryRoot: URL,
        queries: [String]
    ) throws -> PythonReference {
        let script = RealLibraryDiagnosticPaths.pythonEncoderScript
        guard FileManager.default.isReadableFile(atPath: script.path) else {
            throw XCTSkip("script Python de référence absent : \(script.path)")
        }
        let inputURL = workRoot.appendingPathComponent("python-input.json")
        let payload: [String: Any] = [
            "images": sample.map {
                ["rel": $0.relativePath, "abs": libraryRoot.appendingPathComponent($0.relativePath).path]
            },
            "queries": queries,
        ]
        try JSONSerialization.data(withJSONObject: payload).write(to: inputURL)

        let process = Process()
        if let custom = ProcessInfo.processInfo.environment["MEDIAHUB_POC_PYTHON"], !custom.isEmpty {
            process.executableURL = URL(fileURLWithPath: custom)
        } else {
            process.executableURL = RealLibraryDiagnosticPaths.defaultPOCPython
        }
        process.arguments = [script.path, "--input", inputURL.path]
        var env = ProcessInfo.processInfo.environment
        env["MEDIAHUB_SEMANTIC_MODEL_ROOT"] = packageRoot.path
        process.environment = env
        let outURL = workRoot.appendingPathComponent("python-output.json")
        FileManager.default.createFile(atPath: outURL.path, contents: nil)
        let outHandle = try FileHandle(forWritingTo: outURL)
        let errURL = workRoot.appendingPathComponent("python-stderr.txt")
        FileManager.default.createFile(atPath: errURL.path, contents: nil)
        let errHandle = try FileHandle(forWritingTo: errURL)
        process.standardOutput = outHandle
        process.standardError = errHandle
        try process.run()
        process.waitUntilExit()
        outHandle.closeFile()
        errHandle.closeFile()
        let data = try Data(contentsOf: outURL)
        guard process.terminationStatus == 0 else {
            let err = String(data: data, encoding: .utf8) ?? ""
            XCTFail("référence Python échouée (status \(process.terminationStatus)) : \(err)")
            return PythonReference(embeddings: [:], rankings: [:], dependenciesDescription: err)
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            XCTFail("sortie Python illisible")
            return PythonReference(embeddings: [:], rankings: [:], dependenciesDescription: nil)
        }
        var embeddings: [String: Data] = [:]
        if let rawEmb = json["image_embeddings"] as? [String: String] {
            for (rel, b64) in rawEmb {
                guard let bytes = Data(base64Encoded: b64) else { continue }
                embeddings[rel] = bytes
            }
        }
        let rankings = json["query_rankings"] as? [String: [String]] ?? [:]
        var deps: String?
        if let dep = json["dependencies"] as? [String: Any] {
            deps = dep.map { "\($0.key): \($0.value)" }.sorted().joined(separator: "; ")
        }
        return PythonReference(embeddings: embeddings, rankings: rankings, dependenciesDescription: deps)
    }

    // MARK: - Statistiques

    private struct CosineBucket {
        var values: [Double] = []
        var summary: String {
            guard !values.isEmpty else { return "aucune paire" }
            let sorted = values.sorted()
            let under = values.filter { $0 < 0.99 }.count
            let median = sorted[sorted.count / 2]
            let min = sorted.first ?? 0
            return "n=\(values.count) min=\(String(format: "%.6f", min)) médiane=\(String(format: "%.6f", median)) sous_0.99=\(under)"
        }
    }

    /// Référence Python : octets float32 bruts ; Swift index : FP16 stocké.
    private func cosineSwiftVsPythonReference(_ swiftFP16: Data, pythonFP32: Data, dimension: Int) throws -> Double {
        let swiftVec = try SemanticVectorFP16.decodeFloat32(swiftFP16)
        let pythonVec: [Float]
        let float32Bytes = dimension * MemoryLayout<Float32>.size
        if pythonFP32.count == float32Bytes {
            pythonVec = pythonFP32.withUnsafeBytes { raw in
                let base = raw.bindMemory(to: Float32.self)
                return (0..<dimension).map { Float(base[$0]) }
            }
        } else {
            return try SemanticVectorFP16.cosineSimilarity(swiftFP16, pythonFP32, dimension: dimension)
        }
        guard swiftVec.count == dimension, pythonVec.count == dimension else {
            throw SemanticVectorFP16Error.invalidByteCount(expected: dimension, actual: swiftVec.count)
        }
        var dot = 0.0, na = 0.0, nb = 0.0
        for i in 0..<dimension {
            let x = Double(swiftVec[i]), y = Double(pythonVec[i])
            dot += x * y
            na += x * x
            nb += y * y
        }
        let denom = na.squareRoot() * nb.squareRoot()
        guard denom > 1e-12 else { return 0 }
        return dot / denom
    }

    private struct CosineReport {
        var summary: String
        var orient1: CosineBucket
        var orientOther: CosineBucket
    }

    private func cosineReport(
        swift: [String: Data],
        python: [String: Data],
        dimension: Int,
        orientByRel: [String: Int]
    ) -> CosineReport {
        var all = CosineBucket()
        var o1 = CosineBucket()
        var oOther = CosineBucket()
        for (rel, sw) in swift {
            guard let py = python[rel] else { continue }
            guard let cosine = try? cosineSwiftVsPythonReference(sw, pythonFP32: py, dimension: dimension) else {
                continue
            }
            all.values.append(cosine)
            if orientByRel[rel] == 1 {
                o1.values.append(cosine)
            } else {
                oOther.values.append(cosine)
            }
        }
        return CosineReport(summary: all.summary, orient1: o1, orientOther: oOther)
    }

    private struct DiversityReport {
        var summary: String
    }

    private func diversityReport(vectors: [Data], dimension: Int) -> DiversityReport {
        guard vectors.count >= 2 else {
            return DiversityReport(summary: "échantillon trop petit")
        }
        var identicalPairs = 0
        var cosines: [Double] = []
        var norms: [Double] = []
        for (i, a) in vectors.enumerated() {
            if let vals = try? SemanticVectorFP16.decodeFloat32(a) {
                var sum: Double = 0
                for v in vals { sum += Double(v) * Double(v) }
                norms.append(sum.squareRoot())
            }
            for j in (i + 1)..<vectors.count {
                if vectors[i] == vectors[j] { identicalPairs += 1 }
                if let c = try? SemanticVectorFP16.cosineSimilarity(vectors[i], vectors[j], dimension: dimension) {
                    cosines.append(c)
                }
            }
        }
        let meanCos = cosines.isEmpty ? 0 : cosines.reduce(0, +) / Double(cosines.count)
        let meanNorm = norms.isEmpty ? 0 : norms.reduce(0, +) / Double(norms.count)
        return DiversityReport(
            summary: """
            cosinus moyen entre photos distinctes : \(String(format: "%.6f", meanCos))
            paires de vecteurs identiques : \(identicalPairs)
            norme L2 moyenne : \(String(format: "%.6f", meanNorm))
            """
        )
    }

    private func buildCorpus(
        photos: [Photo],
        swiftVectors: [String: Data],
        space: SemanticVectorSpace,
        library: Bibliotheque
    ) throws -> SemanticSearchCorpus {
        var matrix = Data()
        var assetIDs: [Int64] = []
        var bindings: [SemanticSourceBinding] = []
        for photo in photos {
            guard let vector = swiftVectors[photo.relativePath] else { continue }
            matrix.append(vector)
            assetIDs.append(photo.id)
            bindings.append(
                SemanticSourceBinding(
                    libraryId: library.id,
                    relativePath: photo.relativePath,
                    fingerprint: SemanticSourceFingerprint(
                        byteSize: photo.byteSize,
                        contentModificationTime: photo.modifiedAt.timeIntervalSince1970
                    )
                )
            )
        }
        return SemanticSearchCorpus(
            catalogInstanceID: UUID(),
            vectorSpaceID: space.id,
            libraryID: library.id,
            dimension: space.dimension,
            rows: bindings.count,
            assetIDs: assetIDs,
            bindings: bindings,
            matrix: matrix,
            token: SemanticIndex.CorpusInvalidationToken(
                vectorSpaceID: space.id,
                encodingEpoch: 1,
                validCount: bindings.count,
                maxUpdatedAt: 0
            )
        )
    }

    private func labelsRecallIfPresent(
        swiftRankings10: [String: [String]],
        swiftRankings50: [String: [String]],
        corpusSize: Int
    ) -> String? {
        guard let raw = ProcessInfo.processInfo.environment["MEDIAHUB_REAL_LIBRARY_LABELS"], !raw.isEmpty else {
            return nil
        }
        let url = URL(fileURLWithPath: raw)
        guard let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: [String]]
        else { return "LABELS illisible : \(raw)" }
        var lines = ["=== LABELS (rappel) ===", "corpus analysé : \(corpusSize)"]
        for (query, expected) in json.sorted(by: { $0.key < $1.key }) {
            let ranked10 = swiftRankings10[query] ?? []
            let ranked50 = swiftRankings50[query] ?? []
            let r10 = recall(expected: expected, ranked: ranked10, k: 10)
            let r50 = recall(expected: expected, ranked: ranked50, k: 50)
            lines.append("« \(query) » rappel@10=\(String(format: "%.3f", r10)) rappel@50=\(String(format: "%.3f", r50))")
        }
        return lines.joined(separator: "\n")
    }

    private func recall(expected: [String], ranked: [String], k: Int) -> Double {
        guard !expected.isEmpty else { return 0 }
        let top = Set(ranked.prefix(k))
        let hit = expected.filter { top.contains($0) }.count
        return Double(hit) / Double(expected.count)
    }

    // MARK: - Chemins

    private func realLibraryRoot() -> URL? {
        guard let raw = ProcessInfo.processInfo.environment["MEDIAHUB_REAL_LIBRARY_ROOT"], !raw.isEmpty else {
            return nil
        }
        return URL(fileURLWithPath: raw, isDirectory: true)
    }

    private func sampleSize() -> Int {
        if let raw = ProcessInfo.processInfo.environment["MEDIAHUB_REAL_LIBRARY_SAMPLE"],
           let n = Int(raw), n > 0 { return n }
        return RealLibraryDiagnosticSeed.defaultSampleCount
    }

    private func heicSampleSize() -> Int {
        if let raw = ProcessInfo.processInfo.environment["MEDIAHUB_REAL_LIBRARY_HEIC_SAMPLE"],
           let n = Int(raw), n > 0 { return n }
        return RealLibraryDiagnosticSeed.defaultHEICSampleCount
    }

    private func orientationHistogram(for photos: [Photo], libraryRoot: URL) -> String {
        var counts: [Int: Int] = [:]
        for photo in photos {
            let url = libraryRoot.appendingPathComponent(photo.relativePath)
            let o = RealLibraryEXIFOrientation.read(from: url)
            counts[o, default: 0] += 1
        }
        return counts.keys.sorted().map { key in "o\(key)=\(counts[key] ?? 0)" }.joined(separator: ", ")
    }

    private func orientationCosineStats(_ values: [Double]) -> String {
        guard !values.isEmpty else { return "aucune photo orientation ≠ 1 encodée" }
        let sorted = values.sorted()
        let under095 = values.filter { $0 < 0.95 }.count
        let median = sorted[sorted.count / 2]
        let min = sorted.first ?? 0
        return "n=\(values.count) min=\(String(format: "%.4f", min)) médiane=\(String(format: "%.4f", median)) sous_0.95=\(under095)"
    }

    private struct PythonHEICComparison {
        var summary: String
    }

    private func pythonHEICComparisonIfAvailable(
        packageRoot: URL,
        workRoot: URL,
        sample: [Photo],
        libraryRoot: URL,
        swiftVectors: [String: Data]
    ) -> PythonHEICComparison {
        let venvPython = RealLibraryDiagnosticPaths.defaultPOCPython
        guard FileManager.default.isReadableFile(atPath: venvPython.path) else {
            return PythonHEICComparison(summary: "non faite : venv etape-2 absent (\(venvPython.path))")
        }
        let probe = Process()
        probe.executableURL = venvPython
        probe.arguments = ["-c", "import pillow_heif"]
        let probePipe = Pipe()
        probe.standardOutput = probePipe
        probe.standardError = probePipe
        do {
            try probe.run()
            probe.waitUntilExit()
        } catch {
            return PythonHEICComparison(summary: "non faite : impossible de lancer le venv (\(error))")
        }
        guard probe.terminationStatus == 0 else {
            return PythonHEICComparison(summary: "non faite : pillow_heif absent dans le venv etape-2 (non installé)")
        }
        guard let pythonRef = try? runPythonReference(
            packageRoot: packageRoot,
            workRoot: workRoot.appendingPathComponent("python-heic"),
            sample: sample,
            libraryRoot: libraryRoot,
            queries: []
        ), !pythonRef.embeddings.isEmpty else {
            return PythonHEICComparison(summary: "non faite : référence Python sans embeddings HEIC")
        }
        let stats = cosineReport(
            swift: swiftVectors,
            python: pythonRef.embeddings,
            dimension: SemanticVectorSpace.msiglipImageFP16V2.dimension,
            orientByRel: [:]
        )
        return PythonHEICComparison(summary: "pillow_heif présent · \(stats.summary) (prétraitement PIL ≠ recette v2)")
    }

    private static func isPILComparableRaster(extension ext: String) -> Bool {
        switch ext.lowercased() {
        case "jpg", "jpeg", "png": return true
        default: return false
        }
    }

    private func makeWorkRoot() throws -> URL {
        let dir = repoBuildDir().appendingPathComponent("real-library-diagnostic-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func repoBuildDir() -> URL {
        RealLibraryDiagnosticPaths.repoRoot(fromTestFile: URL(fileURLWithPath: #filePath))
            .appendingPathComponent(".build", isDirectory: true)
    }
}