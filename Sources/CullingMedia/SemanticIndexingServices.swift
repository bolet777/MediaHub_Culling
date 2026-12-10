import CullingCore
import Foundation

public struct SemanticIndexingServices: Sendable {
    public var configuration: SemanticIndexingConfiguration
    public var makeIndexer: @Sendable () -> any SemanticIndexing
    public var makeEncoder: @Sendable (_ catalog: Catalog) throws -> any SemanticImageEncoding
    public var skipAnalysisOnBatteryForWorkerCap: @Sendable () -> Bool
    public var makeWorkerCapMonitoring: @Sendable () -> SystemConditionMonitoring?
    public var onWorkerCapDecision: @Sendable (SemanticWorkerCapDecision) -> Void
    public init(
        configuration: SemanticIndexingConfiguration = .unconfigured,
        makeIndexer: @escaping @Sendable () -> any SemanticIndexing = { SemanticIndexer() },
        makeEncoder: @escaping @Sendable (_ catalog: Catalog) throws -> any SemanticImageEncoding,
        skipAnalysisOnBatteryForWorkerCap: @escaping @Sendable () -> Bool = { false },
        makeWorkerCapMonitoring: @escaping @Sendable () -> SystemConditionMonitoring? = { nil },
        onWorkerCapDecision: @escaping @Sendable (SemanticWorkerCapDecision) -> Void = { _ in }
    ) {
        self.configuration = configuration
        self.makeIndexer = makeIndexer
        self.makeEncoder = makeEncoder
        self.skipAnalysisOnBatteryForWorkerCap = skipAnalysisOnBatteryForWorkerCap
        self.makeWorkerCapMonitoring = makeWorkerCapMonitoring
        self.onWorkerCapDecision = onWorkerCapDecision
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
            if configuration.activeVectorSpace.id == SemanticVectorSpace.msiglipImageFP16V2.id {
                _ = try SemanticModelBundle.loadProductionImageWeights(from: root)
            } else {
                _ = try SemanticModelBundle.load(from: root, expectedSpace: configuration.activeVectorSpace)
            }
            return .ready
        } catch {
            return .unavailable(message: String(describing: error))
        }
    }

  /// Configuration après import ou relance (racine du paquet copié ou de développement).
  public static func configured(bundleRoot: URL?) -> SemanticIndexingServices {
    let space = SemanticVectorSpace.msiglipImageFP16V2
    guard let bundleRoot else { return productionUnconfigured() }
    let root = bundleRoot
    return SemanticIndexingServices(
      configuration: SemanticIndexingConfiguration(bundleRootURL: root, activeVectorSpace: space),
      makeIndexer: { SemanticIndexer() },
      makeEncoder: { _ in
        let bundle = try SemanticModelBundle.loadProductionImageWeights(from: root)
        return try CoreMLSemanticImageEncoder(bundle: bundle)
      }
    )
  }
}