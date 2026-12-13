import CullingCore
import CullingMedia
import Foundation

enum ContentSearchL10n {
    static func weakMatchText(_ key: ContentWeakMatchCopyKey) -> String {
        L10n.text(key.catalogKey)
    }

    static var weakMatchBannerAccessibility: String {
        [weakMatchText(.bannerTitle), weakMatchText(.bannerSubtitle)].joined(separator: " ")
    }

    static func semanticNotice(_ notice: SemanticModelNotice) -> String {
        L10n.text(notice.localizationKey)
    }

    static func importStep(_ step: SemanticModelImportStep) -> String {
        L10n.text(step.localizationKey)
    }

    static func discoveryFailureMessage(_ reason: DiscoveryFailureReason) -> String {
        if let key = reason.localizationKey {
            return L10n.text(key)
        }
        switch reason {
        case .ratingResumeFailed:
            return ""
        case let .unexpected(description):
            return description
        }
    }

    struct WeakMatchPresentation: Equatable, Sendable {
        var bannerTitle: String?
        var bannerSubtitle: String?
        var showDespiteWeakMatchButton: Bool
        var gridDimmedForWeakMatch: Bool

        init(_ output: ContentSearchWeakMatchPresentation.Output) {
            bannerTitle = output.bannerTitle.map { ContentSearchL10n.weakMatchText($0) }
            bannerSubtitle = output.bannerSubtitle.map { ContentSearchL10n.weakMatchText($0) }
            showDespiteWeakMatchButton = output.showDespiteWeakMatchButton
            gridDimmedForWeakMatch = output.gridDimmedForWeakMatch
        }
    }
}

enum KeywordWriteL10n {
    static func failureMessage(_ kind: KeywordWriteFailureKind) -> String {
        L10n.text(kind.localizationKey)
    }

    /// Affichage d'une raison stockée en base (code ou ancien libellé français).
    static func failureMessage(storedCode: String) -> String {
        guard let kind = KeywordWriteFailureKind.fromStored(storedCode) else {
            return L10n.text("KeywordWriteFailure.unknown")
        }
        return failureMessage(kind)
    }
}