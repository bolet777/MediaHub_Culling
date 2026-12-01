import Foundation

/// Nature d'une bibliothèque. Cette slice ne produit que `folder`.
public enum LibraryKind: String, Sendable, Equatable {
    case folder
}

/// État d'accès à une bibliothèque (`data-model.md`).
public enum LibraryState: String, Sendable, Equatable {
    /// Dossier lisible.
    case online
    /// Volume ou chemin introuvable.
    case missing
    /// Dossier trouvé, lecture refusée.
    case inaccessible
}

/// Un dossier explicitement ajouté par la personne (`src_root`).
public struct Bibliotheque: Sendable, Equatable, Identifiable {
    public var id: Int64
    public var kind: LibraryKind
    public var name: String
    /// Signet de sécurité accordé par le choix du dossier.
    public var bookmark: Data
    public var volumeUUID: String?
    /// Dernier chemin résolu, forme NFC. Identité de la bibliothèque.
    public var lastPath: String
    public var state: LibraryState

    public init(
        id: Int64,
        kind: LibraryKind = .folder,
        name: String,
        bookmark: Data,
        volumeUUID: String?,
        lastPath: String,
        state: LibraryState
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.bookmark = bookmark
        self.volumeUUID = volumeUUID
        self.lastPath = lastPath
        self.state = state
    }
}

public enum PathNormalization {
    /// Forme Unicode NFC, utilisée pour toute comparaison de chemin.
    public static func nfc(_ path: String) -> String {
        path.precomposedStringWithCanonicalMapping
    }

    /// Chemin canonique d'un dossier : liens symboliques résolus, forme NFC.
    /// Utilisé à l'ajout et au relancement pour que `/tmp/x` et
    /// `/private/tmp/x` désignent la même bibliothèque.
    public static func canonicalPath(of url: URL) -> String {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        let resolved: String
        if realpath(url.path, &buffer) != nil {
            resolved = String(cString: buffer)
        } else {
            resolved = url.standardizedFileURL.path
        }
        return nfc(resolved)
    }
}
