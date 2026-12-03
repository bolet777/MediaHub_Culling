import Foundation

// Slice 008 (livraison 2) : propositions de rapprochement. LOGIQUE PURE (ni disque ni base).
//
// Une proposition n'est **pas** une preuve d'identité : c'est un candidat plausible, présenté avec ses
// raisons et ses limites, que l'utilisateur confirme ou refuse. Rien n'est jamais appliqué sans son geste.
// Règle R5 de `specs/008-photo-relocation/contracts/rapprochement-regles.md` :
//   (a) taille ET date exacte égales, mais identifiant de fichier absent, inutilisable ou différent ;
//   (b) le départ et un candidat ont le MÊME chemin (le fichier est revenu, ou un autre l'occupe).
// Ne suffisent jamais, seuls : un nom, une taille seule, une date seule, la proximité de noms (R4).

/// Comparaison des identifiants de fichier du départ et du candidat.
public enum FileIDComparison: String, Sendable, Equatable {
    /// Même volume, deux identifiants utilisables **égaux**.
    case equal
    /// Même volume, deux identifiants utilisables **différents** (par exemple une copie).
    case different
    /// Au moins un côté n'a pas d'identifiant utilisable (autre système de fichiers, lien dur, volume inconnu).
    case unavailable
}

/// Pourquoi un candidat est proposé. Une raison n'est qu'un **fait relevé**.
public enum RelocationProposalReason: Equatable, Sendable {
    /// Même taille et même date de modification à la nanoseconde.
    case sameSizeAndDate(FileIDComparison)
    /// Un fichier occupe le chemin du départ (revenu après avoir disparu, ou autre fichier au même chemin).
    case samePath
}

/// Un départ ouvert, tel que la règle le voit.
public struct ProposalDeparture: Equatable, Sendable {
    public var relocationID: Int64
    public var photoID: Int64
    public var path: String
    public var observation: Observation?
    public var vetoes: Set<RelocationVetoKey>

    public init(
        relocationID: Int64, photoID: Int64, path: String, observation: Observation?,
        vetoes: Set<RelocationVetoKey> = []
    ) {
        self.relocationID = relocationID
        self.photoID = photoID
        self.path = path
        self.observation = observation
        self.vetoes = vetoes
    }
}

/// Une photo **présente** de la même bibliothèque, candidate possible.
public struct ProposalPresent: Equatable, Sendable {
    public var photoID: Int64
    public var path: String
    public var observation: Observation?
    /// Clé du candidat « tel qu'il est » (chemin, taille, date) pour comparer aux refus mémorisés.
    public var key: RelocationVetoKey

    public init(photoID: Int64, path: String, observation: Observation?, key: RelocationVetoKey) {
        self.photoID = photoID
        self.path = path
        self.observation = observation
        self.key = key
    }
}

public struct ProposedCandidate: Equatable, Sendable {
    public var photoID: Int64
    public var path: String
    public var reasons: [RelocationProposalReason]
}

public enum RelocationProposalRules {
    /// Compare deux observations : `nil` si l'une manque.
    static func compare(_ departure: Observation?, _ candidate: Observation?)
        -> (size: Bool, mtime: Bool, fileID: FileIDComparison)? {
        guard let a = departure, let b = candidate else { return nil }
        let fileID: FileIDComparison
        if let x = a.fileNo, let y = b.fileNo, a.volumeUUID == b.volumeUUID {
            fileID = x == y ? .equal : .different
        } else {
            fileID = .unavailable
        }
        return (a.size == b.size, a.mtimeNs == b.mtimeNs, fileID)
    }

    /// Candidats proposés pour chaque départ (clé : identifiant du départ dans `cull_relocation`).
    /// **Pure et déterministe** : ni l'ordre des départs ni celui des photos présentes ne compte.
    ///
    /// - Une paire refusée (veto) n'est jamais reproposée tant que le candidat est identique.
    /// - Un candidat qui partage l'identifiant de fichier d'**un autre** départ (preuve plus forte pour
    ///   celui-là) n'est pas proposé pour celui-ci, sauf s'il le partage aussi.
    /// - Aucun candidat n'est choisi : plusieurs candidats sont **tous** rendus.
    public static func propose(
        departures: [ProposalDeparture], present: [ProposalPresent]
    ) -> [Int64: [ProposedCandidate]] {
        var result: [Int64: [ProposedCandidate]] = [:]
        for departure in departures {
            var found: [ProposedCandidate] = []
            for candidate in present where candidate.photoID != departure.photoID {
                if departure.vetoes.contains(candidate.key) { continue }
                var reasons: [RelocationProposalReason] = []
                if let compared = compare(departure.observation, candidate.observation),
                   compared.size, compared.mtime {
                    let ownedByAnother = compared.fileID != .equal && departures.contains {
                        $0.photoID != departure.photoID
                            && ($0.observation.flatMap { owner in candidate.observation.map(owner.sameFile(as:)) } ?? false)
                    }
                    if !ownedByAnother { reasons.append(.sameSizeAndDate(compared.fileID)) }
                }
                if candidate.path == departure.path { reasons.append(.samePath) }
                if !reasons.isEmpty {
                    found.append(ProposedCandidate(photoID: candidate.photoID, path: candidate.path, reasons: reasons))
                }
            }
            if !found.isEmpty {
                result[departure.relocationID] = found.sorted { ($0.path, $0.photoID) < ($1.path, $1.photoID) }
            }
        }
        return result
    }
}

/// Le choix explicite quand le départ et le fichier retrouvé ont deux notes **différentes**.
public enum RelocationRatingChoice: String, Sendable, Equatable {
    case departure
    case candidate
}

/// Le choix explicite de l'utilisateur quand le départ et le fichier retrouvé ont deux décisions
/// **différentes**. Rien n'est jamais choisi à sa place.
public enum RelocationDecisionChoice: String, Sendable, Equatable {
    /// Garder la décision de la photo mise à part.
    case departure
    /// Garder la décision que porte déjà le fichier retrouvé.
    case candidate
}

/// Ce qu'une confirmation a déplacé ou mis de côté, enregistré dans le relevé pour pouvoir tout restituer.
public struct RelocationCarry: Codable, Equatable, Sendable {
    public struct Decision: Codable, Equatable, Sendable {
        public var flag: String
        public var updatedAt: Double

        public init(flag: String, updatedAt: Double) {
            self.flag = flag
            self.updatedAt = updatedAt
        }
    }

    public struct Member: Codable, Equatable, Sendable {
        public var collectionID: Int64
        public var addedAt: Double

        public init(collectionID: Int64, addedAt: Double) {
            self.collectionID = collectionID
            self.addedAt = addedAt
        }
    }

    /// Note déplacée. Les champs sont optionnels dans le relevé : une preuve ancienne, sans note, se lit encore.
    public struct Rating: Codable, Equatable, Sendable {
        public var stars: Int
        public var updatedAt: Double

        public init(stars: Int, updatedAt: Double) {
            self.stars = stars
            self.updatedAt = updatedAt
        }
    }

    /// Ancienne photo du fichier retrouvé (son identifiant disparaît à la confirmation).
    public var candidateID: Int64
    /// `"departure"` ou `"candidate"` quand les deux décisions différaient, sinon absent.
    public var choice: String?
    /// Décision de la photo après la confirmation.
    public var finalDecision: Decision?
    /// Vrai si cette décision venait du fichier retrouvé (elle repart avec lui en cas d'annulation).
    public var finalDecisionFromCandidate: Bool
    /// Décision de la photo mise à part, écartée par le choix explicite de l'utilisateur.
    public var displacedFromDeparture: Decision?
    /// Décision du fichier retrouvé, écartée (choix explicite, ou identique à celle de la photo mise à part).
    public var displacedFromCandidate: Decision?
    /// Collections du fichier retrouvé reportées sur la photo (elles repartent avec lui en cas d'annulation).
    public var movedMembers: [Member]
    /// Collections du fichier retrouvé que la photo avait déjà (ligne en double écartée).
    public var droppedMembers: [Member]
    /// Collections de la photo après la confirmation (pour détecter un changement ultérieur).
    public var finalMembers: [Int64]
    /// `"departure"` ou `"candidate"` quand les deux notes différaient. Absent des preuves anciennes.
    public var ratingChoice: String?
    /// Note de la photo après la confirmation. Absente : « Sans note ».
    public var finalRating: Rating?
    /// Vrai si cette note venait du fichier retrouvé. `nil` sur une preuve ancienne : elle n'en avait pas.
    public var finalRatingFromCandidate: Bool?
    public var displacedRatingFromDeparture: Rating?
    public var displacedRatingFromCandidate: Rating?
    /// Effacement après la confirmation. Absent des preuves anciennes, et absent quand la note finale est une étoile.
    public struct Clear: Codable, Equatable, Sendable {
        public var identity: String
        public var clearedAt: Double

        public init(identity: String, clearedAt: Double) {
            self.identity = identity
            self.clearedAt = clearedAt
        }
    }

    public var finalClear: Clear?
    public var finalClearFromCandidate: Bool?
    public var displacedClearFromDeparture: Clear?
    public var displacedClearFromCandidate: Clear?

    public init(
        candidateID: Int64, choice: String?, finalDecision: Decision?, finalDecisionFromCandidate: Bool,
        displacedFromDeparture: Decision?, displacedFromCandidate: Decision?,
        movedMembers: [Member], droppedMembers: [Member], finalMembers: [Int64],
        ratingChoice: String? = nil, finalRating: Rating? = nil, finalRatingFromCandidate: Bool? = nil,
        displacedRatingFromDeparture: Rating? = nil, displacedRatingFromCandidate: Rating? = nil,
        finalClear: Clear? = nil, finalClearFromCandidate: Bool? = nil,
        displacedClearFromDeparture: Clear? = nil, displacedClearFromCandidate: Clear? = nil
    ) {
        self.candidateID = candidateID
        self.choice = choice
        self.finalDecision = finalDecision
        self.finalDecisionFromCandidate = finalDecisionFromCandidate
        self.displacedFromDeparture = displacedFromDeparture
        self.displacedFromCandidate = displacedFromCandidate
        self.movedMembers = movedMembers
        self.droppedMembers = droppedMembers
        self.finalMembers = finalMembers
        self.ratingChoice = ratingChoice
        self.finalRating = finalRating
        self.finalRatingFromCandidate = finalRatingFromCandidate
        self.displacedRatingFromDeparture = displacedRatingFromDeparture
        self.displacedRatingFromCandidate = displacedRatingFromCandidate
        self.finalClear = finalClear
        self.finalClearFromCandidate = finalClearFromCandidate
        self.displacedClearFromDeparture = displacedClearFromDeparture
        self.displacedClearFromCandidate = displacedClearFromCandidate
    }
}
