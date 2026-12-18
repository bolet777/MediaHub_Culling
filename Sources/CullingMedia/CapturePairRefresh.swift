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
/// Slice 084 : `stable` (photos inchangées depuis le dernier calcul complet) ; un groupe dont tous les membres sont
/// stables garde son verdict enregistré et aucun de ses fichiers n'est ouvert. Vide : tout est recalculé.
public enum CapturePairRefresh {
    public static func refresh(
        catalog: Catalog, libraryID: Int64, root: URL, reader: any CaptureFactsReading = ImageCaptureFacts(),
        stable: Set<Int64> = []
    ) throws {
        let photos = try catalog.photos(inLibrary: libraryID)
        var facts: [Int64: CaptureFacts] = [:]
        let byID = Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) })
        let stored = stable.isEmpty ? [:] : Dictionary(
            try catalog.capturePairs(inLibrary: libraryID).map { ("\($0.folderKey)\u{1f}\($0.stemKey)", $0) }
        ) { first, _ in first }
        for group in CapturePairing.groups(photos: photos) where group.structurallyEligible {
            let token = "\(group.folderKey)\u{1f}\(group.stemKey)"
            if CapturePairing.keepsStoredVerdict(group, stable: stable, stored: stored[token]) { continue }
            for id in group.jpegIDs + group.dngIDs {
                guard facts[id] == nil, let photo = byID[id] else { continue }
                let url = root.appendingPathComponent(photo.relativePath)
                facts[id] = reader.facts(at: url)
            }
        }
        try catalog.syncCapturePairs(inLibrary: libraryID, facts: facts, stable: stable)
    }
}
