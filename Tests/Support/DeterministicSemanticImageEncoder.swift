import CryptoKit
import CullingCore
import CullingMedia
import Foundation

/// Vecteur **simulé** pour les tests : déterministe, jamais un résultat sémantique réel.
public struct DeterministicSemanticImageEncoder: SemanticImageEncoding {
    public let space: SemanticVectorSpace
    public var isSimulated: Bool { space.isSimulated }
    private let label: String

    public init(space: SemanticVectorSpace = .testMockV1, label: String = "test-mock") {
        self.space = space
        self.label = label
    }

    public func encode(
        photo: Photo,
        sourceFileURL: URL,
        fingerprint: SemanticSourceFingerprint
    ) throws -> Data {
        _ = sourceFileURL
        let path = PathNormalization.nfc(photo.relativePath)
        // Pas de date de modification dans la graine : elle change à chaque création de fixture,
        // ce qui rendait les scores (et le verdict faible/net) aléatoires d'une exécution à l'autre.
        let seed = "\(label)|\(space.id)|\(photo.id)|\(photo.libraryId)|\(path)|\(fingerprint.byteSize)"
        let digest = SHA256.hash(data: Data(seed.utf8))
        var floats = [Float]()
        floats.reserveCapacity(space.dimension)
        var counter: UInt32 = 0
        while floats.count < space.dimension {
            var payload = Data()
            payload.append(contentsOf: digest)
            payload.append(contentsOf: withUnsafeBytes(of: counter.bigEndian) { Data($0) })
            let digest = Array(SHA256.hash(data: payload))
            let take = min(digest.count, space.dimension - floats.count)
            for byte in digest.prefix(take) {
                floats.append(Float(byte) / 255.0 - 0.5)
            }
            counter += 1
        }
        return try SemanticVectorFP16.encodeL2Unit(floats, dimension: space.dimension)
    }
}

/// Compte les appels d'encodage (idempotence).
public final class CountingSemanticImageEncoder: SemanticImageEncoding, @unchecked Sendable {
    public let space: SemanticVectorSpace
    public var isSimulated: Bool { space.isSimulated }
    private let inner: DeterministicSemanticImageEncoder
    private let lock = NSLock()
    public private(set) var callCount = 0

    public init(space: SemanticVectorSpace = .testMockV1) {
        self.space = space
        inner = DeterministicSemanticImageEncoder(space: space)
    }

    public func encode(
        photo: Photo,
        sourceFileURL: URL,
        fingerprint: SemanticSourceFingerprint
    ) throws -> Data {
        lock.lock()
        callCount += 1
        lock.unlock()
        return try inner.encode(photo: photo, sourceFileURL: sourceFileURL, fingerprint: fingerprint)
    }

    public func resetCount() {
        lock.lock()
        callCount = 0
        lock.unlock()
    }
}