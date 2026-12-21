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

/// Slice 102 : colonnes facultatives de la liste, dans leur ordre d'affichage. La miniature, le nom et la décision
/// restent toujours visibles.
public enum LibraryListColumn: String, CaseIterable, Sendable {
    case captureDate
    case settings
    case formatSize
    case stars
}

/// Colonnes visibles de la liste. Préférence d'application : on mémorise les colonnes **masquées**, pour qu'une
/// colonne ajoutée plus tard soit visible sans geste.
public enum LibraryListColumns {
    public static let hiddenDefaultsKey = "libraryListHiddenColumns"
    public static let all = Set(LibraryListColumn.allCases)

    /// Absent ou d'un autre type : toutes visibles. Une valeur inconnue est ignorée. Cette lecture n'écrit rien.
    public static func visible(hiddenStored: Any?) -> Set<LibraryListColumn> {
        guard let raw = hiddenStored as? [String] else { return all }
        return all.subtracting(raw.compactMap(LibraryListColumn.init(rawValue:)))
    }

    /// Valeur à écrire : les colonnes masquées, dans l'ordre d'affichage.
    public static func hiddenStoredValue(visible: Set<LibraryListColumn>) -> [String] {
        LibraryListColumn.allCases.filter { !visible.contains($0) }.map(\.rawValue)
    }
}

/// Préférence d'interface de l'application entière (`LibraryPresentationPreference.scope`) :
/// toutes les bibliothèques, hors catalogue, hors photo. L'écriture reste le geste de la personne.
public struct LibraryPresentationPreference: Equatable, Sendable {
    public static let sortDefaultsKey = "librarySortDirection"
    public static let displayDefaultsKey = "libraryDisplayMode"
    /// Noms sous les vignettes (grille seulement). Absent : affichés.
    public static let thumbnailFileNamesDefaultsKey = "libraryThumbnailFileNames"
    /// Garder la colonne inspecteur (340 pt) visible sans sélection. Absent : vrai (menu « Cacher l'inspecteur sans sélection » décoché).
    public static let inspectorDefaultsKey = "libraryShowInspector"

    public var sortDirection: LibrarySortDirection
    public var displayMode: LibraryDisplayMode
    public var showsThumbnailFileNames: Bool
    public var keepInspectorVisible: Bool

    public init(
        sortDirection: LibrarySortDirection,
        displayMode: LibraryDisplayMode,
        showsThumbnailFileNames: Bool = true,
        keepInspectorVisible: Bool = true
    ) {
        self.sortDirection = sortDirection
        self.displayMode = displayMode
        self.showsThumbnailFileNames = showsThumbnailFileNames
        self.keepInspectorVisible = keepInspectorVisible
    }

    public static let fallback = LibraryPresentationPreference(
        sortDirection: .ascending, displayMode: .thumbnails,
        showsThumbnailFileNames: true, keepInspectorVisible: true
    )

    public static func read(sortStored: Any?, modeStored: Any?) -> LibraryPresentationPreference {
        LibraryPresentationPreference(
            sortDirection: LibrarySortDirection.read(stored: sortStored),
            displayMode: LibraryDisplayMode.read(stored: modeStored)
        )
    }

    public static func read(
        sortStored: Any?,
        modeStored: Any?,
        thumbnailNamesStored: Any?,
        inspectorStored: Any?
    ) -> LibraryPresentationPreference {
        LibraryPresentationPreference(
            sortDirection: LibrarySortDirection.read(stored: sortStored),
            displayMode: LibraryDisplayMode.read(stored: modeStored),
            showsThumbnailFileNames: boolPreference(stored: thumbnailNamesStored, default: true),
            keepInspectorVisible: boolPreference(stored: inspectorStored, default: true)
        )
    }

    /// Absent ou d'un autre type : `default`. `UserDefaults` renvoie un `NSNumber` pour un booléen.
    public static func boolPreference(stored: Any?, default defaultValue: Bool) -> Bool {
        guard let value = stored else { return defaultValue }
        if let number = value as? NSNumber { return number.boolValue }
        return value as? Bool ?? defaultValue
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
