import SwiftUI

/// Colonnes communes de la barre latérale. Les chiffres reprennent les cibles de clic déjà en place :
/// on ne les réduit pas pour serrer les lignes.
enum SidebarMetrics {
    /// Gouttière du chevron d'une bibliothèque. Les lignes sans chevron gardent la même marge,
    /// pour que les icônes et les noms restent sur une seule colonne.
    static let rowLeading: CGFloat = 16
    static let rowTrailing: CGFloat = 10
    static let rowVertical: CGFloat = 7
    static let iconColumn: CGFloat = 18
    static let iconGap: CGFloat = 8
    static let chevronWidth: CGFloat = 16
    /// Chevron de la bibliothèque : hauteur d'origine, zone distincte du nom.
    static let libraryChevronHeight: CGFloat = 28
    /// Chevron d'une année : hauteur d'origine.
    static let yearChevronHeight: CGFloat = 24
    /// Bouton « + » : taille d'origine.
    static let plusWidth: CGFloat = 22
    static let plusHeight: CGFloat = 20

    /// Où commence le nom, une fois l'icône passée.
    static var nameLeading: CGFloat { rowLeading + iconColumn + iconGap }
}

/// Symboles de la barre. Dossier, collection, tag et avatar neutre : aucun portrait.
enum SidebarSymbol {
    static let library = "folder"
    static let collection = "rectangle.stack"
    static let person = "person.crop.circle.fill"
    static let smartTag = "tag"
    static let smartGear = "gearshape.fill"
    static let warning = "exclamationmark.triangle"
}

extension View {
    /// Fond de sélection, marge et zone de clic de la ligne entière.
    func sidebarRowSurface(selected: Bool, leading: CGFloat = SidebarMetrics.rowLeading) -> some View {
        padding(.leading, leading)
            .padding(.trailing, SidebarMetrics.rowTrailing)
            .padding(.vertical, SidebarMetrics.rowVertical)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(selected ? Theme.selectedRow : Color.clear)
            )
            .contentShape(Rectangle())
    }
}

/// Titre de section, même graisse et même marge que « BIBLIOTHÈQUES ».
struct SidebarSectionHeader<Accessory: View>: View {
    var title: String
    var help: String?
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(Theme.textTertiary)
                .accessibilityAddTraits(.isHeader)
                .modifier(SidebarHelp(help))
            Spacer(minLength: 4)
            accessory()
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }
}

/// Filet entre deux sections. Décoratif : il n'annonce rien.
struct SidebarSeparator: View {
    var body: some View {
        Rectangle()
            .fill(Theme.separator)
            .frame(height: 1)
            .background(LayoutMarker(name: "sidebar-separator"))
            .padding(.horizontal, 4)
            .padding(.top, 12)
            .padding(.bottom, 4)
            .accessibilityHidden(true)
    }
}

struct SidebarIcon: View {
    var systemName: String
    var tint: Color = Theme.textSecondary
    var pointSize: CGFloat = 13

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: pointSize))
            .frame(width: SidebarMetrics.iconColumn, height: SidebarMetrics.iconColumn)
            .foregroundStyle(tint)
            .accessibilityHidden(true)
            .background(LayoutMarker(name: "sidebar-icon"))
    }
}

/// Tag et engrenage, dans la même colonne que les autres icônes.
struct SmartCollectionIcon: View {
    var tint: Color

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Image(systemName: SidebarSymbol.smartTag)
                .font(.system(size: 12))
            Image(systemName: SidebarSymbol.smartGear)
                .font(.system(size: 6.5, weight: .bold))
                .offset(x: 1, y: 1)
        }
        .frame(width: SidebarMetrics.iconColumn, height: SidebarMetrics.iconColumn)
        .foregroundStyle(tint)
        .accessibilityHidden(true)
        .background(LayoutMarker(name: "sidebar-icon"))
    }
}

struct SidebarCount: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .monospacedDigit()
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(1)
            .layoutPriority(1)
            .background(LayoutMarker(name: "sidebar-count", label: text))
    }
}

/// État vide, une seule ligne, alignée sur les noms.
struct SidebarEmptyLine: View {
    var text: String
    var marker: String

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(Theme.textTertiary)
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.leading, SidebarMetrics.nameLeading)
            .padding(.trailing, SidebarMetrics.rowTrailing)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LayoutMarker(name: marker, label: text))
    }
}

struct SidebarPlusButton: View {
    var help: String
    var label: String
    var isEnabled: Bool = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.peach)
                .frame(width: SidebarMetrics.plusWidth, height: SidebarMetrics.plusHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .disabled(!isEnabled)
        .help(help)
        .accessibilityLabel(label)
        .background(LayoutMarker(name: "sidebar-plus", label: label, value: help))
    }
}

private struct SidebarHelp: ViewModifier {
    var text: String?

    init(_ text: String?) { self.text = text }

    func body(content: Content) -> some View {
        if let text, !text.isEmpty {
            content.help(text)
        } else {
            content
        }
    }
}
