import CullingCore
import SwiftUI

enum FileWriteCopy {
    static var local: String { L10n.text("FileWriteCopy.local") }
    static var pending: String { L10n.text("FileWriteCopy.pending") }
    static var verified: String { L10n.text("FileWriteCopy.verified") }
    static var retryButton: String { L10n.text("FileWriteCopy.retryButton") }
    static var activateMenu: String { L10n.text("FileWriteCopy.activateMenu") }
    static var deactivateMenu: String { L10n.text("FileWriteCopy.deactivateMenu") }
    static var activateDecisionsMenu: String { L10n.text("FileWriteCopy.activateDecisionsMenu") }
    static var deactivateDecisionsMenu: String { L10n.text("FileWriteCopy.deactivateDecisionsMenu") }
    static var notesLater: String { L10n.text("FileWriteCopy.notesLater") }
    static var notesHelp: String { L10n.text("FileWriteCopy.notesHelp") }
    static var decisionsHelp: String { L10n.text("FileWriteCopy.decisionsHelp") }
    static var refusedFormat: String { L10n.text("FileWriteCopy.refusedFormat") }
    static var writtenAbsentInFile: String { L10n.text("FileWriteCopy.writtenAbsentInFile") }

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

    static func blocked(fileName: String, reason: FileWriteFailure, detail: String?, keptBackup: URL? = nil) -> String {
        var text = L10n.text("FileWriteCopy.blocked.lead", fileName, failed(reason))
        if let detail, !detail.isEmpty,
           reason == .unreadable || reason == .structure || reason == .preservation {
            text += L10n.text("FileWriteCopy.blocked.detail", detail)
        }
        if let keptBackup {
            text += L10n.text("FileWriteCopy.blocked.backupKept", keptBackup.path)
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
