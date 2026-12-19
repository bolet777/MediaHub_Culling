import AppKit
import CullingCore
import CullingMedia
import SwiftUI

// MARK: - En-tête du résultat (recherche par contenu)

/// Bandeaux prioritaires sous la ligne pastille (047).
struct ContentSearchResultHeader: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if model.isContentSearchActive {
            ContentSearchStatusLine(model: model, includeOuterBanner: true, includeNominalRow: false)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textSecondary)
                .background(LayoutMarker(name: "content-search-header", label: model.contentSearchHeaderAccessibilityLabel()))
                .accessibilityElement(children: .contain)
                .accessibilityLabel(model.contentSearchHeaderAccessibilityLabel())
        }
    }
}

@ViewBuilder
private func contentSearchLimitsBody(fontSize: CGFloat = 12) -> some View {
    VStack(alignment: .leading, spacing: 4) {
        Text(ContentSearchText.Limits.approximate)
        Text(ContentSearchText.Limits.noCounting)
        Text(ContentSearchText.Limits.negation)
        Text(ContentSearchText.Limits.names)
        Text(ContentSearchText.Limits.textInImage)
        Text(ContentSearchText.Limits.metadata)
    }
    .font(.system(size: fontSize))
    .foregroundStyle(Theme.textSecondary)
    .padding(.top, fontSize <= 12 ? 4 : 0)
}

struct ContentSearchLimitsSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ContentSearchText.limitsTitle)
                .font(.headline)
            contentSearchLimitsBody(fontSize: 13)
            Spacer()
            Button(ContentSearchText.Panel.close) { dismiss() }
                .buttonStyle(PeachButtonStyle())
        }
        .padding(20)
        .frame(width: 420)
        .accessibilityElement(children: .contain)
    }
}

private struct ContentSearchAnalysisControlButtons: View {
    @ObservedObject var model: AppModel
    var presentation: ContentSearchAnalysisPresentation?

    var body: some View {
        HStack(spacing: 8) {
            if presentation?.showsAutoStartCancelButton == true {
                Button(ContentSearchText.Analysis.autoStartCancel) { model.cancelSemanticAutoStartFromUser() }
                    .buttonStyle(.plain)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.peach)
                    .frame(minHeight: 28)
                    .accessibilityLabel(ContentSearchText.Analysis.autoStartCancelAccessibility)
            }
            if presentation?.showsPauseButton == true {
                Button(ContentSearchText.Analysis.pauseButton) { model.pauseSemanticAnalysis() }
                    .buttonStyle(.plain)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.peach)
                    .frame(minHeight: 28)
                    .accessibilityLabel(ContentSearchText.Analysis.pauseButtonAccessibility)
            }
            if presentation?.showsResumeButton == true {
                Button(ContentSearchText.Analysis.resumeButton) { model.resumeSemanticAnalysis() }
                    .buttonStyle(.plain)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.peach)
                    .frame(minHeight: 28)
                    .accessibilityLabel(ContentSearchText.Analysis.resumeButtonAccessibility)
            }
            if presentation?.showsResumeDespiteSystemButton == true {
                Button(ContentSearchText.Analysis.resumeDespiteSystemButton) {
                    model.requestResumeSemanticAnalysisDespiteSystemConditions()
                }
                .buttonStyle(.plain)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.peach)
                    .frame(minHeight: 28)
                .accessibilityLabel(ContentSearchText.Analysis.resumeDespiteSystemAccessibility)
            }
        }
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
            Button(L10n.text("FilterBarText.cancel"), role: .cancel) { model.cancelResumeDespiteSystemConfirmation() }
        } message: {
            Text(ContentSearchText.Analysis.resumeDespiteSystemWarning)
        }
    }
}

private struct ContentSearchAnalyzeButton: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Button(ContentSearchText.analyzeButton) { model.startSemanticIndexing() }
            .buttonStyle(.plain)
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(Theme.peach)
            .frame(minWidth: 28, minHeight: 28)
            .accessibilityLabel(ContentSearchText.analyzeButtonAccessibility)
    }
}

struct ContentSearchDetailsPopover: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(ContentSearchText.Details.popoverTitle)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            if let coverage = model.contentSearchController?.lastCoverage {
                if coverage.eligible > 0 {
                    countedRow(
                        label: ContentSearchText.Details.analyzed,
                        count: coverage.eligible
                    )
                }
                ForEach(ContentSearchDetailsFormatting.rows(coverage: coverage), id: \.0) { row in
                    Text(L10n.text("ContentSearchDetailsPopover.detailLine", row.1, row.0))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                }
                ForEach(ContentSearchDetailsFormatting.legacyHeaderLines(coverage: coverage), id: \.self) { line in
                    Text(line)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.peach)
                }
            }
            if let presentation = model.contentSearchAnalysisPresentation {
                Text(presentation.primaryStatusText)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityLabel(presentation.accessibilityLabel)
                ContentSearchAnalysisControlButtons(model: model, presentation: presentation)
                if presentation.showsAnalyzeButton {
                    ContentSearchAnalyzeButton(model: model)
                }
            }
            Button(ContentSearchText.Details.limitsLink) {
                model.contentSearchState.isContentSearchDetailsPresented = false
                model.contentSearchState.isContentSearchLimitsPresented = true
            }
            .buttonStyle(.plain)
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(Theme.peach)
            .frame(minHeight: 28, alignment: .leading)
            .accessibilityLabel(ContentSearchText.limitsFieldAccessibility)
            Button(ContentSearchText.Details.analysisSettingsLink) {
                model.contentSearchState.isContentSearchDetailsPresented = false
                model.requestInspectorSettingsForContentSearchModel()
            }
            .buttonStyle(.plain)
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(Theme.peach)
            .frame(minHeight: 28, alignment: .leading)
            .accessibilityLabel(ContentSearchText.Details.analysisSettingsLink)
            Button(ContentSearchText.Panel.close) { model.contentSearchState.isContentSearchDetailsPresented = false }
                .buttonStyle(PeachButtonStyle())
        }
        .padding(16)
        .frame(width: 360, alignment: .leading)
        .onExitCommand { model.contentSearchState.isContentSearchDetailsPresented = false }
        .background(LayoutMarker(name: "content-search-details-popover", label: ContentSearchText.Details.popoverTitle))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ContentSearchText.Details.popoverTitle)
    }

    private func countedRow(label: String, count: Int) -> some View {
        Text(L10n.text("ContentSearchDetailsPopover.detailNumber", label, count.formatted(.number.locale(AppLocale.formatting))))
            .font(.system(size: 13))
            .foregroundStyle(Theme.textSecondary)
    }
}
