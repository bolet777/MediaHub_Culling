import Foundation
import GRDB

public enum RelocationCause: String, Sendable, Equatable {
    /// Le fichier n'est plus à son chemin.
    case disappeared
    /// Un autre fichier (autre identifiant) occupe maintenant son chemin (règle R13).
    case replaced
}

public enum RelocationEntryState: String, Sendable, Equatable {
    case applied
    case undone
}

/// Un rapprochement appliqué ou défait, pour l'historique.
public struct RelocationEntry: Equatable, Sendable, Identifiable {
    public var id: Int64
    public var photoID: Int64
    public var state: RelocationEntryState
    public var fromPath: String
    public var toPath: String
    public var resolvedAt: Date
    public var evidenceJSON: String
    /// Vrai pour le rapprochement appliqué le plus récent de la photo (le seul qui se défait).
    public var isLatestForPhoto: Bool

    public init(
        id: Int64, photoID: Int64, state: RelocationEntryState, fromPath: String, toPath: String,
        resolvedAt: Date, evidenceJSON: String, isLatestForPhoto: Bool
    ) {
        self.id = id
        self.photoID = photoID
        self.state = state
        self.fromPath = fromPath
        self.toPath = toPath
        self.resolvedAt = resolvedAt
        self.evidenceJSON = evidenceJSON
        self.isLatestForPhoto = isLatestForPhoto
    }
}

/// Une photo dont les décisions et appartenances sont conservées **à part** : son fichier est introuvable
/// ou remplacé.
public struct SetAsideEntry: Equatable, Sendable, Identifiable {
    public var id: Int64
    public var photoID: Int64
    public var path: String
    public var cause: RelocationCause
    public var departedAt: Date
    public var hasDecision: Bool
    public var membershipCount: Int
    public var hasRating: Bool

    public init(
        id: Int64, photoID: Int64, path: String, cause: RelocationCause, departedAt: Date,
        hasDecision: Bool, membershipCount: Int, hasRating: Bool = false
    ) {
        self.id = id
        self.photoID = photoID
        self.path = path
        self.cause = cause
        self.departedAt = departedAt
        self.hasDecision = hasDecision
        self.membershipCount = membershipCount
        self.hasRating = hasRating
    }
}

public struct RelocationOverview: Equatable, Sendable {
    /// Historique chargé (récent d'abord) : **peut être plus court que `historyTotal`**.
    public var entries: [RelocationEntry]
    /// Photos mises à part chargées (récentes d'abord) : **peut être plus court que `setAsideTotal`**.
    public var setAside: [SetAsideEntry]
    /// Totaux **exacts**, comptés dans le catalogue, indépendants de ce qui est chargé.
    public var appliedTotal: Int
    public var historyTotal: Int
    public var setAsideTotal: Int

    public init(
        entries: [RelocationEntry], setAside: [SetAsideEntry],
        appliedTotal: Int? = nil, historyTotal: Int? = nil, setAsideTotal: Int? = nil
    ) {
        self.entries = entries
        self.setAside = setAside
        self.appliedTotal = appliedTotal ?? entries.filter { $0.state == .applied }.count
        self.historyTotal = historyTotal ?? entries.count
        self.setAsideTotal = setAsideTotal ?? setAside.count
    }

    public static let empty = RelocationOverview(entries: [], setAside: [])
    public var isEmpty: Bool { historyTotal == 0 && setAsideTotal == 0 }
    /// Rapprochements appliqués : **le total exact**, pas le nombre de lignes chargées.
    public var appliedCount: Int { appliedTotal }
    public var hasMoreEntries: Bool { entries.count < historyTotal }
    public var hasMoreSetAside: Bool { setAside.count < setAsideTotal }
}

/// Pages d'affichage (slice 008) : combien de lignes sont chargées d'abord, et combien de plus à chaque
/// « Afficher davantage ». Aucune liste n'est plafonnée sans que le reste soit atteignable.
public enum RelocationPaging {
    public static let entries = 50
    public static let setAside = 50
    public static let proposalGroups = 20
    public static let candidates = 20
    public static let search = 40
}

public enum RelocationUndoRefusal: Equatable, Sendable {
    case notApplied
    case notLatest
    case alreadySetAside
    case photoMovedSince
    case fileChangedSince
    case decisionChangedSince
    case membershipAddedSince
    /// La note a changé depuis le rapprochement : la restituer écraserait ce changement.
    case ratingChangedSince
    /// Livraison 2 : les décisions ou collections que la confirmation avait réunies ont changé depuis
    /// (retrait, ajout, modification) : les restituer pourrait écraser ou ressusciter un choix de l'utilisateur.
    case dataChangedSince
}

public enum RelocationUndoResult: Equatable, Sendable {
    case undone
    case refused(RelocationUndoRefusal)
}

public struct RelocationReconciliation: Equatable, Sendable {
    public var summary: RelocationSummary
    /// Lignes de photos retirées de la liste (comme `removePhotos`), hors celles qui ont été retrouvées.
    public var removed: Int
}
