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
    /// Signet de sécurité accordé par le choix du dossier. Lecture seule.
    public var bookmark: Data
    /// Signet d'écriture, pris au choix du dossier. Absent : l'accès macOS manque.
    public var writeBookmark: Data?
    /// Choix d'écrire les notes. `nil` : pas encore répondu. Distinct du signet.
    public var notesWriteEnabled: Bool?
    /// Choix d'écrire les décisions. Distinct du choix des notes et du signet.
    public var decisionsWriteEnabled: Bool?
    /// Choix d'écrire les mots-clés. Distinct des notes, des décisions et du signet.
    public var keywordsWriteEnabled: Bool?
    public var volumeUUID: String?
    /// Dernier chemin résolu, forme NFC. Identité de la bibliothèque.
    public var lastPath: String
    public var state: LibraryState
    /// Retirée de la liste. La ligne, les photos, les décisions et les collections restent.
    public var hidden: Bool

    public init(
        id: Int64,
        kind: LibraryKind = .folder,
        name: String,
        bookmark: Data,
        writeBookmark: Data? = nil,
        notesWriteEnabled: Bool? = nil,
        decisionsWriteEnabled: Bool? = nil,
        keywordsWriteEnabled: Bool? = nil,
        volumeUUID: String?,
        lastPath: String,
        state: LibraryState,
        hidden: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.bookmark = bookmark
        self.writeBookmark = writeBookmark
        self.notesWriteEnabled = notesWriteEnabled
        self.decisionsWriteEnabled = decisionsWriteEnabled
        self.keywordsWriteEnabled = keywordsWriteEnabled
        self.volumeUUID = volumeUUID
        self.lastPath = lastPath
        self.state = state
        self.hidden = hidden
    }
}

/// Ce que devient un dossier choisi quand une ligne existe déjà.
///
/// L'identité d'une bibliothèque, dans ce catalogue, est son chemin canonique
/// (`last_path`, forme NFC) : un second ajout du même chemin retrouve la même
/// ligne. Le volume n'est pas cette identité. Il sert seulement à ne pas
/// démasquer une bibliothèque retirée quand les deux volumes sont connus et
/// différents — un autre disque au même chemin (slice 008). Un volume absent
/// d'un côté ne prouve rien : ni que c'est le même dossier, ni que c'est un autre.
public enum LibraryAddition: Equatable, Sendable {
    case insert(volumeUUID: String?)
    case update(volumeUUID: String?)
    case unhide(volumeUUID: String?)
    case refuseDifferentVolume
}

public enum LibraryAdditionRules {
    public static func decide(
        storedHidden: Bool?, storedVolume: String?, incomingVolume: String?
    ) -> LibraryAddition {
        guard let storedHidden else { return .insert(volumeUUID: incomingVolume) }
        if !storedHidden { return .update(volumeUUID: incomingVolume) }
        if let storedVolume, let incomingVolume, storedVolume != incomingVolume {
            return .refuseDifferentVolume
        }
        return .unhide(volumeUUID: incomingVolume ?? storedVolume)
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
