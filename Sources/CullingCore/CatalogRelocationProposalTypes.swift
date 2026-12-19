import Foundation
import GRDB

/// Une photo présente, telle qu'on la montre à l'utilisateur avant qu'il choisisse.
public struct RelocationCandidateInfo: Equatable, Sendable, Identifiable {
    public var photoID: Int64
    public var path: String
    public var decision: PhotoDecision?
    public var collectionNames: [String]
    /// Note personnelle, absente pour « Sans note » ou pour un effacement explicite.
    public var rating: Int?
    /// Effacement volontaire, distinct d'une photo qui n'a jamais eu de note.
    public var explicitClear: Bool
    public var id: Int64 { photoID }

    public init(
        photoID: Int64, path: String, decision: PhotoDecision?, collectionNames: [String],
        rating: Int? = nil, explicitClear: Bool = false
    ) {
        self.photoID = photoID
        self.path = path
        self.decision = decision
        self.collectionNames = collectionNames
        self.rating = rating
        self.explicitClear = explicitClear
    }

    public var carriesData: Bool { decision != nil || rating != nil || explicitClear || !collectionNames.isEmpty }
}

public struct RelocationProposal: Equatable, Sendable, Identifiable {
    /// Identifiant du départ dans `cull_relocation`.
    public var departureID: Int64
    public var candidate: RelocationCandidateInfo
    public var reasons: [RelocationProposalReason]
    /// Nombre d'**autres** départs auxquels ce même fichier est aussi proposé.
    public var competingDepartures: Int
    public var id: String { "\(departureID)-\(candidate.photoID)" }

    public init(
        departureID: Int64, candidate: RelocationCandidateInfo, reasons: [RelocationProposalReason],
        competingDepartures: Int
    ) {
        self.departureID = departureID
        self.candidate = candidate
        self.reasons = reasons
        self.competingDepartures = competingDepartures
    }
}

/// Une photo mise à part et **tous** ses candidats : aucun n'est choisi, aucun n'est préselectionné.
public struct RelocationProposalGroup: Equatable, Sendable, Identifiable {
    public var departure: SetAsideEntry
    public var departureDecision: PhotoDecision?
    public var departureCollectionNames: [String]
    public var departureRating: Int?
    public var departureExplicitClear: Bool
    public var proposals: [RelocationProposal]
    /// Candidats non montrés (au-delà de `RelocationProposalLimits.perDeparture`).
    public var hiddenProposals: Int
    public var id: Int64 { departure.id }

    public init(
        departure: SetAsideEntry, departureDecision: PhotoDecision?, departureCollectionNames: [String],
        proposals: [RelocationProposal], hiddenProposals: Int, departureRating: Int? = nil,
        departureExplicitClear: Bool = false
    ) {
        self.departure = departure
        self.departureDecision = departureDecision
        self.departureCollectionNames = departureCollectionNames
        self.proposals = proposals
        self.hiddenProposals = hiddenProposals
        self.departureRating = departureRating
        self.departureExplicitClear = departureExplicitClear
    }
}

/// Une page de propositions : les premiers groupes (récents d'abord) et le **total exact** des photos mises à
/// part qui ont au moins un candidat, avec leur liste complète d'identifiants (pour que la liste « Mises à
/// part » n'affiche jamais comme « sans proposition » une photo dont la proposition n'est simplement pas
/// encore chargée).
public struct RelocationProposalPage: Equatable, Sendable {
    public var groups: [RelocationProposalGroup]
    public var total: Int
    public var proposedDepartureIDs: Set<Int64>

    public init(groups: [RelocationProposalGroup], total: Int, proposedDepartureIDs: Set<Int64>) {
        self.groups = groups
        self.total = total
        self.proposedDepartureIDs = proposedDepartureIDs
    }

    public static let empty = RelocationProposalPage(groups: [], total: 0, proposedDepartureIDs: [])
    public var hasMore: Bool { groups.count < total }
}

/// Une page de résultats de la recherche de rattachement et le **total exact** des correspondances.
public struct RelocationSearchPage: Equatable, Sendable {
    public var results: [RelocationCandidateInfo]
    public var total: Int

    public init(results: [RelocationCandidateInfo], total: Int) {
        self.results = results
        self.total = total
    }

    public var hasMore: Bool { results.count < total }
}

public enum RelocationProposalLimits {
    public static let perDeparture = 20
    public static let groups = 200
    public static let searchResults = 40
}

/// Ce que l'utilisateur voit **avant** de confirmer : les deux côtés, leurs données, et ce qui en résulterait.
public struct RelocationAttachPreview: Equatable, Sendable {
    public var departureID: Int64
    public var departurePhotoID: Int64
    public var departurePath: String
    public var departureDecision: PhotoDecision?
    public var departureCollectionNames: [String]
    public var departureRating: Int?
    public var departureExplicitClear: Bool
    public var candidate: RelocationCandidateInfo
    /// Faits relevés maintenant sur les deux côtés ; vide : rien ne relie les deux (rattachement à la main).
    public var reasons: [RelocationProposalReason]
    /// Les deux côtés portent chacun une décision, et elles diffèrent : un choix explicite est exigé.
    public var needsDecisionChoice: Bool
    /// Les deux côtés portent chacun une note, et elles diffèrent.
    public var needsRatingChoice: Bool
    /// Collections de la photo après rapprochement (union, sans doublon).
    public var mergedCollectionNames: [String]
    /// Empreinte de ce qui est affiché ; la confirmation la revérifie dans sa transaction.
    public var fingerprint: String

    public init(
        departureID: Int64, departurePhotoID: Int64, departurePath: String, departureDecision: PhotoDecision?,
        departureCollectionNames: [String], candidate: RelocationCandidateInfo,
        reasons: [RelocationProposalReason], needsDecisionChoice: Bool, mergedCollectionNames: [String],
        fingerprint: String, departureRating: Int? = nil, needsRatingChoice: Bool = false,
        departureExplicitClear: Bool = false
    ) {
        self.departureID = departureID
        self.departurePhotoID = departurePhotoID
        self.departurePath = departurePath
        self.departureDecision = departureDecision
        self.departureCollectionNames = departureCollectionNames
        self.departureRating = departureRating
        self.departureExplicitClear = departureExplicitClear
        self.candidate = candidate
        self.reasons = reasons
        self.needsDecisionChoice = needsDecisionChoice
        self.needsRatingChoice = needsRatingChoice
        self.mergedCollectionNames = mergedCollectionNames
        self.fingerprint = fingerprint
    }
}

public enum RelocationConfirmRefusal: Error, Equatable, Sendable {
    /// Le départ n'est plus ouvert (déjà rapproché, ou plus en attente).
    case departureNotOpen
    /// Le fichier choisi n'est plus une photo de la bibliothèque.
    case candidateNotFound
    /// Le fichier est dans une autre bibliothèque : le rapprochement entre bibliothèques n'existe pas.
    case otherLibrary
    /// Deux décisions différentes : le choix n'a pas été fait.
    case choiceRequired
    /// Deux notes différentes : le choix n'a pas été fait.
    case ratingChoiceRequired
    /// Les données ont changé depuis l'affichage : rien n'a été écrit, l'écran doit être relu.
    case changedSinceShown
    /// L'identifiant d'origine ne peut pas être rendu à la photo (garde I7).
    case identifierInUse
}

public enum RelocationConfirmResult: Equatable, Sendable {
    case applied(relocationID: Int64)
    case refused(RelocationConfirmRefusal)
}
