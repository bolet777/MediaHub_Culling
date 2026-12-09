import CullingCore
import Foundation

public enum SemanticModelReadiness: Equatable, Sendable {
    case unconfigured
    case ready
    case unavailable(message: String)
}

public struct SemanticIndexingConfiguration: Sendable {
    public var bundleRootURL: URL?
    public var activeVectorSpace: SemanticVectorSpace

    public init(bundleRootURL: URL?, activeVectorSpace: SemanticVectorSpace = .msiglipImageFP16V1) {
        self.bundleRootURL = bundleRootURL
        self.activeVectorSpace = activeVectorSpace
    }

    public static let unconfigured = SemanticIndexingConfiguration(bundleRootURL: nil)
}