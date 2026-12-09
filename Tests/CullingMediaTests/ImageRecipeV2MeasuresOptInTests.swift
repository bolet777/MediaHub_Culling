import CullingCore
import CullingMedia
import CullingTestSupport
import Darwin
import Foundation
import XCTest

/// Mesures slice 043 M1–M5 : `MEDIAHUB_IMAGE_RECIPE_V2_MEASURES=1`
/// `MEDIAHUB_REAL_LIBRARY_ROOT`, `MEDIAHUB_SEMANTIC_MODEL_ROOT` obligatoires.
final class ImageRecipeV2MeasuresOptInTests: XCTestCase {
    private static let rankingQueries = [
        "chien", "une photo d'un chien", "a dog", "chat", "mer", "montagne", "enfant", "voiture",
    ]

    func testImageRecipeV2MeasuresOptIn() async throws {
        guard ProcessInfo.processInfo.environment["MEDIAHUB_IMAGE_RECIPE_V2_MEASURES"] == "1" else {
            throw XCTSkip("MEDIAHUB_IMAGE_RECIPE_V2_MEASURES=1")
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

        let bundle = try SemanticModelBundle.load(from: packageRoot, expectedSpace: .msiglipImageFP16V1)
        let encoder = try CoreMLSemanticImageEncoder(bundle: bundle)
        let engine = try ImageRecipeV2CoreMLEngine(bundle: bundle)

        let catalogDir = workRoot.appendingPathComponent("catalog", isDirectory: true)
        let catalog = try Catalog(directory: catalogDir)
        let library = try LibraryAccess(catalog: catalog).add(folder: libraryRoot)
        _ = await LibraryDiscovery(catalog: catalog, batchSize: 500).run(library: library, root: libraryRoot) { _ in }
        let index = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: bundle.vectorSpace)
        try index.register(vectorSpace: bundle.vectorSpace)

        let listed = ImageRecipeV2MeasureSupport.listMedia(in: libraryRoot)
        let jpegSample = ImageRecipeV2MeasureSupport.sample(
            urls: listed.jpeg, count: ImageRecipeV2MeasureSeed.jpegCount, seed: ImageRecipeV2MeasureSeed.jpegSeed
        )
        let heicSample = ImageRecipeV2MeasureSupport.sample(
            urls: listed.heic, count: ImageRecipeV2MeasureSeed.heicCount, seed: ImageRecipeV2MeasureSeed.heicSeed
        )
        let pngSample = ImageRecipeV2MeasureSupport.sample(
            urls: listed.png, count: ImageRecipeV2MeasureSeed.pngCount, seed: ImageRecipeV2MeasureSeed.pngSeed
        )
        let m1Sample = jpegSample + heicSample + pngSample
        let photosByRel: [String: Photo] = Dictionary(
            uniqueKeysWithValues: try catalog.photos(inLibrary: library.id).map { ($0.relativePath, $0) }
        )

        var lines: [String] = []
        lines.append("# Mesures slice 043 — recette d'image v2")
        lines.append("")
        lines.append("## Conditions")
        lines.append("- Configuration : **Release** (`swift test -c release`)")
        lines.append("- Machine : \(ProcessInfo.processInfo.hostName) — \(machineDescription())")
        lines.append("- Bibliothèque : \(libraryRoot.path) (lecture seule, empreinte vérifiée)")
        lines.append("- Paquet modèle : \(packageRoot.path)")
        lines.append("- Espace image actuel : `\(SemanticVectorSpace.msiglipImageFP16V1.id)` / `\(SemanticVectorSpace.msiglipImageFP16V1.preprocessRecipe)`")
        lines.append("- Compute Units Core ML : **cpuOnly** (comme production 041)")
        lines.append("- Échantillon M1 : \(jpegSample.count) JPEG, \(heicSample.count) HEIC, \(pngSample.count) PNG (graines fixes)")
        lines.append("")

        lines.append("## M1 — Décomposition du temps par photo (ms)")
        var m1Totals: [[Double]] = []
        var resolutionLines: [String] = []
        for url in m1Sample {
            let rel = url.path.replacingOccurrences(of: libraryRoot.path + "/", with: "")
            let dims = ImageRecipeV2MeasureSupport.pixelDimensions(at: url) ?? ImageRecipePixelDimensions(pixelWidth: -1, pixelHeight: -1)
            resolutionLines.append("  - \(rel) : \(dims.pixelWidth)×\(dims.pixelHeight)")
            guard let photo = photosByRel[rel] else { continue }
            let result = try ImageRecipeV2MeasureSupport.pipelineToVector(
                url: url,
                path: .fullResolutionNoTransform,
                engine: engine,
                index: index,
                photo: photo,
                vectorSpaceID: bundle.vectorSpace.id
            )
            m1Totals.append([
                result.timings.decodeImageIO,
                result.timings.colorToRGB,
                result.timings.resize256,
                result.timings.normalizeTensor,
                result.timings.coreML,
                result.timings.indexWrite,
                result.timings.total,
            ])
        }
        let phaseNames = ["decodeImageIO", "colorToRGB", "resize256", "normalizeTensor", "coreML", "indexWrite", "total"]
        lines.append("| Phase | médiane (ms) | p90 (ms) |")
        lines.append("|-------|--------------|----------|")
        for (idx, name) in phaseNames.enumerated() {
            let stats = ImageRecipeV2MeasureSupport.medianP90Ms(m1Totals.map { $0[idx] })
            lines.append("| \(name) | \(fmt(stats.median)) | \(fmt(stats.p90)) |")
        }
        lines.append("")
        lines.append("<details><summary>Résolutions échantillon M1 (\(m1Sample.count) fichiers)</summary>")
        lines.append("")
        lines.append(resolutionLines.joined(separator: "\n"))
        lines.append("")
        lines.append("</details>")
        lines.append("")

        lines.append("## M2 — Options de décodage (fidélité cosinus vs recette actuelle)")
        let fidelitySubset = Array(
            jpegSample.filter { RealLibraryEXIFOrientation.read(from: $0) == 1 }.prefix(12)
            + heicSample.filter { RealLibraryEXIFOrientation.read(from: $0) == 1 }.prefix(8)
        )
        let orientedSubset = Array(
            (jpegSample + heicSample).filter { RealLibraryEXIFOrientation.read(from: $0) != 1 }.prefix(12)
        )
        let pilDir = workRoot.appendingPathComponent("pil-png", isDirectory: true)
        try FileManager.default.createDirectory(at: pilDir, withIntermediateDirectories: true)

        lines.append("| Chemin | temps médian (ms) | cosinus vs actuel (o=1) | cosinus vs PIL redressé (o≠1) |")
        lines.append("|--------|-------------------|-------------------------|-------------------------------|")
        var m2Times: [ImageRecipeDecodePath: [Double]] = [:]
        var m2CurrentVectors: [String: Data] = [:]
        for url in fidelitySubset + orientedSubset {
            let rel = url.lastPathComponent
            let v = try ImageRecipeV2MeasureSupport.encodeCurrentRecipe(
                url: url,
                encoder: encoder,
                photo: stubPhoto(id: 0, rel: rel, url: url, libraryId: library.id)
            )
            m2CurrentVectors[url.path] = v
        }

        for path in ImageRecipeDecodePath.allCases {
            var times: [Double] = []
            var cosOrient1: [Double] = []
            var cosUpright: [Double] = []
            for url in fidelitySubset {
                let t0 = CFAbsoluteTimeGetCurrent()
                let vector = try ImageRecipeV2MeasureSupport.pipelineToVector(
                    url: url,
                    path: path,
                    engine: engine,
                    index: nil,
                    photo: nil,
                    vectorSpaceID: bundle.vectorSpace.id
                ).vector
                times.append((CFAbsoluteTimeGetCurrent() - t0) * 1000)
                if let ref = m2CurrentVectors[url.path] {
                    cosOrient1.append(try SemanticVectorFP16.cosineSimilarity(
                        vector, ref, dimension: bundle.vectorSpace.dimension
                    ))
                }
            }
            for url in orientedSubset {
                let t0 = CFAbsoluteTimeGetCurrent()
                let vector = try ImageRecipeV2MeasureSupport.pipelineToVector(
                    url: url,
                    path: path,
                    engine: engine,
                    index: nil,
                    photo: nil,
                    vectorSpaceID: bundle.vectorSpace.id
                ).vector
                times.append((CFAbsoluteTimeGetCurrent() - t0) * 1000)
                let uprightURL: URL
                if url.pathExtension.lowercased() == "heic" || url.pathExtension.lowercased() == "heif" {
                    uprightURL = try ImageRecipeV2MeasureSupport.exportUprightPNG(source: url, in: pilDir)
                } else {
                    uprightURL = try ImageRecipeV2MeasureSupport.exportUprightPNG(source: url, in: pilDir)
                }
                let pilVector = try ImageRecipeV2MeasureSupport.pipelineToVector(
                    url: uprightURL,
                    path: .fullResolutionNoTransform,
                    engine: engine,
                    index: nil,
                    photo: nil,
                    vectorSpaceID: bundle.vectorSpace.id
                ).vector
                cosUpright.append(try SemanticVectorFP16.cosineSimilarity(
                    vector, pilVector, dimension: bundle.vectorSpace.dimension
                ))
            }
            m2Times[path] = times
            let tStats = ImageRecipeV2MeasureSupport.medianP90Ms(times)
            let c1 = ImageRecipeV2MeasureSupport.medianP90Ms(cosOrient1)
            let cu = ImageRecipeV2MeasureSupport.medianP90Ms(cosUpright)
            lines.append(
                "| `\(path.rawValue)` | \(fmt(tStats.median)) | méd \(fmt(c1.median)) (n=\(cosOrient1.count)) | méd \(fmt(cu.median)) min \(fmt(cosUpright.min() ?? 0)) (n=\(cosUpright.count)) |"
            )
        }
        lines.append("")
        lines.append("Limite HEIC / PIL : la « référence PIL redressée » utilise ici un PNG upright exporté par ImageIO (`CreateThumbnailWithTransform`), pas Pillow sur HEIC. Les écarts de profil de couleur peuvent biaiser le cosinus.")
        lines.append("")

        lines.append("## M3 — Parallélisme (débit encodage, Release)")
        let parallelPool = Array(jpegSample.prefix(20))
        lines.append("| Tâches parallèles | photos | durée (s) | photos/s |")
        lines.append("|-------------------|--------|-----------|----------|")
        for workers in [1, 2, 4, 8] {
            let t0 = CFAbsoluteTimeGetCurrent()
            try await runParallelEncode(urls: parallelPool, workers: workers, bundle: bundle, libraryId: library.id)
            let elapsed = CFAbsoluteTimeGetCurrent() - t0
            let rate = elapsed > 0 ? Double(parallelPool.count) / elapsed : 0
            lines.append("| \(workers) | \(parallelPool.count) | \(String(format: "%.2f", elapsed)) | \(String(format: "%.2f", rate)) |")
        }
        lines.append("")
        lines.append("Charge CPU : non instrumentée dans ce test (pas d’échantillonnage `host_statistics`).")
        lines.append("Fluidité fil principal UI : **non mesuré** (pas de fenêtre AppKit dans ce test).")
        lines.append("")

        lines.append("## M4 — Invariance orientation (cosinus original vs copie tournée EXIF)")
        let invarianceBase = ImageRecipeV2MeasureSupport.sample(
            urls: listed.jpeg.filter { RealLibraryEXIFOrientation.read(from: $0) == 1 },
            count: ImageRecipeV2MeasureSeed.invarianceSamples,
            seed: ImageRecipeV2MeasureSeed.invarianceSeed
        )
        let orientedDir = workRoot.appendingPathComponent("oriented-copies", isDirectory: true)
        try FileManager.default.createDirectory(at: orientedDir, withIntermediateDirectories: true)
        let orientTags = [3, 6, 8]
        lines.append("| Recette | tag EXIF | médiane cosinus | minimum |")
        lines.append("|---------|----------|-----------------|---------|")
        for path in ImageRecipeDecodePath.allCases {
            for tag in orientTags {
                var cosines: [Double] = []
                for base in invarianceBase {
                    guard let upright = loadCGImage(url: base) else { continue }
                    let copyURL = orientedDir.appendingPathComponent("o\(tag)-\(base.lastPathComponent)")
                    if !FileManager.default.fileExists(atPath: copyURL.path) {
                        let stored = try ViewerFixtures.storedImage(for: upright, orientation: tag)
                        try ViewerFixtures.write(stored, to: copyURL, type: "public.jpeg", orientation: tag, quality: 0.95)
                    }
                    let vOrig = try ImageRecipeV2MeasureSupport.pipelineToVector(
                        url: base, path: path, engine: engine, index: nil, photo: nil, vectorSpaceID: bundle.vectorSpace.id
                    ).vector
                    let vCopy = try ImageRecipeV2MeasureSupport.pipelineToVector(
                        url: copyURL, path: path, engine: engine, index: nil, photo: nil, vectorSpaceID: bundle.vectorSpace.id
                    ).vector
                    cosines.append(try SemanticVectorFP16.cosineSimilarity(
                        vOrig, vCopy, dimension: bundle.vectorSpace.dimension
                    ))
                }
                let stats = ImageRecipeV2MeasureSupport.medianP90Ms(cosines)
                let min = cosines.min() ?? 0
                lines.append("| `\(path.rawValue)` | \(tag) | \(fmt(stats.median)) | \(fmt(min)) |")
            }
        }
        lines.append("")
        lines.append("Critère d’acceptation orientation proposé : cosinus ≥ 0,99 entre original o=1 et copie tournée pour la recette retenue.")
        lines.append("")

        lines.append("## M5 — Recouvrement top-10 (actuelle vs variante)")
        let rankingUrls = Array(Set(jpegSample + heicSample)).prefix(40)
        var corpusByRecipe: [ImageRecipeDecodePath: SemanticSearchCorpus] = [:]
        for path in [ImageRecipeDecodePath.fullResolutionNoTransform, .thumbnail512WithTransform, .thumbnail256WithTransform] {
            var swiftVectors: [String: Data] = [:]
            var photos: [Photo] = []
            for (row, url) in rankingUrls.enumerated() {
                let rel = url.path.replacingOccurrences(of: libraryRoot.path + "/", with: "")
                let vector = try ImageRecipeV2MeasureSupport.pipelineToVector(
                    url: url, path: path, engine: engine, index: nil, photo: nil, vectorSpaceID: bundle.vectorSpace.id
                ).vector
                swiftVectors[rel] = vector
                photos.append(stubPhoto(id: Int64(row + 1), rel: rel, url: url, libraryId: library.id))
            }
            corpusByRecipe[path] = try buildCorpus(
                photos: photos,
                swiftVectors: swiftVectors,
                space: bundle.vectorSpace,
                library: library
            )
        }

        let textBundle = try SemanticTextBundle.load(from: packageRoot, pairedImageSpace: bundle.vectorSpace)
        let textEncoder = try CoreMLSemanticTextEncoder(bundle: textBundle, clock: SteppingSemanticTextEncoderClock())
        let tokenizer = try await MSigLIPTokenizer.load(from: textBundle)
        let baseline = ImageRecipeDecodePath.fullResolutionNoTransform
        lines.append("| Requête | `thumb512-transform` | `thumb256-transform` |")
        lines.append("|---------|---------------------|----------------------|")
        for query in Self.rankingQueries {
            let ids = try tokenizer.encode(query).ids
            let q = try await textEncoder.encode(ids: ids)
            let topBase = top10(corpus: corpusByRecipe[baseline]!, query: q)
            var cols: [String] = []
            for path in [ImageRecipeDecodePath.thumbnail512WithTransform, .thumbnail256WithTransform] {
                let topNew = top10(corpus: corpusByRecipe[path]!, query: q)
                let overlap = Set(topBase).intersection(Set(topNew)).count
                cols.append("\(overlap)/10")
            }
            lines.append("| \(query) | \(cols[0]) | \(cols[1]) |")
        }
        lines.append("")

        let snapshotAfter = try RealLibraryFolderSnapshot.capture(root: libraryRoot)
        XCTAssertEqual(
            RealLibraryFolderSnapshot.digest(snapshotBefore),
            RealLibraryFolderSnapshot.digest(snapshotAfter)
        )

        let body = lines.joined(separator: "\n")
        let reportDir = repoMeasuresDir()
        try FileManager.default.createDirectory(at: reportDir, withIntermediateDirectories: true)
        let reportURL = reportDir.appendingPathComponent("measures.md")
        try body.write(to: reportURL, atomically: true, encoding: .utf8)
        print(body)
        print("Rapport écrit : \(reportURL.path)")
    }

    /// Nomme la photo et le tag du minimum M4, puis compare 768 et AllowFloat sur ce minimum.
    func testM4NamesTheMinimumOptIn() async throws {
        guard ProcessInfo.processInfo.environment["MEDIAHUB_IMAGE_RECIPE_V2_M4_NAMES"] == "1" else {
            throw XCTSkip("MEDIAHUB_IMAGE_RECIPE_V2_M4_NAMES=1")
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
        let bundle = try SemanticModelBundle.load(from: packageRoot, expectedSpace: .msiglipImageFP16V1)
        let engine = try ImageRecipeV2CoreMLEngine(bundle: bundle)
        let listed = ImageRecipeV2MeasureSupport.listMedia(in: libraryRoot)
        let base = ImageRecipeV2MeasureSupport.sample(
            urls: listed.jpeg.filter { RealLibraryEXIFOrientation.read(from: $0) == 1 },
            count: ImageRecipeV2MeasureSeed.invarianceSamples,
            seed: ImageRecipeV2MeasureSeed.invarianceSeed
        )
        let orientedDir = workRoot.appendingPathComponent("oriented-copies", isDirectory: true)
        try FileManager.default.createDirectory(at: orientedDir, withIntermediateDirectories: true)
        var lines = ["# M4 par photo — thumb512-transform"]
        struct Hit {
            var rel: String
            var tag: Int
            var cosine: Double
            var original: URL
            var copy: URL
        }
        var hits: [Hit] = []
        for tag in [3, 6, 8] {
            for url in base {
                guard let upright = loadCGImage(url: url) else { continue }
                let copyURL = orientedDir.appendingPathComponent("o\(tag)-\(url.lastPathComponent)")
                let stored = try ViewerFixtures.storedImage(for: upright, orientation: tag)
                try ViewerFixtures.write(stored, to: copyURL, type: "public.jpeg", orientation: tag, quality: 0.95)
                let vOrig = try ImageRecipeV2MeasureSupport.pipelineToVector(
                    url: url, path: .thumbnail512WithTransform, engine: engine,
                    index: nil, photo: nil, vectorSpaceID: bundle.vectorSpace.id
                ).vector
                let vCopy = try ImageRecipeV2MeasureSupport.pipelineToVector(
                    url: copyURL, path: .thumbnail512WithTransform, engine: engine,
                    index: nil, photo: nil, vectorSpaceID: bundle.vectorSpace.id
                ).vector
                let value = try SemanticVectorFP16.cosineSimilarity(
                    vOrig, vCopy, dimension: bundle.vectorSpace.dimension
                )
                let rel = url.path.replacingOccurrences(of: libraryRoot.path + "/", with: "")
                lines.append("thumb512 tag \(tag) \(String(format: "%.4f", value)) \(rel)")
                hits.append(Hit(rel: rel, tag: tag, cosine: value, original: url, copy: copyURL))
            }
        }
        let worst = hits.min { $0.cosine < $1.cosine }
        if let worst {
            lines.append("MINIMUM \(String(format: "%.4f", worst.cosine)) tag \(worst.tag) \(worst.rel)")
            for (name, pixel, allowFloat) in [("thumb768", 768, false), ("thumb512-float", 512, true)] {
                let a = try ImageRecipeV2MeasureSupport.vector(
                    url: worst.original, maxPixel: pixel, transform: true, allowFloat: allowFloat, engine: engine
                )
                let b = try ImageRecipeV2MeasureSupport.vector(
                    url: worst.copy, maxPixel: pixel, transform: true, allowFloat: allowFloat, engine: engine
                )
                let value = try SemanticVectorFP16.cosineSimilarity(a, b, dimension: bundle.vectorSpace.dimension)
                lines.append("\(name) tag \(worst.tag) \(String(format: "%.4f", value)) \(worst.rel)")
            }
        }
        let snapshotAfter = try RealLibraryFolderSnapshot.capture(root: libraryRoot)
        XCTAssertEqual(
            RealLibraryFolderSnapshot.digest(snapshotBefore),
            RealLibraryFolderSnapshot.digest(snapshotAfter)
        )
        let text = lines.joined(separator: "\n") + "\n"
        print(text)
        let reportDir = RealLibraryDiagnosticPaths.repoRoot(fromTestFile: URL(fileURLWithPath: #filePath))
            .appendingPathComponent(".build", isDirectory: true)
        try? FileManager.default.createDirectory(at: reportDir, withIntermediateDirectories: true)
        try text.write(
            to: reportDir.appendingPathComponent("image-recipe-v2-m4-argmin.txt"),
            atomically: true,
            encoding: .utf8
        )
    }

    private func top10(corpus: SemanticSearchCorpus, query: [Float]) -> [String] {
        let scan = ExactScan.topK(corpus: corpus, query: query, allowedRows: nil, k: 10)
        return scan.map { corpus.bindings[$0.row].relativePath }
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

    private func runParallelEncode(urls: [URL], workers: Int, bundle: SemanticModelBundle, libraryId: Int64) async throws {
        let engines = try (0..<workers).map { _ in try ImageRecipeV2CoreMLEngine(bundle: bundle) }
        var next = 0
        let lock = NSLock()
        try await withThrowingTaskGroup(of: Void.self) { group in
            for workerIndex in 0..<workers {
                let engine = engines[workerIndex]
                group.addTask {
                    while true {
                        let picked: Int? = lock.withLock {
                            guard next < urls.count else { return nil }
                            let i = next
                            next += 1
                            return i
                        }
                        guard let index = picked else { return }
                        let url = urls[index]
                        _ = try ImageRecipeV2MeasureSupport.pipelineToVector(
                            url: url,
                            path: .thumbnail512WithTransform,
                            engine: engine,
                            index: nil,
                            photo: nil,
                            vectorSpaceID: bundle.vectorSpace.id
                        )
                    }
                }
            }
            try await group.waitForAll()
        }
    }

    private func stubPhoto(id: Int64, rel: String, url: URL, libraryId: Int64) -> Photo {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        return Photo(
            id: id,
            libraryId: libraryId,
            relativePath: rel,
            fileExtension: url.pathExtension.lowercased(),
            byteSize: Int64(values?.fileSize ?? 0),
            modifiedAt: values?.contentModificationDate ?? Date(),
            state: .present
        )
    }

    private func loadCGImage(url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 4_096,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            ?? CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private func fmt(_ value: Double) -> String { String(format: "%.2f", value) }

    private func machineDescription() -> String {
        var size: UInt64 = 0
        var len = MemoryLayout<UInt64>.size
        sysctlbyname("hw.memsize", &size, &len, nil, 0)
        let memGiB = Double(size) / 1_073_741_824.0
        return String(format: "%.0f Gio RAM — Apple Silicon", memGiB)
    }

    private func realLibraryRoot() -> URL? {
        guard let raw = ProcessInfo.processInfo.environment["MEDIAHUB_REAL_LIBRARY_ROOT"], !raw.isEmpty else {
            return nil
        }
        return URL(fileURLWithPath: raw, isDirectory: true)
    }

    private func makeWorkRoot() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("image-recipe-v2-measures-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func repoMeasuresDir() -> URL {
        RealLibraryDiagnosticPaths.repoRoot(fromTestFile: URL(fileURLWithPath: #filePath))
            .appendingPathComponent("specs/043-recette-image-v2", isDirectory: true)
    }
}