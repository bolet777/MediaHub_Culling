import SwiftUI

struct ContentSearchSettingsRow: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(ContentSearchText.Settings.advancedTitle)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
                .accessibilityAddTraits(.isHeader)
            if !sourceLine.isEmpty {
                Text(sourceLine)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityLabel(sourceLine)
                    .background(LayoutMarker(name: "content-search-model-source", label: sourceLine))
            }
            if let notice = model.semanticModel.contentSearchMigrationNotice {
                Text(ContentSearchText.migrationNotice(notice))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityLabel(ContentSearchText.migrationNotice(notice))
                    .background(
                        LayoutMarker(
                            name: "content-search-migration-notice",
                            label: ContentSearchText.migrationNotice(notice)
                        )
                    )
            }
            if let failure = model.semanticModel.semanticModelMaintenanceFailure {
                Text(failure)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(failure)
                    .background(LayoutMarker(name: "content-search-model-maintenance-failure", label: failure))
            }
            replaceButton
            if model.semanticModel.contentSearchModelSource == .userReplacement {
                restoreButton
            }
            if showsDuplicateRemoval {
                removeDuplicateButton
            } else if showsPreviousRemoval {
                removePreviousButton
            }
            autoAnalyzeToggle
            skipOnBatteryToggle
        }
        .background(LayoutMarker(name: "content-search-settings"))
        .accessibilityElement(children: .contain)
        .confirmationDialog(
            ContentSearchText.Settings.replaceConfirmationTitle,
            isPresented: Binding(
                get: { model.semanticModel.pendingSemanticModelReplacement },
                set: { if !$0 { model.cancelSemanticModelReplacement() } }
            ),
            titleVisibility: .visible
        ) {
            Button(ContentSearchText.Settings.replaceButton) { model.confirmSemanticModelReplacement() }
                .accessibilityLabel(ContentSearchText.Settings.replaceAccessibility)
            Button(FilterBarText.cancel, role: .cancel) { model.cancelSemanticModelReplacement() }
        } message: {
            Text(ContentSearchText.Settings.replaceConfirmation)
        }
        .confirmationDialog(
            ContentSearchText.Settings.restoreConfirmationTitle,
            isPresented: Binding(
                get: { model.semanticModel.pendingSemanticModelRestore },
                set: { if !$0 { model.cancelSemanticModelRestore() } }
            ),
            titleVisibility: .visible
        ) {
            Button(ContentSearchText.Settings.restoreButton, role: .destructive) {
                model.confirmSemanticModelRestore()
            }
            .accessibilityLabel(ContentSearchText.Settings.restoreAccessibility)
            Button(FilterBarText.cancel, role: .cancel) { model.cancelSemanticModelRestore() }
        } message: {
            Text(ContentSearchText.Settings.restoreConfirmation)
        }
        .confirmationDialog(
            showsDuplicateRemoval
                ? ContentSearchText.Settings.removeDuplicate
                : ContentSearchText.Settings.removePrevious,
            isPresented: Binding(
                get: { model.semanticModel.pendingRedundantImportRemoval },
                set: { if !$0 { model.cancelRedundantImportRemoval() } }
            ),
            titleVisibility: .visible
        ) {
            Button(
                showsDuplicateRemoval
                    ? ContentSearchText.Settings.removeDuplicate
                    : ContentSearchText.Settings.removePrevious,
                role: .destructive
            ) {
                model.confirmRedundantImportRemoval()
            }
            .accessibilityLabel(
                showsDuplicateRemoval
                    ? ContentSearchText.Settings.removeDuplicateAccessibility
                    : ContentSearchText.Settings.removePreviousAccessibility
            )
            Button(FilterBarText.cancel, role: .cancel) { model.cancelRedundantImportRemoval() }
        } message: {
            Text(ContentSearchText.Settings.removeCopyConfirmation)
        }
    }

    private var replaceButton: some View {
        Button(action: { model.requestSemanticModelReplacement() }) {
            Text(ContentSearchText.Settings.replaceButton)
                .font(.system(size: 12.5))
                .multilineTextAlignment(.leading)
        }
        .buttonStyle(QuietButtonStyle())
        .disabled(model.semanticModel.contentSearchModelAvailability == .verifying || isImporting)
        .accessibilityLabel(ContentSearchText.Settings.replaceAccessibility)
        .background(
            LayoutMarker(
                name: "content-search-replace-model",
                label: ContentSearchText.Settings.replaceAccessibility
            )
        )
    }

    private var restoreButton: some View {
        Button(action: { model.requestSemanticModelRestore() }) {
            Text(ContentSearchText.Settings.restoreButton)
                .font(.system(size: 12.5))
                .multilineTextAlignment(.leading)
        }
        .buttonStyle(QuietButtonStyle())
        .disabled(isImporting)
        .accessibilityLabel(ContentSearchText.Settings.restoreAccessibility)
        .background(
            LayoutMarker(
                name: "content-search-restore-embedded-model",
                label: ContentSearchText.Settings.restoreAccessibility
            )
        )
    }

    private var removeDuplicateButton: some View {
        Button(action: { model.requestRedundantImportRemoval() }) {
            Text(ContentSearchText.Settings.removeDuplicate)
                .font(.system(size: 12.5))
                .multilineTextAlignment(.leading)
        }
        .buttonStyle(QuietButtonStyle())
        .disabled(isImporting)
        .accessibilityLabel(ContentSearchText.Settings.removeDuplicateAccessibility)
        .background(
            LayoutMarker(
                name: "content-search-remove-duplicate-model",
                label: ContentSearchText.Settings.removeDuplicateAccessibility
            )
        )
    }

    private var removePreviousButton: some View {
        Button(action: { model.requestRedundantImportRemoval() }) {
            Text(ContentSearchText.Settings.removePrevious)
                .font(.system(size: 12.5))
                .multilineTextAlignment(.leading)
        }
        .buttonStyle(QuietButtonStyle())
        .disabled(isImporting)
        .accessibilityLabel(ContentSearchText.Settings.removePreviousAccessibility)
        .background(
            LayoutMarker(
                name: "content-search-remove-previous-model",
                label: ContentSearchText.Settings.removePreviousAccessibility
            )
        )
    }

    private var sourceLine: String {
        switch model.semanticModel.contentSearchModelAvailability {
        case .verifying:
            return ContentSearchText.Panel.verifyingTitle
        case let .invalid(notice):
            return ContentSearchL10n.semanticNotice(notice)
        case .absent:
            return ContentSearchText.Panel.noModelTitle
        case let .importing(step):
            return step
        case .ready:
            switch model.semanticModel.contentSearchModelSource {
            case .embedded:
                return ContentSearchText.Settings.embedded
            case .userReplacement:
                return ContentSearchText.Settings.replacement
            case .developmentOverride, .none:
                return ""
            }
        }
    }

    private var isImporting: Bool {
        if case .importing = model.semanticModel.contentSearchModelAvailability { return true }
        return false
    }

    private var showsDuplicateRemoval: Bool {
        model.semanticModel.contentSearchModelSource == .embedded && model.semanticModel.contentSearchMigrationNotice == .redundantImport
    }

    private var showsPreviousRemoval: Bool {
        guard model.semanticModel.contentSearchModelSource == .embedded else { return false }
        switch model.semanticModel.contentSearchMigrationNotice {
        case .importedPackageLeftInPlace, .reimportRequired:
            return true
        case .redundantImport, .none:
            return false
        }
    }

    private var autoAnalyzeToggle: some View {
        let binding = Binding(
            get: { model.loadSemanticAnalysisPolicy().autoAnalyzeEnabled },
            set: { model.setSemanticAutoAnalyzeEnabled($0) }
        )
        return VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: binding) {
                Text(ContentSearchText.Settings.autoAnalyzeToggle)
                    .font(.system(size: 12.5))
            }
            .toggleStyle(.switch)
            .accessibilityLabel(ContentSearchText.Settings.autoAnalyzeAccessibility)
            Text(ContentSearchText.Settings.autoAnalyzeHelp)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
                .accessibilityLabel(ContentSearchText.Settings.autoAnalyzeHelp)
        }
        .background(LayoutMarker(name: "content-search-auto-analyze-toggle"))
    }

    private var skipOnBatteryToggle: some View {
        let binding = Binding(
            get: { model.loadSemanticAnalysisPolicy().skipAnalysisOnBattery },
            set: { model.setSemanticSkipAnalysisOnBattery($0) }
        )
        return VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: binding) {
                Text(ContentSearchText.Settings.skipOnBatteryToggle)
                    .font(.system(size: 12.5))
            }
            .toggleStyle(.switch)
            .accessibilityLabel(ContentSearchText.Settings.skipOnBatteryAccessibility)
            Text(ContentSearchText.Settings.skipOnBatteryHelp)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
                .accessibilityLabel(ContentSearchText.Settings.skipOnBatteryHelp)
        }
        .background(LayoutMarker(name: "content-search-skip-on-battery-toggle"))
    }
}
