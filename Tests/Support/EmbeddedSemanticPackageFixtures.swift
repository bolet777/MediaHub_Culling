import CullingCore
import CullingMedia
import Foundation

/// Mini-paquet (< 1 Mo) pour les tests de garde d'intégrité embarqué (slice 045).
public enum EmbeddedSemanticPackageFixtures {
    public struct Fixture {
        public var packageRoot: URL
        public var marker: SemanticModelBundleIntegrityMarker
        public var applicationSupport: URL
    }

  /// Paquet v2 synthétique avec marqueur d'intégrité cohérent.
  public static func writeVerifiedMiniPackage(
    buildReference: String = "test-build"
  ) throws -> Fixture {
        let built = try SemanticTextPackageFixtures.writeImportablePackage()
        let root = built.root
        let textManifestURL = root.appendingPathComponent(SemanticTextBundle.manifestFileName)
        var textData = try Data(contentsOf: textManifestURL)
        var textManifest = try JSONDecoder().decode(SemanticTextBundleManifest.self, from: textData)
        textManifest.pairedImageVectorSpaceID = SemanticVectorSpace.msiglipImageFP16V2.id
        textData = try JSONEncoder().encode(textManifest)
        try textData.write(to: textManifestURL)

        let marker = try SemanticPackageIntegrity.makeIntegrityMarker(
            at: root,
            appBuildReference: buildReference
        )
        try SemanticPackageIntegrity.writeIntegrityMarker(marker, to: root)

        let applicationSupport = FileManager.default.temporaryDirectory
            .appendingPathComponent("semantic-support-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: applicationSupport, withIntermediateDirectories: true)

        return Fixture(packageRoot: root, marker: marker, applicationSupport: applicationSupport)
    }
}