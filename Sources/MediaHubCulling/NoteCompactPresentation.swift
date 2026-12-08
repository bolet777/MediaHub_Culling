import CullingCore
import SwiftUI

enum NoteCompactStatusID: String, Equatable, Sendable {
    case noSelection, unrated, cullingOnlyFormat, cullingOnlyActivation, cullingOnlyGrant
    case pendingWrite, writingNow, writtenVerified, writtenFileChanged, writtenFileUnconfirmed
    case readDisagrees, sidecarKeeps
    case writeFailed, syncConflict, notesDiffer
    case reviewRejected, reviewInvalid, reviewContradictory, reviewUnreadable, reviewUnsupported
    /// Groupe ou couple : phrase de `GroupRatingSummary`. Jamais un statut d'écriture de fichier.
    case groupNote
}

struct NoteCompactStatusLine: Equatable, Sendable {
    var id: NoteCompactStatusID
    var iconName: String
    var shortLabel: String
    var detailText: String
    var showsInfoButton: Bool

    /// Un statut qui demande une action ou une décision : conflit, différence, échec, relecture différente,
    /// note à revoir, écriture ancienne. L'attention ne tient pas à la seule teinte : l'icône et le libellé diffèrent.
    var needsAttention: Bool {
        switch id {
        case .syncConflict, .notesDiffer, .writeFailed, .readDisagrees, .sidecarKeeps,
             .reviewRejected, .reviewInvalid, .reviewContradictory, .reviewUnreadable, .reviewUnsupported,
             .writtenFileChanged, .writtenFileUnconfirmed:
            return true
        case .noSelection, .unrated, .cullingOnlyFormat, .cullingOnlyActivation, .cullingOnlyGrant,
             .pendingWrite, .writingNow, .writtenVerified, .groupNote:
            return false
        }
    }
}

enum NoteMenuActionID: String, Equatable, Sendable {
    case writeFile, retryWrite, cancelWrite, grantFolder, activateWrite, deactivateWrite
    case releaseFileNote, resolveWrite, resolveTake
    /// Groupe ou couple : « Sans note, raccourci 0 ».
    case clearGroupNote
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
    static let optionsMenuLabel = "Options de la note"
    static let infoButtonLabel = "Détails de la note"

    static func make(_ input: NoteCompactInput) -> (status: NoteCompactStatusLine?, actions: [NoteMenuAction]) {
        let status = resolveStatus(input)
        let actions = resolveActions(input, status: status)
        return (status, actions)
    }

    private static func resolveStatus(_ input: NoteCompactInput) -> NoteCompactStatusLine? {
        guard input.hasSelection else {
            return line(
                .noSelection, icon: "photo", short: "Aucune photo sélectionnée",
                detail: "Choisissez une photo pour noter ou voir l'état d'écriture."
            )
        }

        if let review = input.displayed.reviewKind {
            return reviewStatus(review, detail: input.detailCaption)
        }

        if input.conflictText != nil {
            return line(
                .syncConflict, icon: "arrow.left.arrow.right", short: "Notes en conflit",
                detail: [input.conflictText, input.detailCaption].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
            )
        }

        if input.difference != nil {
            let spoken = input.difference?.spoken ?? DecisionRatingCopy.differTitle
            return line(.notesDiffer, icon: "arrow.left.arrow.right", short: DecisionRatingCopy.differTitle, detail: spoken)
        }

        if input.writingNow {
            return line(.writingNow, icon: "arrow.triangle.2.circlepath", short: "Écriture en cours…", detail: input.detailCaption)
        }

        if input.record?.kind == .failed {
            let why = input.failure.map { FileWriteCopy.failed($0) } ?? input.detailCaption
            return line(.writeFailed, icon: "exclamationmark.triangle", short: "Échec d'écriture", detail: input.detailCaption.isEmpty ? why : input.detailCaption)
        }

        if input.record?.kind == .pending || (input.queuedWrite && !input.writingNow) {
            return line(.pendingWrite, icon: "clock", short: "En attente d'écriture", detail: input.detailCaption)
        }

        if input.record?.kind == .verified {
            if input.readAgrees, input.conflictText == nil, input.difference == nil {
                // « Écrite dans le fichier » exige un fichier inchangé depuis l'écriture.
                switch input.writtenFileFreshness {
                case .fresh:
                    return line(
                        .writtenVerified, icon: "checkmark.circle", short: "Écrite dans le fichier",
                        detail: input.detailCaption
                    )
                case .changed:
                    return line(
                        .writtenFileChanged, icon: "exclamationmark.circle", short: "Fichier modifié depuis l'écriture",
                        detail: input.detailCaption
                    )
                case .unconfirmed:
                    return line(
                        .writtenFileUnconfirmed, icon: "questionmark.circle", short: "État du fichier non confirmé",
                        detail: input.detailCaption
                    )
                }
            }
            if input.externalSource == .sidecar {
                return line(
                    .sidecarKeeps, icon: "info.circle", short: "Sidecar inchangé",
                    detail: [DecisionRatingCopy.sidecarKeeps, input.detailCaption].joined(separator: " ")
                )
            }
            return line(
                .readDisagrees, icon: "exclamationmark.circle", short: "Relecture différente",
                detail: [DecisionRatingCopy.readDisagrees, input.detailCaption].joined(separator: " ")
            )
        }

        if !input.extensionEcrivable {
            return line(
                .cullingOnlyFormat, icon: "info.circle", short: "Dans Culling uniquement",
                detail: formatOnlyDetail(input.detailCaption)
            )
        }

        if !input.notesWriteEnabled {
            return line(
                .cullingOnlyActivation, icon: "lock", short: "Dans Culling uniquement",
                detail: [FileWriteCopy.notesLater, input.detailCaption].filter { !$0.isEmpty }.joined(separator: " ")
            )
        }

        if input.needsGrant {
            return line(
                .cullingOnlyGrant, icon: "lock", short: "Dans Culling uniquement",
                detail: [FileWriteCopy.needGrant, input.detailCaption].filter { !$0.isEmpty }.joined(separator: " ")
            )
        }

        if input.record?.kind == .local || input.record == nil {
            let localDetail = input.detailCaption.isEmpty ? FileWriteCopy.local : input.detailCaption
            return line(.cullingOnlyActivation, icon: "lock", short: "Dans Culling uniquement", detail: localDetail)
        }

        if case .unrated(_, _, nil) = input.displayed {
            return line(.unrated, icon: "star", short: "Sans note", detail: input.detailCaption)
        }

        if input.displayed.starValue != nil {
            return line(.unrated, icon: "star", short: DecisionRatingCopy.state(input.displayed.starValue), detail: input.detailCaption)
        }

        return line(.unrated, icon: "star", short: "Sans note", detail: input.detailCaption)
    }

    private static func reviewStatus(_ kind: ReviewKind, detail: String) -> NoteCompactStatusLine {
        let title = NoteFilterText.reviewTitle(kind)
        let id: NoteCompactStatusID
        switch kind {
        case .rejected: id = .reviewRejected
        case .invalid: id = .reviewInvalid
        case .contradictory: id = .reviewContradictory
        case .unreadable: id = .reviewUnreadable
        case .unsupported: id = .reviewUnsupported
        }
        return line(id, icon: "exclamationmark.triangle", short: title, detail: detail.isEmpty ? title : detail)
    }

    private static func formatOnlyDetail(_ caption: String) -> String {
        let core = "Ce format ne permet pas encore l'écriture des notes."
        if caption.contains(FileWriteCopy.refusedFormat) { return caption }
        return "\(core) \(FileWriteCopy.refusedFormat)"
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
        var items: [NoteMenuAction] = []

        if input.showGrant {
            items.append(.init(
                id: .grantFolder, title: FileWriteCopy.grantButton, enabled: true, systemImage: "folder"
            ))
        }
        if input.showsActivation {
            items.append(.init(
                id: .activateWrite, title: FileWriteCopy.activateButton, enabled: true, systemImage: "checkmark.seal"
            ))
        } else if input.notesWriteEnabled, input.extensionEcrivable {
            items.append(.init(
                id: .deactivateWrite, title: FileWriteCopy.deactivateMenu, enabled: true, systemImage: "xmark.seal"
            ))
        }

        if input.showManualWrite {
            let title = input.record?.kind == .failed ? FileWriteCopy.retryButton : FileWriteCopy.writeButton
            let action: NoteMenuActionID = input.record?.kind == .failed ? .retryWrite : .writeFile
            items.append(.init(id: action, title: title, enabled: input.canWrite, systemImage: "square.and.arrow.down"))
        }

        if input.showRestore {
            items.append(.init(
                id: .cancelWrite, title: FileWriteCopy.restoreButton, enabled: input.canRestore,
                systemImage: "arrow.uturn.backward"
            ))
        }

        if input.difference != nil || status?.id == .syncConflict {
            items.append(.init(
                id: .resolveWrite, title: DecisionRatingCopy.resolveKeep, enabled: input.resolveWriteEnabled,
                systemImage: "square.and.arrow.down"
            ))
            items.append(.init(
                id: .resolveTake,
                title: DecisionRatingCopy.resolveTake(from: input.differenceSource),
                enabled: input.releaseEnabled, systemImage: "arrow.uturn.backward"
            ))
        } else if input.releaseEnabled {
            items.append(.init(
                id: .releaseFileNote, title: DecisionRatingCopy.releaseLabel, enabled: true,
                systemImage: "arrow.uturn.backward"
            ))
        }

        return items
    }

    /// Statut court d'un groupe ou d'un couple : la phrase de groupe actuelle, sans détail ni écriture de fichier.
    static func groupStatus(_ phrase: String) -> NoteCompactStatusLine {
        NoteCompactStatusLine(
            id: .groupNote, iconName: "star", shortLabel: phrase, detailText: phrase, showsInfoButton: false
        )
    }

    /// Entrées du menu d'un groupe ou d'un couple : « Sans note » et « Reprendre la note du fichier » si possible.
    /// Aucune action d'écriture de fichier : elle n'existe que pour une photo seule.
    static func groupActions(canRelease: Bool) -> [NoteMenuAction] {
        var items = [NoteMenuAction(
            id: .clearGroupNote, title: DecisionRatingCopy.clearLabel, enabled: true, systemImage: "star.slash"
        )]
        if canRelease {
            items.append(NoteMenuAction(
                id: .releaseFileNote, title: DecisionRatingCopy.releaseLabel, enabled: true,
                systemImage: "arrow.uturn.backward"
            ))
        }
        return items
    }

    static func starAccessibilityLabel(rank: Int, current: Int?) -> String {
        if rank == 1, current == 1 {
            return "Noter 1 étoile, retire la note"
        }
        return DecisionRatingCopy.starLabel(rank)
    }
}