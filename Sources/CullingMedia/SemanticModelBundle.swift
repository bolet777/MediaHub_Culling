import CullingCore
import CryptoKit
import Foundation

public enum SemanticModelBundleError: Error, Equatable {
    case manifestMissing
    case manifestInvalid(String)
    case manifestFingerprintMismatch(expected: String, manifest: String)
    case vectorSpaceMismatch
    case artifactMissing(String)
    case artifactHashMismatch(String)
    case compiledModelMissing
    case artifactPathNotConfined(String)
    case compiledModelTreeIncomplete(String)
    case compiledModelSymlinkEscape(String)
    case networkRefused
}

/// Lecture locale d’un manifeste + artefacts (aucun réseau).
public struct SemanticModelBundleManifest: Sendable, Equatable, Codable {
    public var manifestVersion: Int
    public var vectorSpace: ManifestVectorSpace
    public var compiledModelRelativePath: String
    public var inputFeatureName: String
    public var outputFeatureName: String
    public var artifacts: [ManifestArtifact]

    public struct ManifestVectorSpace: Sendable, Equatable, Codable {
        public var id: String
        public var modelRevision: String
        public var preprocessRecipe: String
        public var tokenizerRevision: String
        public var weightPrecision: String
        public var dimension: Int
        public var normalization: String
        public var schemaVersion: Int

        public init(
            id: String,
            modelRevision: String,
            preprocessRecipe: String,
            tokenizerRevision: String,
            weightPrecision: String,
            dimension: Int,
            normalization: String,
            schemaVersion: Int
        ) {
            self.id = id
            self.modelRevision = modelRevision
            self.preprocessRecipe = preprocessRecipe
            self.tokenizerRevision = tokenizerRevision
            self.weightPrecision = weightPrecision
            self.dimension = dimension
            self.normalization = normalization
            self.schemaVersion = schemaVersion
        }
    }

    public struct ManifestArtifact: Sendable, Equatable, Codable {
        public var relativePath: String
        public var sha256: String

        public init(relativePath: String, sha256: String) {
            self.relativePath = relativePath
            self.sha256 = sha256
        }
    }

    public init(
        manifestVersion: Int,
        vectorSpace: ManifestVectorSpace,
        compiledModelRelativePath: String,
        inputFeatureName: String,
        outputFeatureName: String,
        artifacts: [ManifestArtifact]
    ) {
        self.manifestVersion = manifestVersion
        self.vectorSpace = vectorSpace
        self.compiledModelRelativePath = compiledModelRelativePath
        self.inputFeatureName = inputFeatureName
        self.outputFeatureName = outputFeatureName
        self.artifacts = artifacts
    }

    public func semanticVectorSpace(fingerprint: String) -> SemanticVectorSpace {
        SemanticVectorSpace(
            id: vectorSpace.id,
            modelRevision: vectorSpace.modelRevision,
            preprocessRecipe: vectorSpace.preprocessRecipe,
            tokenizerRevision: vectorSpace.tokenizerRevision,
            weightPrecision: vectorSpace.weightPrecision,
            dimension: vectorSpace.dimension,
            normalization: vectorSpace.normalization,
            schemaVersion: vectorSpace.schemaVersion,
            modelBundleFingerprint: fingerprint,
            isSimulated: false
        )
    }

    public func matches(_ space: SemanticVectorSpace) -> Bool {
        vectorSpace.id == space.id
            && vectorSpace.modelRevision == space.modelRevision
            && vectorSpace.preprocessRecipe == space.preprocessRecipe
            && vectorSpace.tokenizerRevision == space.tokenizerRevision
            && vectorSpace.weightPrecision == space.weightPrecision
            && vectorSpace.dimension == space.dimension
            && vectorSpace.normalization == space.normalization
            && vectorSpace.schemaVersion == space.schemaVersion
    }
}

public struct SemanticModelBundle: Sendable {
    public let rootURL: URL
    public let manifest: SemanticModelBundleManifest
    public let manifestFingerprint: String
    public let compiledModelURL: URL
    public let vectorSpace: SemanticVectorSpace

    public static func load(
        from rootURL: URL,
        expectedSpace: SemanticVectorSpace,
        manifestFileName: String = "msiglip-image-fp16-bundle-manifest.json"
    ) throws -> SemanticModelBundle {
        let manifestURL = rootURL.appendingPathComponent(manifestFileName)
        guard FileManager.default.fileExists(atPath: manifestURL.path) else {
            throw SemanticModelBundleError.manifestMissing
        }
        let manifestBytes = try Data(contentsOf: manifestURL)
        let manifestFingerprint = SHA256.hash(data: manifestBytes).map { String(format: "%02x", $0) }.joined()
        guard manifestFingerprint == expectedSpace.modelBundleFingerprint else {
            throw SemanticModelBundleError.manifestFingerprintMismatch(
                expected: expectedSpace.modelBundleFingerprint, manifest: manifestFingerprint
            )
        }
        let decoded = try JSONDecoder().decode(SemanticModelBundleManifest.self, from: manifestBytes)
        guard decoded.manifestVersion == 1 else {
            throw SemanticModelBundleError.manifestInvalid("manifestVersion")
        }
        guard decoded.vectorSpace.dimension > 0,
              decoded.vectorSpace.weightPrecision.lowercased() == "fp16"
        else {
            throw SemanticModelBundleError.manifestInvalid("vectorSpace")
        }
        guard decoded.matches(expectedSpace) else { throw SemanticModelBundleError.vectorSpaceMismatch }

        let confinedRoot = rootURL.standardizedFileURL
        for artifact in decoded.artifacts {
            let fileURL = try confinedArtifactURL(root: confinedRoot, relativePath: artifact.relativePath)
            guard FileManager.default.fileExists(atPath: fileURL.path) else {
                throw SemanticModelBundleError.artifactMissing(artifact.relativePath)
            }
            let hash = try sha256Hex(of: fileURL)
            guard hash.lowercased() == artifact.sha256.lowercased() else {
                throw SemanticModelBundleError.artifactHashMismatch(artifact.relativePath)
            }
        }

        let compiled = try confinedArtifactURL(root: confinedRoot, relativePath: decoded.compiledModelRelativePath)
        guard FileManager.default.fileExists(atPath: compiled.path) else {
            throw SemanticModelBundleError.compiledModelMissing
        }
        try validateCompiledModelTree(root: confinedRoot, compiledModelURL: compiled, manifest: decoded)

        return SemanticModelBundle(
            rootURL: rootURL,
            manifest: decoded,
            manifestFingerprint: manifestFingerprint,
            compiledModelURL: compiled,
            vectorSpace: decoded.semanticVectorSpace(fingerprint: manifestFingerprint)
        )
    }

    private static func sha256Hex(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = handle.readData(ofLength: 1_048_576)
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    public static func confinedArtifactURL(root: URL, relativePath: String) throws -> URL {
        let trimmed = relativePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !trimmed.isEmpty, !trimmed.contains(".."), !relativePath.hasPrefix("/") else {
            throw SemanticModelBundleError.artifactPathNotConfined(relativePath)
        }
        return try resolvedConfinedURL(root: root, url: root.appendingPathComponent(trimmed))
    }

    static func resolvedConfinedURL(root: URL, url: URL) throws -> URL {
        let rootPath = root.standardizedFileURL.path
        let resolved = url.resolvingSymlinksInPath().standardizedFileURL
        let resolvedPath = resolved.path
        guard resolvedPath == rootPath || resolvedPath.hasPrefix(rootPath + "/") else {
            throw SemanticModelBundleError.artifactPathNotConfined(url.lastPathComponent)
        }
        return resolved
    }

    private static func validateCompiledModelTree(
        root: URL,
        compiledModelURL: URL,
        manifest: SemanticModelBundleManifest
    ) throws {
        let resolvedCompiled = try resolvedConfinedURL(root: root, url: compiledModelURL)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: resolvedCompiled.path, isDirectory: &isDirectory),
              isDirectory.boolValue
        else {
            throw SemanticModelBundleError.compiledModelMissing
        }

        var filesOnDisk = Set<String>()
        guard let enumerator = FileManager.default.enumerator(
            at: resolvedCompiled,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else {
            throw SemanticModelBundleError.compiledModelTreeIncomplete(resolvedCompiled.lastPathComponent)
        }

        let rootPath = root.standardizedFileURL.path
        for case let item as URL in enumerator {
            let resolved = item.resolvingSymlinksInPath().standardizedFileURL
            let path = resolved.path
            guard path == rootPath || path.hasPrefix(rootPath + "/") else {
                throw SemanticModelBundleError.compiledModelSymlinkEscape(item.lastPathComponent)
            }
            let values = try item.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            if values.isSymbolicLink == true {
                _ = try resolvedConfinedURL(root: root, url: resolved)
            }
            if values.isRegularFile == true {
                let relative = path.dropFirst(rootPath.count).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                filesOnDisk.insert(String(relative))
            }
        }

        for artifact in manifest.artifacts {
            let normalized = artifact.relativePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard filesOnDisk.contains(normalized) else {
                throw SemanticModelBundleError.compiledModelTreeIncomplete(normalized)
            }
        }
    }
}

/// Racine du paquet : override dev, import explicite ou ressources du `.app`.
public enum SemanticModelBundleLocator {
    public static let embeddedResourceName = "SemanticModelBundle"

    public static func bundleRootFromEnvironment() -> URL? {
        guard let path = ProcessInfo.processInfo.environment["MEDIAHUB_SEMANTIC_MODEL_ROOT"],
              !path.isEmpty
        else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    public static func corpusImagesRootFromEnvironment() -> URL? {
        guard let path = ProcessInfo.processInfo.environment["MEDIAHUB_SEMANTIC_CORPUS_IMAGES"],
              !path.isEmpty
        else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    /// `Contents/Resources/SemanticModelBundle/` du bundle principal, si présent.
    public static func embeddedBundleRootURL(bundle: Bundle = .main) -> URL? {
        guard let resources = bundle.resourceURL else { return nil }
        let root = resources.appendingPathComponent(embeddedResourceName, isDirectory: true)
        let textManifest = root.appendingPathComponent(SemanticTextBundle.manifestFileName)
        guard FileManager.default.fileExists(atPath: textManifest.path) else { return nil }
        return root
    }
}