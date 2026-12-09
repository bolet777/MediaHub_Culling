import CryptoKit
import CullingCore
import Foundation
import XCTest

public enum SemanticTestSupport {
    public static func serveContext(
        space: SemanticVectorSpace,
        visibleLibraryIDs: Set<Int64>
    ) -> SemanticEmbeddingServeContext {
        SemanticEmbeddingServeContext(
            activeVectorSpaceID: space.id,
            visibleLibraryIDs: visibleLibraryIDs
        )
    }

    public static func serveContext(
        space: SemanticVectorSpace,
        library: Bibliotheque
    ) -> SemanticEmbeddingServeContext {
        serveContext(space: space, visibleLibraryIDs: [library.id])
    }

    public static func visibleLibraryIDs(in catalog: Catalog) throws -> Set<Int64> {
        Set(try catalog.libraries().filter { !$0.hidden }.map(\.id))
    }
    public static func mockValidVector(space: SemanticVectorSpace = .testMockV1, seed: UInt8 = 0xAB) throws -> Data {
        var floats = [Float]()
        floats.reserveCapacity(space.dimension)
        for index in 0..<space.dimension {
            floats.append(Float(seed) / 255.0 + Float(index) * 0.000_1 - 0.3)
        }
        return try SemanticVectorFP16.encodeL2Unit(floats, dimension: space.dimension)
    }
    /// Binaire `SemanticIndexCrashProbe` (build : `swift build --product SemanticIndexCrashProbe`).
    public static func crashProbeExecutable(packageRoot: URL) -> URL? {
        let url = packageRoot
            .appendingPathComponent(".build/debug/SemanticIndexCrashProbe")
        guard FileManager.default.isExecutableFile(atPath: url.path) else { return nil }
        return url
    }

    public static func packageRoot(fromTestFile: URL) -> URL {
        fromTestFile
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    public static func sha256Hex(of fileURL: URL) throws -> String {
        let data = try Data(contentsOf: fileURL)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}