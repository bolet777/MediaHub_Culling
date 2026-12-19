import AppKit
import CullingCore
import CullingMedia
import SwiftUI

// MARK: - Panneau « Filtrer les photos »

/// Voile sous le panneau : couvre la grille, la barre latérale et l'aperçu, pas l'en-tête. Un clic l'abandonne.
struct FilterVeil: View {
    /// Commande seulement : le voile n'affiche aucun état.
    let model: AppModel
    var name = "filter-panel-veil"

    var body: some View {
        Button { model.abandonFilterDraft() } label: {
            Color.black.opacity(0.4).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .background(LayoutMarker(name: name))
        .accessibilityHidden(true)
    }
}

/// Pose le voile et le panneau au-dessus de la colonne centrale, sous l'en-tête (pastilles comprises) : un seul clic
/// atteint une pastille ou « Tout effacer » pendant que le panneau est ouvert.
struct FilterPanelOverlay: View {
    let model: AppModel
    /// Seule l'ouverture de la session décide de la présence du panneau (slice 065).
    @ObservedObject private var panel: FilterPanelModel
    let anchors: FilterPanelAnchors
    static let panelWidth: CGFloat = 340

    init(model: AppModel, anchors: FilterPanelAnchors) {
        self.model = model
        _panel = ObservedObject(wrappedValue: model.filterPanelModel)
        self.anchors = anchors
    }

    var body: some View {
        // Sans panneau ouvert, pas de GeometryReader : sinon il prend toute la colonne et perturbe
        // la disposition quand l’en-tête change (ex. panneau d’état en mode Contenu).
        if panel.isOpen, let headerAnchor = anchors.header {
            GeometryReader { proxy in
                let frame = proxy[headerAnchor]
                let top = frame.maxY
                // « Filtres » est au bout de la deuxième ligne : le panneau s'aligne sur le bord droit de l'en-tête.
                let x = max(8, min(frame.maxX - 24 - Self.panelWidth, proxy.size.width - Self.panelWidth - 8))
                ZStack(alignment: .topLeading) {
                    FilterVeil(model: model)
                        .frame(width: proxy.size.width, height: max(0, proxy.size.height - top))
                        .offset(y: top)
                    FilterPanelView(model: model, maxHeight: max(180, proxy.size.height - top - 12))
                        .offset(x: x, y: top + 4)
                }
            }
        }
    }
}

private struct PanelContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Une section du panneau : son titre, le résumé du brouillon, et son contenu quand elle est déployée.
private struct FilterPanelSection<Content: View>: View {
    let title: String
    let summary: String
    let active: Bool
    let expanded: Bool
    let marker: String
    let toggle: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.textTertiary)
                .accessibilityHidden(true)
            Button(action: toggle) {
                HStack(spacing: 8) {
                    if active {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.copper)
                            .accessibilityHidden(true)
                    }
                    Text(summary)
                        .font(.system(size: 12.5, weight: active ? .semibold : .regular))
                        .foregroundStyle(active ? Theme.peach : Theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 4)
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(active ? Theme.copper.opacity(0.14) : Theme.background, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(active ? Theme.copper : Theme.separator, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .focusable(false)
            .background(LayoutMarker(name: marker, label: title, value: active ? L10n.text("FilterPanelSection.actif") : ""))
            .accessibilityLabel(title)
            .accessibilityValue(FilterBarText.sectionValue(summary: summary, active: active, expanded: expanded))
            if expanded {
                VStack(alignment: .leading, spacing: 2) { content() }
                    .padding(.top, 2)
            }
        }
    }
}

/// Le panneau : il travaille sur le brouillon de la session (`FilterPanelModel`). Rien n'est appliqué avant
/// « Appliquer ». `AppModel` fournit les formats de la vue, la liste des mots-clés et l'enregistrement.
struct FilterPanelView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var panel: FilterPanelModel
    let maxHeight: CGFloat
    @State private var decisionsOpen = false
    @State private var starsOpen = false
    @State private var moreOpen = false
    @State private var contentHeight: CGFloat = 0
    @FocusState private var focused: Bool

    init(model: AppModel, maxHeight: CGFloat) {
        self.model = model
        _panel = ObservedObject(wrappedValue: model.filterPanelModel)
        self.maxHeight = maxHeight
    }

    private var draft: FilterDraft { panel.draft ?? FilterDraft(model.filterBar.filters) }

    /// Formats proposés : ceux de la vue, plus ceux que le brouillon porte déjà (pour pouvoir les retirer).
    private var formats: [FileFormat] {
        let present = Set(model.availableFormats).union(draft.formats)
        return FileFormat.allCases.filter(present.contains)
    }

    var body: some View {
        let draft = self.draft
        VStack(alignment: .leading, spacing: 0) {
            Text(FilterBarText.panelTitle)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 8)
                .accessibilityAddTraits(.isHeader)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    decisions(draft)
                    stars(draft)
                    keywords(draft)
                    other(draft)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
                .background(GeometryReader { proxy in
                    Color.clear.preference(key: PanelContentHeightKey.self, value: proxy.size.height)
                })
            }
            .onPreferenceChange(PanelContentHeightKey.self) { contentHeight = $0 }
            .frame(height: max(60, min(contentHeight, maxHeight - 130)))
            .background(LayoutMarker(name: "filter-panel-scroll"))
            Divider().overlay(Theme.separator)
            footer
        }
        .frame(width: FilterPanelOverlay.panelWidth)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.copper.opacity(0.6), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 18, y: 8)
        .background(LayoutMarker(name: "filter-panel", label: FilterBarText.panelTitle))
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onExitCommand { model.abandonFilterDraft() }
        .onAppear { focused = true }
        .onChange(of: panel.focusToken) { _, _ in focused = true }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(FilterBarText.panelTitle)
        .preferredColorScheme(.dark)
    }

    private func decisions(_ draft: FilterDraft) -> some View {
        FilterPanelSection(
            title: FilterBarText.decisionSection, summary: FilterBarText.decisionSummary(draft.decisions),
            active: !draft.decisions.isEmpty, expanded: decisionsOpen, marker: "filter-section-decisions",
            toggle: { decisionsOpen.toggle() }
        ) {
            ForEach(DecisionChoice.allCases, id: \.self) { choice in
                FilterOptionRow(title: CoreModelL10n.decisionChoiceTitle(choice), selected: draft.decisions.contains(choice)) {
                    model.toggleDraftDecision(choice)
                }
            }
        }
    }

    private func stars(_ draft: FilterDraft) -> some View {
        FilterPanelSection(
            title: FilterBarText.starsSection, summary: FilterBarText.starsSummary(draft.stars),
            active: draft.stars != nil, expanded: starsOpen, marker: "filter-section-stars",
            toggle: { starsOpen.toggle() }
        ) {
            ForEach(Array(StarFilterMenu.choices.enumerated()), id: \.offset) { _, choice in
                FilterOptionRow(title: NoteFilterText.choiceTitle(choice), selected: draft.stars == choice) {
                    model.setDraftStars(draft.stars == choice ? nil : choice)
                }
            }
            if draft.stars != nil {
                Divider().padding(.vertical, 2)
                FilterOptionRow(title: FilterBarText.removeStars, selected: false) { model.setDraftStars(nil) }
            }
        }
    }

    private func keywords(_ draft: FilterDraft) -> some View {
        FilterPanelSection(
            title: FilterBarText.keywordsSection, summary: FilterBarText.keywordSummary(draft.keyword),
            active: draft.keyword != nil, expanded: model.keywordList.isOpen, marker: "filter-section-keywords",
            toggle: { if model.keywordList.isOpen { model.keywordList.release() } else { model.loadKeywordList() } }
        ) {
            if draft.keyword != nil {
                FilterOptionRow(title: FilterBarText.removeKeyword, selected: false) { model.setDraftKeyword(nil) }
            }
            KeywordListView(model: model)
        }
    }

    private func other(_ draft: FilterDraft) -> some View {
        FilterPanelSection(
            title: FilterBarText.otherFilters,
            summary: FilterDateText.otherSummary(
                range: CaptureDayRange(from: draft.captureFrom, to: draft.captureTo), formats: draft.formats
            ),
            active: !draft.formats.isEmpty || draft.captureFrom != nil || draft.captureTo != nil,
            expanded: moreOpen, marker: "filter-section-other",
            toggle: { moreOpen.toggle() }
        ) {
            FilterDateSection(model: model, draft: draft)
            if formats.isEmpty {
                Text(FilterBarText.noFormat)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.horizontal, 10)
            }
            ForEach(formats, id: \.self) { format in
                FilterOptionRow(title: format.title, selected: draft.formats.contains(format)) {
                    model.toggleDraftFormat(format)
                }
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.offersSmartCollectionSave {
                Button { model.requestSavingSmartCollection() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "folder.badge.plus").accessibilityHidden(true)
                        Text(FilterBarText.save).lineLimit(1).truncationMode(.tail)
                    }
                }
                .buttonStyle(QuietButtonStyle())
                .focusable(false)
                .disabled(!model.canSaveCollection)
                .background(LayoutMarker(name: "save-smart-collection-panel", label: FilterBarText.saveAccessibility))
                .accessibilityLabel(FilterBarText.saveAccessibility)
                .help(model.smartCollectionSaveHelp)
            }
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button(FilterBarText.close) { model.abandonFilterDraft() }
                    .buttonStyle(QuietButtonStyle())
                    .keyboardShortcut(.cancelAction)
                    .background(LayoutMarker(name: "filter-panel-close", label: FilterBarText.close))
                    .accessibilityHint(L10n.text("FilterPanelView.fermePanneauSansRienAppliquer"))
                Button(FilterBarText.apply) { model.applyFilterDraft() }
                    .buttonStyle(PeachButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .background(LayoutMarker(name: "filter-panel-apply", label: FilterBarText.apply))
            }
        }
        .padding(14)
    }
}
