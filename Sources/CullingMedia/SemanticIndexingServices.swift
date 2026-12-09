import CullingCore
import Foundation

public struct SemanticIndexingServices: Sendable {
    public var configuration: SemanticIndexingConfiguration
    public var makeIndexer: @Sendable () -> any SemanticIndexing
    public var makeEncoder: @Sendable (_ catalog: Catalog) throws -> any SemanticImageEncoding

    public init(
        configuration: SemanticIndexingConfiguration = .unconfigured,
        makeIndexer: @escaping @Sendable () -> any SemanticIndexing = { SemanticIndexer() },
        makeEncoder: @escaping @Sendable (_ catalog: Catalog) throws -> any SemanticImageEncoding
    ) {
        self.configuration = configuration
        self.makeIndexer = makeIndexer
        self.makeEncoder = makeEncoder
    }

    public static func testMock(
        encoder: @escaping @Sendable (Catalog) throws -> any SemanticImageEncoding
    ) -> SemanticIndexingServices {
        SemanticIndexingServices(
            configuration: SemanticIndexingConfiguration(
                bundleRootURL: URL(fileURLWithPath: "/dev/null"),
                activeVectorSpace: .testMockV1
            ),
            makeIndexer: { SemanticIndexer() },
            makeEncoder: encoder
        )
    }

    public static func productionUnconfigured() -> SemanticIndexingServices {
        SemanticIndexingServices(
            configuration: .unconfigured,
            makeIndexer: { SemanticIndexer() },
            makeEncoder: { _ in throw SemanticModelBundleError.manifestMissing }
        )
    }

    public func refreshedReadiness() -> SemanticModelReadiness {
        guard let root = configuration.bundleRootURL else { return .unconfigured }
        do {
            _ = try SemanticModelBundle.load(from: root, expectedSpace: configuration.activeVectorSpace)
            return .ready
        } catch {
            return .unavailable(message: String(describing: error))
        }
    }
}