import Foundation

// Slice 008 (livraison 1) : règles PURES de rapprochement d'une photo dont le fichier a changé
// d'emplacement. Aucun accès au disque ni à la base ici : ce fichier ne décide que sur des valeurs.
// Contrat : `specs/008-photo-relocation/contracts/rapprochement-regles.md` (R0 à R13).
//
// Ce que ce code NE dit PAS : « même image ». Il dit « même objet fichier, de même taille et de
// même date, observé avant et après », avec les limites du contrat, section 0.

/// Système de fichiers de la racine. Seul APFS est pris en charge pour un rapprochement automatique
/// (livraison 1) ; tout le reste est `other`.
public enum FSKind: String, Sendable, Equatable {
    case apfs
    case other
}

/// Ce qu'un `stat` a appris d'un fichier à un instant donné.
public struct Observation: Equatable, Sendable {
    public enum Basis: String, Sendable, Equatable {
        /// Photo née avec son observation, ou triplet (identifiant, taille, date) qui a changé.
        case observed
        /// Photo déjà connue avant la 008 : première observation, sans certification rétroactive.
        case baseline
    }

    /// Identifiant de fichier **utilisable** : non nil seulement si APFS, volume connu et un seul lien.
    public let fileNo: UInt64?
    public let volumeUUID: String?
    public let fsKind: FSKind
    public let linkCount: Int
    public let size: Int64
    public let mtimeNs: Int64
    public var observedAt: Double
    public var basis: Basis

    /// `fileNo` est annulé si une condition d'utilisabilité manque : APFS, volume connu, `st_nlink == 1`.
    /// (Les conditions « fichier régulier » et « même appareil que la racine » sont vérifiées par
    /// l'observateur système, qui n'appelle pas ce constructeur avec un identifiant sinon.)
    public init(
        fileNo: UInt64?, volumeUUID: String?, fsKind: FSKind, linkCount: Int,
        size: Int64, mtimeNs: Int64, observedAt: Double, basis: Basis
    ) {
        let usable = fsKind == .apfs && volumeUUID != nil && linkCount == 1
            && (fileNo ?? 0) != 0 && (fileNo ?? 0) <= UInt64(Int64.max)
        self.fileNo = usable ? fileNo : nil
        self.volumeUUID = volumeUUID
        self.fsKind = fsKind
        self.linkCount = linkCount
        self.size = size
        self.mtimeNs = mtimeNs
        self.observedAt = observedAt
        self.basis = basis
    }

    public var isUsable: Bool { fileNo != nil }

    /// Même objet fichier, même taille, même date à la nanoseconde (les deux identifiants utilisables).
    func sameFile(as other: Observation) -> Bool {
        guard let a = fileNo, let b = other.fileNo else { return false }
        return a == b && volumeUUID == other.volumeUUID
    }

    func sameSignals(as other: Observation) -> Bool {
        sameFile(as: other) && size == other.size && mtimeNs == other.mtimeNs
    }
}

/// Un changement d'identité de fichier au même chemin, relevé par un lot de découverte et traité à la
/// fin d'une découverte **complète** seulement (règle R13).
public struct IdentityChange: Equatable, Sendable {
    public var assetID: Int64
    public var path: String
    public var observation: Observation

    public init(assetID: Int64, path: String, observation: Observation) {
        self.assetID = assetID
        self.path = path
        self.observation = observation
    }
}

public struct RelocationEvidence: Codable, Equatable, Sendable {
    public struct Signals: Codable, Equatable, Sendable {
        public var fileID: Bool
        public var size: Bool
        public var mtime: Bool
    }

    public struct Values: Codable, Equatable, Sendable {
        public var fileNo: UInt64
        public var volumeUUID: String
        public var fsKind: String
        public var linkCount: Int
        public var size: Int64
        public var mtimeNs: Int64
    }

    public var v: Int
    public var rule: String
    public var mode: String
    public var signals: Signals
    public var values: Values
    public var basis: String
    public var observedAt: Double
    public var candidates: Int
    /// Livraison 2 : `"confirmed"` pour un rapprochement confirmé ou rattaché par l'utilisateur (absent pour
    /// un rapprochement automatique). Champ **facultatif** : la version du relevé reste 1, un relevé de la
    /// livraison 1 se lit sans changement.
    public var kind: String?
    /// Livraison 2 : ce que la confirmation a **déplacé ou mis de côté** quand le fichier retrouvé portait déjà
    /// des données (de quoi tout restituer en défaisant). Absent quand il n'y avait rien à fusionner.
    public var carry: RelocationCarry?

    public static let currentVersion = 1

    func encoded() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: (try? encoder.encode(self)) ?? Data(), as: UTF8.self)
    }

    /// Lecture tolérante : `nil` pour un relevé illisible ; une version **inconnue** est rendue par
    /// `RelocationEvidenceReading.otherVersion`, jamais comme une erreur.
    public static func read(_ json: String) -> RelocationEvidenceReading {
        guard let data = json.data(using: .utf8) else { return .unreadable }
        struct Header: Decodable { var v: Int }
        guard let header = try? JSONDecoder().decode(Header.self, from: data) else { return .unreadable }
        guard header.v == currentVersion else { return .otherVersion(header.v) }
        guard let evidence = try? JSONDecoder().decode(RelocationEvidence.self, from: data) else { return .unreadable }
        return .evidence(evidence)
    }
}

public enum RelocationEvidenceReading: Equatable, Sendable {
    case evidence(RelocationEvidence)
    case otherVersion(Int)
    case unreadable
}

public enum RelocationUnresolvedReason: String, Sendable, Equatable {
    /// Le départ n'avait aucune observation (photo jamais observée, ou ancienne donnée).
    case noObservation
    /// L'observation du départ n'avait pas d'identifiant utilisable (volume non APFS, lien dur, volume inconnu).
    case unusableObservation
    /// Une décision ou une appartenance est antérieure à l'observation (R12).
    case dataBeforeObservation
    /// Aucune photo présente ne partage l'identité du départ, ou le seul candidat porte déjà des données (R8).
    case noCandidate
    /// Même objet fichier, mais taille ou date différentes : le fichier a été modifié.
    case weakCandidate
    /// Plusieurs candidats, plusieurs départs pour un candidat, ou une autre photo présente partage l'identité.
    case ambiguous
    /// La paire a été refusée (Défaire).
    case vetoed
}

public enum RelocationVerdict: Equatable, Sendable {
    case automatic(candidateID: Int64, evidence: RelocationEvidence)
    case unresolved(RelocationUnresolvedReason)
}

/// Clé d'un refus : le candidat **tel qu'il est** (chemin, taille, date).
public struct RelocationVetoKey: Hashable, Sendable {
    public var libraryID: Int64
    public var path: String
    public var size: Int64
    public var mtimeNs: Int64

    public init(libraryID: Int64, path: String, size: Int64, mtimeNs: Int64) {
        self.libraryID = libraryID
        self.path = path
        self.size = size
        self.mtimeNs = mtimeNs
    }
}

public struct RelocationDeparture: Equatable, Sendable {
    public var photoID: Int64
    public var libraryID: Int64
    public var observation: Observation?
    /// Plus ancienne date parmi les décisions et appartenances de la photo.
    public var earliestDataAt: Double?
    public var vetoes: Set<RelocationVetoKey>

    public init(
        photoID: Int64, libraryID: Int64, observation: Observation?,
        earliestDataAt: Double?, vetoes: Set<RelocationVetoKey> = []
    ) {
        self.photoID = photoID
        self.libraryID = libraryID
        self.observation = observation
        self.earliestDataAt = earliestDataAt
        self.vetoes = vetoes
    }
}

/// Une photo **présente** de la bibliothèque (revue par la découverte) pouvant partager l'identité d'un départ.
public struct RelocationPresent: Equatable, Sendable {
    public var photoID: Int64
    public var libraryID: Int64
    public var path: String
    public var observation: Observation?
    public var hasUserData: Bool

    public init(photoID: Int64, libraryID: Int64, path: String, observation: Observation?, hasUserData: Bool) {
        self.photoID = photoID
        self.libraryID = libraryID
        self.path = path
        self.observation = observation
        self.hasUserData = hasUserData
    }
}

public enum RelocationRules {
    /// Verdict de chaque départ. **Pure et déterministe** : le résultat ne dépend ni de l'ordre des
    /// départs, ni de celui des photos présentes (I9).
    public static func match(
        departures: [RelocationDeparture], present: [RelocationPresent]
    ) -> [Int64: RelocationVerdict] {
        var verdicts: [Int64: RelocationVerdict] = [:]
        var chosen: [Int64: Int64] = [:]          // départ -> candidat retenu avant l'unicité entre départs
        var evidences: [Int64: RelocationEvidence] = [:]

        for departure in departures {
            guard let observation = departure.observation else {
                verdicts[departure.photoID] = .unresolved(.noObservation)
                continue
            }
            guard observation.isUsable else {
                verdicts[departure.photoID] = .unresolved(.unusableObservation)
                continue
            }
            // R12 : toutes les données doivent être postérieures à l'observation.
            guard let earliest = departure.earliestDataAt, earliest >= observation.observedAt else {
                verdicts[departure.photoID] = .unresolved(.dataBeforeObservation)
                continue
            }
            let sharing = present.filter { ($0.observation?.sameFile(as: observation)) == true && $0.photoID != departure.photoID }
            if sharing.isEmpty {
                verdicts[departure.photoID] = .unresolved(.noCandidate)
                continue
            }
            if sharing.count > 1 {
                verdicts[departure.photoID] = .unresolved(.ambiguous)
                continue
            }
            let candidate = sharing[0]
            guard let seen = candidate.observation else {
                verdicts[departure.photoID] = .unresolved(.noCandidate)
                continue
            }
            if candidate.hasUserData || candidate.libraryID != departure.libraryID {
                verdicts[departure.photoID] = .unresolved(.noCandidate)       // R8 : conflit refusé
                continue
            }
            guard seen.size == observation.size, seen.mtimeNs == observation.mtimeNs else {
                verdicts[departure.photoID] = .unresolved(.weakCandidate)
                continue
            }
            let key = RelocationVetoKey(
                libraryID: candidate.libraryID, path: candidate.path, size: seen.size, mtimeNs: seen.mtimeNs
            )
            if departure.vetoes.contains(key) {
                verdicts[departure.photoID] = .unresolved(.vetoed)
                continue
            }
            chosen[departure.photoID] = candidate.photoID
            evidences[departure.photoID] = RelocationEvidence(
                v: RelocationEvidence.currentVersion, rule: "R1", mode: "auto",
                signals: .init(fileID: true, size: true, mtime: true),
                values: .init(
                    fileNo: observation.fileNo ?? 0, volumeUUID: observation.volumeUUID ?? "",
                    fsKind: observation.fsKind.rawValue, linkCount: observation.linkCount,
                    size: observation.size, mtimeNs: observation.mtimeNs
                ),
                basis: observation.basis.rawValue, observedAt: observation.observedAt, candidates: 1
            )
        }

        // I5 : un candidat sert au plus une fois ; deux départs pour un candidat : aucun des deux.
        var users: [Int64: [Int64]] = [:]
        for (departureID, candidateID) in chosen { users[candidateID, default: []].append(departureID) }
        for (departureID, candidateID) in chosen {
            if (users[candidateID] ?? []).count > 1 {
                verdicts[departureID] = .unresolved(.ambiguous)
            } else if let evidence = evidences[departureID] {
                verdicts[departureID] = .automatic(candidateID: candidateID, evidence: evidence)
            }
        }
        return verdicts
    }
}

/// Pourquoi une découverte n'a ni retiré ni rapproché quoi que ce soit.
public enum RelocationSkip: Equatable, Sendable {
    /// Le dossier semble vide ou très différent (heuristique, jamais une garantie).
    case suspectFolder(seen: Int, known: Int)
    /// Un sous-dossier n'a pas pu être lu : la découverte est **incomplète**.
    case unreadableFolders
    /// Un autre volume est monté au même chemin (identité différente de celle enregistrée).
    case volumeChanged(current: String)
}

public struct RelocationSummary: Equatable, Sendable {
    /// Photos retrouvées à un nouvel emplacement (rapprochements automatiques appliqués).
    public var relocated: Int
    /// Photos dont les décisions ou appartenances sont **mises à part** par cette découverte.
    public var setAside: Int
    /// Parmi elles, celles dont un **autre fichier** occupe maintenant le chemin (R13).
    public var replaced: Int
    public var skipped: RelocationSkip?

    public static let none = RelocationSummary(relocated: 0, setAside: 0, replaced: 0, skipped: nil)

    public init(relocated: Int = 0, setAside: Int = 0, replaced: Int = 0, skipped: RelocationSkip? = nil) {
        self.relocated = relocated
        self.setAside = setAside
        self.replaced = replaced
        self.skipped = skipped
    }

    public var isEmpty: Bool { self == .none }
}
