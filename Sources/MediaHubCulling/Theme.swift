import AppKit
import CullingCore
import SwiftUI

/// Palette sombre à accents cuivre et pêche, d'après `Maquette/maquette2.png`.
enum Theme {
    static let background = Color(hex: 0x1C1715)
    static let sidebar = Color(hex: 0x231D1B)
    static let panel = Color(hex: 0x272120)
    static let toolbar = Color(hex: 0x2A2321)
    static let card = Color(hex: 0x2F2826)
    static let separator = Color(hex: 0x3A312D)
    static let selectedRow = Color(hex: 0x4D342C)
    static let peach = Color(hex: 0xF6AE8F)
    static let copper = Color(hex: 0xC8825F)
    static let textPrimary = Color(hex: 0xF3ECE8)
    static let textSecondary = Color(hex: 0xA79A93)
    static let textTertiary = Color(hex: 0x7A6E68)

    static let nsBackground = NSColor(hex: 0x1C1715)
    static let nsCard = NSColor(hex: 0x2F2826)
    static let nsPeach = NSColor(hex: 0xF6AE8F)
    static let nsCopper = NSColor(hex: 0xC8825F)
    static let nsTextSecondary = NSColor(hex: 0xA79A93)

    /// Fond de la pastille de décision : sombre, un peu translucide, pour rester
    /// lisible sur toute vignette sans cacher la photo.

    /// Teinte du symbole et du liseré de la pastille. La couleur aide, elle ne
    /// porte pas l'information : chaque décision a aussi son propre symbole
    /// (coche, horloge, croix).
    /// Fond du disque de décision dans la bande sous la vignette (symbole blanc dessus).
    static func nsDecisionDisc(_ decision: PhotoDecision) -> NSColor {
        switch decision {
        case .keep: return NSColor(hex: 0x30B25C)
        case .maybe: return NSColor(hex: 0xD98E1F)
        case .reject: return NSColor(hex: 0xDC4B4B)
        }
    }

    static func nsDecisionTint(_ decision: PhotoDecision) -> NSColor {
        switch decision {
        case .keep: return NSColor(hex: 0x8FD3A4)
        case .maybe: return NSColor(hex: 0xF2C46D)
        case .reject: return NSColor(hex: 0xEE8F8F)
        }
    }

    /// Même teinte que la pastille, pour les boutons de « Votre décision ».
    static func decisionTint(_ decision: PhotoDecision) -> Color {
        Color(nsColor: nsDecisionTint(decision))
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
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Theme.peach)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.copper.opacity(0.7), lineWidth: 1))
            .background(Theme.copper.opacity(configuration.isPressed ? 0.25 : 0.1), in: RoundedRectangle(cornerRadius: 8))
    }
}

enum Format {
    static func photoCount(_ count: Int) -> String {
        let number = count.formatted(.number.locale(Locale(identifier: "fr_FR")))
        return count > 1 ? "\(number) photos" : "\(number) photo"
    }

    static func bytes(_ size: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }
}
