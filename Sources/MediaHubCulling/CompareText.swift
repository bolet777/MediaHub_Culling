import CullingCore
import Foundation

/// Textes de la comparaison de deux photos (slice 010, `contracts/comparaison.md`, section 2). **Pur** : aucun accès
/// à AppKit, testé comme texte (jamais écouté avec VoiceOver). La slice **permet de regarder** ; elle ne juge pas et
/// ne recommande jamais une photo : aucun mot de jugement (FR-019).
enum CompareText {
    static var title: String { L10n.text("CompareText.title") }
    static var backToGrid: String { ViewerText.backToGrid }
    static var activeLabel: String { L10n.text("CompareText.activeLabel") }
    static var inactiveAccessibility: String { L10n.text("CompareText.inactiveAccessibility") }
    static var removedFromList: String { L10n.text("CompareText.removedFromList") }
    static var advanceDisabled: String { L10n.text("CompareText.advanceDisabled") }
    static var advanceDisabledHelp: String { L10n.text("CompareText.advanceDisabledHelp") }

    static var help: String { L10n.text("CompareText.help") }
    static var helpDetail: String { L10n.text("CompareText.helpDetail") }
    static var backHelp: String { L10n.text("CompareText.backHelp") }

    static func markBannerGrid(name: String, unavailable: Bool = false) -> String {
        if unavailable {
            return L10n.text("CompareText.markBannerGrid.unavailable", name)
        }
        return L10n.text("CompareText.markBannerGrid", name)
    }

    static func markBannerViewer(name: String, unavailable: Bool = false) -> String {
        if unavailable {
            return L10n.text("CompareText.markBannerViewer.unavailable", name)
        }
        return L10n.text("CompareText.markBannerViewer", name)
    }

    static var markedUnavailableNote: String { L10n.text("CompareText.markedUnavailableNote") }

    static func budgetRefusal(requested: Int, others: Int, total: Int) -> String {
        let shown = Int((Double(requested) / 1_000_000).rounded(.up))
        let loaded = Int((Double(others) / 1_000_000).rounded(.up))
        let allowed = Int((Double(total) / 1_000_000).rounded(.down))
        return L10n.text(
            "CompareText.budgetRefusal",
            millionsLabel(shown),
            millionsLabel(loaded),
            millionsLabel(allowed)
        )
    }

    private static func millionsLabel(_ value: Int) -> String {
        value <= 1
            ? L10n.text("CompareText.millions.one", value)
            : L10n.text("CompareText.millions.many", L10n.number(value))
    }

    static func paneName(left: Bool) -> String {
        left ? L10n.text("CompareText.paneName.left") : L10n.text("CompareText.paneName.right")
    }

    static func paneAccessibility(
        left: Bool, isActive: Bool, name: String, position: Int?, count: Int, decision: String, indication: String
    ) -> String {
        var parts = [paneName(left: left) + (isActive ? L10n.text("CompareText.paneAccessibility.active") : ", " + inactiveAccessibility)]
        var title = name
        if let position { title = ViewerText.nameAndPosition(name: name, position: position, count: count) }
        parts.append(title)
        parts.append(L10n.text("CompareText.paneAccessibility.decision", decision))
        parts.append(indication)
        return parts.joined(separator: ". ")
    }

    static func backAccessibility(activeName: String) -> String {
        L10n.text("CompareText.backAccessibility", backToGrid, activeName)
    }
}