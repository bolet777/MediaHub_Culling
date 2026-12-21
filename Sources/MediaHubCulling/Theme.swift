import AppKit
import CullingCore
import SwiftUI

/// Palette sombre à accents cuivre et pêche, d'après `Maquette/maquette2.png`.
enum Theme {
    static let background = Color(hex: 0x1C1715)
    static let sidebar = Color(hex: 0x231D1B)
    static let panel = Color(hex: 0x272120)
    /// Bandeau supérieur (barre d'outils unifiée) : brun sombre chaud, à peine teinté de terracotta.
    static let toolbar = Color(hex: 0x2E211D)
    static let nsToolbar = NSColor(hex: 0x2E211D)
    /// Fond des contrôles posés sur le bandeau (champ, rail Nom/Contenu, Filtres au repos) : un cran plus creux.
    static let toolbarControl = Color(hex: 0x231915)
    /// Contour des contrôles du bandeau au repos.
    static let toolbarControlStroke = Color(hex: 0x4A342C)
    /// Liseré sous le bandeau, à la place du trait noir du système.
    static let toolbarSeparator = Color(hex: 0x3E2B25)
    static let card = Color(hex: 0x2F2826)
    static let separator = Color(hex: 0x3A312D)
    static let selectedRow = Color(hex: 0x4D342C)
    static let peach = Color(hex: 0xF6AE8F)
    static let copper = Color(hex: 0xC8825F)
    /// Icônes de la ligne de coordonnées GPS (épingle, cible).
    static let terracotta = Color(hex: 0xE56F57)
    static let textPrimary = Color(hex: 0xF3ECE8)
    static let textSecondary = Color(hex: 0xA79A93)
    static let textTertiary = Color(hex: 0x7A6E68)

    /// Contrôle segmenté de décision : segment choisi (terracotta sourd), fond neutre, contour commun et séparateurs.
    static let segmentSelected = Color(hex: 0xA9745B)
    static let segmentFill = Color(hex: 0x292221)
    static let segmentOutline = Color(hex: 0x786E68)
    static let segmentDivider = Color(hex: 0x625A55)

    static let nsBackground = NSColor(hex: 0x1C1715)
    static let nsCard = NSColor(hex: 0x2F2826)
    static let nsPeach = NSColor(hex: 0xF6AE8F)
    static let nsCopper = NSColor(hex: 0xC8825F)
    static let nsTextSecondary = NSColor(hex: 0xA79A93)
    /// Métadonnées atténuées des lignes de la liste (slice 102), même teinte que `textTertiary`.
    static let nsTextTertiary = NSColor(hex: 0x7A6E68)

    /// Fond de la pastille de décision : sombre, un peu translucide, pour rester
    /// lisible sur toute vignette sans cacher la photo.

    /// Teinte du symbole et du liseré de la pastille. La couleur aide, elle ne
    /// porte pas l'information : chaque décision a aussi son propre symbole
    /// (coche, horloge, croix).
    /// Fond du disque de décision dans la bande sous la vignette.
    static func nsDecisionDisc(_ decision: PhotoDecision) -> NSColor {
        DecisionMarkStyle.nsDisc(decision)
    }

    /// Glyphe teinté du repère (ligne d'état, tests de teinte).
    static func nsDecisionTint(_ decision: PhotoDecision) -> NSColor {
        DecisionMarkStyle.nsGlyph(decision)
    }

    static func decisionTint(_ decision: PhotoDecision) -> Color {
        DecisionMarkStyle.swiftGlyph(decision)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

/// Bouton plein pêche, comme « Analyser avec l'IA » de la maquette.
struct PeachButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(Color(hex: 0x2B1810))
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Theme.peach.opacity(configuration.isPressed ? 0.75 : 1), in: RoundedRectangle(cornerRadius: 8))
    }
}

/// Bouton discret, bordé de cuivre.
struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        QuietButtonBody(configuration: configuration)
    }

    /// Désactivé, le bouton s'atténue : sans cela il garde l'air actif et un clic semble perdu.
    private struct QuietButtonBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.peach)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.copper.opacity(0.7), lineWidth: 1))
                .background(Theme.copper.opacity(configuration.isPressed ? 0.25 : 0.1), in: RoundedRectangle(cornerRadius: 8))
                .opacity(isEnabled ? 1 : 0.45)
        }
    }
}

enum LibraryActivityText {
    static var exploringTitle: String { L10n.text("LibraryActivityText.exploringTitle") }
    static var exploringPartialCounts: String { L10n.text("LibraryActivityText.exploringPartialCounts") }

    static func exploring(found: Int) -> String {
        L10n.plural("LibraryActivityText.exploring", count: found, arguments: L10n.number(found))
    }
}

enum Format {
    static func photoCount(_ count: Int) -> String {
        L10n.photoCount(count)
    }

    static func labelColon(_ label: String, _ value: String) -> String {
        L10n.text("Format.labelColonValue", label, value)
    }

    static func middleDotPair(_ leading: String, _ trailing: String) -> String {
        L10n.text("Format.middleDotPair", leading, trailing)
    }

    static func emDashPair(_ leading: String, _ trailing: String) -> String {
        L10n.text("Format.emDashPair", leading, trailing)
    }

    static func bytes(_ size: Int64) -> String {
        size.formatted(.byteCount(style: .file).locale(AppLocale.formatting))
    }
}
