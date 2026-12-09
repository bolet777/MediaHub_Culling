import CullingCore
import CryptoKit
import Foundation

public enum SemanticTextBundleError: Error, Equatable {
    case manifestMissing
    case manifestInvalid(String)
    case pairingMismatch
    /// Le manifeste de texte est encore couplé à l’espace image v1.
    case legacyImageRecipe
    case artifactMissing(String)
    case artifactHashMismatch(String)
    case compiledModelMissing
    case artifactPathNotConfined(String)
    case compiledModelTreeIncomplete(String)
    case compiledModelSymlinkEscape(String)
}

public struct SemanticTextBundleManifest: Sendable, Equatable, Codable {
    public var manifestVersion: Int
    public var pairedImageVectorSpaceID: String
    public var modelRevision: String
    public var dimension: Int
    public var normalization: String
    public var weightPrecision: String
    public var tokenizerRevision: String
    public var maxTokens: Int
    public var padTokenID: Int
    public var eosTokenID: Int
    public var compiledModelRelativePath: String
    public var inputFeatureName: String
    public var outputFeatureName: String
    public var tokenizerArtifacts: [TokenizerArtifact]
    public var artifacts: [Artifact]
    public var selfCheck: [SelfCheckEntry]

    public struct TokenizerArtifact: Sendable, Equatable, Codable {
        public var relativePath: String
        public var sha256: String
        public var role: String

        public init(relativePath: String, sha256: String, role: String) {
            self.relativePath = relativePath
            self.sha256 = sha256
            self.role = role
        }
    }

    public struct Artifact: Sendable, Equatable, Codable {
        public var relativePath: String
        public var sha256: String

        public init(relativePath: String, sha256: String) {
            self.relativePath = relativePath
            self.sha256 = sha256
        }
    }

    public struct SelfCheckEntry: Sendable, Equatable, Codable {
        public var text: String
        public var expectedEmbedding: [Double]
        public var minCosine: Double

        public init(text: String, expectedEmbedding: [Double], minCosine: Double) {
            self.text = text
            self.expectedEmbedding = expectedEmbedding
            self.minCosine = minCosine
        }
    }

    public init(
        manifestVersion: Int,
        pairedImageVectorSpaceID: String,
        modelRevision: String,
        dimension: Int,
        normalization: String,
        weightPrecision: String,
        tokenizerRevision: String,
        maxTokens: Int,
        padTokenID: Int,
        eosTokenID: Int,
        compiledModelRelativePath: String,
        inputFeatureName: String,
        outputFeatureName: String,
        tokenizerArtifacts: [TokenizerArtifact],
        artifacts: [Artifact],
        selfCheck: [SelfCheckEntry]
    ) {
        self.manifestVersion = manifestVersion
        self.pairedImageVectorSpaceID = pairedImageVectorSpaceID
        self.modelRevision = modelRevision
        self.dimension = dimension
        self.normalization = normalization
        self.weightPrecision = weightPrecision
        self.tokenizerRevision = tokenizerRevision
        self.maxTokens = maxTokens
        self.padTokenID = padTokenID
        self.eosTokenID = eosTokenID
        self.compiledModelRelativePath = compiledModelRelativePath
        self.inputFeatureName = inputFeatureName
        self.outputFeatureName = outputFeatureName
        self.tokenizerArtifacts = tokenizerArtifacts
        self.artifacts = artifacts
        self.selfCheck = selfCheck
    }

    public func matches(pairedSpace: SemanticVectorSpace) -> Bool {
        pairedImageVectorSpaceID == pairedSpace.id
            && modelRevision == pairedSpace.modelRevision
            && dimension == pairedSpace.dimension
            && normalization == pairedSpace.normalization
    }
}

public struct SemanticTextBundle: Sendable {
    public static let manifestFileName = "msiglip-text-fp16-bundle-manifest.json"

    public let rootURL: URL
    public let manifest: SemanticTextBundleManifest
    public let manifestFingerprint: String
    public let compiledModelURL: URL
    /// Dossier confiné listé dans le manifeste (ex. `tokenizer/`), seule source pour `MSigLIPTokenizer.load`.
    public let tokenizerDirectoryURL: URL
    public let tokenizerJSONURL: URL

    public static func load(
        from rootURL: URL,
        pairedImageSpace: SemanticVectorSpace
    ) throws -> SemanticTextBundle {
        let manifestURL = rootURL.appendingPathComponent(manifestFileName)
        guard FileManager.default.fileExists(atPath: manifestURL.path) else {
            throw SemanticTextBundleError.manifestMissing
        }
        let manifestBytes = try Data(contentsOf: manifestURL)
        let manifestFingerprint = SHA256.hash(data: manifestBytes).map { String(format: "%02x", $0) }.joined()
        let decoded = try JSONDecoder().decode(SemanticTextBundleManifest.self, from: manifestBytes)
        guard decoded.manifestVersion == 1 else {
            throw SemanticTextBundleError.manifestInvalid("manifestVersion")
        }
        guard decoded.weightPrecision.lowercased() == "fp16" else {
            throw SemanticTextBundleError.manifestInvalid("weightPrecision")
        }
        if decoded.pairedImageVectorSpaceID == SemanticVectorSpace.msiglipImageFP16V1.id,
           pairedImageSpace.id == SemanticVectorSpace.msiglipImageFP16V2.id {
            throw SemanticTextBundleError.legacyImageRecipe
        }
        guard decoded.matches(pairedSpace: pairedImageSpace) else {
            throw SemanticTextBundleError.pairingMismatch
        }
        guard decoded.maxTokens == 64 else {
            throw SemanticTextBundleError.manifestInvalid("maxTokens")
        }

        let confinedRoot = rootURL.standardizedFileURL
        for artifact in decoded.tokenizerArtifacts {
            try verifyArtifact(artifact.relativePath, expectedHash: artifact.sha256, root: confinedRoot)
        }
        for artifact in decoded.artifacts {
            try verifyArtifact(artifact.relativePath, expectedHash: artifact.sha256, root: confinedRoot)
        }

        let compiled = try confinedArtifactURL(
            root: confinedRoot, relativePath: decoded.compiledModelRelativePath
        )
        guard FileManager.default.fileExists(atPath: compiled.path) else {
            throw SemanticTextBundleError.compiledModelMissing
        }
        try validateCompiledModelTree(root: confinedRoot, compiledModelURL: compiled, manifest: decoded)

        guard let tokenizerJsonArtifact = decoded.tokenizerArtifacts.first(where: { $0.role == "tokenizer-json" })
        else {
            throw SemanticTextBundleError.manifestInvalid("tokenizerArtifacts")
        }
        guard decoded.tokenizerArtifacts.contains(where: { $0.role == "tokenizer-config" }) else {
            throw SemanticTextBundleError.manifestInvalid("tokenizer-config-missing")
        }
        let tokenizerURL = try confinedArtifactURL(root: confinedRoot, relativePath: tokenizerJsonArtifact.relativePath)
        let tokenizerDirectory = tokenizerURL.deletingLastPathComponent()
        let tokenizerPrefix = tokenizerDirectory.standardizedFileURL.path + "/"
        for artifact in decoded.tokenizerArtifacts {
            let artifactURL = try confinedArtifactURL(root: confinedRoot, relativePath: artifact.relativePath)
            let artifactPath = artifactURL.standardizedFileURL.path
            guard artifactPath == tokenizerURL.standardizedFileURL.path || artifactPath.hasPrefix(tokenizerPrefix) else {
                throw SemanticTextBundleError.manifestInvalid("tokenizerArtifacts path")
            }
        }

        return SemanticTextBundle(
            rootURL: rootURL,
            manifest: decoded,
            manifestFingerprint: manifestFingerprint,
            compiledModelURL: compiled,
            tokenizerDirectoryURL: tokenizerDirectory,
            tokenizerJSONURL: tokenizerURL
        )
    }

    private static func confinedArtifactURL(root: URL, relativePath: String) throws -> URL {
        let trimmed = relativePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        do {
            return try SemanticModelBundle.confinedArtifactURL(root: root, relativePath: relativePath)
        } catch SemanticModelBundleError.artifactPathNotConfined {
            let candidate = root.appendingPathComponent(trimmed)
            if (try? candidate.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true {
                throw SemanticTextBundleError.compiledModelSymlinkEscape(candidate.lastPathComponent)
            }
            throw SemanticTextBundleError.artifactPathNotConfined(relativePath)
        } catch let error as SemanticModelBundleError {
            throw mapBundleError(error, relativePath: relativePath)
        }
    }

    private static func resolvedConfinedURL(root: URL, url: URL) throws -> URL {
        do {
            return try SemanticModelBundle.resolvedConfinedURL(root: root, url: url)
        } catch let error as SemanticModelBundleError {
            throw mapBundleError(error, relativePath: url.lastPathComponent)
        }
    }

    private static func mapBundleError(_ error: SemanticModelBundleError, relativePath: String) -> SemanticTextBundleError {
        switch error {
        case .artifactPathNotConfined(let path):
            return .artifactPathNotConfined(path)
        case .compiledModelSymlinkEscape(let name):
            return .compiledModelSymlinkEscape(name)
        case .compiledModelTreeIncomplete(let path):
            return .compiledModelTreeIncomplete(path)
        case .compiledModelMissing:
            return .compiledModelMissing
        case .artifactMissing(let path):
            return .artifactMissing(path)
        case .artifactHashMismatch(let path):
            return .artifactHashMismatch(path)
        default:
            return .manifestInvalid(relativePath)
        }
    }

    private static func verifyArtifact(_ relativePath: String, expectedHash: String, root: URL) throws {
        let fileURL = try confinedArtifactURL(root: root, relativePath: relativePath)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw SemanticTextBundleError.artifactMissing(relativePath)
        }
        let hash = try sha256Hex(of: fileURL)
        guard hash.lowercased() == expectedHash.lowercased() else {
            throw SemanticTextBundleError.artifactHashMismatch(relativePath)
        }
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

    private static func validateCompiledModelTree(
        root: URL,
        compiledModelURL: URL,
        manifest: SemanticTextBundleManifest
    ) throws {
        let resolvedCompiled = try resolvedConfinedURL(root: root, url: compiledModelURL)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: resolvedCompiled.path, isDirectory: &isDirectory),
              isDirectory.boolValue
        else {
            throw SemanticTextBundleError.compiledModelMissing
        }

        var filesOnDisk = Set<String>()
        guard let enumerator = FileManager.default.enumerator(
            at: resolvedCompiled,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else {
            throw SemanticTextBundleError.compiledModelTreeIncomplete(resolvedCompiled.lastPathComponent)
        }

        let rootPath = root.standardizedFileURL.path
        for case let item as URL in enumerator {
            let resolved = item.resolvingSymlinksInPath().standardizedFileURL
            let path = resolved.path
            guard path == rootPath || path.hasPrefix(rootPath + "/") else {
                throw SemanticTextBundleError.compiledModelSymlinkEscape(item.lastPathComponent)
            }
            let values = try item.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            if values.isSymbolicLink == true {
                let targetPath = item.resolvingSymlinksInPath().standardizedFileURL.path
                guard targetPath == rootPath || targetPath.hasPrefix(rootPath + "/") else {
                    throw SemanticTextBundleError.compiledModelSymlinkEscape(item.lastPathComponent)
                }
                continue
            }
            if values.isRegularFile == true {
                let relative = path.dropFirst(rootPath.count).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                filesOnDisk.insert(String(relative))
            }
        }

        for artifact in manifest.artifacts {
            let normalized = artifact.relativePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard filesOnDisk.contains(normalized) else {
                throw SemanticTextBundleError.compiledModelTreeIncomplete(normalized)
            }
        }
    }
}