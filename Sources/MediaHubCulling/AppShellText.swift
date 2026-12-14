import CullingCore
import Foundation

/// Menus, panneaux système, notices et erreurs de l'enveloppe applicative (`MediaHubCullingApp`).
enum AppShellText {
    static var addFolderMenu: String { L10n.text("AppShellText.addFolderMenu") }
    static var showThumbnailFileNamesMenu: String { L10n.text("AppShellText.showThumbnailFileNamesMenu") }
    static var keepInspectorVisibleMenu: String { L10n.text("AppShellText.keepInspectorVisibleMenu") }
    static var selectAllMenu: String { L10n.text("AppShellText.selectAllMenu") }
    static var chooseFolderMessage: String { L10n.text("AppShellText.chooseFolderMessage") }
    /// Bouton par défaut du panneau d'ajout de dossier (`NSOpenPanel.prompt`).
    static var chooseFolderPanelPrompt: String { L10n.text("AppShellText.chooseFolderPanelPrompt") }
    static var grantContextLibrary: String { L10n.text("AppShellText.grantContextLibrary") }
    static var chooseWriteFolderTitle: String { L10n.text("AppShellText.chooseWriteFolderTitle") }
    static var authorizeWritePrompt: String { L10n.text("AppShellText.authorizeWritePrompt") }
    static var keywordsWriteTitle: String { L10n.text("AppShellText.keywordsWriteTitle") }
    static var activateWriteButton: String { L10n.text("AppShellText.activateWriteButton") }
    static var notNowButton: String { L10n.text("AppShellText.notNowButton") }

    static func keywordsWritePrompt(libraryName: String) -> String {
        L10n.text("AppShellText.keywordsWritePrompt", libraryName)
    }

    static func catalogOpenFailed(cause: String) -> String {
        L10n.text("AppShellText.catalogOpenFailed", plain(cause))
    }

    static var keywordTargetMissing: String { L10n.text("AppShellText.keywordTargetMissing") }
    static var keywordAssociationNotSaved: String { L10n.text("AppShellText.keywordAssociationNotSaved") }
    static var keywordSavedWriteNotAllowed: String { L10n.text("AppShellText.keywordSavedWriteNotAllowed") }
    static var keywordSavedWriteNotEnabled: String { L10n.text("AppShellText.keywordSavedWriteNotEnabled") }

    static func keywordWriteStatus(verified: Int, pending: Int, failed: Int) -> String {
        L10n.text("AppShellText.keywordWriteStatus", verified, pending, failed)
    }

    static func folderAddFailed(cause: String) -> String {
        L10n.text("AppShellText.folderAddFailed", plain(cause))
    }

    static func relocationPrepareFailed(cause: String) -> String {
        L10n.text("AppShellText.relocationPrepareFailed", plain(cause))
    }

    static func relocationFailed(cause: String) -> String {
        L10n.text("AppShellText.relocationFailed", plain(cause))
    }

    static func relocationRefusalSaveFailed(cause: String) -> String {
        L10n.text("AppShellText.relocationRefusalSaveFailed", plain(cause))
    }

    static func relocationUndoFailed(cause: String) -> String {
        L10n.text("AppShellText.relocationUndoFailed", plain(cause))
    }

    static func volumeIdentityUpdateFailed(cause: String) -> String {
        L10n.text("AppShellText.volumeIdentityUpdateFailed", plain(cause))
    }

    static var jpegChangedSinceWrite: String { L10n.text("AppShellText.jpegChangedSinceWrite") }
    static var jpegStateUnconfirmed: String { L10n.text("AppShellText.jpegStateUnconfirmed") }

    static func filterApplyFailed(cause: String) -> String {
        L10n.text("AppShellText.filterApplyFailed", plain(cause))
    }

    static var collectionGone: String { L10n.text("AppShellText.collectionGone") }
    static var collectionSaveNoKeywords: String { L10n.text("AppShellText.collectionSaveNoKeywords") }

    static func collectionCreateFailed(cause: String) -> String {
        L10n.text("AppShellText.collectionCreateFailed", cause)
    }

    static func collectionSaveFailed(cause: String) -> String {
        L10n.text("AppShellText.collectionSaveFailed", plain(cause))
    }

    static func collectionRenameFailed(cause: String) -> String {
        L10n.text("AppShellText.collectionRenameFailed", plain(cause))
    }

    static func collectionOpenFailed(cause: String) -> String {
        L10n.text("AppShellText.collectionOpenFailed", plain(cause))
    }

    static func libraryRemoveFailed(name: String, cause: String) -> String {
        L10n.text("AppShellText.libraryRemoveFailed", name, plain(cause))
    }

    static func collectionDeleteFailed(name: String, cause: String) -> String {
        L10n.text("AppShellText.collectionDeleteFailed", name, plain(cause))
    }

    static func collectionDisplayFailed(cause: String) -> String {
        L10n.text("AppShellText.collectionDisplayFailed", plain(cause))
    }

    static func photoAddToCollectionFailed(cause: String) -> String {
        L10n.text("AppShellText.photoAddToCollectionFailed", cause)
    }

    static func photoRemoveFromCollectionFailed(cause: String) -> String {
        L10n.text("AppShellText.photoRemoveFromCollectionFailed", cause)
    }

    static func forgetMissingFailed(cause: String) -> String {
        L10n.text("AppShellText.forgetMissingFailed", plain(cause))
    }

    static func personDisplayFailed(cause: String) -> String {
        L10n.text("AppShellText.personDisplayFailed", plain(cause))
    }

    static func decisionSaveFailed(cause: String) -> String {
        L10n.text("AppShellText.decisionSaveFailed", plain(cause))
    }

    static var notePhotoGone: String { L10n.text("RatingText.groupResult.allMissingOne") }
    static var noteSaveFailed: String { L10n.text("RatingText.groupError.one") }

    static var defaultPhotoName: String { L10n.text("AppShellText.defaultPhotoName") }

    static func keywordReadStopped(message: String, read: Int) -> String {
        L10n.text("AppShellText.keywordReadStopped", plain(message), read)
    }

    static func discoveryFailed(message: String) -> String {
        L10n.text("AppShellText.discoveryFailed", plain(message))
    }

    static var imageDecisionNotRestored: String { L10n.text("AppShellText.imageDecisionNotRestored") }

    static func releaseRatingGroupResult(changed: Int) -> String {
        if changed == 0 { return L10n.text("RatingText.groupResult.noneChanged") }
        return changed == 1
            ? L10n.text("RatingText.groupRelease.changedOne")
            : L10n.text("RatingText.groupRelease.changedMany", changed)
    }

    private static func plain(_ cause: String) -> String {
        var text = cause.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix(".") { text.removeLast() }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}