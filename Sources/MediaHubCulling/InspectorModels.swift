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

    /// Section « Collections » en mode groupe (« + » de la sélection, sans compteur ni liste) : sélection multiple
    /// seulement (specs/040, C-53, E09). Un couple groupé garde la section d'une photo seule (C-52, E04) : compteur,
    /// collections de la photo et retrait, qui vise ses deux fichiers.
    var usesGroupCollections: Bool { self == .group }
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

/// Ligne unique sous l'aperçu : « JPEG · 10,8 Mo · 17 mars 2024 ». Slice 082 : la date est celle de `src_capture`,
/// jamais celle du fichier, écrite comme dans la chip du filtre de date. Lue sans date : le mois de son dossier
/// `AAAA/MM` (slice 083, « mars 2015, d'après le dossier »), sinon « sans date de prise de vue » ; pas encore lue
/// (`nil`) : rien.
enum PreviewInfoLine {
    static func text(_ file: Photo, capture: CaptureRead?) -> String {
        let head = "\(file.fileExtension.uppercased()) · \(Format.bytes(file.byteSize))"
        switch capture {
        case nil: return head
        case let .dated(day, _): return "\(head) · \(FilterDateText.day(day))"
        case .undated, .unreadable:
            if let month = FolderMonth.of(relativePath: file.relativePath) {
                return "\(head) · \(L10n.text("PreviewInfoLine.folderMonth", FilterDateText.month(month)))"
            }
            return "\(head) · \(L10n.text("PreviewInfoLine.noCaptureDate"))"
        }
    }
}

/// Slice 085 : ligne de coordonnées sous la ligne d'info, lue dans `src_location`, jamais dans le fichier. Rien
/// pour une photo sans position, illisible ou pas encore lue. Un clic ouvre Plans (`mapsURL`).
struct PreviewLocationLine: Equatable {
    let text: String
    let accessibilityLabel: String
    let mapsURL: URL

    init?(_ read: LocationRead?) {
        guard let position = read?.position, let url = Self.mapsURL(position) else { return nil }
        text = Self.text(position)
        accessibilityLabel = L10n.text("PreviewLocation.accessibilityLabel", text)
        mapsURL = url
    }

    /// « 48,85837° N, 2,29448° E » : valeur absolue, cinq décimales, séparateur de la langue de l'app.
    static func text(_ position: GPSPosition) -> String {
        let north = position.latitude >= 0, east = position.longitude >= 0
        return L10n.text(
            "PreviewLocation.coordinates",
            degrees(position.latitude), north ? L10n.text("PreviewLocation.north") : L10n.text("PreviewLocation.south"),
            degrees(position.longitude), east ? L10n.text("PreviewLocation.east") : L10n.text("PreviewLocation.west")
        )
    }

    /// `maps://?ll=48.85837,2.29448&q=48.85837,2.29448` : nombres POSIX (point décimal, signe `-`), quelle que soit
    /// la langue ; le repère porte les coordonnées, jamais le nom du fichier (Q-A).
    static func mapsURL(_ position: GPSPosition) -> URL? {
        let pair = [posix(position.latitude), posix(position.longitude)].joined(separator: ",")
        var components = URLComponents()
        components.scheme = "maps"
        components.host = ""
        components.queryItems = [URLQueryItem(name: "ll", value: pair), URLQueryItem(name: "q", value: pair)]
        return components.url
    }

    private static func degrees(_ value: Double) -> String {
        abs(value).formatted(.number.precision(.fractionLength(5)).grouping(.never).locale(AppLocale.formatting))
    }

    private static func posix(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(5)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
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
