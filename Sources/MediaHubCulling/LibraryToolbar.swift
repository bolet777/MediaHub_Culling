import CullingCore
import SwiftUI

// Slice 096 : barre d'outils macOS native (`specs/096-barre-outils-native/spec.md`). Barre de titre et barre
// d'outils unifiées : le titre est la bibliothèque, le sous-titre son compteur, puis la recherche, Nom/Contenu,
// Filtres, Trier et Affichage. Aucune barre n'est dessinée à la main ; les commandes déplacées gardent leurs effets.
// Dans la vue agrandie et la comparaison, la barre ne garde que le titre (D2).

/// Titre, sous-titre et commandes de la barre, posés sur la colonne de détail.
struct LibraryToolbarModifier: ViewModifier {
    @ObservedObject var model: AppModel

    func body(content: Content) -> some View {
        content
            .modifier(LibraryWindowTitle(title: model.fatalError == nil ? model.selectedLibrary?.name : nil))
            .navigationSubtitle(subtitle)
            // Bandeau brun chaud sur toute la largeur de la colonne, à la place du gris du système.
            .toolbarBackground(Theme.toolbar, for: .windowToolbar)
            .toolbarBackground(.visible, for: .windowToolbar)
            .toolbar {
                // Mêmes conditions que ⌘F : une bibliothèque affichée, ni vue agrandie ni comparaison.
                if model.canFocusSearchField {
                    ToolbarItem(placement: .primaryAction) {
                        FilterSearchField(model: model)
                    }
                    SearchModeToolbarItem(model: model)
                    ToolbarItemGroup(placement: .primaryAction) {
                        FiltersButton(model: model)
                        ToolbarPresentationMenu(
                            title: LibraryToolbarText.sort, systemImage: "arrow.up.arrow.down", marker: "sort-button",
                            value: model.sortMenuAccessibilityValue, help: L10n.text("HeaderMenuButton.sortHelp"),
                            choices: model.sortMenuChoices
                        )
                        ToolbarPresentationMenu(
                            title: LibraryToolbarText.display,
                            systemImage: model.presentation.displayMode == .list ? "list.bullet" : "square.grid.2x2",
                            marker: "display-button", value: model.displayMenuAccessibilityValue,
                            help: L10n.text("HeaderMenuButton.displayHelp"), choices: model.displayMenuChoices,
                            togglesTitle: ListColumnText.menuSection, toggles: model.listColumnToggles
                        )
                    }
                }
            }
    }

    /// Le compteur de l'en-tête d'avant. Pendant une découverte : « Exploration… », sans roue.
    /// Vide sans bibliothèque, dans la vue agrandie et dans la comparaison.
    private var subtitle: String {
        guard model.canFocusSearchField else { return "" }
        if case let .running(found) = model.libraryRun.discovery, model.libraryRun.activeRun != .refresh {
            return LibraryActivityText.exploring(found: max(found, model.photos.count))
        }
        return model.headerCountText
    }
}

/// Liseré chaud sous le bandeau, en haut d'une colonne. Le fond de barre posé retire le trait noir du système ;
/// celui-ci le remplace sans décaler le contenu ni recevoir les clics.
struct ToolbarSeparatorLine: ViewModifier {
    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            Rectangle().fill(Theme.toolbarSeparator).frame(height: 1).allowsHitTesting(false)
        }
    }
}

/// Sans bibliothèque, aucun titre de navigation n'est posé : la fenêtre garde le nom de la scène.
private struct LibraryWindowTitle: ViewModifier {
    let title: String?

    func body(content: Content) -> some View {
        if let title {
            content.navigationTitle(title)
        } else {
            content
        }
    }
}

/// Slice 102 : libellés des colonnes de la liste.
enum ListColumnText {
    static var menuSection: String { L10n.text("ListColumn.menuSection") }

    static func title(_ column: LibraryListColumn) -> String {
        switch column {
        case .captureDate: L10n.text("ListColumn.captureDate")
        case .settings: L10n.text("ListColumn.settings")
        case .formatSize: L10n.text("ListColumn.formatSize")
        case .stars: L10n.text("ListColumn.stars")
        }
    }
}

enum LibraryToolbarText {
    static var sort: String { L10n.text("FilterSearchRow.sortTitle") }
    static var display: String { L10n.text("FilterSearchRow.affichage") }
    static var searchModeLabel: String { L10n.text("LibraryToolbar.searchModeLabel") }
}

// MARK: - Nom / Contenu

/// Nom/Contenu dans son propre élément de barre. Sous macOS 26, le fond de verre partagé est retiré : le contrôle
/// dessine son rail, et la barre ne le fond pas dans la capsule du champ et de Filtres.
private struct SearchModeToolbarItem: ToolbarContent {
    @ObservedObject var model: AppModel

    var body: some ToolbarContent {
        if #available(macOS 26.0, *) {
            ToolbarItem(placement: .primaryAction) { SearchModePicker(model: model) }
                .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .primaryAction) { SearchModePicker(model: model) }
        }
    }
}

/// Contrôle segmenté, segment choisi sur fond terracotta comme le contrôle de décision. Chaque moitié porte
/// le repère de son segment (FR-006) : les repères ne reçoivent pas les clics, le segment les reçoit.
struct SearchModePicker: View {
    @ObservedObject var model: AppModel

    private static let modes: [ContentSearchFieldMode] = [.name, .content]

    var body: some View {
        let mode = model.filterBar.filterSearchMode
        ToolbarSegmentedControl(
            titles: [ContentSearchText.Mode.name, ContentSearchText.Mode.content],
            selectedIndex: Self.modes.firstIndex(of: mode) ?? 0,
            onSelect: { index in model.setFilterSearchMode(Self.modes[index]) }
        )
        .fixedSize()
        .overlay {
            HStack(spacing: 0) {
                segmentMarker(ContentSearchText.Mode.name, active: mode == .name, name: "search-mode-name")
                segmentMarker(ContentSearchText.Mode.content, active: mode == .content, name: "search-mode-content")
            }
            .allowsHitTesting(false)
        }
        .accessibilityLabel(LibraryToolbarText.searchModeLabel)
        .help(LibraryToolbarText.searchModeLabel)
    }

    private func segmentMarker(_ title: String, active: Bool, name: String) -> some View {
        LayoutMarker(
            name: name, label: ContentSearchText.Mode.accessibilityLabel(mode: title),
            value: active ? L10n.text("FilterSearchField.selectionne") : ""
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Trier / Affichage

/// Menu natif : l'option courante porte la coche du système, choisir passe par l'action du modèle.
struct ToolbarPresentationMenu: View {
    let title: String
    let systemImage: String
    let marker: String
    let value: String
    let help: String
    let choices: [PresentationChoice]
    /// Cases à cocher sous les choix exclusifs (slice 102). Vides : le menu n'a que ses choix.
    var togglesTitle: String = ""
    var toggles: [PresentationToggle] = []

    var body: some View {
        Menu {
            Picker(selection: Binding(
                get: { choices.first(where: \.selected)?.id },
                set: { id in choices.first { $0.id == id }?.action() }
            )) {
                ForEach(choices) { choice in
                    Text(choice.title).tag(Optional(choice.id))
                }
            } label: {
                Text(title)
            }
            .pickerStyle(.inline)
            .labelsHidden()
            if !toggles.isEmpty {
                Section(togglesTitle) {
                    ForEach(toggles) { toggle in
                        Toggle(toggle.title, isOn: Binding(get: { toggle.isOn }, set: toggle.set))
                    }
                }
            }
        } label: {
            Label(title, systemImage: systemImage)
        }
        .menuIndicator(.hidden)
        .fixedSize()
        .background(LayoutMarker(name: marker, label: title, value: value))
        .accessibilityLabel(title)
        .accessibilityValue(value)
        .help(help)
    }
}
