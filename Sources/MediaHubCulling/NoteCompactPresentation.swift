import CullingCore
import SwiftUI

/// Slice 071 : trois formes pour une photo seule (note, échec, note du fichier à vérifier),
/// plus l'absence de sélection et la phrase de groupe. Aucune forme ne suit l'écriture en cours.
enum NoteCompactStatusID: String, Equatable, Sendable {
    case noSelection
    /// La note affichée. Neutre ; cadenas quand la note reste dans Culling.
    case note
    case writeFailed
    /// Rejetée, invalide, contradictoire, illisible ou non prise en charge : la raison est dans le détail.
    case fileNoteToCheck
    /// Groupe ou couple : phrase de `GroupRatingSummary`. Jamais un statut d'écriture de fichier.
    case groupNote
}

struct NoteCompactStatusLine: Equatable, Sendable {
    var id: NoteCompactStatusID
    var iconName: String
    var shortLabel: String
    var detailText: String
    var showsInfoButton: Bool

    /// Seuls un échec et une note de fichier à vérifier demandent l'attention.
    /// L'attention ne tient pas à la seule teinte : l'icône et le libellé diffèrent.
    var needsAttention: Bool {
        id == .writeFailed || id == .fileNoteToCheck
    }
}

enum NoteMenuActionID: String, Equatable, Sendable {
    /// « Sans note » : photo notée, groupe ou couple.
    case clearNote
    /// Après un échec réessayable.
    case retryWrite
}

struct NoteMenuAction: Equatable, Sendable, Identifiable {
    var id: NoteMenuActionID
    var title: String
    var enabled: Bool
    var systemImage: String?

    var identifier: String { "note-menu-\(id.rawValue)" }
}

struct NoteCompactInput: Equatable, Sendable {
    var hasSelection: Bool
    var displayed: DisplayedNote
    var difference: NoteDifferenceContent?
    var conflictText: String?
    var record: FileWriteRecord?
    var detailCaption: String
    var readAgrees: Bool
    var externalSource: NoteProvenance
    var extensionEcrivable: Bool
    var needsGrant: Bool
    var showsActivation: Bool
    var notesWriteEnabled: Bool
    var writingNow: Bool
    var queuedWrite: Bool
    var failure: FileWriteFailure?

    var canWrite: Bool
    var canRestore: Bool
    var showManualWrite: Bool
    var showRestore: Bool
    var showGrant: Bool
    var resolveWriteEnabled: Bool
    var releaseEnabled: Bool
    var differenceSource: NoteProvenance
    /// Fraîcheur de l'écriture vérifiée. Par défaut `fresh` : les appels qui ne la connaissent pas gardent leur sens.
    var writtenFileFreshness: WrittenFileFreshness = .fresh
}

enum NoteCompactPresentation {
    static var optionsMenuLabel: String { L10n.text("NoteCompactPresentation.optionsMenuLabel") }
    static var infoButtonLabel: String { L10n.text("NoteCompactPresentation.infoButtonLabel") }

    static func make(_ input: NoteCompactInput) -> (status: NoteCompactStatusLine?, actions: [NoteMenuAction]) {
        let status = resolveStatus(input)
        let actions = resolveActions(input, status: status)
        return (status, actions)
    }

    private static func resolveStatus(_ input: NoteCompactInput) -> NoteCompactStatusLine? {
        guard input.hasSelection else {
            return line(
                .noSelection, icon: "photo", short: L10n.text("NoteCompactPresentation.aucunePhotoSelectionnee"),
                detail: L10n.text("NoteCompactPresentation.choisissezPhotoPourNoterOuVoir")
            )
        }

        if let review = input.displayed.reviewKind {
            let reason = NoteFilterText.reviewTitle(review)
            return line(
                .fileNoteToCheck, icon: "exclamationmark.triangle",
                short: L10n.text("NoteCompactPresentation.noteFichierAVerifier"),
                detail: [reason, input.detailCaption].filter { !$0.isEmpty }.joined(separator: " ")
            )
        }

        // Slice 071 : un format non écrit n'est pas un échec ; la note reste dans Culling.
        if input.record?.kind == .failed, input.record?.failureReason != .formatRefused, input.extensionEcrivable {
            let why = input.failure.map { FileWriteCopy.failed($0) } ?? input.detailCaption
            return line(
                .writeFailed, icon: "exclamationmark.triangle", short: L10n.text("NoteCompactPresentation.echecEcriture"),
                detail: input.detailCaption.isEmpty ? why : input.detailCaption
            )
        }

        let short = DecisionRatingCopy.state(input.displayed.starValue)
        if let reason = cullingOnlyReason(input) {
            return line(.note, icon: "lock", short: short, detail: reason)
        }
        return line(.note, icon: "star", short: short, detail: "")
    }

    /// Raison pour laquelle la note ne va pas dans le fichier, dite seulement dans le détail.
    private static func cullingOnlyReason(_ input: NoteCompactInput) -> String? {
        if !input.extensionEcrivable {
            return L10n.text("NoteCompactPresentation.formatUnavailable.refused", FileWriteCopy.refusedFormat)
        }
        if !input.notesWriteEnabled { return FileWriteCopy.notesLater }
        if input.needsGrant { return FileWriteCopy.needGrant }
        return nil
    }

    private static func line(
        _ id: NoteCompactStatusID, icon: String, short: String, detail: String
    ) -> NoteCompactStatusLine {
        let trimmed = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        return NoteCompactStatusLine(
            id: id, iconName: icon, shortLabel: short,
            detailText: trimmed.isEmpty ? short : trimmed,
            showsInfoButton: !trimmed.isEmpty && trimmed != short
        )
    }

    private static func resolveActions(
        _ input: NoteCompactInput, status: NoteCompactStatusLine?
    ) -> [NoteMenuAction] {
        // Slice 071 : le menu d'une photo seule est toujours là ; « Sans note » est grisé sans note.
        // Rien n'apparaît ni ne disparaît au clic.
        guard input.hasSelection else { return [] }
        var items = [clearAction(enabled: input.displayed.starValue != nil)]
        if status?.id == .writeFailed, input.showManualWrite {
            items.append(.init(
                id: .retryWrite, title: FileWriteCopy.retryButton, enabled: input.canWrite,
                systemImage: "arrow.clockwise"
            ))
        }
        return items
    }

    private static func clearAction(enabled: Bool) -> NoteMenuAction {
        NoteMenuAction(id: .clearNote, title: DecisionRatingCopy.clearLabel, enabled: enabled, systemImage: "star.slash")
    }

    /// Statut court d'un groupe ou d'un couple : la phrase de groupe actuelle, sans détail ni écriture de fichier.
    static func groupStatus(_ phrase: String) -> NoteCompactStatusLine {
        NoteCompactStatusLine(
            id: .groupNote, iconName: "star", shortLabel: phrase, detailText: phrase, showsInfoButton: false
        )
    }

    /// Menu d'un groupe ou d'un couple : « Sans note » seulement.
    static func groupActions() -> [NoteMenuAction] {
        [clearAction(enabled: true)]
    }

    static func starAccessibilityLabel(rank: Int, current: Int?) -> String {
        if rank == 1, current == 1 {
            return L10n.text("NoteCompactPresentation.noter1EtoileRetireNote")
        }
        return DecisionRatingCopy.starLabel(rank)
    }
}