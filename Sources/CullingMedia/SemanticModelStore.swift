import CryptoKit
import CullingCore
import Foundation

public enum SemanticModelImportRefusal: Error, Equatable {
    case manifestMissing
    case manifestInvalid(String)
    case artifactMissing(String)
    case artifactHashMismatch(String)
    case artifactPathNotConfined(String)
    case compiledModelTreeIncomplete(String)
    case compiledModelSymlinkEscape(String)
    case vectorSpaceMismatch
    case pairingMismatch
    /// Manifeste de texte encore couplé à l’espace image v1.
    case legacyImageRecipe
    case insufficientDisk(requiredBytes: Int64)
    case selfCheckFailed
    case modelLoadFailed
    case cancelled
}

public struct SemanticModelStoredPackage: Sendable, Equatable {
    public var packageID: String
    public var rootURL: URL

    public init(packageID: String, rootURL: URL) {
        self.packageID = packageID
        self.rootURL = rootURL
    }
}

public protocol SemanticTextModelTrialLoading: Sendable {
    func verifyTrialLoad(textBundle: SemanticTextBundle) throws
}

public struct CoreMLSemanticTextModelTrialLoader: SemanticTextModelTrialLoading, Sendable {
    public init() {}
    public func verifyTrialLoad(textBundle: SemanticTextBundle) throws {
        let encoder = try CoreMLSemanticTextEncoder(bundle: textBundle)
        try encoder.warmLoad()
    }
}

public protocol SemanticModelDiskSpaceProviding: Sendable {
    func availableBytes(at directory: URL) throws -> Int64
}

public struct FileManagerSemanticModelDiskSpace: SemanticModelDiskSpaceProviding, Sendable {
    public init() {}
    public func availableBytes(at directory: URL) throws -> Int64 {
        let values = try directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        if let capacity = values.volumeAvailableCapacityForImportantUsage {
            return capacity
        }
        let attrs = try FileManager.default.attributesOfFileSystem(forPath: directory.path)
        if let free = attrs[.systemFreeSize] as? NSNumber {
            return free.int64Value
        }
        return 0
    }
}

/// Import atomique du paquet image + texte sous `semanticModelDirectory`.
public final class SemanticModelStore: @unchecked Sendable {
    public let semanticModelDirectory: URL
    public let pairedImageSpace: SemanticVectorSpace
    private let trialLoader: SemanticTextModelTrialLoading
    private let diskSpace: SemanticModelDiskSpaceProviding

    public static let subdirectoryName = "SemanticModel"
    public static let userReplacementMarkerFileName = "user-replacement-active.json"

    public struct UserReplacementMarker: Sendable, Equatable, Codable {
        public var packageID: String

        public init(packageID: String) {
            self.packageID = packageID
        }
    }

    public init(
        semanticModelDirectory: URL,
        pairedImageSpace: SemanticVectorSpace = .msiglipImageFP16V2,
        trialLoader: SemanticTextModelTrialLoading = CoreMLSemanticTextModelTrialLoader(),
        diskSpace: SemanticModelDiskSpaceProviding = FileManagerSemanticModelDiskSpace()
    ) {
        self.semanticModelDirectory = semanticModelDirectory
        self.pairedImageSpace = pairedImageSpace
        self.trialLoader = trialLoader
        self.diskSpace = diskSpace
    }

    public static func defaultSemanticModelDirectory(beneath applicationSupport: URL) -> URL {
        applicationSupport.appendingPathComponent(subdirectoryName, isDirectory: true)
    }

    public func cleanupStagingOnLaunch() throws {
        try FileManager.default.createDirectory(at: semanticModelDirectory, withIntermediateDirectories: true)
        let contents = try FileManager.default.contentsOfDirectory(
            at: semanticModelDirectory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: []
        )
        for url in contents where url.lastPathComponent.hasPrefix(".staging-") {
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Paquet importé seulement après une action explicite « Remplacer le modèle… » (045).
    public func activeUserReplacementPackage() throws -> SemanticModelStoredPackage? {
        guard let marker = try loadUserReplacementMarker() else { return nil }
        guard let active = try activePackage(), active.packageID == marker.packageID else { return nil }
        return active
    }

    public func markUserReplacementActive(packageID: String) throws {
        try FileManager.default.createDirectory(at: semanticModelDirectory, withIntermediateDirectories: true)
        let url = semanticModelDirectory.appendingPathComponent(Self.userReplacementMarkerFileName)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(UserReplacementMarker(packageID: packageID)).write(to: url, options: .atomic)
    }

    public func clearUserReplacementMarker() throws {
        let url = semanticModelDirectory.appendingPathComponent(Self.userReplacementMarkerFileName)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }

    private func loadUserReplacementMarker() throws -> UserReplacementMarker? {
        let url = semanticModelDirectory.appendingPathComponent(Self.userReplacementMarkerFileName)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try JSONDecoder().decode(UserReplacementMarker.self, from: Data(contentsOf: url))
    }

    public func activePackage() throws -> SemanticModelStoredPackage? {
        try FileManager.default.createDirectory(at: semanticModelDirectory, withIntermediateDirectories: true)
        let contents = try FileManager.default.contentsOfDirectory(
            at: semanticModelDirectory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        let packages = contents.filter { url in
            guard (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
                return false
            }
            let name = url.lastPathComponent
            return !name.hasPrefix(".") && !name.hasPrefix(".staging-")
        }
        guard let first = packages.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }).first else {
            return nil
        }
        let textManifest = first.appendingPathComponent(SemanticTextBundle.manifestFileName)
        guard FileManager.default.fileExists(atPath: textManifest.path) else { return nil }
        let data = try Data(contentsOf: textManifest)
        let fingerprint = data.sha256HexDigest
        return SemanticModelStoredPackage(packageID: fingerprint, rootURL: first)
    }

    public func removeActivePackage() throws {
        guard let active = try activePackage() else { return }
        try FileManager.default.removeItem(at: active.rootURL)
    }

    public func importPackage(
        from sourceRoot: URL,
        textEncoder: SemanticTextEncoding,
        tokenize: @escaping @Sendable (String) async throws -> [Int32],
        isCancelled: @escaping @Sendable () -> Bool = { false },
        onStep: @Sendable (SemanticModelImportStep) -> Void = { _ in }
    ) async -> Result<SemanticModelStoredPackage, SemanticModelImportRefusal> {
        if isCancelled() { return .failure(.cancelled) }
        onStep(.verifying)
        var stagingURL: URL?
        defer {
            if let stagingURL, FileManager.default.fileExists(atPath: stagingURL.path) {
                try? FileManager.default.removeItem(at: stagingURL)
            }
        }

        do {
            let textBundle = try SemanticTextBundle.load(from: sourceRoot, pairedImageSpace: pairedImageSpace)
            _ = try loadImageBundle(from: sourceRoot)

            if isCancelled() { return .failure(.cancelled) }

            let packageBytes = try directoryByteSize(sourceRoot)
            let required = Int64(Double(packageBytes) * 1.2)
            let available = try diskSpace.availableBytes(at: semanticModelDirectory)
            if available < required {
                return .failure(.insufficientDisk(requiredBytes: required))
            }

            try FileManager.default.createDirectory(at: semanticModelDirectory, withIntermediateDirectories: true)
            let staging = semanticModelDirectory.appendingPathComponent(".staging-\(UUID().uuidString)", isDirectory: true)
            stagingURL = staging
            onStep(.copying)
            try copyPackage(from: sourceRoot, to: staging)

            if isCancelled() { return .failure(.cancelled) }

            let stagedText = try SemanticTextBundle.load(from: staging, pairedImageSpace: pairedImageSpace)
            _ = try loadImageBundle(from: staging)
            try trialLoader.verifyTrialLoad(textBundle: stagedText)
            onStep(.checkingText)
            try await SemanticTextSelfCheck.run(
                entries: stagedText.manifest.selfCheck,
                dimension: pairedImageSpace.dimension
            ) { text in
                let ids = try await tokenize(text)
                return try await textEncoder.encode(ids: ids)
            }

            if isCancelled() { return .failure(.cancelled) }

            let destination = semanticModelDirectory.appendingPathComponent(textBundle.manifestFingerprint, isDirectory: true)
            let previous = try activePackage()
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.moveItem(at: staging, to: destination)
            stagingURL = nil
            if let previous, previous.rootURL != destination {
                try? FileManager.default.removeItem(at: previous.rootURL)
            }

            return .success(SemanticModelStoredPackage(packageID: textBundle.manifestFingerprint, rootURL: destination))
        } catch let error as SemanticModelBundleError {
            return .failure(mapImageError(error))
        } catch let error as SemanticTextBundleError {
            return .failure(mapTextError(error))
        } catch is SemanticTextSelfCheckError {
            return .failure(.selfCheckFailed)
        } catch CoreMLSemanticTextEncoderError.modelLoadFailed {
            return .failure(.modelLoadFailed)
        } catch {
            return .failure(.manifestInvalid(error.localizedDescription))
        }
    }

    private func loadImageBundle(from root: URL) throws -> SemanticModelBundle {
        if pairedImageSpace.id == SemanticVectorSpace.msiglipImageFP16V2.id {
            return try SemanticModelBundle.loadProductionImageWeights(from: root)
        }
        return try SemanticModelBundle.load(from: root, expectedSpace: pairedImageSpace)
    }

    private func mapImageError(_ error: SemanticModelBundleError) -> SemanticModelImportRefusal {
        switch error {
        case .manifestMissing: return .manifestMissing
        case .manifestInvalid(let field): return .manifestInvalid(field)
        case .manifestFingerprintMismatch: return .artifactHashMismatch("image manifest")
        case .vectorSpaceMismatch: return .vectorSpaceMismatch
        case .artifactMissing(let path): return .artifactMissing(path)
        case .artifactHashMismatch(let path): return .artifactHashMismatch(path)
        case .artifactPathNotConfined(let path): return .artifactPathNotConfined(path)
        case .compiledModelMissing: return .compiledModelTreeIncomplete("compiled model")
        case .compiledModelTreeIncomplete(let path): return .compiledModelTreeIncomplete(path)
        case .compiledModelSymlinkEscape(let path): return .compiledModelSymlinkEscape(path)
        case .networkRefused: return .manifestInvalid("network")
        }
    }

    private func mapTextError(_ error: SemanticTextBundleError) -> SemanticModelImportRefusal {
        switch error {
        case .manifestMissing: return .manifestMissing
        case .manifestInvalid(let field): return .manifestInvalid(field)
        case .pairingMismatch: return .pairingMismatch
        case .legacyImageRecipe: return .legacyImageRecipe
        case .artifactMissing(let path): return .artifactMissing(path)
        case .artifactHashMismatch(let path): return .artifactHashMismatch(path)
        case .artifactPathNotConfined(let path): return .artifactPathNotConfined(path)
        case .compiledModelMissing: return .compiledModelTreeIncomplete("compiled model")
        case .compiledModelTreeIncomplete(let path): return .compiledModelTreeIncomplete(path)
        case .compiledModelSymlinkEscape(let path): return .compiledModelSymlinkEscape(path)
        }
    }

    private func copyPackage(from source: URL, to destination: URL) throws {
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.copyItem(at: source, to: destination)
    }

    private func directoryByteSize(_ root: URL) throws -> Int64 {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in enumerator {
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            if values.isRegularFile == true, let size = values.fileSize {
                total += Int64(size)
            }
        }
        return total
    }
}

private extension Data {
    var sha256HexDigest: String {
        CryptoKit.SHA256.hash(data: self).map { String(format: "%02x", $0) }.joined()
    }
}