import CullingMedia
import SwiftUI

/// Ligne d'état unifiée (047) : segment principal, actions et bandeaux prioritaires.
struct ContentSearchStatusLine: View {
    @ObservedObject var model: AppModel
    var includeOuterBanner: Bool = true
    var includeNominalRow: Bool = true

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
        VStack(alignment: .leading, spacing: 4) {
            Text(presentation.bannerTitle ?? "")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Theme.peach)
            if let subtitle = presentation.bannerSubtitle {
                Text(subtitle)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            if presentation.showDespiteWeakMatchButton {
                Button(ContentSearchText.WeakMatch.showDespiteButton) {
                    model.setContentSearchShowDespiteWeakMatch()
                }
                .buttonStyle(.plain)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.peach)
                .frame(minHeight: 28, alignment: .leading)
                .accessibilityLabel(ContentSearchText.WeakMatch.showDespiteAccessibility)
                .background(LayoutMarker(name: "content-search-show-despite", label: ContentSearchText.WeakMatch.showDespiteButton))
            }
        }
        .font(.system(size: 12.5))
        .foregroundStyle(Theme.textSecondary)
        .frame(maxHeight: 56, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ContentSearchText.WeakMatch.bannerAccessibility)
        .background(LayoutMarker(name: "content-search-weak-banner", label: ContentSearchText.WeakMatch.bannerTitle))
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
            Text(displayText(presentation))
                .lineLimit(1)
                .truncationMode(.middle)
                .foregroundStyle(presentation.showsTransientSpinner ? Theme.peach : Theme.textSecondary)
            Spacer(minLength: 4)
            statusActions(presentation)
        }
        .font(.system(size: 12.5))
        .frame(minHeight: 24, maxHeight: 28, alignment: .center)
        .accessibilityElement(children: .contain)
        .background(LayoutMarker(name: "content-search-status-line", label: presentation.accessibilitySummary))
        .accessibilityLabel(presentation.accessibilitySummary)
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
        let actions = presentation.actions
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