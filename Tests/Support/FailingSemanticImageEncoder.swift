import CullingCore
import CullingMedia
import Foundation

/// Encodeur simulé qui échoue sur certains `assetID` (tests d'échec d'encodage).
public final class FailingSemanticImageEncoder: SemanticImageEncoding, @unchecked Sendable {
    public let space: SemanticVectorSpace
    private let inner: DeterministicSemanticImageEncoder
    private let lock = NSLock()
    public var failAssetIDs: Set<Int64> = []

    public var isSimulated: Bool { space.isSimulated }

    public init(space: SemanticVectorSpace = .testMockV1) {
        self.space = space
        inner = DeterministicSemanticImageEncoder(space: space, label: "failing-mock")
    }

    public func encode(
        photo: Photo,
        sourceFileURL: URL,
        fingerprint: SemanticSourceFingerprint
    ) throws -> Data {
        lock.lock()
        let shouldFail = failAssetIDs.contains(photo.id)
        lock.unlock()
        if shouldFail {
            throw NSError(domain: "FailingSemanticImageEncoder", code: 1, userInfo: nil)
        }
        return try inner.encode(photo: photo, sourceFileURL: sourceFileURL, fingerprint: fingerprint)
    }
}