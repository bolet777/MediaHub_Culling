import CullingCore
import SwiftUI

// MARK: - Barre latérale

struct SidebarView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(LibraryText.sectionTitle)
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(Theme.textTertiary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                SidebarPlusButton(
                    help: LibraryText.addFolderHelp,
                    label: LibraryText.addFolderAccessibility,
                    isEnabled: model.fatalError == nil
                ) {
                    model.addFolder()
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 6)

            ScrollView {
                VStack(spacing: 2) {
                    ForEach(model.libraryList.libraries) { library in
                        let showsTree = library.id == model.selectedLibraryID && model.hasPeriodTree
                        let count = model.libraryList.photoCounts[library.id] ?? 0
                        SidebarRow(
                            library: library,
                            count: count,
                            // Une collection, une personne ou une période sélectionnée prend la surbrillance :
                            // jamais deux lignes.
                            isSelected: library.id == model.selectedLibraryID && model.viewScope.activeCollectionID == nil
                                && model.viewScope.activePerson == nil && model.viewScope.activePeriod == nil
                                && model.viewScope.activeNoteFilter == nil,
                            tree: showsTree
                                ? SidebarRow.Tree(
                                    collapsed: model.periodTree.isCollapsed,
                                    provisional: model.arePeriodCountsProvisional,
                                    toggle: { model.periodTree.toggleCollapsed() }
                                )
                                : nil
                        ) {
                            // Cliquer la bibliothèque déjà affichée quitte la collection, la personne ou la
                            // période actives (sans effet sur un simple filtre) ; une autre bibliothèque s'affiche.
                            if library.id == model.selectedLibraryID {
                                model.leaveCollection()
                            } else {
                                model.select(libraryID: library.id)
                            }
                        } withdraw: {
                            model.requestLibraryWithdrawal(id: library.id)
                        }
                        .environment(\.libraryAuthorization, model.writeAccess.menuOffersAuthorization(library)
                            ? LibraryAuthorizationAction(
                                enabled: WriteAuthorizationRules.menuEnabled(library),
                                perform: { model.authorizeFromLibraryMenu(libraryID: library.id) }
                            )
                            : nil)
                        if showsTree, !model.periodTree.isCollapsed {
                            PeriodTreeView(model: model, fromCatalog: library.state != .online)
                        }
                    }
                    if model.selectedLibrary != nil, model.fatalError == nil {
                        SidebarSeparator()
                        ManualCollectionSection(model: model)
                        SidebarSeparator()
                        CollectionSection(model: model)
                        SidebarSeparator()
                        PeopleSection(model: model)
                        SidebarSeparator()
                        NoteFilterSection(model: model)
                        if let relocationModel = model.relocationModel {
                            RelocationSidebarRow(model: relocationModel)
                        }
                    }
                }
                .padding(.horizontal, 10)
            }
            .overlay {
                SidebarDragSurface(model: model)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .overlay(alignment: .bottom) {
                if model.photoDrag.cue == .refuseIncompatible {
                    Text(PhotoDragText.incompatibleBanner)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Theme.card, in: Capsule())
                        .overlay(Capsule().strokeBorder(Theme.peach, lineWidth: 1))
                        .padding(.bottom, 8)
                        .accessibilityLabel(PhotoDragText.incompatibleRefusal)
                        .background(LayoutMarker(name: "sidebar-drop-banner", label: PhotoDragText.incompatibleBanner))
                        .allowsHitTesting(false)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.sidebar.ignoresSafeArea())
    }
}

private struct SidebarRow: View {
    let library: Bibliotheque
    let count: Int
    let isSelected: Bool
    /// Arbre des périodes de cette bibliothèque (slice 007) : un chevron à gauche de la ligne, zone de clic
    /// distincte du texte. `nil` : pas d'arbre, la ligne est celle d'avant.
    var tree: Tree?
    let action: () -> Void
    let withdraw: () -> Void
    @Environment(\.libraryAuthorization) private var authorization

    struct Tree {
        let collapsed: Bool
        let provisional: Bool
        let toggle: () -> Void
    }

    var body: some View {
        HStack(spacing: 0) {
            if let tree {
                Button(action: tree.toggle) {
                    Image(systemName: tree.collapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: SidebarMetrics.chevronWidth, height: SidebarMetrics.libraryChevronHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityLabel(PeriodText.libraryChevronLabel(collapsed: tree.collapsed))
                .help(L10n.text("SidebarRow.periodChevronHelp", PeriodText.libraryChevronLabel(collapsed: tree.collapsed), PeriodText.treeHelp))
                .background(LayoutMarker(name: "sidebar-library-chevron"))
            }
            row
        }
        .contextMenu {
            // Slice 091 : réglage de la bibliothèque ; répare aussi un signet perdu.
            if let authorization {
                Button(WriteAuthorizationText.libraryMenu, action: authorization.perform)
                    .disabled(!authorization.enabled)
            }
            Button(LibraryText.withdrawMenu, action: withdraw)
        }
        .accessibilityAction(named: LibraryText.withdrawMenu, withdraw)
    }

    private var row: some View {
        Button(action: action) {
            HStack(spacing: SidebarMetrics.iconGap) {
                SidebarIcon(
                    systemName: symbol,
                    tint: library.state == .online ? Theme.textSecondary : Theme.peach
                )
                Text(library.name)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .background(LayoutMarker(name: "sidebar-name", label: library.name))
                Spacer(minLength: 4)
                if library.state == .online {
                    SidebarCount(text: count.formatted(.number.locale(AppLocale.formatting)))
                } else {
                    Text(library.state == .missing ? L10n.text("SidebarRow.missing") : L10n.text("SidebarRow.inaccessible"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.peach)
                        .lineLimit(1)
                        .layoutPriority(1)
                }
            }
            .sidebarRowSurface(selected: isSelected, leading: tree == nil ? SidebarMetrics.rowLeading : 0)
            .background(LayoutMarker(
                name: "sidebar-library-row", label: library.name, value: isSelected ? "selected" : ""
            ))
        }
        .buttonStyle(.plain)
        .help(library.lastPath)
        .modifier(TreeLabel(label: tree.map {
            PeriodText.libraryLabel(name: library.name, count: count, collapsed: $0.collapsed, provisional: $0.provisional)
        }))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var symbol: String {
        switch library.state {
        case .online: return SidebarSymbol.library
        case .missing: return "externaldrive.badge.xmark"
        case .inaccessible: return "lock"
        }
    }
}

/// Libellé d'accessibilité de la ligne de la bibliothèque **seulement** quand elle porte un arbre.
private struct TreeLabel: ViewModifier {
    let label: String?

    func body(content: Content) -> some View {
        if let label {
            content.accessibilityElement(children: .ignore).accessibilityLabel(label)
        } else {
            content
        }
    }
}
