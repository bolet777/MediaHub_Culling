import CryptoKit
import CullingCore
import Foundation

/// Marqueur généré au build dans `SemanticModelBundle.integrity.json`.
public struct SemanticModelBundleIntegrityMarker: Sendable, Equatable, Codable {
    public static let fileName = "SemanticModelBundle.integrity.json"
    public static let schemaVersion = 1

    public var schemaVersion: Int
    public var packageID: String
    public var imageManifestSHA256: String
    public var textManifestSHA256: String
    public var artifactManifestDigest: String
    public var appBuildReference: String

    public init(
        schemaVersion: Int = Self.schemaVersion,
        packageID: String,
        imageManifestSHA256: String,
        textManifestSHA256: String,
        artifactManifestDigest: String,
        appBuildReference: String
    ) {
        self.schemaVersion = schemaVersion
        self.packageID = packageID
        self.imageManifestSHA256 = imageManifestSHA256
        self.textManifestSHA256 = textManifestSHA256
        self.artifactManifestDigest = artifactManifestDigest
        self.appBuildReference = appBuildReference
    }
}

public enum SemanticPackageIntegrityError: Error, Equatable {
    case rootMissing
    case manifestMissing(String)
    case manifestInvalid(String)
    case notV2Package
    case artifactMissing(String)
    case artifactHashMismatch(String)
    case digestMismatch(expected: String, actual: String)
    case markerMissing
    case markerInvalid
}

/// Empreintes et digest canonique partagés entre le script d'embed et le garde runtime.
public enum SemanticPackageIntegrity {
    public static let expectedPairedImageVectorSpaceID = SemanticVectorSpace.msiglipImageFP16V2.id
    public static let imageManifestFileName = "msiglip-image-fp16-bundle-manifest.json"
    public static let textManifestFileName = SemanticTextBundle.manifestFileName

    public static func sha256Hex(of url: URL) throws -> String {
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

    public static func sha256Hex(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Empreinte du manifeste texte : même identité que `SemanticModelStoredPackage.packageID`.
    public static func textManifestPackageID(at root: URL) -> String? {
        let url = root.appendingPathComponent(textManifestFileName)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return sha256Hex(of: data)
    }

    /// Vérifie tous les artefacts listés dans les manifestes image et texte (SHA complets).
    public static func verifyManifestFingerprints(at root: URL) throws -> (
        imageManifestSHA256: String,
        textManifestSHA256: String,
        packageID: String,
        artifactManifestDigest: String
    ) {
        let confined = root.standardizedFileURL
        guard FileManager.default.fileExists(atPath: confined.path) else {
            throw SemanticPackageIntegrityError.rootMissing
        }
        let imageURL = confined.appendingPathComponent(imageManifestFileName)
        let textURL = confined.appendingPathComponent(textManifestFileName)
        guard FileManager.default.fileExists(atPath: imageURL.path) else {
            throw SemanticPackageIntegrityError.manifestMissing(imageManifestFileName)
        }
        guard FileManager.default.fileExists(atPath: textURL.path) else {
            throw SemanticPackageIntegrityError.manifestMissing(textManifestFileName)
        }
        let imageBytes = try Data(contentsOf: imageURL)
        let textBytes = try Data(contentsOf: textURL)
        let imageManifestSHA256 = sha256Hex(of: imageBytes)
        let textManifestSHA256 = sha256Hex(of: textBytes)
        let textDecoded = try JSONDecoder().decode(SemanticTextBundleManifest.self, from: textBytes)
        guard textDecoded.pairedImageVectorSpaceID == expectedPairedImageVectorSpaceID else {
            throw SemanticPackageIntegrityError.notV2Package
        }
        let imageDecoded = try JSONDecoder().decode(SemanticModelBundleManifest.self, from: imageBytes)

        var lines: [String] = []
        for artifact in imageDecoded.artifacts {
            let fileURL = try SemanticModelBundle.confinedArtifactURL(root: confined, relativePath: artifact.relativePath)
            guard FileManager.default.fileExists(atPath: fileURL.path) else {
                throw SemanticPackageIntegrityError.artifactMissing(artifact.relativePath)
            }
            let hash = try sha256Hex(of: fileURL)
            guard hash.lowercased() == artifact.sha256.lowercased() else {
                throw SemanticPackageIntegrityError.artifactHashMismatch(artifact.relativePath)
            }
            lines.append("\(artifact.relativePath)=\(hash.lowercased())")
        }
        for artifact in textDecoded.tokenizerArtifacts {
            let fileURL = try SemanticModelBundle.confinedArtifactURL(root: confined, relativePath: artifact.relativePath)
            guard FileManager.default.fileExists(atPath: fileURL.path) else {
                throw SemanticPackageIntegrityError.artifactMissing(artifact.relativePath)
            }
            let hash = try sha256Hex(of: fileURL)
            guard hash.lowercased() == artifact.sha256.lowercased() else {
                throw SemanticPackageIntegrityError.artifactHashMismatch(artifact.relativePath)
            }
            lines.append("\(artifact.relativePath)=\(hash.lowercased())")
        }
        for artifact in textDecoded.artifacts {
            let fileURL = try SemanticModelBundle.confinedArtifactURL(root: confined, relativePath: artifact.relativePath)
            guard FileManager.default.fileExists(atPath: fileURL.path) else {
                throw SemanticPackageIntegrityError.artifactMissing(artifact.relativePath)
            }
            let hash = try sha256Hex(of: fileURL)
            guard hash.lowercased() == artifact.sha256.lowercased() else {
                throw SemanticPackageIntegrityError.artifactHashMismatch(artifact.relativePath)
            }
            lines.append("\(artifact.relativePath)=\(hash.lowercased())")
        }
        lines.sort()
        let canonical = lines.joined(separator: "\n")
        let digest = sha256Hex(of: Data(canonical.utf8))
        return (imageManifestSHA256, textManifestSHA256, textManifestSHA256, digest)
    }

    public static func makeIntegrityMarker(
        at root: URL,
        appBuildReference: String
    ) throws -> SemanticModelBundleIntegrityMarker {
        let verified = try verifyManifestFingerprints(at: root)
        return SemanticModelBundleIntegrityMarker(
            packageID: verified.packageID,
            imageManifestSHA256: verified.imageManifestSHA256,
            textManifestSHA256: verified.textManifestSHA256,
            artifactManifestDigest: verified.artifactManifestDigest,
            appBuildReference: appBuildReference
        )
    }

    public static func loadIntegrityMarker(at bundleRoot: URL) throws -> SemanticModelBundleIntegrityMarker {
        let url = bundleRoot.appendingPathComponent(SemanticModelBundleIntegrityMarker.fileName)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw SemanticPackageIntegrityError.markerMissing
        }
        let decoded = try JSONDecoder().decode(SemanticModelBundleIntegrityMarker.self, from: Data(contentsOf: url))
        guard decoded.schemaVersion == SemanticModelBundleIntegrityMarker.schemaVersion else {
            throw SemanticPackageIntegrityError.markerInvalid
        }
        return decoded
    }

    public static func writeIntegrityMarker(_ marker: SemanticModelBundleIntegrityMarker, to bundleRoot: URL) throws {
        let url = bundleRoot.appendingPathComponent(SemanticModelBundleIntegrityMarker.fileName)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(marker).write(to: url, options: .atomic)
    }
}

public enum CullingBuildReference {
    public static func from(bundle: Bundle) -> String? {
        bundle.infoDictionary?["CullingBuildReference"] as? String
    }
}