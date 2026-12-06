import Foundation

/// Sens du résultat affiché. `LibrarySortDirection.value` : `ascending` ou `descending`.
public enum LibrarySortDirection: String, Equatable, Sendable {
    case ascending
    case descending

    /// Une valeur absente, d'un autre type, ou hors des deux chaînes, se lit `ascending`.
    /// Cette lecture n'écrit rien.
    public static func read(stored: Any?) -> LibrarySortDirection {
        guard let raw = stored as? String, let value = LibrarySortDirection(rawValue: raw) else { return .ascending }
        return value
    }
}

/// Présentation du même résultat. `LibraryDisplayMode.value` : `thumbnails` ou `list`.
public enum LibraryDisplayMode: String, Equatable, Sendable {
    case thumbnails
    case list

    /// Une valeur absente, d'un autre type, ou inconnue, se lit `thumbnails`. Cette lecture n'écrit rien.
    public static func read(stored: Any?) -> LibraryDisplayMode {
        guard let raw = stored as? String, let value = LibraryDisplayMode(rawValue: raw) else { return .thumbnails }
        return value
    }
}

/// Quel volet de présentation est ouvert. Un seul à la fois.
public enum LibraryPresentationMenu: Equatable, Sendable {
    case sort
    case display
}

/// Préférence d'interface de l'application entière (`LibraryPresentationPreference.scope`) :
/// toutes les bibliothèques, hors catalogue, hors photo. L'écriture reste le geste de la personne.
public struct LibraryPresentationPreference: Equatable, Sendable {
    public static let sortDefaultsKey = "librarySortDirection"
    public static let displayDefaultsKey = "libraryDisplayMode"

    public var sortDirection: LibrarySortDirection
    public var displayMode: LibraryDisplayMode

    public init(sortDirection: LibrarySortDirection, displayMode: LibraryDisplayMode) {
        self.sortDirection = sortDirection
        self.displayMode = displayMode
    }

    public static let fallback = LibraryPresentationPreference(sortDirection: .ascending, displayMode: .thumbnails)

    public static func read(sortStored: Any?, modeStored: Any?) -> LibraryPresentationPreference {
        LibraryPresentationPreference(
            sortDirection: LibrarySortDirection.read(stored: sortStored),
            displayMode: LibraryDisplayMode.read(stored: modeStored)
        )
    }
}

/// Comparaison documentée de l'ordre catalogue `rel_path COLLATE NOCASE, rel_path`.
/// Le chemin chaud inverse le tableau déjà trié : il n'appelle pas cette fonction.
public enum LibraryPathOrder {
    /// `true` si `lhs` précède `rhs` au sens croissant.
    public static func comesBefore(_ lhs: String, _ rhs: String) -> Bool {
        let left = foldedScalars(lhs)
        let right = foldedScalars(rhs)
        if left != right { return left.lexicographicallyPrecedes(right) }
        return scalars(lhs).lexicographicallyPrecedes(scalars(rhs))
    }

    private static func scalars(_ text: String) -> [UInt32] {
        text.unicodeScalars.map(\.value)
    }

    /// Repli des seules lettres ASCII A–Z. Les autres codes, accents compris, restent.
    private static func foldedScalars(_ text: String) -> [UInt32] {
        text.unicodeScalars.map { scalar in
            let value = scalar.value
            return (65 ... 90).contains(value) ? value + 32 : value
        }
    }
}
