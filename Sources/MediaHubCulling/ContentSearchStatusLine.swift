import CullingMedia
import SwiftUI

/// Ligne d'état unifiée (047) : segment principal, actions et bandeaux prioritaires.
struct ContentSearchStatusLine: View {
    @ObservedObject var model: AppModel
    var includeOuterBanner: Bool = true
    var includeNominalRow: Bool = true
    /// La rangée des pastilles a déjà « Tout effacer » : ne pas le redessiner ici.
    var nominalOmitsClear: Bool = false

    var body: some View {
        if let presentation = model.contentSearchStatusLineModel {
            VStack(alignment: .leading, spacing: 6) {
                if includeOuterBanner {
                    priorityBanner(presentation)
                    if case let .weakBanner046(weak) = presentation.surface {
                        weakMatchBanner(weak)
                    }
                }
                if includeNominalRow, showsNominalRow(presentation) {
                    nominalRow(presentation)
                }
            }
        }
    }

  private func showsNominalRow(_ presentation: ContentSearchStatusLineModel) -> Bool {
        switch presentation.surface {
        case .priorityBanner:
            return false
        case .weakBanner046, .line:
            return !presentation.primarySegment.isEmpty || !presentation.actions.isEmpty
                || presentation.showsTransientSpinner
        }
    }

    @ViewBuilder
    private func priorityBanner(_ presentation: ContentSearchStatusLineModel) -> some View {
        if case let .priorityBanner(kind) = presentation.surface {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(presentation.primarySegment)
                    .foregroundStyle(Theme.peach)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                bannerActions(kind, presentation: presentation)
            }
            .font(.system(size: 12.5))
            .foregroundStyle(Theme.textSecondary)
            .frame(maxHeight: 56, alignment: .leading)
            .accessibilityElement(children: .contain)
            .background(LayoutMarker(name: "content-search-priority-banner", label: presentation.primarySegment))
            .accessibilityLabel(presentation.accessibilitySummary)
        }
    }

    @ViewBuilder
    private func bannerActions(
        _ kind: ContentSearchStatusLineModel.ErrorKind,
        presentation: ContentSearchStatusLineModel
    ) -> some View {
        switch kind {
        case .modelBlocked:
            statusButton(.openSettings, title: ContentSearchText.StatusLine.openSettings, marker: "content-search-open-settings")
        case .searchFailed:
            HStack(spacing: 8) {
                statusButton(.retrySearch, title: ContentSearchText.StatusLine.retrySearch, marker: "content-search-retry")
                statusButton(.clearContentSearch, title: ContentSearchText.StatusLine.clearContentSearch, marker: "content-search-clear")
            }
        }
    }

    private func weakMatchBanner(_ presentation: ContentSearchL10n.WeakMatchPresentation) -> some View {
        ViewThatFits(in: .horizontal) {
            weakMatchWide(presentation)
            weakMatchNarrow(presentation)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Theme.separator, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ContentSearchText.WeakMatch.bannerAccessibility)
        .background(LayoutMarker(
            name: "content-search-weak-banner",
            label: ContentSearchText.WeakMatch.bannerTitle,
            value: presentation.bannerSubtitle ?? ""
        ))
    }

    private func weakMatchWide(_ presentation: ContentSearchL10n.WeakMatchPresentation) -> some View {
        HStack(alignment: .center, spacing: 12) {
            weakMatchIcon
            weakMatchCopy(presentation)
                .frame(minWidth: 140, alignment: .leading)
            Spacer(minLength: 8)
            if presentation.showDespiteWeakMatchButton {
                weakMatchButton
            }
        }
    }

    private func weakMatchNarrow(_ presentation: ContentSearchL10n.WeakMatchPresentation) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                weakMatchIcon
                weakMatchCopy(presentation)
            }
            if presentation.showDespiteWeakMatchButton {
                weakMatchButton
            }
        }
    }

    private var weakMatchIcon: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.peach)
                .accessibilityHidden(true)
            Rectangle()
                .fill(Theme.separator)
                .frame(width: 1, height: 28)
                .accessibilityHidden(true)
        }
    }

    private func weakMatchCopy(_ presentation: ContentSearchL10n.WeakMatchPresentation) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(presentation.bannerTitle ?? "")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            if let subtitle = presentation.bannerSubtitle {
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
        }
    }

    private var weakMatchButton: some View {
        Button(ContentSearchText.WeakMatch.showDespiteButton) {
            model.setContentSearchShowDespiteWeakMatch()
        }
        .buttonStyle(QuietButtonStyle())
        .focusable(false)
        .fixedSize()
        .accessibilityLabel(ContentSearchText.WeakMatch.showDespiteAccessibility)
        .background(LayoutMarker(name: "content-search-show-despite", label: ContentSearchText.WeakMatch.showDespiteButton))
    }

    private func nominalRow(_ presentation: ContentSearchStatusLineModel) -> some View {
        HStack(alignment: .center, spacing: 8) {
            if presentation.showsTransientSpinner {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.7)
                    .frame(width: 14, height: 14)
                    .accessibilityHidden(true)
            }
            statusLabel(presentation)
            Spacer(minLength: 4)
            statusActions(presentation)
        }
        .font(.system(size: 12.5))
        .frame(minHeight: 24, maxHeight: 28, alignment: .center)
        .accessibilityElement(children: .contain)
        .background(LayoutMarker(name: "content-search-status-line", label: presentation.accessibilitySummary))
        .accessibilityLabel(presentation.accessibilitySummary)
    }

    @ViewBuilder
    private func statusLabel(_ presentation: ContentSearchStatusLineModel) -> some View {
        let finished = ContentSearchText.Analysis.finished
        let tint = presentation.showsTransientSpinner ? Theme.peach : Theme.textSecondary
        if presentation.secondarySegment == finished, !presentation.primarySegment.isEmpty {
            Text(presentation.primarySegment)
                .lineLimit(1)
                .truncationMode(.middle)
                .foregroundStyle(tint)
            finishedMark
            Text(finished)
                .lineLimit(1)
                .foregroundStyle(tint)
        } else if presentation.primarySegment == finished
            || (presentation.primarySegment.isEmpty && presentation.secondarySegment == finished)
        {
            finishedMark
            Text(finished)
                .lineLimit(1)
                .foregroundStyle(tint)
        } else {
            Text(displayText(presentation))
                .lineLimit(1)
                .truncationMode(.middle)
                .foregroundStyle(tint)
        }
    }

    private var finishedMark: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Theme.textSecondary)
            .accessibilityHidden(true)
    }

    private func displayText(_ presentation: ContentSearchStatusLineModel) -> String {
        if let secondary = presentation.secondarySegment, !secondary.isEmpty, !presentation.primarySegment.isEmpty {
            return Format.middleDotPair(presentation.primarySegment, secondary)
        }
        if !presentation.primarySegment.isEmpty { return presentation.primarySegment }
        return presentation.secondarySegment ?? ""
    }

    @ViewBuilder
    private func statusActions(_ presentation: ContentSearchStatusLineModel) -> some View {
        let actions = presentation.actions.filter { nominalOmitsClear ? $0 != .clearContentSearch : true }
        let overflow = actions.filter { $0 != .details }
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 6) {
                ForEach(actions, id: \.self) { action in
                    inlineAction(action)
                }
            }
            HStack(alignment: .center, spacing: 6) {
                compactDetailsMenu(overflow: overflow)
            }
        }
    }

    @ViewBuilder
    private func inlineAction(_ action: ContentSearchStatusAction) -> some View {
        switch action {
        case .pause, .resume, .resumeDespiteSystem, .cancelAutoStart, .analyze, .refresh, .details,
             .clearContentSearch, .openSettings, .retrySearch:
            if action == .details {
                detailsTrigger(title: title(for: action), marker: marker(for: action))
            } else {
                statusButton(action, title: title(for: action), marker: marker(for: action))
            }
        }
    }

    private func compactDetailsMenu(overflow: [ContentSearchStatusAction]) -> some View {
        Menu {
            Button(ContentSearchText.Header.detailsAccessibility) { model.isContentSearchDetailsPresented = true }
            if !overflow.isEmpty {
                Divider()
                ForEach(overflow, id: \.self) { action in
                    Button(title(for: action)) { perform(action) }
                        .accessibilityLabel(ContentSearchStatusLineComposer.accessibilityLabel(for: action))
                }
            }
        } label: {
            Text(ContentSearchText.StatusLine.detailsMenu)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.peach)
                .frame(minWidth: 28, minHeight: 28)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityLabel(ContentSearchText.Header.detailsAccessibility)
        .background(LayoutMarker(name: "content-search-details-menu", label: ContentSearchText.StatusLine.detailsMenu))
        .popover(isPresented: $model.isContentSearchDetailsPresented, arrowEdge: .bottom) {
            ContentSearchDetailsPopover(model: model)
        }
    }

    private func detailsTrigger(title: String, marker: String) -> some View {
        Button(title) { model.isContentSearchDetailsPresented = true }
            .buttonStyle(.plain)
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(Theme.peach)
            .frame(minWidth: 28, minHeight: 28)
            .accessibilityLabel(ContentSearchText.Header.detailsAccessibility)
            .background(LayoutMarker(name: marker, label: title))
            .popover(isPresented: $model.isContentSearchDetailsPresented, arrowEdge: .bottom) {
                ContentSearchDetailsPopover(model: model)
            }
    }

    private func title(for action: ContentSearchStatusAction) -> String {
        switch action {
        case .pause: return ContentSearchText.Analysis.pauseButton
        case .resume: return ContentSearchText.Analysis.resumeButton
        case .resumeDespiteSystem: return ContentSearchText.Analysis.resumeDespiteSystemButton
        case .cancelAutoStart: return ContentSearchText.Analysis.autoStartCancel
        case .analyze: return ContentSearchText.analyzeButton
        case .refresh: return ContentSearchText.Header.refreshButton
        case .details: return ContentSearchText.Header.detailsButton
        case .clearContentSearch: return ContentSearchText.StatusLine.clearContentSearch
        case .openSettings: return ContentSearchText.StatusLine.openSettings
        case .retrySearch: return ContentSearchText.StatusLine.retrySearch
        }
    }

    private func marker(for action: ContentSearchStatusAction) -> String {
        switch action {
        case .pause: return "content-search-pause"
        case .resume: return "content-search-resume"
        case .resumeDespiteSystem: return "content-search-resume-despite"
        case .cancelAutoStart: return "content-search-auto-start-cancel"
        case .analyze: return "content-search-analyze"
        case .refresh: return "content-search-refresh"
        case .details: return "content-search-details"
        case .clearContentSearch: return "content-search-clear"
        case .openSettings: return "content-search-open-settings"
        case .retrySearch: return "content-search-retry"
        }
    }

    private func statusButton(_ action: ContentSearchStatusAction, title: String, marker: String) -> some View {
        Group {
            if action == .resumeDespiteSystem {
                Button(title) { model.requestResumeSemanticAnalysisDespiteSystemConditions() }
                    .confirmationDialog(
                        ContentSearchText.Analysis.resumeDespiteSystemButton,
                        isPresented: Binding(
                            get: { model.isSemanticResumeDespiteSystemConfirmationPresented },
                            set: { if !$0 { model.cancelResumeDespiteSystemConfirmation() } }
                        ),
                        titleVisibility: .visible
                    ) {
                        Button(ContentSearchText.Analysis.resumeDespiteSystemButton) {
                            model.confirmResumeSemanticAnalysisDespiteSystemConditions()
                        }
                        Button(FilterBarText.cancel, role: .cancel) { model.cancelResumeDespiteSystemConfirmation() }
                    } message: {
                        Text(ContentSearchText.Analysis.resumeDespiteSystemWarning)
                    }
            } else {
                Button(title) { perform(action) }
            }
        }
        .buttonStyle(.plain)
        .font(.system(size: 12.5, weight: .medium))
        .foregroundStyle(Theme.peach)
        .frame(minWidth: 28, minHeight: 28)
        .accessibilityLabel(ContentSearchStatusLineComposer.accessibilityLabel(for: action))
        .background(LayoutMarker(name: marker, label: title))
    }

    private func perform(_ action: ContentSearchStatusAction) {
        switch action {
        case .pause: model.pauseSemanticAnalysis()
        case .resume: model.resumeSemanticAnalysis()
        case .resumeDespiteSystem: break
        case .cancelAutoStart: model.cancelSemanticAutoStartFromUser()
        case .analyze: model.startSemanticIndexing()
        case .refresh: model.refreshContentSearchFromCorpus()
        case .details: model.isContentSearchDetailsPresented = true
        case .clearContentSearch: model.removeContentSearchChip()
        case .openSettings: model.requestInspectorSettingsForContentSearchModel()
        case .retrySearch: model.retryActiveContentSearch()
        }
    }
}