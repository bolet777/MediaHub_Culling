import CullingCore
import CullingMedia
import Foundation

// Valeurs de présentation de l'inspecteur (specs/040, data-model.md). Elles sont dérivées d'états que `AppModel`
// publie déjà : aucun accès au catalogue ni au disque, aucune cible d'action (`actionTargetPhotoIDs()` reste la
// seule source) et aucune donnée persistante.

/// Ce que l'inspecteur montre : une photo, un couple groupé, un membre séparé ou un groupe de prises de vue.
enum InspectorContext: Equatable {
    case single, couple, separatedMember, group

    /// `selectionCount` : prises de vue sélectionnées. `isCoupleEntry` : l'entrée principale est un couple groupé.
    /// `linkedSeparated` : la photo est un membre d'un couple dont les deux fichiers sont liés mais séparés.
    static func resolve(selectionCount: Int, isCoupleEntry: Bool, linkedSeparated: Bool) -> InspectorContext {
        if selectionCount >= 2 { return .group }
        if isCoupleEntry { return .couple }
        return linkedSeparated ? .separatedMember : .single
    }

    /// Un couple groupé a deux fichiers cibles et suit les règles de groupe pour la décision et la note.
    func usesGroupRules(targetCount: Int) -> Bool { targetCount >= 2 }
}

/// Décision affichée : un bouton n'est actif que si toutes les décisions de la cible sont identiques.
struct CompactDecisionState: Equatable {
    var active: PhotoDecision?
    var clearEnabled: Bool
    /// Seulement si les décisions diffèrent (« Décisions variées : conservées 1 · sans décision 1 »).
    var variedSummary: String?
    var accessibleValue: String

    static var title: String { L10n.text("CompactDecisionState.title") }
    static var clearLabel: String { L10n.text("CompactDecisionState.clearLabel") }

    /// Une prise (couple JPEG + DNG) sélectionnée seule : si ses deux fichiers n'ont pas la même décision,
    /// le bouton de la décision de la prise elle-même (celle du badge de la vignette) reste actif, et la ligne
    /// « Décisions variées » signale l'écart. Une sélection de plusieurs entrées garde la règle de groupe.
    static func make(
        ids: [Int64], decisions: [Int64: PhotoDecision], coupleIdentity: Int64?
    ) -> CompactDecisionState {
        var state = make(ids: ids, decisions: decisions)
        if state.active == nil, let identity = coupleIdentity, ids.contains(identity),
           let own = decisions[identity] {
            state.active = own
        }
        return state
    }

    static func make(ids: [Int64], decisions: [Int64: PhotoDecision]) -> CompactDecisionState {
        let summary = GroupDecisionSummary.make(ids: ids, decisions: decisions)
        if summary.total > 0, summary.isUniform, let uniform = summary.uniformDecision {
            return CompactDecisionState(
                active: uniform, clearEnabled: uniform != nil, variedSummary: nil,
                accessibleValue: DecisionPanel.stateText(uniform)
            )
        }
        return CompactDecisionState(
            active: nil, clearEnabled: summary.total > 0 && summary.undecided < summary.total,
            variedSummary: summary.total > 0 ? GroupActionText.groupState(summary) : nil,
            accessibleValue: L10n.text("CompactDecisionState.decisionsVariees")
        )
    }
}

/// Sélecteur JPEG | DNG d'un couple groupé. Il ne désigne jamais une cible d'écriture.
struct MemberPickerState: Equatable {
    enum Member: Equatable { case jpeg, dng }

    var visible: Bool
    var consulted: Member
    var jpegAvailable: Bool
    var dngAvailable: Bool

    var accessibleValue: String {
        consulted == .dng ? CoreModelL10n.capturePair(.consultedDNG) : CoreModelL10n.capturePair(.consultedJPEG)
    }
}

/// Date de prise de vue de la photo montrée, lue dans le fichier (EXIF), jamais stockée.
enum CaptureDateState: Equatable {
    /// Lecture en cours : aucune date n'est écrite plutôt qu'une date provisoire.
    case pending
    case instant(CaptureInstant)
    /// Pas de date EXIF lisible : la date du fichier est montrée, signalée comme telle.
    case absent
}

/// Ligne unique sous l'aperçu : « JPEG · 10,8 Mo · 7 déc. 2026 ». La date est celle de la prise de vue ;
/// sans elle, « modifié le 7 déc. 2026 » (date du fichier).
enum PreviewInfoLine {
    static func text(_ file: Photo, capture: CaptureDateState) -> String {
        let head = "\(file.fileExtension.uppercased()) · \(Format.bytes(file.byteSize))"
        switch capture {
        case .pending: return head
        case let .instant(instant): return "\(head) · \(date(instant))"
        case .absent: return "\(head) · \(L10n.text("PreviewInfoLine.modifiedOn", date(file.modifiedAt)))"
        }
    }

    static func date(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year().locale(AppLocale.formatting))
    }

    /// Un instant sans fuseau garde sa date civile (lue en UTC) ; un instant avec fuseau suit l'heure locale.
    static func date(_ instant: CaptureInstant) -> String {
        let style = Date.FormatStyle.dateTime.day().month(.abbreviated).year().locale(AppLocale.formatting)
        switch instant.kind {
        case let .naive(milliseconds):
            var utc = style
            utc.timeZone = TimeZone(identifier: "UTC")!
            return Date(timeIntervalSince1970: Double(milliseconds) / 1_000).formatted(utc)
        case let .absolute(milliseconds):
            return Date(timeIntervalSince1970: Double(milliseconds) / 1_000).formatted(style)
        }
    }
}

/// En-tête : titre, repère de couple, détail des fichiers et actions secondaires.
struct InspectorHeaderModel: Equatable {
    struct FileDetail: Equatable {
        var name: String
        var format: String
        var size: String
        var availability: String?

        var line: String {
            [name, format, size, availability].compactMap { $0 }.joined(separator: " · ")
        }
    }

    enum MenuAction: Hashable {
        case showSeparately, regroup

        var title: String {
            switch self {
            case .showSeparately: return CoreModelL10n.capturePair(.separate)
            case .regroup: return CoreModelL10n.capturePair(.regroup)
            }
        }
    }

    var title: String
    var badge: String?
    var filesLabel: String?
    var subtitle: String?
    var availabilityMessage: String?
    var fileDetails: [FileDetail]
    /// Vide : le menu n'est pas affiché (FR-034).
    var menuActions: [MenuAction]

    var menuLabel: String { menuActions.isEmpty ? L10n.text("InspectorHeaderModel.actionsFichier") : L10n.text("InspectorHeaderModel.actionsCouple") }

    /// « présent » n'est jamais écrit : seuls les états qui demandent d'y regarder le sont.
    static func availability(_ state: PhotoState) -> String? {
        switch state {
        case .present: return nil
        case .unreadable: return L10n.text("InspectorHeaderModel.illisible")
        case .unavailable: return L10n.text("InspectorHeaderModel.indisponible")
        }
    }

    static func detail(of file: Photo) -> FileDetail {
        FileDetail(
            name: file.fileName, format: file.fileExtension.uppercased(), size: Format.bytes(file.byteSize),
            availability: availability(file.state)
        )
    }
}
