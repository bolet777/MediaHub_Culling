import Foundation

/// État d'écriture dans le fichier. Distinct de la note locale (`cull_rating`).
public enum FileWriteKind: String, Equatable, Sendable {
    case local, pending, verified, failed
}

public enum FileWriteFailure: String, Equatable, Sendable {
    case formatRefused, externalChange, preservation, unreadable, interrupted, access
    case structure, missing, readOnly, locked
}

/// `write` prépare une note. `restore` remet la sauvegarde, journalisée avant le remplacement.
public enum FileWriteIntent: String, Equatable, Sendable {
    case write, restore
}

public struct FileWriteRecord: Equatable, Sendable {
    public var assetID: Int64
    public var kind: FileWriteKind
    public var failureReason: FileWriteFailure?
    public var stars: Int?
    public var requestedClear: Bool
    public var backupName: String?
    public var writtenSHA256: String?
    public var contentSHA256: String?
    /// Nom exact du temporaire de cette opération, ou `nil`. Jamais un motif.
    public var tempName: String?
    public var intent: FileWriteIntent
    /// Taille et date adoptées avec le remplacement. Servent à voir un fichier périmé sans le relire.
    public var adoptedSize: Int64?
    public var adoptedMTimeNs: Int64?
    public var updatedAt: Date

    public init(
        assetID: Int64, kind: FileWriteKind, failureReason: FileWriteFailure?,
        stars: Int?, requestedClear: Bool, backupName: String?,
        writtenSHA256: String?, contentSHA256: String?, tempName: String? = nil,
        intent: FileWriteIntent = .write, adoptedSize: Int64? = nil, adoptedMTimeNs: Int64? = nil,
        updatedAt: Date
    ) {
        self.assetID = assetID
        self.kind = kind
        self.failureReason = kind == .failed ? failureReason : nil
        self.stars = stars
        self.requestedClear = requestedClear
        self.backupName = backupName
        self.writtenSHA256 = writtenSHA256
        self.contentSHA256 = contentSHA256
        self.tempName = tempName
        self.intent = intent
        self.adoptedSize = adoptedSize
        self.adoptedMTimeNs = adoptedMTimeNs
        self.updatedAt = updatedAt
    }
}

/// Nom de fichier temporaire journalisé. Un autre nom, même avec le même suffixe, n'est pas le nôtre.
public enum FileWriteTemporary {
    public static func isJournalName(_ name: String) -> Bool {
        name.range(
            of: #"^\.[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}\.culling-tmp$"#,
            options: .regularExpression
        ) != nil
    }
}

/// Décision de reprise. Aucun fichier n'est modifié ici.
public enum FileWriteResume {
    public enum Decision: Equatable, Sendable {
        /// Le condensat égale les octets préparés. Ce n'est pas encore une vérification.
        case octetsPrepares
        /// Le fichier est encore la sauvegarde : le remplacement n'est pas resté.
        case interrupted
        /// Ni l'un ni l'autre : une modification externe. Ne pas écrire.
        case externalConflict
    }

    public static func decide(fileSHA: String, writtenSHA: String, backupSHA: String) -> Decision {
        if fileSHA == writtenSHA { return .octetsPrepares }
        if fileSHA == backupSHA { return .interrupted }
        return .externalConflict
    }
}

/// Taille, date et observation à enregistrer sur la même photo après un remplacement connu.
public struct FileWriteAdoption: Equatable, Sendable {
    public var size: Int64
    public var modifiedAt: Date
    public var observation: Observation

    public init(size: Int64, modifiedAt: Date, observation: Observation) {
        self.size = size
        self.modifiedAt = modifiedAt
        self.observation = observation
    }
}
