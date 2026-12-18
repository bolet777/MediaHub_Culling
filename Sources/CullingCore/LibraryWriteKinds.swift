import Foundation
import GRDB

/// Les trois écritures dans les fichiers d'une bibliothèque. Chacune garde son propre choix en base
/// (`notes_write_enabled`, `decisions_write_enabled`, `keywords_write_enabled`) et se désactive seule.
public struct LibraryWriteKinds: OptionSet, Sendable, Hashable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let notes = LibraryWriteKinds(rawValue: 1 << 0)
    public static let decisions = LibraryWriteKinds(rawValue: 1 << 1)
    public static let keywords = LibraryWriteKinds(rawValue: 1 << 2)
    public static let all: LibraryWriteKinds = [.notes, .decisions, .keywords]

    /// Les types un à un, dans un ordre stable.
    public var members: [LibraryWriteKinds] {
        [.notes, .decisions, .keywords].filter { contains($0) }
    }
}

public extension Bibliotheque {
    /// Choix mémorisé pour un seul type. `nil` : jamais répondu.
    func writeSetting(_ kind: LibraryWriteKinds) -> Bool? {
        switch kind {
        case .notes: return notesWriteEnabled
        case .decisions: return decisionsWriteEnabled
        case .keywords: return keywordsWriteEnabled
        default: return nil
        }
    }
}

extension Catalog {
    /// Active les types demandés en une seule instruction. Les autres colonnes ne changent pas.
    public func enableWrites(_ kinds: LibraryWriteKinds, forLibrary id: Int64) throws {
        guard !kinds.isEmpty else { return }
        var assignments: [String] = []
        if kinds.contains(.notes) { assignments.append("notes_write_enabled = 1") }
        if kinds.contains(.decisions) { assignments.append("decisions_write_enabled = 1") }
        if kinds.contains(.keywords) { assignments.append("keywords_write_enabled = 1") }
        try pool.write { db in
            guard try Int.fetchOne(db, sql: "SELECT 1 FROM src_root WHERE id = ?", arguments: [id]) != nil
            else { throw CatalogError.libraryNotFound }
            try db.execute(
                sql: "UPDATE src_root SET \(assignments.joined(separator: ", ")) WHERE id = ?",
                arguments: [id]
            )
        }
    }
}
