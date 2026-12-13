import Foundation

/// Motif d'échec de découverte exposable à l'interface.
public enum DiscoveryFailureReason: Equatable, Sendable {
    case ratingResumeFailed
    case unexpected(description: String)

    public var localizationKey: String? {
        switch self {
        case .ratingResumeFailed:
            return "DiscoveryFailure.ratingResumeFailed"
        case .unexpected:
            return nil
        }
    }

    public var technicalDescription: String {
        switch self {
        case .ratingResumeFailed:
            return "ratingResumeFailed"
        case let .unexpected(description):
            return description
        }
    }
}