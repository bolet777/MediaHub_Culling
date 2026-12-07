import Foundation

/// Jeton d'une note lue dans un fichier ou un sidecar. L'absence de ligne
/// `cull_rating` n'est pas un de ces jetons : elle ne prouve pas un effacement.
public enum ExternalRatingToken: Equatable, Sendable {
    case absent
    case stars(Int)
    case zero
    case rejected
    case invalid
    case contradictory
    case unreadable
    case unsupported

    public var code: String {
        switch self {
        case .absent: return "absent"
        case let .stars(value): return "stars:\(value)"
        case .zero: return "zero"
        case .rejected: return "rejected"
        case .invalid: return "invalid"
        case .contradictory: return "contradictory"
        case .unreadable: return "unreadable"
        case .unsupported: return "unsupported"
        }
    }

    public init?(code: String) {
        switch code {
        case "absent": self = .absent
        case "zero": self = .zero
        case "rejected": self = .rejected
        case "invalid": self = .invalid
        case "contradictory": self = .contradictory
        case "unreadable": self = .unreadable
        case "unsupported": self = .unsupported
        default:
            guard code.hasPrefix("stars:"), let value = Int(code.dropFirst(6)), (1 ... 5).contains(value) else { return nil }
            self = .stars(value)
        }
    }

    /// Valeur qu'on peut garder quand la relecture échoue.
    public var isRemembered: Bool {
        switch self {
        case .absent, .unreadable, .unsupported: return false
        case .stars, .zero, .rejected, .invalid, .contradictory: return true
        }
    }
}

/// Ce que la lecture d'une photo a vu. `sidecarToken == nil` : aucun sidecar retenu.
public struct FileRatingRead: Equatable, Sendable {
    public var imageToken: ExternalRatingToken
    public var imageFailed: Bool
    public var sidecarToken: ExternalRatingToken?
    public var sidecarFailed: Bool
    /// Moment de la lecture qui a produit ces jetons. `nil` : inconnu, donc pas une preuve que le fichier actuel a été vu.
    public var readAt: Date?

    public init(
        imageToken: ExternalRatingToken, imageFailed: Bool,
        sidecarToken: ExternalRatingToken?, sidecarFailed: Bool,
        readAt: Date? = nil
    ) {
        self.imageToken = imageToken
        self.imageFailed = imageFailed
        self.sidecarToken = sidecarToken
        self.sidecarFailed = sidecarFailed
        self.readAt = readAt
    }
}

/// Note externe retenue pour l'affichage. `identity` est ce qu'un effacement mémorise.
public struct ExternalNote: Equatable, Sendable {
    public var token: ExternalRatingToken
    public var failed: Bool
    public var source: NoteProvenance
    public var identity: String

    public init(token: ExternalRatingToken, failed: Bool, source: NoteProvenance, identity: String) {
        self.token = token
        self.failed = failed
        self.source = source
        self.identity = identity
    }

    public static let none = ExternalNote(token: .absent, failed: false, source: .none, identity: "absent")

    public var review: ReviewKind? {
        if failed { return .unreadable }
        switch token {
        case .rejected: return .rejected
        case .invalid: return .invalid
        case .contradictory: return .contradictory
        case .unreadable: return .unreadable
        case .unsupported: return .unsupported
        case .absent, .stars, .zero: return nil
        }
    }
}

public enum NoteProvenance: Equatable, Sendable {
    case none
    case culling
    case file
    case sidecar
}

public enum ReviewKind: Equatable, Sendable {
    case rejected
    case invalid
    case contradictory
    case unreadable
    case unsupported
}

/// Note affichée. Un état `review` n'est pas « Sans note ».
public enum DisplayedNote: Equatable, Sendable {
    case stars(Int, provenance: NoteProvenance, differs: Bool, review: ReviewKind?)
    case unrated(provenance: NoteProvenance, differs: Bool, review: ReviewKind?)
    case review(ReviewKind)

    public var reviewKind: ReviewKind? {
        switch self {
        case let .stars(_, _, _, review): return review
        case let .unrated(_, _, review): return review
        case let .review(kind): return kind
        }
    }

    public var starValue: Int? {
        if case let .stars(value, _, _, nil) = self { return value }
        return nil
    }
}

public enum NoteFilterChoice: Equatable, Sendable {
    case unrated
    case atLeast(Int)
    case review

    public func matches(_ note: DisplayedNote) -> Bool {
        switch self {
        case .unrated:
            if case .unrated(_, _, nil) = note { return true }
            return false
        case let .atLeast(minimum):
            guard let stars = note.starValue else { return false }
            return stars >= minimum
        case .review:
            return note.reviewKind != nil
        }
    }
}

public enum NoteFilterCounts: Equatable, Sendable {
    public static func tally(_ notes: [DisplayedNote]) -> (unrated: Int, atLeast: [Int: Int], review: Int) {
        var unrated = 0
        var atLeast: [Int: Int] = [:]
        var review = 0
        for note in notes {
            if NoteFilterChoice.unrated.matches(note) { unrated += 1 }
            if note.reviewKind != nil { review += 1 }
            if let stars = note.starValue {
                for minimum in 1 ... stars {
                    atLeast[minimum, default: 0] += 1
                }
            }
        }
        return (unrated, atLeast, review)
    }
}

public enum ExternalRatingRules {
    /// `xmp:Rating` est la source. Microsoft et ACDSee ne font que la contredire.
    /// `nil` pour un contrôle : le champ est absent, ce n'est pas une contradiction.
    public static func token(xmp: String?, microsoft: String?, acdsee: String?) -> ExternalRatingToken {
        switch parse(xmp) {
        case .missing:
            if controlMeansStars(microsoft) || controlMeansStars(acdsee) { return .contradictory }
            return .absent
        case .invalid:
            return .invalid
        case let .value(number):
            if !agrees(number: number, microsoft: microsoft) || !agrees(number: number, acdsee: acdsee, exact: true) {
                return .contradictory
            }
            switch number {
            case -1: return .rejected
            case 0: return .zero
            case 1 ... 5: return .stars(number)
            default: return .invalid
            }
        }
    }

    /// L'image et le sidecar ne portent pas la même note valide, ou l'un des deux est contradictoire ou illisible.
    /// Deux étoiles égales, même après un changement de taille du fichier, ne sont pas une contradiction.
    public static func sourcesContradict(_ read: FileRatingRead) -> Bool {
        guard let sidecar = read.sidecarToken, sidecar != .absent else { return false }
        if read.imageFailed || read.sidecarFailed { return true }
        switch (read.imageToken, sidecar) {
        case (.contradictory, _), (_, .contradictory), (.invalid, _), (_, .invalid):
            return true
        default:
            return read.imageToken != sidecar
        }
    }

    /// Le sidecar l'emporte s'il contient le champ. Un sidecar illisible ne cède pas la place au fichier.
    public static func external(from read: FileRatingRead) -> ExternalNote {
        if let sidecar = read.sidecarToken {
            if read.sidecarFailed {
                return failed(sidecar, source: .sidecar)
            }
            if sidecar != .absent {
                return plain(sidecar, source: .sidecar)
            }
        }
        if read.imageFailed {
            return failed(read.imageToken, source: .file)
        }
        return plain(read.imageToken, source: read.imageToken == .absent ? .none : .file)
    }

    public static func display(
        stars: PhotoRating?, clearIdentity: String?, external: ExternalNote
    ) -> DisplayedNote {
        let review = external.review
        if let stars {
            let differs = external.identity != "stars:\(stars.value)"
            return .stars(stars.value, provenance: .culling, differs: differs, review: review)
        }
        if let clearIdentity {
            let differs = external.identity != clearIdentity
            let shownReview = differs ? review : nil
            return .unrated(provenance: .culling, differs: differs, review: shownReview)
        }
        switch external.token {
        case let .stars(value) where review == nil:
            return .stars(value, provenance: external.source, differs: false, review: nil)
        case .zero where review == nil:
            return .unrated(provenance: external.source == .none ? .file : external.source, differs: false, review: nil)
        case .absent where review == nil:
            return .unrated(provenance: .none, differs: false, review: nil)
        default:
            if let review { return .review(review) }
            return .unrated(provenance: .none, differs: false, review: nil)
        }
    }

    /// « Sans note » déjà vrai, sans intention locale : ne pas fabriquer un effacement.
    public static func recordsClear(stars: PhotoRating?, clearIdentity: String?, external: ExternalNote) -> Bool {
        if stars != nil || clearIdentity != nil { return true }
        if case .unrated(_, _, nil) = display(stars: nil, clearIdentity: nil, external: external) { return false }
        return true
    }

    private enum Parsed {
        case missing
        case invalid
        case value(Int)
    }

    private static func parse(_ raw: String?) -> Parsed {
        guard let raw else { return .missing }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let number = Int(text) else { return .invalid }
        return .value(number)
    }

    private static func controlMeansStars(_ raw: String?) -> Bool {
        guard let number = Int(raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") else { return false }
        return number != 0
    }

    private static func agrees(number: Int, microsoft: String?, exact: Bool = false) -> Bool {
        if exact { return agrees(number: number, acdsee: microsoft, exact: true) }
        guard let microsoft else { return true }
        guard let value = Int(microsoft.trimmingCharacters(in: .whitespacesAndNewlines)) else { return false }
        // `MicrosoftPhoto:Rating` est un pourcentage. ExifTool 13.36 le nomme RatingPercent :
        // 1, 25, 50, 75, 99 pour 1 à 5 étoiles. Ce n'est pas `xmp:RatingPercent`.
        // Le rejet XMP (−1) n'a pas de pourcentage. Un champ présent ne le représente pas.
        let expected: Int
        switch number {
        case -1: return false
        case 0: expected = 0
        case 1: expected = 1
        case 2: expected = 25
        case 3: expected = 50
        case 4: expected = 75
        case 5: expected = 99
        default: return false
        }
        return value == expected
    }

    /// `acdsee:rating` est un entier sans échelle de rejet propre : il doit égaler `xmp:Rating`.
    /// −1 n'est admis que comme la même valeur que ce champ, pas comme un code ACDSee distinct.
    private static func agrees(number: Int, acdsee: String?, exact: Bool) -> Bool {
        guard exact else { return agrees(number: number, microsoft: acdsee) }
        guard let acdsee else { return true }
        guard let value = Int(acdsee.trimmingCharacters(in: .whitespacesAndNewlines)) else { return false }
        return value == number
    }

    private static func plain(_ token: ExternalRatingToken, source: NoteProvenance) -> ExternalNote {
        ExternalNote(token: token, failed: false, source: source, identity: token.code)
    }

    private static func failed(_ token: ExternalRatingToken, source: NoteProvenance) -> ExternalNote {
        let kept = token.isRemembered ? token : ExternalRatingToken.unreadable
        return ExternalNote(token: kept, failed: true, source: source, identity: "unreadable:\(kept.code)")
    }
}
