import CullingCore
import Foundation

/// Encodage d'image vers un vecteur d'espace sémantique.
public protocol SemanticImageEncoding: Sendable {
    var space: SemanticVectorSpace { get }
    var isSimulated: Bool { get }
    func encode(
        photo: Photo,
        sourceFileURL: URL,
        fingerprint: SemanticSourceFingerprint
    ) throws -> Data
}