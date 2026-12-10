import Foundation

public struct SemanticIntegrityCache: Sendable, Equatable, Codable {
    public static let fileName = "semantic-integrity-cache.json"

    public var appBuildReference: String
    public var packageID: String
    public var artifactManifestDigest: String
    public var verifiedAt: String

    public init(
        appBuildReference: String,
        packageID: String,
        artifactManifestDigest: String,
        verifiedAt: String
    ) {
        self.appBuildReference = appBuildReference
        self.packageID = packageID
        self.artifactManifestDigest = artifactManifestDigest
        self.verifiedAt = verifiedAt
    }
}

public enum EmbeddedSemanticVerifyOutcome: Equatable, Sendable {
    case valid
    case damaged(message: String)
}

public enum EmbeddedSemanticPackageGuard {
    public static let embeddedDamagedUserMessage =
        "Le modèle fourni avec l’application est endommagé. Réinstallez l’application."

    public static func cacheFileURL(applicationSupport: URL) -> URL {
        applicationSupport.appendingPathComponent(SemanticIntegrityCache.fileName)
    }

    public static func loadCache(applicationSupport: URL) -> SemanticIntegrityCache? {
        let url = cacheFileURL(applicationSupport: applicationSupport)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(SemanticIntegrityCache.self, from: data)
        else { return nil }
        return decoded
    }

    public static func saveCache(_ cache: SemanticIntegrityCache, applicationSupport: URL) throws {
        try FileManager.default.createDirectory(at: applicationSupport, withIntermediateDirectories: true)
        let url = cacheFileURL(applicationSupport: applicationSupport)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(cache).write(to: url, options: .atomic)
    }

    /// Vrai quand le cache de lancement ne couvre pas encore ce build : la vérification complète va prendre un court instant.
    public static func needsFullEmbeddedVerification(
        at bundleRoot: URL,
        applicationSupport: URL,
        appBuildReference: String?
    ) -> Bool {
        guard let marker = try? SemanticPackageIntegrity.loadIntegrityMarker(at: bundleRoot) else {
            return true
        }
        let buildRef = appBuildReference ?? ""
        guard !buildRef.isEmpty,
              marker.appBuildReference == buildRef,
              let cache = loadCache(applicationSupport: applicationSupport),
              cache.appBuildReference == buildRef,
              cache.packageID == marker.packageID,
              cache.artifactManifestDigest == marker.artifactManifestDigest
        else { return true }
        return false
    }

    /// Confirme que le paquet embarqué est intact (cache rapide ou vérification SHA complète une fois).
    public static func verifyEmbeddedPackage(
        at bundleRoot: URL,
        applicationSupport: URL,
        appBuildReference: String?,
        bundle: Bundle = .main
    ) -> EmbeddedSemanticVerifyOutcome {
        let buildRef = appBuildReference ?? CullingBuildReference.from(bundle: bundle) ?? ""
        do {
            let marker = try SemanticPackageIntegrity.loadIntegrityMarker(at: bundleRoot)
            if !buildRef.isEmpty,
               marker.appBuildReference == buildRef,
               let cache = loadCache(applicationSupport: applicationSupport),
               cache.appBuildReference == buildRef,
               cache.packageID == marker.packageID,
               cache.artifactManifestDigest == marker.artifactManifestDigest
            {
                return .valid
            }
            let verified = try SemanticPackageIntegrity.verifyManifestFingerprints(at: bundleRoot)
            guard verified.packageID == marker.packageID,
                  verified.artifactManifestDigest == marker.artifactManifestDigest,
                  verified.textManifestSHA256 == marker.textManifestSHA256,
                  verified.imageManifestSHA256 == marker.imageManifestSHA256
            else {
                return .damaged(message: embeddedDamagedUserMessage)
            }
            let iso = ISO8601DateFormatter().string(from: Date())
            try saveCache(
                SemanticIntegrityCache(
                    appBuildReference: buildRef.isEmpty ? marker.appBuildReference : buildRef,
                    packageID: marker.packageID,
                    artifactManifestDigest: marker.artifactManifestDigest,
                    verifiedAt: iso
                ),
                applicationSupport: applicationSupport
            )
            return .valid
        } catch {
            return .damaged(message: embeddedDamagedUserMessage)
        }
    }
}