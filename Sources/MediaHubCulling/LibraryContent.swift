import CullingCore
import SwiftUI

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

struct LibraryContent: View {
    @ObservedObject var model: AppModel
    let library: Bibliotheque

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Vue agrandie : le nom, le nombre et « Mots-clés » disparaissent tout de suite,
            // même hors plein écran, et ne gardent aucune place. Ils reviennent avec la grille.
            // Le filtre, la liste et la sélection restent dans le modèle.
            if !model.viewerSession.isViewerOpen, !model.viewerSession.isComparing {
                header.zIndex(model.presentation.openMenu == nil ? 0 : 1)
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
                if !model.viewerSession.isViewerOpen {
                    KeywordFilterBar(model: model)
                }
            }
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(nil, value: model.viewerSession.isViewerOpen)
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
                model.libraryRun.activeRun, discovery: model.libraryRun.discovery, indexing: model.libraryRun.keywordIndexing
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
            if let panel = model.contentSearchState.contentSearchPanelPresentation {
                ContentSearchStatePanel(model: model, presentation: panel)
            }
            if !model.filterBar.filters.isEmpty || model.isProximitySearchActive {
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
        if case let .running(found) = model.libraryRun.discovery, model.libraryRun.activeRun != .refresh {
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
        if case .running = model.libraryRun.discovery, model.libraryRun.activeRun != .refresh { return true }
        return false
    }

    /// Mentions d'état actuelles : bibliothèque indisponible, lecture des mots-clés, synchronisation des choix.
    private var hasStatusLine: Bool {
        if discoveryRunning { return false }
        if library.state != .online && !model.photos.isEmpty { return true }
        if case .running = model.libraryRun.keywordIndexing, model.libraryRun.activeRun != .refresh { return true }
        if case .running = model.decisionState.pickSync { return true }
        return model.decisionState.pickAttention.writeFailures > 0
    }

    private var statusLine: some View {
        FlowLayout(spacing: 8, rowSpacing: 4) {
            if library.state != .online && !model.photos.isEmpty {
                Text(L10n.text("LibraryContent.unavailablePhotos")).lineLimit(1)
            }
            if case let .running(done, total) = model.libraryRun.keywordIndexing, model.libraryRun.activeRun != .refresh {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.7)
                        .frame(width: 14, height: 14)
                    Text(total > 0 ? L10n.text("LibraryActivityText.readingProgress", L10n.number(done), L10n.number(total)) : L10n.text("LibraryContent.lectureMotsClesPersonnes"))
                        .lineLimit(1)
                }
            }
            if case let .running(done, total) = model.decisionState.pickSync {
                Text(PickSyncText.progress(done: done, total: total)).lineLimit(1)
            } else if model.decisionState.pickAttention.writeFailures > 0 {
                Text(PickSyncText.failures(model.decisionState.pickAttention.writeFailures)).lineLimit(1)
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
                if case .running = model.libraryRun.discovery {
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
        } else if model.displayedPhotos.isEmpty, !model.filterBar.filters.isEmpty {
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
        } else if model.displayedPhotos.isEmpty, model.viewScope.keywordFilter != nil {
            // Filtre sans résultat : la barre reste, le filtre n'est pas retiré seul.
            VStack(spacing: 14) {
                MessageView(symbol: "tag.slash", title: KeywordFilterText.noResult, detail: nil)
                Button(L10n.text("LibraryContent.retirerFiltre")) { model.clearKeywordFilter() }
                    .buttonStyle(QuietButtonStyle())
                    .focusable(false)
                    .padding(.bottom, 40)
            }
        } else if model.displayedPhotos.isEmpty, model.viewScope.activePerson != nil {
            // Personne sans photo : la vue reste, elle ne se ferme jamais seule.
            VStack(spacing: 14) {
                MessageView(symbol: "person.crop.circle.badge.questionmark", title: PeopleText.noPhoto, detail: nil)
                Button(PeopleText.leave) { model.leavePerson() }
                    .buttonStyle(QuietButtonStyle())
                    .focusable(false)
                    .padding(.bottom, 40)
            }
        } else if model.displayedPhotos.isEmpty, model.viewScope.activeNoteFilter != nil {
            VStack(spacing: 14) {
                MessageView(symbol: "star.slash", title: L10n.text("LibraryContent.aucunePhotoPourCetteNote"), detail: nil)
                Button(L10n.text("LibraryContent.retirerFiltre")) { model.clearNoteFilter() }
                    .buttonStyle(QuietButtonStyle())
                    .focusable(false)
                    .padding(.bottom, 40)
            }
        } else if model.displayedPhotos.isEmpty, model.viewScope.activePeriod != nil {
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
