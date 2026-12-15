import Foundation

/// `digiKam:PickLabel` dans l'XMP intégré. L'absence n'est pas la valeur `0`.
/// Une valeur hors `0`…`3` est `invalid` et ne devient pas une décision.
public enum PickFileLabel: String, Equatable, Sendable, Codable {
    case absent
    case none
    case reject
    case review
    case keep
    case invalid

    public var code: String {
        switch self {
        case .absent: return "absent"
        case .none: return "0"
        case .reject: return "1"
        case .review: return "2"
        case .keep: return "3"
        case .invalid: return "invalid"
        }
    }

    public init(code: String) {
        switch code {
        case "absent": self = .absent
        case "0": self = .none
        case "1": self = .reject
        case "2": self = .review
        case "3": self = .keep
        default: self = .invalid
        }
    }

    /// Décision portée par une valeur explicite. `nil` pour `0`. L'absence et l'invalide n'en ont pas.
    public var decision: PhotoDecision? {
        switch self {
        case .reject: return .reject
        case .review: return .maybe
        case .keep: return .keep
        case .none, .absent, .invalid: return nil
        }
    }

    public var isExplicitDecision: Bool {
        switch self {
        case .none, .reject, .review, .keep: return true
        case .absent, .invalid: return false
        }
    }

    /// Valeur écrite pour une décision de Culling. « Sans décision » est `0`, jamais l'absence du champ.
    public static func written(for decision: PhotoDecision?) -> PickFileLabel {
        switch decision {
        case nil: return .none
        case .reject?: return .reject
        case .maybe?: return .review
        case .keep?: return .keep
        }
    }

    public static func parsed(_ text: String) -> PickFileLabel {
        switch text.trimmingCharacters(in: .whitespacesAndNewlines) {
        case "0": return .none
        case "1": return .reject
        case "2": return .review
        case "3": return .keep
        default: return .invalid
        }
    }
}

/// Dernier couple connu où le fichier et Culling disaient la même chose.
public struct PickBaseline: Equatable, Sendable {
    public var label: PickFileLabel
    public var decision: PhotoDecision?

    public init(label: PickFileLabel, decision: PhotoDecision?) {
        self.label = label
        self.decision = decision
    }
}

/// Ce que la lecture a obtenu, sans encore décider qui l'emporte.
public enum PickReadKind: Equatable, Sendable {
    case label(PickFileLabel)
    /// Octets illisibles ou paquet XMP non exploitable.
    case unreadable
    /// Extension ou structure hors de cette tranche. Aucun octet de métadonnée n'est exigé.
    case unsupported
}

public enum PickWriteGate: Equatable, Sendable {
    /// Écrire l'étiquette sur les octets qui correspondent encore à l'identité attendue.
    case write
    /// Le fichier porte déjà l'étiquette demandée. Ne pas le rouvrir en écriture.
    case already
    /// Les deux côtés ont divergé. Ne rien écrire.
    case conflict
    /// Le fichier a changé, sans étiquette divergente à montrer. Ne rien écrire.
    case externalChange
    case unreadable
}

public enum PickRelation: String, Equatable, Sendable {
    case synced
    /// Décision locale conservée, champ absent : l'enregistrement dans l'image est proposé.
    case offerWrite
    case conflict
    case invalid
    case unsupported
    case unreadable
    /// La décision locale a changé depuis le dernier couple synchronisé. Le fichier, non.
    case needsWrite
    case writeFailed
}

public enum PickReconcile: Equatable, Sendable {
    /// `setLocal` met la décision du catalogue à `decision` (`nil` retire la ligne).
    case align(decision: PhotoDecision?, setLocal: Bool, baseline: PickBaseline, relation: PickRelation)
    /// La décision locale et le couple synchronisé restent. Le fichier observé est quand même noté.
    case hold(PickRelation)

    /// Un échec d'écriture reste affiché tant que la lecture ne change pas la décision.
    public var replacesFailure: Bool {
        switch self {
        case let .align(_, setLocal, _, _): return setLocal
        case .hold(.conflict): return true
        case .hold: return false
        }
    }
}

/// Règles pures. Un champ absent n'efface pas une décision. Aucun conflit n'est tranché.
public enum PickSyncRules {
    public static func reconcile(
        local: PhotoDecision?, file: PickReadKind, baseline: PickBaseline?
    ) -> PickReconcile {
        switch file {
        case .unsupported:
            return .hold(.unsupported)
        case .unreadable:
            return .hold(.unreadable)
        case let .label(label):
            return reconcile(local: local, label: label, baseline: baseline)
        }
    }

    private static func reconcile(
        local: PhotoDecision?, label: PickFileLabel, baseline: PickBaseline?
    ) -> PickReconcile {
        guard let baseline else { return first(local: local, label: label) }
        let fileChanged = baseline.label != label
        let localChanged = baseline.decision != local
        if !fileChanged && !localChanged {
            return .align(
                decision: local, setLocal: false, baseline: baseline, relation: .synced
            )
        }
        if fileChanged && !localChanged {
            return fileMoved(local: local, label: label)
        }
        if !fileChanged && localChanged {
            return .hold(.needsWrite)
        }
        if label.isExplicitDecision && label.decision == local {
            return .align(
                decision: local, setLocal: false,
                baseline: PickBaseline(label: label, decision: local), relation: .synced
            )
        }
        if label == .absent {
            return .hold(.offerWrite)
        }
        if label == .invalid {
            return .hold(.invalid)
        }
        return .hold(.conflict)
    }

    /// Jamais synchronisé. L'absence ne retire pas une décision déjà posée dans Culling.
    private static func first(local: PhotoDecision?, label: PickFileLabel) -> PickReconcile {
        switch label {
        case .absent:
            let relation: PickRelation = local == nil ? .synced : .offerWrite
            return .align(
                decision: local, setLocal: false,
                baseline: PickBaseline(label: .absent, decision: local), relation: relation
            )
        case .invalid:
            return .hold(.invalid)
        case .none, .reject, .review, .keep:
            let fileDecision = label.decision
            if local == nil || local == fileDecision {
                return .align(
                    decision: fileDecision, setLocal: local != fileDecision,
                    baseline: PickBaseline(label: label, decision: fileDecision), relation: .synced
                )
            }
            return .hold(.conflict)
        }
    }

    /// Une écriture automatique n'a pas le droit d'écraser une modification externe.
    /// `force` est le geste explicite (« Enregistrer », « Réessayer », « Garder Culling »).
    /// `ownWrite` est le fichier que cette même file vient d'écrire : la décision suivante peut le réécrire.
    public static func writeGate(
        local: PhotoDecision?, file: PickReadKind, baseline: PickBaseline?,
        identityMatches: Bool, ownWrite: Bool, force: Bool
    ) -> PickWriteGate {
        if force { return .write }
        switch file {
        case .unreadable, .unsupported:
            return identityMatches || ownWrite ? .unreadable : .externalChange
        case let .label(label):
            let wanted = PickFileLabel.written(for: local)
            guard identityMatches || ownWrite else {
                if label == .invalid { return .conflict }
                if label.isExplicitDecision, label != wanted, label != baseline?.label { return .conflict }
                return .externalChange
            }
            if label == wanted { return .already }
            if ownWrite { return .write }
            if label == .invalid { return .conflict }
            if label == .absent || label == baseline?.label { return .write }
            if baseline == nil, !label.isExplicitDecision { return .write }
            return .conflict
        }
    }

    /// Seul le fichier a bougé depuis le couple synchronisé.
    private static func fileMoved(local: PhotoDecision?, label: PickFileLabel) -> PickReconcile {
        switch label {
        case .absent:
            return .hold(.offerWrite)
        case .invalid:
            return .hold(.invalid)
        case .none, .reject, .review, .keep:
            let fileDecision = label.decision
            return .align(
                decision: fileDecision, setLocal: local != fileDecision,
                baseline: PickBaseline(label: label, decision: fileDecision), relation: .synced
            )
        }
    }
}

/// Ligne légère du catalogue, pour choisir quoi ouvrir sans relire les fichiers inchangés.
public struct PickAssetRow: Equatable, Sendable {
    public var id: Int64
    public var ext: String
    public var size: Int64
    public var mtime: Double
    public var state: PhotoState
    public var relativePath: String
    public var hasSync: Bool
    public var observedSize: Int64?
    public var observedMtime: Double?
    public var relation: PickRelation?

    public init(
        id: Int64, ext: String, size: Int64, mtime: Double, state: PhotoState, relativePath: String,
        hasSync: Bool, observedSize: Int64?, observedMtime: Double?, relation: PickRelation?
    ) {
        self.id = id
        self.ext = ext
        self.size = size
        self.mtime = mtime
        self.state = state
        self.relativePath = relativePath
        self.hasSync = hasSync
        self.observedSize = observedSize
        self.observedMtime = observedMtime
        self.relation = relation
    }
}

public struct PickWorkItem: Equatable, Sendable {
    public enum Action: Equatable, Sendable {
        case readMetadata
        case markUnsupported
    }

    public var id: Int64
    public var relativePath: String
    public var action: Action
    public var size: Int64
    public var mtime: Double

    public init(id: Int64, relativePath: String, action: Action, size: Int64, mtime: Double) {
        self.id = id
        self.relativePath = relativePath
        self.action = action
        self.size = size
        self.mtime = mtime
    }
}

/// Extensions dont cette tranche lit et écrit le champ intégré. Pas de fichier `.xmp`.
public enum PickFormats {
    public static func isWritable(_ ext: String) -> Bool {
        let name = ext.lowercased()
        return name == "jpg" || name == "jpeg"
    }
}

/// Parcours du catalogue, pas des fichiers. `metadataReads` est le nombre d'ouvertures prévues.
public struct PickPlan: Equatable, Sendable {
    public var items: [PickWorkItem]
    public var considered: Int
    public var skippedUnchanged: Int
    public var metadataReads: Int
    public var unsupportedMarks: Int

    public static func make(rows: [PickAssetRow], force: Bool, visible: [Int64]) -> PickPlan {
        var items: [PickWorkItem] = []
        items.reserveCapacity(rows.count / 8)
        var skipped = 0
        for row in rows {
            guard row.state != .unavailable else {
                skipped += 1
                continue
            }
            if PickFormats.isWritable(row.ext) {
                let changed = !row.hasSync
                    || row.observedSize != row.size
                    || row.observedMtime != row.mtime
                if force || changed {
                    items.append(PickWorkItem(
                        id: row.id, relativePath: row.relativePath, action: .readMetadata,
                        size: row.size, mtime: row.mtime
                    ))
                } else {
                    skipped += 1
                }
            } else if !row.hasSync {
                items.append(PickWorkItem(
                    id: row.id, relativePath: row.relativePath, action: .markUnsupported,
                    size: row.size, mtime: row.mtime
                ))
            } else {
                skipped += 1
            }
        }
        let order = Dictionary(uniqueKeysWithValues: visible.enumerated().map { ($0.element, $0.offset) })
        items.sort { left, right in
            let leftRank = order[left.id] ?? Int.max
            let rightRank = order[right.id] ?? Int.max
            if leftRank != rightRank { return leftRank < rightRank }
            return left.id < right.id
        }
        let reads = items.reduce(into: 0) { if $1.action == .readMetadata { $0 += 1 } }
        let marks = items.count - reads
        return PickPlan(
            items: items, considered: rows.count, skippedUnchanged: skipped,
            metadataReads: reads, unsupportedMarks: marks
        )
    }
}

public struct PickSyncStats: Equatable, Sendable {
    public var considered: Int
    public var skippedUnchanged: Int
    public var filesOpened: Int
    public var headerBytes: Int
    public var applied: Int
    public var stale: Int
    public var cancelled: Bool

    public init(
        considered: Int = 0, skippedUnchanged: Int = 0, filesOpened: Int = 0, headerBytes: Int = 0,
        applied: Int = 0, stale: Int = 0, cancelled: Bool = false
    ) {
        self.considered = considered
        self.skippedUnchanged = skippedUnchanged
        self.filesOpened = filesOpened
        self.headerBytes = headerBytes
        self.applied = applied
        self.stale = stale
        self.cancelled = cancelled
    }
}
