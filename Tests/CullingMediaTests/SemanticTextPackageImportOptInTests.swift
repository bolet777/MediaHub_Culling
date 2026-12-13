import CullingCore
import CullingMedia
import CullingTestSupport
import Foundation
import XCTest

final class SemanticTextPackageImportOptInTests: XCTestCase {
    func testTextBundleAndSelfCheckOptIn() async throws {
        let root = try requirePackageRoot()
        let paired = SemanticVectorSpace.msiglipImageFP16V2
        _ = try SemanticModelBundle.loadProductionImageWeights(from: root)
        let textBundle = try SemanticTextBundle.load(from: root, pairedImageSpace: paired)
        let tokenizer = try await MSigLIPTokenizer.load(from: textBundle)
        let encoder = try CoreMLSemanticTextEncoder(bundle: textBundle)

        try await SemanticTextSelfCheck.run(
            entries: textBundle.manifest.selfCheck,
            dimension: paired.dimension
        ) { text in
            let ids = try tokenizer.encode(text).ids
            return try await encoder.encode(ids: ids)
        }
    }

    func testFullSemanticModelStoreImportOptIn() async throws {
        let source = try requirePackageRoot()
        let staged = try stagePackageCopy(from: source)
        defer { try? FileManager.default.removeItem(at: staged) }

        let paired = SemanticVectorSpace.msiglipImageFP16V2
        _ = try SemanticModelBundle.loadProductionImageWeights(from: staged)
        let textBundle = try SemanticTextBundle.load(from: staged, pairedImageSpace: paired)
        let tokenizer = try await MSigLIPTokenizer.load(from: textBundle)
        let coreEncoder = try CoreMLSemanticTextEncoder(bundle: textBundle)

        let appSupport = FileManager.default.temporaryDirectory
            .appendingPathComponent("semantic-import-opt-in-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: appSupport, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: appSupport) }

        let store = SemanticModelStore(semanticModelDirectory: appSupport, pairedImageSpace: paired)
        try store.cleanupStagingOnLaunch()
        let stepRecorder = ImportStepRecorder()
        let result = await store.importPackage(
            from: staged,
            textEncoder: coreEncoder,
            tokenize: { text in try tokenizer.encode(text).ids },
            onStep: { stepRecorder.append($0) }
        )
        let stepLog = stepRecorder.snapshot
        switch result {
        case .success(let package):
            XCTAssertTrue(FileManager.default.fileExists(atPath: package.rootURL.path))
            XCTAssertEqual(try store.activePackage()?.packageID, package.packageID)
            XCTAssertFalse(stepLog.isEmpty)
            _ = try SemanticModelBundle.load(from: package.rootURL, expectedSpace: .msiglipImageFP16V1)
            let importedText = try SemanticTextBundle.load(from: package.rootURL, pairedImageSpace: paired)
            let importedTokenizer = try await MSigLIPTokenizer.load(from: importedText)
            let importedEncoder = try CoreMLSemanticTextEncoder(bundle: importedText)
            try await SemanticTextSelfCheck.run(
                entries: importedText.manifest.selfCheck,
                dimension: paired.dimension
            ) { text in
                let ids = try importedTokenizer.encode(text).ids
                return try await importedEncoder.encode(ids: ids)
            }
            importedEncoder.releaseResources()
        case .failure(let refusal):
            XCTFail("import refusé (\(refusal)) après étapes \(stepLog.joined(separator: " → "))")
        }
    }

    private func requirePackageRoot() throws -> URL {
        guard let root = bundleRootFromEnvironment() else {
            throw XCTSkip("Set MEDIAHUB_SEMANTIC_MODEL_ROOT to a paquet with image + text manifests")
        }
        let textManifest = root.appendingPathComponent(SemanticTextBundle.manifestFileName)
        guard FileManager.default.isReadableFile(atPath: textManifest.path) else {
            throw XCTSkip("Paquet sans \(SemanticTextBundle.manifestFileName) — lancer ajouter-manifeste-texte.py sur une copie")
        }
        return root
    }

    private func stagePackageCopy(from source: URL) throws -> URL {
        let dest = FileManager.default.temporaryDirectory
            .appendingPathComponent("semantic-paquet-copy-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.copyItem(at: source, to: dest)
        return dest
    }

    private func bundleRootFromEnvironment() -> URL? {
        guard let raw = ProcessInfo.processInfo.environment["MEDIAHUB_SEMANTIC_MODEL_ROOT"], !raw.isEmpty else {
            return nil
        }
        let url = URL(fileURLWithPath: raw, isDirectory: true)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }
}

private final class ImportStepRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var steps: [String] = []

    func append(_ step: SemanticModelImportStep) {
        lock.lock()
        steps.append(step.rawValue)
        lock.unlock()
    }

    var snapshot: [String] {
        lock.lock()
        defer { lock.unlock() }
        return steps
    }
}