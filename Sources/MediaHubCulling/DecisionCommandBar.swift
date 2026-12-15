import CullingCore
import SwiftUI

/// Identifiants stables du bloc de décision, partagés par une photo et par un groupe.
enum DecisionCommandID {
    static let panel = "decision-panel"
    static let state = "decision-state"
    static let bar = "decision-command-bar"
    static let rating = "decision-rating-slot"
    static let clearRating = "decision-rating-clear"
    static let releaseRating = "decision-rating-release"
    static let provenance = "decision-rating-provenance"
    static let fileWriteState = "decision-file-write-state"
    static let fileWrite = "decision-file-write"
    static let fileRestore = "decision-file-restore"
    static let fileGrant = "decision-file-grant"
    static let noteDifference = "note-difference"
    static let resolve = "decision-rating-resolve"
    static let noteOptionsMenu = "note-options-menu"
    static let noteInfo = "note-info-button"
    static let noteStatus = "note-compact-status"
    static let advance = "decision-advance"

    static func star(_ rank: Int) -> String { "decision-rating-star-\(rank)" }
    static let activeMark = "decision-active-mark"

    static func choice(_ action: DecisionAction) -> String {
        switch action {
        case .keep: return "decision-choice-keep"
        case .maybe: return "decision-choice-maybe"
        case .reject: return "decision-choice-reject"
        case .clear: return "decision-choice-clear"
        }
    }
}

/// Textes de la rangée de note (`contracts/notation.md`).
enum DecisionRatingCopy {
    static let starCount = 5
    static var help: String { L10n.text("DecisionRatingCopy.help") }
    static var clearLabel: String { L10n.text("DecisionRatingCopy.clearLabel") }
    static var releaseLabel: String { L10n.text("DecisionRatingCopy.releaseLabel") }
    static var releaseHelp: String { L10n.text("DecisionRatingCopy.releaseHelp") }

    static func starLabel(_ rank: Int) -> String {
        rank == 1
            ? L10n.text("DecisionRatingCopy.starLabel.one")
            : L10n.text("DecisionRatingCopy.starLabel.many", rank)
    }

    static func state(_ stars: Int?) -> String {
        CoreModelL10n.ratingLabel(stars)
    }

    /// Valeur annoncée du groupe : « Sans note » ou « n étoiles sur 5 ».
    static func announced(_ stars: Int?) -> String {
        guard let stars else { return L10n.text("RatingLabel.none") }
        return L10n.text("DecisionRatingCopy.announced", stars)
    }

    static var sectionTitle: String { L10n.text("DecisionRatingCopy.sectionTitle") }
    static var differTitle: String { L10n.text("DecisionRatingCopy.differTitle") }
    static var cullingSide: String { L10n.text("DecisionRatingCopy.cullingSide") }
    static var imageSide: String { L10n.text("DecisionRatingCopy.imageSide") }
    static var fileSide: String { L10n.text("DecisionRatingCopy.fileSide") }
    static var resolve: String { L10n.text("DecisionRatingCopy.resolve") }
    static var resolveKeep: String { L10n.text("DecisionRatingCopy.resolveKeep") }
    static var resolveTake: String { L10n.text("DecisionRatingCopy.resolveTake") }
    static var readDisagrees: String { L10n.text("DecisionRatingCopy.readDisagrees") }
    static var sidecarKeeps: String { L10n.text("DecisionRatingCopy.sidecarKeeps") }

    static func resolveTake(from source: NoteProvenance) -> String {
        source == .sidecar
            ? L10n.text("DecisionRatingCopy.resolveTakeSidecar")
            : resolveTake
    }

    static var resolveHelp: String { L10n.text("DecisionRatingCopy.resolveHelp") }
    static var storedInCulling: String { L10n.text("DecisionRatingCopy.storedInCulling") }
    static var writtenInFile: String { L10n.text("DecisionRatingCopy.writtenInFile") }
    static var untouched: String { L10n.text("DecisionRatingCopy.untouched") }

    /// « Sans note » quand il n'y a pas de note. Zéro n'est pas une note enregistrée.
    static func fraction(_ stars: Int?) -> String {
        guard let stars else { return state(nil) }
        return L10n.text("DecisionRatingCopy.fraction", stars)
    }
}

/// Marque courte d'un côté de la carte « Notes différentes ».
enum NoteMark: Equatable {
    case stars(Int)
    case words(String)

    var spoken: String {
        switch self {
        case let .stars(count): return DecisionRatingCopy.state(count)
        case let .words(text): return text
        }
    }
}

struct NoteDifferenceContent: Equatable {
    var culling: NoteMark
    var file: NoteMark
    var source: NoteProvenance = .file
    var leadingTitle: String = DecisionRatingCopy.cullingSide

    var sideTitle: String {
        source == .sidecar ? L10n.text("DecisionRatingCopy.sidecarSide") : DecisionRatingCopy.fileSide
    }

    var spoken: String {
        L10n.text(
            "NoteDifferenceContent.spoken",
            DecisionRatingCopy.differTitle,
            leadingTitle,
            culling.spoken,
            sideTitle,
            file.spoken,
            DecisionRatingCopy.untouched
        )
    }
}

enum NoteStorageLine: Equatable {
    case lock(String)
    case explanation(String)

    var text: String {
        switch self {
        case let .lock(value), let .explanation(value): return value
        }
    }
}

/// Présentation de la zone Note. Elle ne décide pas quelle note garder.
enum NotePanelPresentation {
    static func difference(
        displayed: DisplayedNote, external: ExternalNote, conflict: Bool, read: FileRatingRead? = nil
    ) -> NoteDifferenceContent? {
        if let read, ExternalRatingRules.sourcesContradict(read) {
            return NoteDifferenceContent(
                culling: mark(token: read.imageToken, failed: read.imageFailed),
                file: mark(token: read.sidecarToken ?? .unreadable, failed: read.sidecarFailed),
                source: .sidecar,
                leadingTitle: DecisionRatingCopy.imageSide
            )
        }
        // `conflict` peut rester vrai une observation trop tard, alors que les deux notes
        // normalisées sont déjà les mêmes. Ce retard n'est pas une différence de note.
        _ = conflict
        let culling: NoteMark
        let diverges: Bool
        switch displayed {
        case let .stars(value, provenance, differs, _):
            guard provenance == .culling else { return nil }
            diverges = differs
            culling = .stars(value)
        case let .unrated(provenance, differs, _):
            guard provenance == .culling else { return nil }
            diverges = differs
            culling = .words(DecisionRatingCopy.state(nil))
        default:
            return nil
        }
        guard diverges else { return nil }
        return NoteDifferenceContent(culling: culling, file: fileMark(external), source: external.source)
    }

    private static func mark(token: ExternalRatingToken, failed: Bool) -> NoteMark {
        let note = failed
            ? ExternalNote(token: token, failed: true, source: .file, identity: "unreadable:\(token.code)")
            : ExternalNote(token: token, failed: false, source: .file, identity: token.code)
        return fileMark(note)
    }

    static func fileMark(_ external: ExternalNote) -> NoteMark {
        if let review = external.review {
            return .words(NoteFilterText.reviewTitle(review))
        }
        if case let .stars(value) = external.token, (1 ... 5).contains(value) {
            return .stars(value)
        }
        return .words(DecisionRatingCopy.state(nil))
    }

    static func storage(
        caption: String, kind: FileWriteKind?, readAgrees: Bool = true, source: NoteProvenance = .file
    ) -> NoteStorageLine {
        switch kind {
        case nil, .local:
            return caption == FileWriteCopy.local
                ? .lock(DecisionRatingCopy.storedInCulling)
                : .explanation(caption)
        case .pending:
            return caption == FileWriteCopy.pending
                ? .lock(FileWriteCopy.pending)
                : .explanation(caption)
        case .verified:
            guard calmWritten(caption) else { return .explanation(caption) }
            if readAgrees { return .lock(DecisionRatingCopy.writtenInFile) }
            if source == .sidecar { return .explanation(DecisionRatingCopy.sidecarKeeps) }
            return .explanation(DecisionRatingCopy.readDisagrees)
        case .failed:
            return .explanation(caption)
        }
    }

    /// La dernière écriture vérifiée ne prouve l'accord que si la note lue est cette valeur.
    static func readAgrees(record: FileWriteRecord?, external: ExternalNote) -> Bool {
        guard let record, record.kind == .verified else { return true }
        if record.requestedClear || record.stars == nil {
            return external.token == .absent || external.token == .zero
        }
        guard let stars = record.stars else { return false }
        return external.token == .stars(stars)
    }

    /// Le bouton d'écriture reste hors de la carte. « Résoudre » s'en charge quand les notes diffèrent.
    static func showsManualWrite(
        canWrite: Bool, kind: FileWriteKind?, failure: FileWriteFailure?, hasDifference: Bool
    ) -> Bool {
        guard canWrite, !hasDifference else { return false }
        switch kind {
        case .pending: return true
        case .failed: return FileWriteCopy.retries(failure)
        default: return false
        }
    }

    private static func calmWritten(_ caption: String) -> Bool {
        if caption == FileWriteCopy.writtenAbsentInFile { return true }
        let one = caption.hasSuffix(FileWriteCopy.writtenInFileSingularSuffix)
        let many = caption.hasSuffix(FileWriteCopy.writtenInFilePluralSuffix)
        guard one || many else { return false }
        return !caption.contains(". ")
    }
}

/// L'écriture vérifiée d'une note est-elle encore celle du fichier ? `fresh` : taille et date adoptées concordent ;
/// `changed` : le fichier a une autre taille ou date, ou sa taille actuelle n'est pas connue ; `unconfirmed` : aucune
/// taille n'a été adoptée, l'état du fichier n'est pas confirmé.
enum WrittenFileFreshness: Equatable, Sendable {
    case fresh, changed, unconfirmed
}

enum FileWriteCopy {
    static var local: String { L10n.text("FileWriteCopy.local") }
    static var pending: String { L10n.text("FileWriteCopy.pending") }
    static var verified: String { L10n.text("FileWriteCopy.verified") }
    static var writeButton: String { L10n.text("FileWriteCopy.writeButton") }
    static var retryButton: String { L10n.text("FileWriteCopy.retryButton") }
    static var restoreButton: String { L10n.text("FileWriteCopy.restoreButton") }
    static var grantButton: String { L10n.text("FileWriteCopy.grantButton") }
    static var activateButton: String { L10n.text("FileWriteCopy.activateButton") }
    static var activateMenu: String { L10n.text("FileWriteCopy.activateMenu") }
    static var deactivateMenu: String { L10n.text("FileWriteCopy.deactivateMenu") }
    static var activateDecisionsMenu: String { L10n.text("FileWriteCopy.activateDecisionsMenu") }
    static var deactivateDecisionsMenu: String { L10n.text("FileWriteCopy.deactivateDecisionsMenu") }
    static var activateDecisionsButton: String { L10n.text("FileWriteCopy.activateDecisionsButton") }
    static var notesTitle: String { L10n.text("FileWriteCopy.notesTitle") }
    static var decisionsTitle: String { L10n.text("FileWriteCopy.decisionsTitle") }
    static var notesLater: String { L10n.text("FileWriteCopy.notesLater") }
    static var decisionsLater: String { L10n.text("FileWriteCopy.decisionsLater") }
    static var writeHelp: String { L10n.text("FileWriteCopy.writeHelp") }
    static var notesHelp: String { L10n.text("FileWriteCopy.notesHelp") }
    static var decisionsHelp: String { L10n.text("FileWriteCopy.decisionsHelp") }
    static var grantHelp: String { L10n.text("FileWriteCopy.grantHelp") }
    static var restoreHelp: String { L10n.text("FileWriteCopy.restoreHelp") }
    static var refusedFormat: String { L10n.text("FileWriteCopy.refusedFormat") }
    static var needGrant: String { L10n.text("FileWriteCopy.needGrant") }
    static var writtenAbsentInFile: String { L10n.text("FileWriteCopy.writtenAbsentInFile") }
    static var writtenInFileSingularSuffix: String { L10n.text("FileWriteCopy.writtenInFileSingularSuffix") }
    static var writtenInFilePluralSuffix: String { L10n.text("FileWriteCopy.writtenInFilePluralSuffix") }

    static func notesPrompt(libraryName: String) -> String {
        L10n.text("FileWriteCopy.notesPrompt", libraryName)
    }

    static func decisionsPrompt(libraryName: String) -> String {
        L10n.text("FileWriteCopy.decisionsPrompt", libraryName)
    }

    static func grantPanel(libraryName: String) -> String {
        L10n.text("FileWriteCopy.grantPanel", libraryName)
    }

    static func grantMismatch(libraryName: String) -> String {
        L10n.text("FileWriteCopy.grantMismatch", libraryName)
    }

    static func parts(_ reason: FileWriteFailure) -> (why: String, action: String) {
        switch reason {
        case .access:
            return (
                L10n.text("FileWriteCopy.failure.access.why"),
                L10n.text("FileWriteCopy.failure.access.action")
            )
        case .locked:
            return (
                L10n.text("FileWriteCopy.failure.locked.why"),
                L10n.text("FileWriteCopy.failure.locked.action")
            )
        case .readOnly:
            return (
                L10n.text("FileWriteCopy.failure.readOnly.why"),
                L10n.text("FileWriteCopy.failure.readOnly.action")
            )
        case .missing:
            return (
                L10n.text("FileWriteCopy.failure.missing.why"),
                L10n.text("FileWriteCopy.failure.missing.action")
            )
        case .formatRefused:
            return (
                L10n.text("FileWriteCopy.failure.formatRefused.why"),
                L10n.text("FileWriteCopy.failure.formatRefused.action")
            )
        case .structure:
            return (
                L10n.text("FileWriteCopy.failure.structure.why"),
                L10n.text("FileWriteCopy.failure.structure.action")
            )
        case .unreadable:
            return (
                L10n.text("FileWriteCopy.failure.unreadable.why"),
                L10n.text("FileWriteCopy.failure.unreadable.action")
            )
        case .preservation:
            return (
                L10n.text("FileWriteCopy.failure.preservation.why"),
                L10n.text("FileWriteCopy.failure.preservation.action")
            )
        case .externalChange:
            return (
                L10n.text("FileWriteCopy.failure.externalChange.why"),
                L10n.text("FileWriteCopy.failure.externalChange.action")
            )
        case .interrupted:
            return (
                L10n.text("FileWriteCopy.failure.interrupted.why"),
                L10n.text("FileWriteCopy.failure.interrupted.action")
            )
        }
    }

    static func failed(_ reason: FileWriteFailure) -> String {
        let part = parts(reason)
        return L10n.text("FileWriteCopy.failed", part.why, part.action)
    }

    static func blocked(fileName: String, reason: FileWriteFailure, detail: String?) -> String {
        var text = L10n.text("FileWriteCopy.blocked.lead", fileName, failed(reason))
        if let detail, !detail.isEmpty,
           reason == .unreadable || reason == .structure || reason == .preservation {
            text += L10n.text("FileWriteCopy.blocked.detail", detail)
        }
        return text
    }

    static func groupBalance(written: [String], failed: [(String, FileWriteFailure)], unsupported: [String], missing: [String]) -> String {
        var lines: [String] = []
        if written.isEmpty, failed.isEmpty, unsupported.isEmpty, missing.isEmpty {
            return L10n.text("FileWriteCopy.groupBalance.onlyLocal")
        }
        if !written.isEmpty {
            lines.append(
                written.count == 1
                    ? L10n.text("FileWriteCopy.groupBalance.writtenOne", written[0])
                    : L10n.text("FileWriteCopy.groupBalance.writtenMany", written.count, written.joined(separator: ", "))
            )
        }
        if !failed.isEmpty {
            let detail = failed.map { Format.emDashPair($0.0, parts($0.1).why) }.joined(separator: " ")
            lines.append(
                failed.count == 1
                    ? L10n.text("FileWriteCopy.groupBalance.failedOne", detail)
                    : L10n.text("FileWriteCopy.groupBalance.failedMany", failed.count, detail)
            )
        }
        if !unsupported.isEmpty {
            lines.append(L10n.text("FileWriteCopy.groupBalance.unsupported", unsupported.joined(separator: ", ")))
        }
        if !missing.isEmpty {
            lines.append(L10n.text("FileWriteCopy.groupBalance.missing", missing.joined(separator: ", ")))
        }
        return lines.joined(separator: " ")
    }

    static func retries(_ reason: FileWriteFailure?) -> Bool {
        switch reason {
        case .externalChange, .formatRefused, .structure, .missing: return false
        default: return true
        }
    }

    /// `localStars` et `localClear` sont la note de Culling, pas celle du fichier.
    /// `photoSize` et `photoMTime` viennent du catalogue déjà chargé. Aucun fichier n'est relu ici.
    static func caption(
        _ record: FileWriteRecord?, localStars: Int? = nil, localClear: Bool = false,
        photoSize: Int64? = nil, photoMTime: TimeInterval? = nil
    ) -> String {
        guard let record else { return local }
        switch record.kind {
        case .local: return local
        case .pending: return pending
        case .verified:
            return verifiedLine(
                record, localStars: localStars, localClear: localClear,
                photoSize: photoSize, photoMTime: photoMTime
            )
        case .failed:
            return failed(record.failureReason ?? .unreadable)
        }
    }

    static func writtenValue(_ record: FileWriteRecord) -> String {
        if record.requestedClear || record.stars == nil { return writtenAbsentInFile }
        let n = record.stars ?? 0
        return n == 1
            ? L10n.text("FileWriteCopy.writtenOneStarInFile")
            : L10n.text("FileWriteCopy.writtenManyStarsInFile", n)
    }

    private static func verifiedLine(
        _ record: FileWriteRecord, localStars: Int?, localClear: Bool,
        photoSize: Int64?, photoMTime: TimeInterval?
    ) -> String {
        var parts = [writtenValue(record)]
        if let ecart = ecart(record, stars: localStars, clear: localClear) {
            parts.append(ecart)
        }
        if stale(record, photoSize: photoSize, photoMTime: photoMTime) {
            parts.append(
                record.adoptedSize == nil
                    ? L10n.text("FileWriteCopy.fileStateUnconfirmed")
                    : L10n.text("FileWriteCopy.fileChangedSinceWrite")
            )
        }
        return parts.joined(separator: " ")
    }

    /// Trois faits locaux, jamais confondus. Une valeur présente l'emporte sur un effacement résiduel.
    /// Aucune branche ne change `kind` : l'égalité n'est pas une vérification.
    private static func ecart(_ record: FileWriteRecord, stars: Int?, clear: Bool) -> String? {
        let ecritEfface = record.requestedClear || record.stars == nil
        if let stars {
            if ecritEfface || stars != record.stars { return L10n.text("FileWriteCopy.ecart.cullingDiffers") }
            return nil
        }
        if clear {
            return ecritEfface ? nil : L10n.text("FileWriteCopy.ecart.cullingClear")
        }
        return L10n.text("FileWriteCopy.ecart.noIntention")
    }

    /// Une seconde d'écart, comme la comparaison déjà utilisée pour les indicateurs.
    private static func stale(_ record: FileWriteRecord, photoSize: Int64?, photoMTime: TimeInterval?) -> Bool {
        freshness(record, photoSize: photoSize, photoMTime: photoMTime) != .fresh
    }

    /// Fraîcheur d'une écriture vérifiée, d'après la taille et la date déjà enregistrées et celles de la photo
    /// publiée. Même partition que `verifiedLine` : aucune lecture de fichier.
    static func freshness(
        _ record: FileWriteRecord, photoSize: Int64?, photoMTime: TimeInterval?
    ) -> WrittenFileFreshness {
        guard let size = record.adoptedSize, let nanos = record.adoptedMTimeNs,
              let photoSize, let photoMTime else {
            return record.adoptedSize == nil ? .unconfirmed : .changed
        }
        let mtime = Double(nanos) / 1_000_000_000
        return size != photoSize || abs(mtime - photoMTime) >= 1 ? .changed : .fresh
    }
}

enum DecisionChoiceCopy {
    static var selected: String { L10n.text("DecisionChoiceCopy.selected") }
    static var notSelected: String { L10n.text("DecisionChoiceCopy.notSelected") }

    static func accessibilityLabel(for action: DecisionAction) -> String {
        switch action {
        case .reject:
            return L10n.text("DecisionChoiceCopy.accessibilityLabel.reject")
        case .clear:
            return L10n.text("DecisionChoiceCopy.accessibilityLabel.clear")
        default:
            return L10n.text("DecisionChoiceCopy.accessibilityLabel.default", action.label, action.shortcut)
        }
    }

    static func help(for action: DecisionAction) -> String {
        switch action {
        case .reject:
            return L10n.text("DecisionChoiceCopy.help.reject")
        default:
            return L10n.text("DecisionChoiceCopy.help.default", action.label, action.shortcut)
        }
    }
}

/// Ce qui distingue le bouton actif sans s'en remettre à la seule teinte :
/// un contour plus épais, une barre, un libellé plus fort.
struct DecisionChoiceStyle: Equatable {
    var borderWidth: CGFloat
    var markHeight: CGFloat
    var emphasizesLabel: Bool

    static func resolve(
        isActive: Bool, increasedContrast: Bool, differentiateWithoutColor: Bool
    ) -> DecisionChoiceStyle {
        let idleBorder: CGFloat = increasedContrast ? 1.5 : 1
        guard isActive else {
            return DecisionChoiceStyle(borderWidth: idleBorder, markHeight: 0, emphasizesLabel: false)
        }
        let mark: CGFloat
        if differentiateWithoutColor {
            mark = 8
        } else if increasedContrast {
            mark = 6
        } else {
            mark = 4
        }
        let border: CGFloat = (increasedContrast || differentiateWithoutColor) ? 3 : 2.5
        return DecisionChoiceStyle(borderWidth: border, markHeight: mark, emphasizesLabel: true)
    }
}

/// Permet aux tests d'appliquer contraste renforcé et différenciation sans couleur.
/// `nil` : on suit le réglage du système.
struct DecisionAccessibilityOverride: Equatable {
    var increasedContrast: Bool?
    var differentiateWithoutColor: Bool?
}

private struct DecisionAccessibilityOverrideKey: EnvironmentKey {
    static let defaultValue = DecisionAccessibilityOverride()
}

extension EnvironmentValues {
    var decisionAccessibilityOverride: DecisionAccessibilityOverride {
        get { self[DecisionAccessibilityOverrideKey.self] }
        set { self[DecisionAccessibilityOverrideKey.self] = newValue }
    }
}

enum DecisionChoiceMetrics {
    /// Le texte suit le réglage de taille, puis se resserre dans la largeur de la colonne.
    static func scale(for size: DynamicTypeSize) -> CGFloat {
        switch size {
        case .xSmall: return 0.85
        case .small: return 0.92
        case .medium: return 0.96
        case .large: return 1
        case .xLarge: return 1.12
        case .xxLarge: return 1.24
        case .xxxLarge: return 1.36
        case .accessibility1: return 1.5
        case .accessibility2: return 1.68
        case .accessibility3: return 1.86
        case .accessibility4: return 2.04
        case .accessibility5: return 2.22
        @unknown default: return 1
        }
    }

    /// Gras d'accessibilité : tous les libellés passent en gras. Sinon, seul l'actif est renforcé.
    static func labelWeight(active: Bool, boldText: Bool) -> Font.Weight {
        if boldText { return .bold }
        return active ? .semibold : .medium
    }
}

/// Trois grands boutons de même largeur, « Sans décision », puis les étoiles.
/// Aucune de ces vues n'écrit autre chose que l'action de décision qu'on lui donne.
struct DecisionCommandBar: View {
    var active: PhotoDecision?
    var clearSelected: Bool
    var commandsEnabled: Bool
    var clearEnabled: Bool
    var perform: (DecisionAction) -> Void
    var rating: PhotoRating? = nil
    var ratingMixed = false
    var ratingCaption = L10n.text("RatingLabel.none")
    var ratingEnabled = false
    var rate: (PhotoRating?) -> Void = { _ in }
    var clearHighlighted = false
    var releaseEnabled = false
    var release: () -> Void = {}
    var showsFileWrite = false
    var fileWrite: () -> Void = {}
    var fileRestore: () -> Void = {}
    var fileGrantTitle = FileWriteCopy.grantButton
    var fileGrant: () -> Void = {}
    /// Une photo : titre « Note », fraction, carte si les notes diffèrent.
    var compactRating = false
    var noteDifference: NoteDifferenceContent? = nil
    var resolveWriteEnabled = false
    var storage: NoteStorageLine = .lock(DecisionRatingCopy.storedInCulling)
    var showWriteButton = false
    var showRestoreButton = false
    var showGrantButton = false
    var noteStatus: NoteCompactStatusLine? = nil
    var noteMenuActions: [NoteMenuAction] = []
    var onNoteMenuAction: (NoteMenuActionID) -> Void = { _ in }
    /// Valeur accessible de la décision : « Conservée », « Décisions variées »…
    var decisionAccessibleValue = ""
    /// Seulement si les décisions diffèrent (groupe, couple).
    var variedSummary: String? = nil
    /// Bilan par fichier d'un couple, de la catégorie « note » seulement (FR-033).
    var writeReport: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                Text(CompactDecisionState.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                DecisionClearCommand(
                    isSelected: clearSelected,
                    isEnabled: clearEnabled,
                    perform: { perform(.clear) }
                )
            }
            HStack(alignment: .top, spacing: 8) {
                ForEach(DecisionAction.primaryChoices, id: \.self) { action in
                    DecisionChoiceCard(
                        action: action,
                        isActive: action.decision == active,
                        isEnabled: commandsEnabled,
                        perform: { perform(action) }
                    )
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(CompactDecisionState.title)
            .accessibilityValue(decisionAccessibleValue)
            .background(LayoutMarker(name: "decision-group", label: CompactDecisionState.title, value: decisionAccessibleValue))
            if let variedSummary {
                Text(variedSummary)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .background(LayoutMarker(name: "group-state", label: variedSummary))
                    .accessibilityIdentifier("group-state")
            }
            DecisionRatingRow(
                rating: rating, mixed: ratingMixed, caption: ratingCaption,
                enabled: ratingEnabled, clearHighlighted: clearHighlighted, rate: rate,
                releaseEnabled: releaseEnabled, release: release,
                compact: compactRating, difference: noteDifference,
                resolveWriteEnabled: resolveWriteEnabled, resolveWrite: fileWrite,
                storage: storage, showsStorage: showsFileWrite && !compactRating,
                noteStatus: noteStatus, noteMenuActions: noteMenuActions, onNoteMenuAction: onNoteMenuAction,
                writeReport: writeReport
            )
            if showsFileWrite, !compactRating, showWriteButton || showRestoreButton || showGrantButton {
                FileWriteRow(
                    showWrite: showWriteButton, write: fileWrite,
                    showRestore: showRestoreButton, restore: fileRestore,
                    showGrant: showGrantButton, grantTitle: fileGrantTitle, grant: fileGrant
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LayoutMarker(name: DecisionCommandID.bar))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(DecisionCommandID.bar)
    }
}

/// Cinq étoiles et « Sans note ». Les boutons ne prennent pas le focus.
/// Le groupe lui-même n'est pas un bouton : ce sont les étoiles et l'effacement.
/// Une photo : titre « Note », fraction, carte seulement si les notes diffèrent.
private struct DecisionRatingRow: View {
    var rating: PhotoRating?
    var mixed: Bool
    var caption: String
    var enabled: Bool
    var clearHighlighted: Bool
    var rate: (PhotoRating?) -> Void
    var releaseEnabled: Bool
    var release: () -> Void
    var compact: Bool
    var difference: NoteDifferenceContent?
    var resolveWriteEnabled: Bool
    var resolveWrite: () -> Void
    var storage: NoteStorageLine
    var showsStorage: Bool
    var noteStatus: NoteCompactStatusLine? = nil
    var noteMenuActions: [NoteMenuAction] = []
    var onNoteMenuAction: (NoteMenuActionID) -> Void = { _ in }
    var writeReport: String? = nil

    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var noteDetailOpen = false

    private var shown: PhotoRating? { mixed ? nil : rating }
    private var shownStarCount: Int? { mixed ? nil : rating?.value }
    private var absenceIsTheChoice: Bool { enabled && !mixed && clearHighlighted }
    private var spoken: String { mixed ? caption : DecisionRatingCopy.state(shown?.value) }
    private var announced: String { mixed ? caption : DecisionRatingCopy.announced(shown?.value) }

    private var starSize: CGFloat {
        15 * min(DecisionChoiceMetrics.scale(for: dynamicType), 1.35)
    }

    private var captionSize: CGFloat {
        11 * min(DecisionChoiceMetrics.scale(for: dynamicType), 1.55)
    }

    var body: some View {
        Group {
            if compact {
                compactBody
            } else {
                groupedBody
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.vertical, compact ? 0 : 8)
        .padding(.horizontal, compact ? 0 : 8)
        .background(LayoutMarker(
            name: DecisionCommandID.rating, label: spoken, value: announced, enabled: enabled
        ))
        .overlay {
            if !compact {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Theme.separator, lineWidth: 1)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(spoken)
        .accessibilityValue(announced)
        .accessibilityIdentifier(DecisionCommandID.rating)
        .help(DecisionRatingCopy.help)
        .opacity(enabled ? 1 : 0.45)
    }

    private var compactBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                Text(DecisionRatingCopy.sectionTitle)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 2) {
                    ForEach(1 ... DecisionRatingCopy.starCount, id: \.self) { rank in
                        starButton(rank)
                    }
                }
                Spacer(minLength: 4)
                // Un menu sans entrée n'apporte aucune information : il n'est pas affiché (FR-034).
                if !noteMenuActions.isEmpty { noteOptionsMenu }
            }
            if let noteStatus {
                compactStatusRow(noteStatus)
            }
            if let writeReport {
                Text(writeReport)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .background(LayoutMarker(name: "couple-write-report", label: writeReport))
                    .accessibilityIdentifier("couple-write-report")
            }
        }
    }

    private var noteOptionsMenu: some View {
        Menu {
            ForEach(noteMenuActions) { action in
                Button {
                    onNoteMenuAction(action.id)
                } label: {
                    if let symbol = action.systemImage {
                        Label(action.title, systemImage: symbol)
                    } else {
                        Text(action.title)
                    }
                }
                .disabled(!action.enabled)
                .accessibilityIdentifier(action.identifier)
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
                .overlay(alignment: .topTrailing) {
                    // Point d'attention : décoration, la valeur accessible dit « à traiter ».
                    if noteStatus?.needsAttention == true {
                        Circle().fill(Theme.peach).frame(width: 7, height: 7).accessibilityHidden(true)
                    }
                }
        }
        .frame(width: 32, height: 32)
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .background(LayoutMarker(
            name: DecisionCommandID.noteOptionsMenu, label: NoteCompactPresentation.optionsMenuLabel,
            value: noteStatus?.needsAttention == true ? L10n.text("DecisionRatingCopy.needsAttention") : ""
        ))
        .accessibilityValue(noteStatus?.needsAttention == true ? L10n.text("DecisionRatingCopy.needsAttention") : "")
        .accessibilityLabel(NoteCompactPresentation.optionsMenuLabel)
        .accessibilityIdentifier(DecisionCommandID.noteOptionsMenu)
        .help(NoteCompactPresentation.optionsMenuLabel)
    }

    private func compactStatusRow(_ status: NoteCompactStatusLine) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: status.iconName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(status.needsAttention ? Theme.peach : Theme.textTertiary)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(status.shortLabel)
                .font(.system(size: 12, weight: status.needsAttention ? .medium : .regular))
                .foregroundStyle(status.needsAttention ? Theme.textPrimary : Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if status.showsInfoButton {
                Button {
                    noteDetailOpen = true
                } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.textTertiary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .popover(isPresented: $noteDetailOpen, arrowEdge: .bottom) {
                    ScrollView {
                        Text(status.detailText)
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.textPrimary)
                            .textSelection(.enabled)
                            .frame(maxWidth: 280, alignment: .leading)
                            .padding(12)
                    }
                    .accessibilityLabel(status.detailText)
                }
                .accessibilityLabel(NoteCompactPresentation.infoButtonLabel)
                .accessibilityIdentifier(DecisionCommandID.noteInfo)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(status.shortLabel)
        .background(LayoutMarker(name: DecisionCommandID.noteStatus, label: status.shortLabel))
        .accessibilityIdentifier(DecisionCommandID.noteStatus)
    }

    private var groupedBody: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                ForEach(1 ... DecisionRatingCopy.starCount, id: \.self) { rank in
                    starButton(rank)
                }
            }
            Text(caption)
                .font(.system(size: captionSize, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(4)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .background(LayoutMarker(name: DecisionCommandID.provenance, label: caption))
            clearButton
            if releaseEnabled {
                releaseButton(DecisionRatingCopy.releaseLabel)
            }
        }
    }

    private func starButton(_ rank: Int) -> some View {
        let filled = !mixed && (shown?.value ?? 0) >= rank
        let selected = !mixed && shown?.value == rank
        return Button {
            let next = ThumbnailStarClick.value(clicked: rank, current: shownStarCount)
            rate(next)
        } label: {
            Image(systemName: filled ? "star.fill" : "star")
                .font(.system(size: starSize, weight: selected && !compact ? .bold : .regular))
                .foregroundStyle(filled ? (compact ? Theme.peach : Theme.copper) : Theme.textTertiary)
                .frame(width: max(28, starSize + 8), height: max(28, starSize + 10))
                .contentShape(Rectangle())
                .overlay(alignment: .bottom) {
                    if selected && !compact {
                        Capsule().fill(Theme.textPrimary).frame(height: 2)
                    }
                }
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .inspectorFocusRing(radius: 4, marker: DecisionCommandID.star(rank))
        .background(LayoutMarker(
            name: DecisionCommandID.star(rank),
            label: DecisionRatingCopy.starLabel(rank),
            value: selected ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected,
            enabled: enabled
        ))
        .accessibilityIdentifier(DecisionCommandID.star(rank))
        .accessibilityLabel(NoteCompactPresentation.starAccessibilityLabel(rank: rank, current: shownStarCount))
        .accessibilityValue(selected ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(DecisionRatingCopy.starLabel(rank))
    }

    private func differenceCard(_ difference: NoteDifferenceContent) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(DecisionRatingCopy.differTitle)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.peach)
            HStack(spacing: 8) {
                sideLabel(difference.leadingTitle)
                markView(difference.culling)
                Rectangle()
                    .fill(Theme.separator)
                    .frame(width: 1, height: 14)
                    .accessibilityHidden(true)
                sideLabel(difference.sideTitle)
                markView(difference.file)
                Spacer(minLength: 8)
                resolveMenu
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.copper.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Theme.copper.opacity(0.7), lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(difference.spoken)
        .accessibilityIdentifier(DecisionCommandID.noteDifference)
        .help(DecisionRatingCopy.resolveHelp)
    }

    private func sideLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12))
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(1)
    }

    @ViewBuilder
    private func markView(_ mark: NoteMark) -> some View {
        switch mark {
        case let .stars(count):
            HStack(spacing: 2) {
                ForEach(1 ... count, id: \.self) { _ in
                    Image(systemName: "star.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.peach)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(DecisionRatingCopy.state(count))
        case let .words(text):
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var resolveMenu: some View {
        Menu {
            Button(DecisionRatingCopy.resolveKeep, action: resolveWrite)
                .disabled(!resolveWriteEnabled)
                .accessibilityIdentifier(DecisionCommandID.fileWrite)
            Button(DecisionRatingCopy.resolveTake(from: difference?.source ?? .file), action: release)
                .disabled(!releaseEnabled)
                .accessibilityIdentifier(DecisionCommandID.releaseRating)
                .accessibilityLabel(DecisionRatingCopy.releaseLabel)
        } label: {
            Text(L10n.text("DecisionRatingCopy.resolveMenuLabel", DecisionRatingCopy.resolve))
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.peach)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .focusable(false)
        .accessibilityIdentifier(DecisionCommandID.resolve)
        .accessibilityLabel(DecisionRatingCopy.resolve)
        .help(DecisionRatingCopy.resolveHelp)
    }

    @ViewBuilder
    private var storageLine: some View {
        switch storage {
        case let .lock(text):
            HStack(spacing: 6) {
                Image(systemName: "lock")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textTertiary)
                    .accessibilityHidden(true)
                Text(text)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(text)
            .accessibilityIdentifier(DecisionCommandID.fileWriteState)
        case let .explanation(text):
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(DecisionCommandID.fileWriteState)
        }
    }

    private func releaseButton(_ title: String) -> some View {
        Button(action: release) {
            Text(title)
                .font(.system(size: captionSize, weight: .regular))
                .foregroundStyle(Theme.copper)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .background(LayoutMarker(
            name: DecisionCommandID.releaseRating,
            label: DecisionRatingCopy.releaseLabel,
            enabled: true
        ))
        .accessibilityIdentifier(DecisionCommandID.releaseRating)
        .accessibilityLabel(DecisionRatingCopy.releaseLabel)
        .help(DecisionRatingCopy.releaseHelp)
    }

    private var clearButton: some View {
        Button { rate(nil) } label: {
            Text(L10n.text("RatingLabel.none"))
                .font(.system(size: captionSize, weight: absenceIsTheChoice ? .semibold : .regular))
                .foregroundStyle(absenceIsTheChoice ? Theme.textPrimary : Theme.textTertiary)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .bottom) {
                    if absenceIsTheChoice {
                        Capsule().fill(Theme.textPrimary).frame(width: 28, height: 2)
                    }
                }
        }
        .buttonStyle(.plain)
        .focusable(false)
        .disabled(!enabled)
        .background(LayoutMarker(
            name: DecisionCommandID.clearRating,
            label: DecisionRatingCopy.clearLabel,
            value: absenceIsTheChoice ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected,
            enabled: enabled
        ))
        .accessibilityIdentifier(DecisionCommandID.clearRating)
        .accessibilityLabel(DecisionRatingCopy.clearLabel)
        .accessibilityValue(absenceIsTheChoice ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected)
        .accessibilityAddTraits(absenceIsTheChoice ? .isSelected : [])
        .help(L10n.text("DecisionRatingCopy.clearHelp"))
    }
}

/// Boutons d'écriture, seulement quand il y a quelque chose à faire.
private struct FileWriteRow: View {
    var showWrite: Bool
    var write: () -> Void
    var showRestore: Bool
    var restore: () -> Void
    var showGrant: Bool
    var grantTitle: String
    var grant: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            if showGrant {
                Button(grantTitle, action: grant)
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .focusable(false)
                    .help(FileWriteCopy.grantHelp)
                    .accessibilityIdentifier(DecisionCommandID.fileGrant)
            }
            if showWrite {
                Button(FileWriteCopy.writeButton, action: write)
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .focusable(false)
                    .help(FileWriteCopy.writeHelp)
                    .accessibilityIdentifier(DecisionCommandID.fileWrite)
            }
            if showRestore {
                Button(FileWriteCopy.restoreButton, action: restore)
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .focusable(false)
                    .help(FileWriteCopy.restoreHelp)
                    .accessibilityIdentifier(DecisionCommandID.fileRestore)
            }
        }
    }
}

/// Cadre du libellé visible et du contenu (icône + libellé), dans l'espace de la carte.
private struct DecisionChoiceGeometry: Equatable {
    var labels: [CGRect] = []
    var content: CGRect = .zero
}

private struct DecisionChoiceGeometryKey: PreferenceKey {
    static var defaultValue = DecisionChoiceGeometry()
    static func reduce(value: inout DecisionChoiceGeometry, nextValue: () -> DecisionChoiceGeometry) {
        let next = nextValue()
        value.labels.append(contentsOf: next.labels)
        if next.content.width > 0, next.content.height > 0 { value.content = next.content }
    }
}

/// Bouton de décision de la rangée basse (symbole et libellé, 36 pt au moins). Le raccourci quitte la face : il reste dans
/// l'aide et dans le libellé accessible. Atteignable par Tab et VoiceOver ; les raccourcis de la grille ne changent pas.
private struct DecisionChoiceCard: View {
    private var cardSpace: String { "decision-choice-card-\(DecisionCommandID.choice(action))" }
    let action: DecisionAction
    let isActive: Bool
    let isEnabled: Bool
    let perform: () -> Void

    @State private var hovered = false
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
    @Environment(\.legibilityWeight) private var legibility
    @Environment(\.decisionAccessibilityOverride) private var accessibilityOverride

    private var increasedContrast: Bool {
        accessibilityOverride.increasedContrast ?? (contrast == .increased)
    }

    private var differentiateWithoutColor: Bool {
        accessibilityOverride.differentiateWithoutColor ?? differentiate
    }

    private var style: DecisionChoiceStyle {
        DecisionChoiceStyle.resolve(
            isActive: isActive,
            increasedContrast: increasedContrast,
            differentiateWithoutColor: differentiateWithoutColor
        )
    }

    private var reservedMark: CGFloat {
        DecisionChoiceStyle.resolve(
            isActive: true,
            increasedContrast: increasedContrast,
            differentiateWithoutColor: differentiateWithoutColor
        ).markHeight
    }

    private var typeScale: CGFloat { DecisionChoiceMetrics.scale(for: dynamicType) }
    private var labelSize: CGFloat { 12.5 * min(typeScale, 1.35) }
    private var iconSize: CGFloat { 14 * min(typeScale, 1.2) }
    /// Hauteur minimale de 36 pt, qui suit la taille du texte ; la barre active est réservée dans tous les états.
    private var rowHeight: CGFloat { max(36, 30 + reservedMark) * min(typeScale, 1.25) }
    /// Texte très grand ou « sans la couleur » : symbole au-dessus du libellé.
    private var forcesVertical: Bool { typeScale > 1.3 || differentiateWithoutColor }

    private var tint: Color {
        guard action.decision != nil else { return Theme.textSecondary }
        return Theme.copper
    }

    private var activeBarColor: Color {
        guard let decision = action.decision else { return Theme.textPrimary }
        return DecisionMarkStyle.inspectorActiveBar(for: decision)
    }

    private var icon: some View {
        Image(systemName: action.symbol)
            .font(.system(size: iconSize, weight: .semibold))
            .foregroundStyle(tint)
            .frame(height: iconSize * 1.25)
            .accessibilityHidden(true)
    }

    private static var longestLabel: String {
        DecisionAction.primaryChoices.map(\.label).max { $0.count < $1.count } ?? ""
    }

    /// La largeur du libellé est celle de sa graisse la plus large : passer à l'état actif ne change ni la largeur
    /// ni le choix de la mise en page (horizontale ou verticale), donc aucune géométrie (spec 040, contracts/decision.md).
    private var label: some View {
        ZStack {
            // Le plus long des trois libellés, gras : les trois boutons prennent la même mise en page.
            Text(Self.longestLabel)
                .font(.system(size: labelSize, weight: DecisionChoiceMetrics.labelWeight(active: true, boldText: true)))
                .lineLimit(1)
                .hidden()
                .accessibilityHidden(true)
            Text(action.label)
                .font(.system(
                    size: labelSize,
                    weight: DecisionChoiceMetrics.labelWeight(active: isActive, boldText: legibility == .bold)
                ))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .allowsTightening(true)
                .background { labelGeometry }
        }
    }

    /// Cadre du libellé visible, pour que le trait suive le texte et non l'icône.
    private var labelGeometry: some View {
        GeometryReader { proxy in
            Color.clear.preference(
                key: DecisionChoiceGeometryKey.self,
                value: DecisionChoiceGeometry(labels: [proxy.frame(in: .named(cardSpace))])
            )
        }
    }

    private var contentGeometry: some View {
        GeometryReader { proxy in
            Color.clear.preference(
                key: DecisionChoiceGeometryKey.self,
                value: DecisionChoiceGeometry(content: proxy.frame(in: .named(cardSpace)))
            )
        }
    }

    private var horizontal: some View {
        HStack(spacing: 4) { icon; label }
    }

    private var vertical: some View {
        VStack(spacing: 2) { icon; label }
    }

    var body: some View {
        Button(action: perform) {
            Group {
                if forcesVertical {
                    vertical
                } else {
                    ViewThatFits(in: .horizontal) { horizontal; vertical }
                }
            }
            .background { contentGeometry }
            .padding(.horizontal, 4)
            .padding(.top, 4)
            .padding(.bottom, 4 + reservedMark / 2)
            .frame(maxWidth: .infinity, minHeight: rowHeight, maxHeight: .infinity)
            .background { cardFill }
            .overlay { cardBorder }
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.5)
        .inspectorFocusRing(radius: 10, marker: DecisionCommandID.choice(action))
        .onHover { hovered = $0 }
        .frame(maxWidth: .infinity, minHeight: rowHeight, maxHeight: .infinity)
        .background(LayoutMarker(
            name: DecisionCommandID.choice(action),
            label: DecisionChoiceCopy.accessibilityLabel(for: action),
            value: isActive ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected,
            enabled: isEnabled
        ))
        .coordinateSpace(name: cardSpace)
        .overlayPreferenceValue(DecisionChoiceGeometryKey.self, alignment: .bottomLeading) { geometry in
            activeMark(geometry)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(DecisionChoiceCopy.accessibilityLabel(for: action))
        .accessibilityValue(isActive ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected)
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityIdentifier(DecisionCommandID.choice(action))
        .help(DecisionChoiceCopy.help(for: action))
    }

    private var cardFill: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.card)
            if isActive {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(tint.opacity(increasedContrast ? 0.4 : 0.26))
            } else if hovered && isEnabled {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.05))
            }
        }
    }

    private var cardBorder: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .stroke(isActive ? tint : (increasedContrast ? Theme.textSecondary : Theme.separator), lineWidth: style.borderWidth)
    }

    /// Le trait a la largeur du libellé visible et son centre. S'il y a deux mesures
    /// (les deux mises en page essayées), on garde celle du contenu réellement posé.
    private func labelSpan(in geometry: DecisionChoiceGeometry) -> CGRect? {
        let candidates = geometry.labels.filter { $0.width > 1 && $0.height > 1 }
        let content = geometry.content
        let visible: [CGRect]
        if content.width > 1, content.height > 1 {
            let host = content.insetBy(dx: -2, dy: -2)
            visible = candidates.filter { host.contains(CGPoint(x: $0.midX, y: $0.midY)) }
        } else {
            visible = candidates
        }
        guard let first = visible.first else { return nil }
        guard visible.count > 1 else { return first }
        let stacked = content.height > iconSize * 1.25 + 8
        if stacked {
            return visible.min { abs($0.midX - content.midX) < abs($1.midX - content.midX) }
        }
        return visible.max { $0.midX < $1.midX }
    }

    @ViewBuilder
    private func activeMark(_ geometry: DecisionChoiceGeometry) -> some View {
        if style.markHeight > 0, let text = labelSpan(in: geometry) {
            ZStack {
                Capsule().fill(activeBarColor)
                LayoutMarker(name: DecisionCommandID.activeMark)
            }
            .frame(width: text.width, height: style.markHeight)
            .padding(.bottom, 4)
            .offset(x: text.minX)
            .accessibilityIdentifier(DecisionCommandID.activeMark)
            .allowsHitTesting(false)
        }
    }
}

/// Gomme à droite du titre « Décision » : retire la décision (raccourci U). Icône seule de 32 pt ; son libellé
/// accessible est « Retirer la décision », l'ancien libellé devient l'aide. Inactive sans décision à retirer.
private struct DecisionClearCommand: View {
    let isSelected: Bool
    let isEnabled: Bool
    let perform: () -> Void

    var body: some View {
        Button(action: perform) {
            Image(systemName: "eraser")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(isEnabled ? Theme.textSecondary : Theme.textTertiary)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.6)
        .inspectorFocusRing(radius: 6, marker: DecisionCommandID.choice(.clear))
        .background(LayoutMarker(
            name: DecisionCommandID.choice(.clear),
            label: CompactDecisionState.clearLabel,
            value: isSelected ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected,
            enabled: isEnabled
        ))
        .accessibilityLabel(CompactDecisionState.clearLabel)
        .accessibilityValue(isSelected ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected)
        .accessibilityIdentifier(DecisionCommandID.choice(.clear))
        .help(DecisionChoiceCopy.help(for: .clear))
    }
}
