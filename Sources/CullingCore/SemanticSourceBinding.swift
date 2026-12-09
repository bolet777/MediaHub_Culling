import Foundation

/// Identité de la source analysée au moment de l'encodage (slice 041).
public struct SemanticSourceBinding: Sendable, Equatable, Codable {
    public var libraryId: Int64
    /// Chemin relatif NFC, sans barre initiale (comme `Photo.relativePath`).
    public var relativePath: String
    public var fingerprint: SemanticSourceFingerprint

    public init(libraryId: Int64, relativePath: String, fingerprint: SemanticSourceFingerprint) {
        self.libraryId = libraryId
        self.relativePath = PathNormalization.nfc(relativePath)
        self.fingerprint = fingerprint
    }

    public static func from(photo: Photo) -> SemanticSourceBinding {
        SemanticSourceBinding(
            libraryId: photo.libraryId,
            relativePath: photo.relativePath,
            fingerprint: .from(photo: photo)
        )
    }

    /// Concordance avec la photo publiée du catalogue (pas sur l'entier `asset_id` seul).
    public func matches(photo: Photo) -> Bool {
        libraryId == photo.libraryId
            && PathNormalization.nfc(photo.relativePath) == relativePath
            && fingerprint.matches(photo: photo)
    }
}