import CullingCore
import Foundation

/// Lecture des faits, injectable pour les tests. N'écrit rien.
public protocol CaptureFactsReading: Sendable {
    func facts(at url: URL) -> CaptureFacts
}

public struct ImageCaptureFacts: CaptureFactsReading {
    public init() {}
    public func facts(at url: URL) -> CaptureFacts { CaptureMetadata.facts(at: url) }
}

/// Recalcule les couples d'une bibliothèque après une découverte complète.
/// N'ouvre un fichier que s'il fait partie d'un candidat structurel.
public enum CapturePairRefresh {
    public static func refresh(
        catalog: Catalog, libraryID: Int64, root: URL, reader: any CaptureFactsReading = ImageCaptureFacts()
    ) throws {
        let photos = try catalog.photos(inLibrary: libraryID)
        var facts: [Int64: CaptureFacts] = [:]
        let byID = Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) })
        for group in CapturePairing.groups(photos: photos) where group.structurallyEligible {
            for id in group.jpegIDs + group.dngIDs {
                guard facts[id] == nil, let photo = byID[id] else { continue }
                let url = root.appendingPathComponent(photo.relativePath)
                facts[id] = reader.facts(at: url)
            }
        }
        try catalog.syncCapturePairs(inLibrary: libraryID, facts: facts)
    }
}
