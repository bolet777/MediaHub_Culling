import SwiftUI

/// Règle de mise en page (`KeywordLayoutTests`, `ContentSearchChromeTests`) : aucun
/// `.fixedSize(horizontal: false, vertical: true)` ici. Le panneau vit dans l'en-tête de la colonne centrale, de
/// largeur flexible : SwiftUI mesurerait le texte à une largeur minuscule, la taille minimale de toute la fenêtre
/// passerait à plus de 1 800 pt et le contenu (barre latérale, en-tête, inspecteur) monterait hors de la fenêtre
/// dès le clic sur « Contenu ». Un `Text` sans `fixedSize` passe à la ligne tout seul.
struct ContentSearchStatePanel: View {
    @ObservedObject var model: AppModel
    let presentation: ContentSearchPanelPresentation

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            panelBody
            if case .verifying = presentation {
                ProgressView()
                    .accessibilityLabel(ContentSearchText.Panel.verifyingAccessibility)
            }
            if case let .importing(step, progress) = presentation {
                if let progress {
                    ProgressView(value: progress)
                        .accessibilityLabel(step)
                } else {
                    ProgressView()
                        .accessibilityLabel(step)
                }
                Text(step)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecondary)
            }
            HStack(spacing: 10) {
                ForEach(Array(buttons.enumerated()), id: \.offset) { _, spec in
                    panelButton(spec)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
        .background(LayoutMarker(name: "content-search-state-panel", label: title))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(panelAccessibilityLabel)
    }

    private var panelAccessibilityLabel: String {
        if case .verifying = presentation {
            return ContentSearchText.Panel.verifyingAccessibility
        }
        if case .analysisWaitingForExploration = presentation {
            return ContentSearchText.Panel.analysisWaitingForExplorationAccessibility
        }
        let parts = accessibilityBodyParts
        if parts.isEmpty { return title }
        return ([title] + parts).joined(separator: ". ")
    }

    private var accessibilityBodyParts: [String] {
        switch presentation {
        case .analyzePlaceholder:
            var parts: [String] = []
            if model.contentSearchLegacyRecipeNotice != nil {
                parts.append(ContentSearchText.Legacy.needsReanalysis)
                parts.append(ContentSearchText.Legacy.needsReanalysisExplanation)
            }
            if let blocked = model.contentSearchState.contentSearchAnalysisStartBlockedMessage { parts.append(blocked) }
            parts.append(ContentSearchText.Panel.analyzeBody)
            return parts
        case let .analysisWaitingForExploration(photosFound):
            return [
                ContentSearchText.Panel.analysisWaitingForExplorationBody,
                photosFound,
            ]
        default:
            let text = plainBodyText
            return text.isEmpty ? [] : [text]
        }
    }

    @ViewBuilder
    private var panelBody: some View {
        switch presentation {
        case .analyzePlaceholder:
            VStack(alignment: .leading, spacing: 8) {
                if let notice = model.contentSearchLegacyRecipeNotice {
                    Text(notice)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .accessibilityLabel(notice)
                    Text(ContentSearchText.Legacy.needsReanalysisExplanation)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.textSecondary)
                        .accessibilityLabel(ContentSearchText.Legacy.needsReanalysisExplanation)
                }
                if let blocked = model.contentSearchState.contentSearchAnalysisStartBlockedMessage {
                    Text(blocked)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .accessibilityLabel(blocked)
                }
                Text(ContentSearchText.Panel.analyzeBody)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
            }
        case let .analysisWaitingForExploration(photosFound):
            VStack(alignment: .leading, spacing: 8) {
                Text(ContentSearchText.Panel.analysisWaitingForExplorationBody)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                Text(photosFound)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityLabel(photosFound)
            }
        default:
            if !plainBodyText.isEmpty {
                Text(plainBodyText)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    @ViewBuilder
    private func panelButton(_ spec: ButtonSpec) -> some View {
        let label = Button(spec.title, action: spec.action)
            .disabled(spec.disabled)
            .frame(minHeight: 28)
            .accessibilityLabel(spec.accessibilityLabel)
        if spec.primary {
            label.buttonStyle(PeachButtonStyle())
        } else {
            label.buttonStyle(QuietButtonStyle())
        }
    }

    private struct ButtonSpec {
        var title: String
        var action: () -> Void
        var primary: Bool
        var disabled: Bool
        var accessibilityLabel: String
    }

    private var title: String {
        switch presentation {
        case .noModel: return ContentSearchText.Panel.noModelTitle
        case .verifying: return ContentSearchText.Panel.verifyingTitle
        case .importing: return ContentSearchText.Panel.importingTitle
        case .importFailed: return ContentSearchText.Panel.importFailedTitle
        case .damaged:
            if case let .invalid(notice) = model.semanticModel.contentSearchModelAvailability,
               notice == .embeddedDamaged
            {
                return ContentSearchText.Panel.embeddedDamagedTitle
            }
            return ContentSearchText.Panel.damagedTitle
        case .analyzePlaceholder: return ContentSearchText.Panel.analyzeTitle
        case .analysisWaitingForExploration: return ContentSearchText.Panel.analysisWaitingForExplorationTitle
        case let .analysisRunning(done, total):
            return ContentSearchText.Panel.analysisRunningTitle(done: done, total: total)
        case .nothingInView: return ContentSearchText.Panel.nothingInViewTitle
        case .tooLarge: return ContentSearchText.Panel.tooLargeTitle
        case .offline: return ContentSearchText.Panel.offlineTitle
        }
    }

    private var plainBodyText: String {
        switch presentation {
        case .noModel: return ContentSearchText.Panel.noModelBody
        case .verifying: return ContentSearchText.Panel.verifyingBody
        case .importing: return ""
        case let .importFailed(message): return message
        case .damaged:
            if case let .invalid(notice) = model.semanticModel.contentSearchModelAvailability {
                return ContentSearchL10n.semanticNotice(notice)
            }
            return ContentSearchText.Panel.damagedBody
        case .analyzePlaceholder, .analysisWaitingForExploration: return ""
        case .analysisRunning: return ContentSearchText.Panel.analysisRunningBody
        case .nothingInView: return ContentSearchText.Panel.nothingInViewBody
        case .tooLarge: return ContentSearchText.Panel.tooLargeBody
        case .offline: return ContentSearchText.Panel.offlineBody
        }
    }

    private var buttons: [ButtonSpec] {
        let cancelAnalysis = ButtonSpec(
            title: ContentSearchText.Panel.cancelAnalysis,
            action: { model.cancelContentSearchLibraryAnalysis() },
            primary: false,
            disabled: false,
            accessibilityLabel: ContentSearchText.Panel.cancelAnalysis
        )
        switch presentation {
        case .noModel, .verifying, .damaged:
            return []
        case .importing:
            return [ButtonSpec(title: ContentSearchText.Panel.cancelImport, action: { model.cancelSemanticModelImport() }, primary: false, disabled: false, accessibilityLabel: ContentSearchText.Panel.cancelImport)]
        case .importFailed:
            return [
                ButtonSpec(title: ContentSearchText.Panel.retry, action: { model.dismissContentSearchImportFailure(); model.beginSemanticModelImport() }, primary: true, disabled: false, accessibilityLabel: ContentSearchText.Panel.retry),
                ButtonSpec(title: ContentSearchText.Panel.close, action: { model.dismissContentSearchImportFailure() }, primary: false, disabled: false, accessibilityLabel: ContentSearchText.Panel.close),
            ]
        case .analyzePlaceholder:
            return [
                ButtonSpec(
                    title: ContentSearchText.Panel.analyzeLibraryButton,
                    action: { model.beginContentSearchLibraryAnalysis() },
                    primary: true,
                    disabled: false,
                    accessibilityLabel: ContentSearchText.Panel.analyzeLibraryButton
                ),
            ]
        case .analysisWaitingForExploration:
            return [cancelAnalysis]
        case .analysisRunning:
            return [
                ButtonSpec(
                    title: ContentSearchText.Analysis.pauseButton,
                    action: { model.pauseSemanticAnalysis() },
                    primary: false,
                    disabled: model.loadSemanticAnalysisPolicy().userPaused,
                    accessibilityLabel: ContentSearchText.Analysis.pauseButtonAccessibility
                ),
                cancelAnalysis,
            ]
        case .nothingInView:
            let running: Bool = {
                if case .running = model.semanticIndexingStatus.phase { return true }
                if case .encoding = model.semanticIndexingStatus.phase { return true }
                return model.semanticSession.isRunning
            }()
            return [
                ButtonSpec(
                    title: ContentSearchText.Panel.analyzeShort,
                    action: { model.beginContentSearchLibraryAnalysis() },
                    primary: true,
                    disabled: running,
                    accessibilityLabel: ContentSearchText.Panel.analyzeShort
                ),
            ]
        case .tooLarge, .offline:
            return [ButtonSpec(title: ContentSearchText.Panel.close, action: { model.dismissContentSearchBlockingPanel() }, primary: false, disabled: false, accessibilityLabel: ContentSearchText.Panel.close)]
        }
    }
}