import CoreGraphics
import CullingCore

/// Dépliage de l'inspecteur. Mémoire d'affichage : pas une propriété de la photo, pas une table.
struct EtatDepliage: Equatable {
    var technicalOpen = false
    var keywordsOpen = false
    var collectionsOpen = false
    var peopleOpen = false
    /// Reste à sa valeur quand `technicalOpen` redevient faux.
    var calculationDetailsOpen = false
    /// Détail des deux fichiers d'un couple (« 2 fichiers »). Conservé à travers un changement de photo.
    var fileDetailsOpen = false
}

/// Pastilles qui tiennent sur une ligne, et le nombre masqué derrière « +N ».
struct ResumeMotsCles: Equatable {
    var visibleCount: Int
    var hiddenCount: Int

    /// `widths` est dans l'ordre déjà affiché. Un seul mot-clé reste visible, même s'il dépasse.
    /// S'il y en a plusieurs, on garde le plus long préfixe qui laisse « +N » dans le créneau.
    /// Au moins une pastille dès que le total est au moins 1.
    static func fit(
        widths: [CGFloat], slot: CGFloat, spacing: CGFloat, overflowWidth: (Int) -> CGFloat
    ) -> ResumeMotsCles {
        let total = widths.count
        guard total > 0 else { return ResumeMotsCles(visibleCount: 0, hiddenCount: 0) }
        if total == 1 { return ResumeMotsCles(visibleCount: 1, hiddenCount: 0) }
        var best = 1
        for visible in 1...total {
            let hidden = total - visible
            var width = widths.prefix(visible).reduce(0, +)
            if visible > 1 { width += spacing * CGFloat(visible - 1) }
            if hidden > 0 { width += spacing + overflowWidth(hidden) }
            if width <= slot + 0.5 {
                best = visible
            } else {
                break
            }
        }
        return ResumeMotsCles(visibleCount: best, hiddenCount: total - best)
    }
}

struct CompteurCollections: Equatable {
    var count: Int

    init(manualMemberships: Int) {
        count = max(0, manualMemberships)
    }
}

struct CompteurPersonnes: Equatable {
    var count: Int

    init(namedCount: Int) {
        count = max(0, namedCount)
    }
}

/// Phrase courte déjà existante, admise sur une ligne fermée. Les trois vides réussis n'y entrent pas.
struct StatutLecture: Equatable {
    var text: String

    init?(closedHeader text: String) {
        let refused = ["Aucun mot-clé", "Dans aucune collection.", "Aucune personne inscrite"]
        guard !text.isEmpty, !refused.contains(text) else { return nil }
        self.text = text
    }
}

struct MarqueAvertissement: Equatable {
    var visible: Bool

    static func make(
        showingSummary: Bool, notices: Int, anomalies: Int = 0, unnamedFaces: Int = 0, invalidRegions: Int = 0
    ) -> MarqueAvertissement {
        let hasSignal = notices > 0 || anomalies > 0 || unnamedFaces > 0 || invalidRegions > 0
        return MarqueAvertissement(visible: showingSummary && hasSignal)
    }
}

enum KeywordHeaderKind: Equatable {
    case pills
    case empty
    case status
}

enum PeopleHeaderKind: Equatable {
    case count(CompteurPersonnes)
    case status
}

enum InspectorHeaderRules {
    static func keywords(state: KeywordReadingState, incomplete: Bool, count: Int) -> KeywordHeaderKind {
        if count > 0 { return .pills }
        if state == .noKeyword, !incomplete { return .empty }
        return .status
    }

    static func people(state: PeopleReadingState, namedCount: Int, incomplete: Bool) -> PeopleHeaderKind {
        switch state {
        case .withPeople:
            return .count(CompteurPersonnes(namedCount: namedCount))
        case .noPerson where !incomplete:
            return .count(CompteurPersonnes(namedCount: 0))
        default:
            return .status
        }
    }
}
