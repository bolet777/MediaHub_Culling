import CullingMedia
import CullingTestSupport
import XCTest

final class EmbeddedSemanticPackageGuardTests: XCTestCase {
    func testIntegrityCacheHitSkipsFullReverification() throws {
        var fixture = try EmbeddedSemanticPackageFixtures.writeVerifiedMiniPackage()
        defer {
            try? FileManager.default.removeItem(at: fixture.packageRoot)
            try? FileManager.default.removeItem(at: fixture.applicationSupport)
        }
        try EmbeddedSemanticPackageGuard.saveCache(
            SemanticIntegrityCache(
                appBuildReference: fixture.marker.appBuildReference,
                packageID: fixture.marker.packageID,
                artifactManifestDigest: fixture.marker.artifactManifestDigest,
                verifiedAt: "2026-01-01T00:00:00Z"
            ),
            applicationSupport: fixture.applicationSupport
        )
        let artifact = fixture.packageRoot
            .appendingPathComponent("image-mock.mlmodelc/weights/weight.bin")
        try Data("corrupted".utf8).write(to: artifact)

        let result = EmbeddedSemanticPackageGuard.verifyEmbeddedPackage(
            at: fixture.packageRoot,
            applicationSupport: fixture.applicationSupport,
            appBuildReference: fixture.marker.appBuildReference
        )
        XCTAssertEqual(result, .valid)
    }

    func testIntegrityCacheMissVerifiesAndPersistsCache() throws {
        let fixture = try EmbeddedSemanticPackageFixtures.writeVerifiedMiniPackage(buildReference: "cache-miss")
        defer {
            try? FileManager.default.removeItem(at: fixture.packageRoot)
            try? FileManager.default.removeItem(at: fixture.applicationSupport)
        }
        let result = EmbeddedSemanticPackageGuard.verifyEmbeddedPackage(
            at: fixture.packageRoot,
            applicationSupport: fixture.applicationSupport,
            appBuildReference: fixture.marker.appBuildReference
        )
        XCTAssertEqual(result, .valid)
        let cache = EmbeddedSemanticPackageGuard.loadCache(applicationSupport: fixture.applicationSupport)
        XCTAssertEqual(cache?.packageID, fixture.marker.packageID)
        XCTAssertEqual(cache?.artifactManifestDigest, fixture.marker.artifactManifestDigest)
        XCTAssertEqual(cache?.appBuildReference, fixture.marker.appBuildReference)
    }

    func testMarkerDigestMismatchFails() throws {
        let fixture = try EmbeddedSemanticPackageFixtures.writeVerifiedMiniPackage()
        defer {
            try? FileManager.default.removeItem(at: fixture.packageRoot)
            try? FileManager.default.removeItem(at: fixture.applicationSupport)
        }
        var badMarker = fixture.marker
        badMarker.artifactManifestDigest = String(repeating: "0", count: 64)
        try SemanticPackageIntegrity.writeIntegrityMarker(badMarker, to: fixture.packageRoot)

        let result = EmbeddedSemanticPackageGuard.verifyEmbeddedPackage(
            at: fixture.packageRoot,
            applicationSupport: fixture.applicationSupport,
            appBuildReference: fixture.marker.appBuildReference
        )
        XCTAssertEqual(result, .damaged(message: EmbeddedSemanticPackageGuard.embeddedDamagedUserMessage))
    }
}