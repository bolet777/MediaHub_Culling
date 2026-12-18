import CullingCore
import SwiftUI

/// Fenêtre : barre latérale (Bibliothèques), grille au centre, aperçu à droite
/// lorsqu'une photo est sélectionnée (`contracts/parcours-bibliotheque.md`),
/// avec les décisions de la slice 002 (`contracts/decisions-photo.md`).
/// Sans sélection, la colonne de droite reste visible si « Cacher l'inspecteur sans sélection » est décoché (slice 058).
/// Aucune autre commande des slices suivantes n'est présentée.
struct LibraryWindow: View {
    @ObservedObject var model: AppModel
    /// Sections dépliées : mémoire d'affichage, pas une propriété de la photo.
    /// Elle survit au masquage de la colonne, quand la sélection est vide.
    @State private var inspectorFold = EtatDepliage()

    var body: some View {
        NavigationSplitView {
            SidebarView(model: model)
                .overlay {
                    if model.isFilterPanelOpen { FilterVeil(model: model, name: "filter-panel-veil-sidebar") }
                }
                .navigationSplitViewColumnWidth(min: 200, ideal: 236, max: 300)
        } detail: {
            Group {
                if let message = model.fatalError {
                    MessageView(
                        symbol: "exclamationmark.triangle", title: L10n.text("LibraryWindow.catalogueIndisponible"), detail: message
                    )
                } else if model.libraries.isEmpty {
                    if model.isRestoring {
                        ProgressView().controlSize(.small).tint(Theme.peach)
                    } else {
                        WelcomeView(model: model)
                    }
                } else if let library = model.selectedLibrary {
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            LibraryContent(model: model, library: library)
                            // La sélection réelle, pas l'image décodée : une photo
                            // indisponible garde l'inspecteur. Rien n'est choisi à sa place.
                            if model.showsInspector {
                                Rectangle().fill(Theme.separator).frame(width: 1)
                                PhotoPreview(model: model, library: library, fold: $inspectorFold)
                                    .frame(width: 340)
                                    .background(Theme.panel.ignoresSafeArea(edges: .top))
                                    .overlay {
                                        if model.isFilterPanelOpen {
                                            FilterVeil(model: model, name: "filter-panel-veil-preview").ignoresSafeArea(edges: .top)
                                        }
                                    }
                            }
                        }
                        .animation(nil, value: model.showsInspector)
                        // Les boutons de la fenêtre sont au-dessus de la barre latérale.
                        // Le centre et l'aperçu montent dans cette bande.
                        Rectangle().fill(Theme.separator).frame(height: 1)
                        GroupResultBanner(model: model)
                        DecisionErrorBanner(model: model)
                        KeywordErrorBanner(model: model)
                        ShortcutHint()
                    }
                } else {
                    MessageView(
                        symbol: "folder", title: L10n.text("LibraryWindow.choisissezBibliotheque"),
                        detail: L10n.text("LibraryWindow.selectionnezDossierDansBarreLaterale")
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background.ignoresSafeArea(edges: .top))
        }
        .modifier(CollectionDialogs(model: model))
        .relocationSheet(using: model.relocationModel)
        .alert(
            L10n.text("LibraryWindow.windowAlertTitle"),
            isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })
        ) {
            Button(L10n.text("LibraryWindow.ok")) { model.notice = nil }
        } message: {
            Text(model.notice ?? "")
        }
        .background(
            Color.clear.confirmationDialog(
                LibraryText.withdrawalTitle(model.pendingLibraryWithdrawal?.name ?? ""),
                isPresented: Binding(
                    get: { model.pendingLibraryWithdrawal != nil },
                    set: { if !$0 { model.cancelLibraryWithdrawal() } }
                ),
                titleVisibility: .visible
            ) {
                Button(LibraryText.withdraw, role: .destructive) { model.confirmLibraryWithdrawal() }
                Button(LibraryText.cancel, role: .cancel) { model.cancelLibraryWithdrawal() }
            } message: {
                Text(LibraryText.withdrawalMessage + model.concernedFilesClause)
            }
        )
    }
}

// MARK: - Textes

enum LibraryText {
    static var sectionTitle: String { L10n.text("LibraryText.sectionTitle") }
    static var addFolderAccessibility: String { L10n.text("LibraryText.addFolderAccessibility") }
    static var addFolderHelp: String { L10n.text("LibraryText.addFolderHelp") }
    static var withdrawMenu: String { L10n.text("LibraryText.withdrawMenu") }
    static var withdraw: String { L10n.text("LibraryText.withdraw") }
    static var cancel: String { L10n.text("LibraryText.cancel") }

    static func withdrawalTitle(_ name: String) -> String { L10n.text("LibraryText.withdrawalTitle", name) }

    /// Fichiers intacts, données de Culling conservées. Ne promet pas qu'un chemin
    /// suffirait à retrouver la bibliothèque : le volume peut contredire le chemin.
    static var withdrawalMessage: String { L10n.text("LibraryText.withdrawalMessage") }

    /// Dossier vide : le DNG est accepté, les autres RAW ne le sont pas.
    static var emptyFolderDetail: String { L10n.text("LibraryText.emptyFolderDetail") }

    static var volumeRefusal: String { L10n.text("LibraryText.volumeRefusal") }

    /// L'accueil ne promet pas un dossier figé : la lecture vient d'abord,
    /// puis chaque écriture après son propre accord.
    static var welcomeDetail: String { L10n.text("LibraryText.welcomeDetail") }
}

// MARK: - Barre latérale

private struct SidebarView: View {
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
                    ForEach(model.libraries) { library in
                        let showsTree = library.id == model.selectedLibraryID && model.hasPeriodTree
                        let count = model.photoCounts[library.id] ?? 0
                        SidebarRow(
                            library: library,
                            count: count,
                            // Une collection, une personne ou une période sélectionnée prend la surbrillance :
                            // jamais deux lignes.
                            isSelected: library.id == model.selectedLibraryID && model.activeCollectionID == nil
                                && model.activePerson == nil && model.activePeriod == nil
                                && model.activeNoteFilter == nil,
                            tree: showsTree
                                ? SidebarRow.Tree(
                                    collapsed: model.isPeriodTreeCollapsed,
                                    provisional: model.arePeriodCountsProvisional,
                                    toggle: { model.togglePeriodTree() }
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
                        .environment(\.libraryAuthorization, model.libraryMenuOffersAuthorization(library)
                            ? LibraryAuthorizationAction(
                                enabled: WriteAuthorizationRules.menuEnabled(library),
                                perform: { model.authorizeFromLibraryMenu(libraryID: library.id) }
                            )
                            : nil)
                        if showsTree, !model.isPeriodTreeCollapsed {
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
                if model.photoDropCue == .refuseIncompatible {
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

private struct RelocationSheetPresenter: ViewModifier {
    @ObservedObject var model: RelocationModel

    func body(content: Content) -> some View {
        content.sheet(
            isPresented: Binding(
                get: { model.isRelocationSheetPresented },
                set: { if !$0 { model.closeRelocations() } }
            )
        ) {
            RelocationSheet(model: model)
        }
    }
}

private extension View {
    @ViewBuilder
    func relocationSheet(using model: RelocationModel?) -> some View {
        if let model {
            modifier(RelocationSheetPresenter(model: model))
        } else {
            self
        }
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

// MARK: - Analyse de contenu (hors mode Contenu)

private struct SemanticAnalysisGlobalIndicatorLine: View {
    @ObservedObject var model: AppModel
    let indicator: LibrarySemanticAnalysisGlobalIndicator

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Button {
                model.setFilterSearchMode(.content)
            } label: {
                Text(indicator.label)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.peach)
                    .lineLimit(1)
            }
            .buttonStyle(.plain)
            .frame(minHeight: 24)
            .background(LayoutMarker(name: "semantic-analysis-global", label: indicator.label))
            .accessibilityLabel(indicator.accessibility)
            if indicator.showsPauseButton {
                Button(ContentSearchText.Analysis.pauseButton) { model.pauseSemanticAnalysis() }
                    .buttonStyle(.plain)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.peach)
                    .accessibilityLabel(ContentSearchText.Analysis.pauseButtonAccessibility)
            }
            if indicator.showsResumeDespiteSystemButton {
                Button(ContentSearchText.Analysis.resumeDespiteSystemButton) {
                    model.requestResumeSemanticAnalysisDespiteSystemConditions()
                }
                .buttonStyle(.plain)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.peach)
                .accessibilityLabel(ContentSearchText.Analysis.resumeDespiteSystemAccessibility)
            }
        }
        .font(.system(size: 12.5))
        .foregroundStyle(Theme.textSecondary)
        .padding(.horizontal, 24)
        .padding(.bottom, 4)
    }
}

// MARK: - Centre

private struct LibraryContent: View {
    @ObservedObject var model: AppModel
    let library: Bibliotheque

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Vue agrandie : le nom, le nombre et « Mots-clés » disparaissent tout de suite,
            // même hors plein écran, et ne gardent aucune place. Ils reviennent avec la grille.
            // Le filtre, la liste et la sélection restent dans le modèle.
            if !model.isViewerOpen, !model.isComparing {
                header.zIndex(model.openPresentationMenu == nil ? 0 : 1)
            }
            if library.state != .online { banner }
            if let relocationModel = model.relocationModel {
                RelocationBanner(model: relocationModel)
                RelocationProposalBanner(model: relocationModel)
            }
            if model.photosLoaded, !model.photos.isEmpty {
                KeywordRefreshStatusLine(model: model)
                if let indicator = model.librarySemanticAnalysisGlobalIndicator {
                    SemanticAnalysisGlobalIndicatorLine(model: model, indicator: indicator)
                }
                if !model.isViewerOpen {
                    KeywordFilterBar(model: model)
                }
            }
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(nil, value: model.isViewerOpen)
        // Slice 026 : le panneau « Filtrer les photos » et son voile, dans la même fenêtre, sous l'en-tête.
        .overlayPreferenceValue(FilterPanelAnchorKey.self) { anchors in
            FilterPanelOverlay(model: model, anchors: anchors)
        }
    }

    /// Slice 026 : l'en-tête compact. Ligne 1 : nom (tronqué) et compteur. Une ligne d'état seulement si un message
    /// a quelque chose à dire. Ligne 2 : recherche, « Filtres », « Trier » et « Affichage ».
    /// Le sens croissant et les vignettes restent le comportement d'origine.
    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(library.name)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .background(LayoutMarker(name: "header-title", label: library.name))
                counter
                    .layoutPriority(1)
                Spacer(minLength: 4)
                if model.offersSmartCollectionSave {
                    SmartCollectionHeaderButton(model: model)
                        .layoutPriority(1)
                }
            }
            if hasStatusLine { statusLine }
            if let refresh = KeywordRefreshText.progress(
                model.activeRun, discovery: model.discovery, indexing: model.keywordIndexing
            ) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.7)
                        .frame(width: 14, height: 14)
                    Text(refresh)
                }
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textSecondary)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(refresh)
            }
            // La rangée se mesure parfois plus haute que ses boutons (passage étroit) et laisse un vide
            // sous le champ. La hauteur visible des contrôles tient dans 40 pt ; le menu déroulant est une
            // superposition, il n'a pas besoin de cette place.
            FilterSearchRow(model: model)
                .frame(height: 40, alignment: .top)
            if let panel = model.contentSearchPanelPresentation {
                ContentSearchStatePanel(model: model, presentation: panel)
            }
            if !model.filters.isEmpty || model.isProximitySearchActive {
                FilterChips(model: model)
            }
            if model.isContentSearchActive {
                ContentSearchResultHeader(model: model)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(LayoutMarker(name: "library-header"))
        .accessibilityIdentifier("library-header")
        .anchorPreference(key: FilterPanelAnchorKey.self, value: .bounds) { FilterPanelAnchors(header: $0) }
    }

    /// Le compteur. Pendant une actualisation, la grille et son compte restent : sa progression a sa propre ligne.
    @ViewBuilder private var counter: some View {
        if case let .running(found) = model.discovery, model.activeRun != .refresh {
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.7)
                    .frame(width: 14, height: 14)
                Text(LibraryActivityText.exploring(found: max(found, model.photos.count)))
                    .accessibilityLabel(LibraryActivityText.exploring(found: max(found, model.photos.count)))
                    .lineLimit(1)
            }
            .font(.system(size: 12.5))
            .foregroundStyle(Theme.textSecondary)
        } else {
            // Filtres actifs : « 42 photos sur 3 336 ».
            Text(model.headerCountText)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .background(LayoutMarker(name: "header-counter"))
        }
    }

    private var discoveryRunning: Bool {
        if case .running = model.discovery, model.activeRun != .refresh { return true }
        return false
    }

    /// Mentions d'état actuelles : bibliothèque indisponible, lecture des mots-clés, synchronisation des choix.
    private var hasStatusLine: Bool {
        if discoveryRunning { return false }
        if library.state != .online && !model.photos.isEmpty { return true }
        if case .running = model.keywordIndexing, model.activeRun != .refresh { return true }
        if case .running = model.pickSync { return true }
        return model.pickAttention.conflicts > 0 || model.pickAttention.writeFailures > 0
    }

    private var statusLine: some View {
        FlowLayout(spacing: 8, rowSpacing: 4) {
            if library.state != .online && !model.photos.isEmpty {
                Text(L10n.text("LibraryContent.unavailablePhotos")).lineLimit(1)
            }
            if case let .running(done, total) = model.keywordIndexing, model.activeRun != .refresh {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.7)
                        .frame(width: 14, height: 14)
                    Text(total > 0 ? L10n.text("LibraryActivityText.readingProgress", L10n.number(done), L10n.number(total)) : L10n.text("LibraryContent.lectureMotsClesPersonnes"))
                        .lineLimit(1)
                }
            }
            if case let .running(done, total) = model.pickSync {
                Text(PickSyncText.progress(done: done, total: total)).lineLimit(1)
            } else if model.pickAttention.conflicts > 0 {
                HStack(spacing: 6) {
                    Text(PickSyncText.conflicts(model.pickAttention.conflicts)).lineLimit(1)
                    Button(L10n.text("LibraryContent.view")) { model.showNextPickConflict() }
                        .buttonStyle(.borderless)
                        .font(.system(size: 12.5))
                }
            } else if model.pickAttention.writeFailures > 0 {
                Text(PickSyncText.failures(model.pickAttention.writeFailures)).lineLimit(1)
            }
        }
        .font(.system(size: 12.5))
        .foregroundStyle(Theme.textSecondary)
    }

    private var banner: some View {
        let missing = library.state == .missing
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: missing ? "externaldrive.badge.xmark" : "lock.fill")
                .font(.system(size: 18))
                .foregroundStyle(Theme.peach)
            VStack(alignment: .leading, spacing: 4) {
                Text(missing ? L10n.text("LibraryContent.dossierAbsent") : L10n.text("LibraryContent.dossierInaccessible"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(missing
                     ? L10n.text("LibraryContent.dossierEstIntrouvableDisqueDebrancheDossier", library.name)
                     : L10n.text("LibraryContent.macosNAutorisePlusLectureDossier", library.name))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                Text(library.lastPath)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack(spacing: 8) {
                    Button(L10n.text("LibraryContent.reessayer")) { model.retry(libraryID: library.id) }
                    Button(L10n.text("LibraryContent.choisirDossier")) { model.addFolder() }
                }
                .buttonStyle(QuietButtonStyle())
                .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.copper.opacity(0.5), lineWidth: 1))
        .padding(.horizontal, 24)
        .padding(.bottom, 14)
    }

    @ViewBuilder
    private var content: some View {
        if !model.photosLoaded {
            Color.clear
        } else if model.photos.isEmpty {
            if library.state == .online {
                if case .running = model.discovery {
                    MessageView(symbol: "magnifyingglass", title: LibraryActivityText.exploringTitle, detail: nil, showsProgress: true)
                } else {
                    MessageView(
                        symbol: "photo.on.rectangle", title: L10n.text("LibraryContent.aucunePhotoPriseCharge"),
                        detail: LibraryText.emptyFolderDetail
                    )
                }
            } else {
                Spacer()
            }
        } else if model.displayedPhotos.isEmpty, !model.filters.isEmpty {
            // Slice 024 : les filtres de la barre ne laissent rien. La barre reste (chips et « Tout effacer ») ;
            // aucun second bouton ici : il ferait grandir la hauteur minimale de la colonne.
            // Compact : la barre peut porter plusieurs rangées de chips, la hauteur minimale de la fenêtre ne bouge pas.
            VStack(spacing: 8) {
                Image(systemName: "line.3.horizontal.decrease.circle")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(Theme.copper)
                    .accessibilityHidden(true)
                Text(FilterBarText.noResult)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.center)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .combine)
        } else if model.displayedPhotos.isEmpty, model.keywordFilter != nil {
            // Filtre sans résultat : la barre reste, le filtre n'est pas retiré seul.
            VStack(spacing: 14) {
                MessageView(symbol: "tag.slash", title: KeywordFilterText.noResult, detail: nil)
                Button(L10n.text("LibraryContent.retirerFiltre")) { model.clearKeywordFilter() }
                    .buttonStyle(QuietButtonStyle())
                    .focusable(false)
                    .padding(.bottom, 40)
            }
        } else if model.displayedPhotos.isEmpty, model.activePerson != nil {
            // Personne sans photo : la vue reste, elle ne se ferme jamais seule.
            VStack(spacing: 14) {
                MessageView(symbol: "person.crop.circle.badge.questionmark", title: PeopleText.noPhoto, detail: nil)
                Button(PeopleText.leave) { model.leavePerson() }
                    .buttonStyle(QuietButtonStyle())
                    .focusable(false)
                    .padding(.bottom, 40)
            }
        } else if model.displayedPhotos.isEmpty, model.activeNoteFilter != nil {
            VStack(spacing: 14) {
                MessageView(symbol: "star.slash", title: L10n.text("LibraryContent.aucunePhotoPourCetteNote"), detail: nil)
                Button(L10n.text("LibraryContent.retirerFiltre")) { model.clearNoteFilter() }
                    .buttonStyle(QuietButtonStyle())
                    .focusable(false)
                    .padding(.bottom, 40)
            }
        } else if model.displayedPhotos.isEmpty, model.activePeriod != nil {
            // Période devenue vide (actualisation) : la vue reste, elle ne se ferme jamais seule.
            VStack(spacing: 14) {
                MessageView(symbol: "folder", title: PeriodText.emptyTitle, detail: nil)
                Button(PeriodText.leave) { model.leavePeriod() }
                    .buttonStyle(QuietButtonStyle())
                    .focusable(false)
                    .padding(.bottom, 40)
            }
        } else if model.displayedPhotos.isEmpty, let manual = model.activeManualCollection {
            // Collection manuelle sans photo présente : la barre reste, rien n'est supprimé d'office.
            VStack(spacing: 14) {
                MessageView(
                    symbol: "rectangle.stack",
                    title: manual.missingCount > 0 ? ManualCollectionText.onlyMissingTitle : ManualCollectionText.emptyCollectionTitle,
                    detail: manual.missingCount > 0 ? nil : ManualCollectionText.emptyCollectionDetail
                )
                Button(CollectionText.leave) { model.leaveCollection() }
                    .buttonStyle(QuietButtonStyle())
                    .focusable(false)
                    .padding(.bottom, 40)
            }
        } else {
            PhotoArea(model: model, library: library)
        }
    }
}

// MARK: - Centre : grille ou vue agrandie

/// Le centre de la fenêtre : la grille **ou** la vue agrandie (slice 009), jamais les deux porteuses du clavier à
/// la fois. Séparée de `LibraryContent` pour que les tests montent exactement ce que la fenêtre monte.
struct PhotoArea: View {
    @ObservedObject var model: AppModel
    let library: Bibliotheque

    var body: some View {
        if model.isComparing {
            PhotoComparison(model: model, comparison: model.comparison, library: library)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.isViewerOpen {
            VStack(spacing: 0) {
                CompareMarkBanner(model: model, inViewer: true)
                PhotoViewer(model: model, viewer: model.viewer, library: library)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 0) {
                CompareMarkBanner(model: model, inViewer: false)
                SelectionCounterBanner(model: model)
            PhotoGrid(
                photos: model.displayedPhotos,
                libraryID: library.id,
                rootURL: model.selectedRoot,
                thumbnails: model.thumbnails,
                focusToken: model.gridFocusToken,
                decisions: model.decisions,
                noteKeys: model.displayedRatingKeys,
                selection: model.selection,
                displayMode: model.displayMode,
                showThumbnailFileNames: model.showThumbnailFileNames,
                revealToken: model.presentationRevealToken,
                selectedID: $model.selectedPhotoID,
                onDecision: { model.decide($0) },
                onRate: { model.rate($0) },
                onOpenViewer: { model.openViewer() },
                onCompare: { model.markOrCompare() },
                onCancelMark: { model.cancelCompareMark() },
                onSelectionGesture: { gesture in
                    model.applySelectionGesture(gesture)
                    return model.selection
                },
                onSelectAll: {
                    model.selectAllDisplayed()
                    return model.selection
                },
                onReduceSelection: {
                    model.reduceSelectionToPrimary()
                    return model.selection
                },
                onPhotoDragBegan: { model.beginPhotoDrag($0) },
                onPhotoDragFinished: { model.finishPhotoDrag() },
                undoManager: model.undoManager,
                coupleIdentities: model.coupleIdentities,
                onVisiblePhotos: { model.noteVisiblePhotos($0) },
                findSimilarPhotosMenuTitle: {
                    SimilarPhotoSearchText.contextMenuTitle
                },
                onFindSimilarPhotos: { model.beginSimilarPhotoSearch(entryIdentity: $0) }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .opacity(model.contentSearchGridIsAttenuated ? 0.55 : 1)
            .accessibilityLabel(model.contentSearchGridAccessibilityHint ?? "")
            .overlay(alignment: .center) {
                if let explanation = model.contentSearchGridExplanation {
                    ContentSearchGridStatus(text: explanation)
                }
            }
                ContentSearchGridFooter(model: model)
            }
        }
    }
}

/// Pagination recherche par contenu (047) : sous la grille, hors zone d'état.
private struct ContentSearchGridFooter: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if model.isContentSearchActive, model.contentSearchDisplayWindowCanShowMore {
            Button(ContentSearchText.WeakMatch.showTwoHundredMore) { model.showMoreContentSearchResults() }
                .buttonStyle(.plain)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.peach)
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .center)
                .padding(.vertical, 6)
                .accessibilityLabel(ContentSearchText.WeakMatch.showTwoHundredMoreAccessibility)
                .background(
                    LayoutMarker(
                        name: "content-search-grid-show-more",
                        label: ContentSearchText.WeakMatch.showTwoHundredMore
                    )
                )
        }
    }
}

// MARK: - Accueil et messages

private struct WelcomeView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "photo.stack")
                .font(.system(size: 46, weight: .light))
                .foregroundStyle(Theme.copper)
            Text(L10n.text("WelcomeView.aucuneBibliotheque"))
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            Text(LibraryText.welcomeDetail)
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
            Button(L10n.text("WelcomeView.choisirDossier")) { model.addFolder() }
                .buttonStyle(PeachButtonStyle())
                .padding(.top, 4)
        }
        .padding(40)
    }
}

struct ContentSearchGridStatus: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.copper.opacity(0.5), lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(text)
        .accessibilityAddTraits(.updatesFrequently)
        .background(LayoutMarker(name: "content-search-grid-status", label: text))
    }
}

struct MessageView: View {
    let symbol: String
    let title: String
    let detail: String?
    var showsProgress = false

    var body: some View {
        VStack(spacing: 12) {
            if showsProgress {
                ProgressView().controlSize(.regular)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: 38, weight: .light))
                    .foregroundStyle(Theme.copper)
            }
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            if let detail {
                Text(detail)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Région mesurable par les tests de disposition. Elle ne dessine rien et ne reçoit pas les clics.
/// Le libellé et la valeur, quand ils sont fournis, reprennent ceux annoncés par le contrôle :
/// les tests lisent cette vue, VoiceOver lit le contrôle SwiftUI.
struct LayoutMarker: NSViewRepresentable {
    var name: String
    var label: String = ""
    var value: String = ""
    var enabled: Bool? = nil

    func makeNSView(context: Context) -> MarkerView {
        let view = MarkerView()
        apply(to: view)
        return view
    }

    func updateNSView(_ view: MarkerView, context: Context) {
        apply(to: view)
    }

    private func apply(to view: MarkerView) {
        view.setAccessibilityIdentifier(name)
        view.setAccessibilityLabel(label.isEmpty ? nil : label)
        view.setAccessibilityValue(value.isEmpty ? nil : value)
        view.markerEnabled = enabled
    }

    final class MarkerView: NSView {
        var markerEnabled: Bool?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func isAccessibilityElement() -> Bool { false }
        override func isAccessibilityEnabled() -> Bool { markerEnabled ?? super.isAccessibilityEnabled() }
    }
}
