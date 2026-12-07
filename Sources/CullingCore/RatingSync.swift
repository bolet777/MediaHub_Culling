import Foundation

/// Dernier accord entre la note de Culling et celle du fichier.
/// Un accord absent signifie qu'ils ne se sont pas encore rejoints.
public struct RatingSyncState: Equatable, Sendable {
    public var agreed: Bool
    public var agreedCode: String?
    public var agreedStars: Int?
    public var agreedClear: Bool
    /// Note du fichier au moment où la note locale a divergé, avant tout accord.
    /// `nil` : cette note n'a pas encore été vue.
    public var pendingFileCode: String?
    public var relation: RatingRelation
    public var observedCode: String?

    public init(
        agreed: Bool, agreedCode: String?, agreedStars: Int?, agreedClear: Bool,
        pendingFileCode: String?, relation: RatingRelation, observedCode: String?
    ) {
        self.agreed = agreed
        self.agreedCode = agreedCode
        self.agreedStars = agreedStars
        self.agreedClear = agreedClear
        self.pendingFileCode = pendingFileCode
        self.relation = relation
        self.observedCode = observedCode
    }
}

public enum RatingRelation: String, Equatable, Sendable {
    case synced
    case needsWrite
    case conflict
    case unreadable
    case unsupported
}

/// Ce que la relecture doit faire. `keep` ne touche pas la note locale.
public enum RatingLocalUpdate: Equatable, Sendable {
    case keep
    case stars(Int)
    case drop
}

public struct RatingSyncDecision: Equatable, Sendable {
    public var relation: RatingRelation
    public var localUpdate: RatingLocalUpdate
    public var agreed: Bool
    public var agreedCode: String?
    public var agreedStars: Int?
    public var agreedClear: Bool
    public var pendingFileCode: String?
    public var observedCode: String

    public init(
        relation: RatingRelation, localUpdate: RatingLocalUpdate, agreed: Bool,
        agreedCode: String?, agreedStars: Int?, agreedClear: Bool,
        pendingFileCode: String?, observedCode: String
    ) {
        self.relation = relation
        self.localUpdate = localUpdate
        self.agreed = agreed
        self.agreedCode = agreedCode
        self.agreedStars = agreedStars
        self.agreedClear = agreedClear
        self.pendingFileCode = pendingFileCode
        self.observedCode = observedCode
    }
}

/// Règles pures. Une note locale en attente et une note de fichier qui a bougé
/// restent toutes les deux. Seul un fichier qui change pendant que la note locale
/// est encore l'accord précédent est repris.
public enum RatingSyncRules {
    public static func reconcile(
        localStars: Int?, localClear: Bool, external: ExternalNote, state: RatingSyncState?,
        previousFileCode: String? = nil
    ) -> RatingSyncDecision {
        let stars = (1 ... 5).contains(localStars ?? 0) ? localStars : nil
        let clear = stars == nil && localClear
        if let blocked = blockedRelation(external) {
            return hold(blocked, external: external, state: state)
        }
        let fileCode = external.token.code
        guard let state else {
            if let previous = previousFileCode, comparable(previous), previous != fileCode {
                let untouched = stars == nil && !clear
                if untouched || same(stars: stars, clear: clear, fileCode: previous) {
                    return adopt(fileCode: fileCode, external: external)
                }
                return RatingSyncDecision(
                    relation: .conflict, localUpdate: .keep, agreed: false, agreedCode: nil,
                    agreedStars: nil, agreedClear: false, pendingFileCode: previous, observedCode: fileCode
                )
            }
            return first(stars: stars, clear: clear, fileCode: fileCode, external: external)
        }
        if state.agreed {
            return agreed(
                stars: stars, clear: clear, fileCode: fileCode, external: external, state: state
            )
        }
        return pending(
            stars: stars, clear: clear, fileCode: fileCode, external: external, state: state
        )
    }

    public static func sentence(localStars: Int?, file: ExternalRatingToken) -> String {
        "Conflit de note : Culling a « \(label(localStars)) » en attente, le fichier a « \(label(file)) ». Aucune des deux n'a été écrasée."
    }

    private static func label(_ stars: Int?) -> String {
        switch stars {
        case nil: return "Sans note"
        case 1?: return "1 étoile"
        default: return "\(stars!) étoiles"
        }
    }

    private static func label(_ token: ExternalRatingToken) -> String {
        switch token {
        case let .stars(value): return label(value)
        case .absent, .zero: return "Sans note"
        default: return "une valeur illisible"
        }
    }

    private static func blockedRelation(_ external: ExternalNote) -> RatingRelation? {
        if external.failed { return .unreadable }
        switch external.token {
        case .unreadable: return .unreadable
        case .unsupported: return .unsupported
        case .invalid, .contradictory, .rejected: return .unreadable
        case .absent, .zero, .stars: return nil
        }
    }

    private static func hold(
        _ relation: RatingRelation, external: ExternalNote, state: RatingSyncState?
    ) -> RatingSyncDecision {
        RatingSyncDecision(
            relation: relation, localUpdate: .keep,
            agreed: state?.agreed ?? false, agreedCode: state?.agreedCode,
            agreedStars: state?.agreedStars, agreedClear: state?.agreedClear ?? false,
            pendingFileCode: state?.pendingFileCode, observedCode: external.identity
        )
    }

    private static func first(
        stars: Int?, clear: Bool, fileCode: String, external: ExternalNote
    ) -> RatingSyncDecision {
        if stars == nil, !clear {
            return agree(fileCode: fileCode, external: external, localUpdate: .keep)
        }
        if same(stars: stars, clear: clear, fileCode: fileCode) {
            return agree(fileCode: fileCode, external: external, localUpdate: .keep, clear: clear, stars: stars)
        }
        return RatingSyncDecision(
            relation: .needsWrite, localUpdate: .keep, agreed: false, agreedCode: nil,
            agreedStars: nil, agreedClear: false, pendingFileCode: fileCode, observedCode: fileCode
        )
    }

    private static func agreed(
        stars: Int?, clear: Bool, fileCode: String, external: ExternalNote, state: RatingSyncState
    ) -> RatingSyncDecision {
        let localChanged = state.agreedStars != stars || state.agreedClear != clear
        let fileChanged = state.agreedCode != fileCode
        if same(stars: stars, clear: clear, fileCode: fileCode) {
            return agree(fileCode: fileCode, external: external, localUpdate: .keep, clear: clear, stars: stars)
        }
        if !localChanged, !fileChanged {
            return agree(fileCode: fileCode, external: external, localUpdate: .keep, clear: clear, stars: stars)
        }
        if fileChanged, !localChanged {
            return adopt(fileCode: fileCode, external: external)
        }
        if !fileChanged, localChanged {
            return RatingSyncDecision(
                relation: .needsWrite, localUpdate: .keep, agreed: true,
                agreedCode: state.agreedCode, agreedStars: state.agreedStars,
                agreedClear: state.agreedClear, pendingFileCode: nil, observedCode: fileCode
            )
        }
        return RatingSyncDecision(
            relation: .conflict, localUpdate: .keep, agreed: true,
            agreedCode: state.agreedCode, agreedStars: state.agreedStars,
            agreedClear: state.agreedClear, pendingFileCode: nil, observedCode: fileCode
        )
    }

    private static func pending(
        stars: Int?, clear: Bool, fileCode: String, external: ExternalNote, state: RatingSyncState
    ) -> RatingSyncDecision {
        if stars == nil, !clear {
            return agree(fileCode: fileCode, external: external, localUpdate: .keep)
        }
        if same(stars: stars, clear: clear, fileCode: fileCode) {
            return agree(fileCode: fileCode, external: external, localUpdate: .keep, clear: clear, stars: stars)
        }
        if state.pendingFileCode == nil || state.pendingFileCode == fileCode {
            return RatingSyncDecision(
                relation: .needsWrite, localUpdate: .keep, agreed: false, agreedCode: nil,
                agreedStars: nil, agreedClear: false, pendingFileCode: fileCode, observedCode: fileCode
            )
        }
        return RatingSyncDecision(
            relation: .conflict, localUpdate: .keep, agreed: false, agreedCode: nil,
            agreedStars: nil, agreedClear: false, pendingFileCode: state.pendingFileCode,
            observedCode: fileCode
        )
    }

    /// Une restauration remet des octets. Elle ne remplace pas la note locale par celle du fichier remis.
    public static func keepingLocalNote(
        localStars: Int?, localClear: Bool, fileCode: String, proposed: RatingSyncDecision
    ) -> RatingSyncDecision {
        guard proposed.localUpdate != .keep else { return proposed }
        let stars = (1 ... 5).contains(localStars ?? 0) ? localStars : nil
        let clear = stars == nil && localClear
        let matches = same(stars: stars, clear: clear, fileCode: fileCode)
        if matches {
            return RatingSyncDecision(
                relation: .synced, localUpdate: .keep, agreed: true, agreedCode: fileCode,
                agreedStars: stars, agreedClear: clear, pendingFileCode: nil, observedCode: fileCode
            )
        }
        return RatingSyncDecision(
            relation: .needsWrite, localUpdate: .keep, agreed: false, agreedCode: nil,
            agreedStars: nil, agreedClear: false, pendingFileCode: fileCode, observedCode: fileCode
        )
    }

    private static func comparable(_ code: String) -> Bool {
        if code == "absent" || code == "zero" { return true }
        guard code.hasPrefix("stars:"), let value = Int(code.dropFirst(6)) else { return false }
        return (1 ... 5).contains(value)
    }

    private static func same(stars: Int?, clear: Bool, fileCode: String) -> Bool {
        if let stars { return fileCode == "stars:\(stars)" }
        if clear { return fileCode == "absent" || fileCode == "zero" }
        return false
    }

    private static func adopt(fileCode: String, external: ExternalNote) -> RatingSyncDecision {
        switch external.token {
        case let .stars(value):
            return agree(fileCode: fileCode, external: external, localUpdate: .stars(value), stars: value)
        case .absent, .zero:
            return agree(fileCode: fileCode, external: external, localUpdate: .drop)
        default:
            return hold(.unreadable, external: external, state: nil)
        }
    }

    private static func agree(
        fileCode: String, external: ExternalNote, localUpdate: RatingLocalUpdate,
        clear: Bool = false, stars: Int? = nil
    ) -> RatingSyncDecision {
        let agreedStars: Int?
        let agreedClear: Bool
        switch localUpdate {
        case let .stars(value):
            agreedStars = value
            agreedClear = false
        case .drop:
            agreedStars = nil
            agreedClear = false
        case .keep:
            agreedStars = stars
            agreedClear = clear
        }
        return RatingSyncDecision(
            relation: .synced, localUpdate: localUpdate, agreed: true, agreedCode: fileCode,
            agreedStars: agreedStars, agreedClear: agreedClear, pendingFileCode: nil,
            observedCode: external.token.code
        )
    }
}
