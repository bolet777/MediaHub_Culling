import Foundation

/// Budgets initiaux acceptés pour le cache de vignettes.
/// Les nombres vivent ici : pas de panneau de réglages.
/// Champs de `specs/031-bound-thumbnail-cache/data-model.md` :
/// `MemoryBudget.limitBytes`, `MemoryBudget.singleEntryLimitBytes`,
/// `DiskBudget.limitBytes`, `DiskBudget.singleFileLimitBytes`,
/// `DiskBudget.temporaryOvershootBytes`.
public struct ThumbnailCacheBudget: Sendable, Equatable {
    public struct MemoryBudget: Sendable, Equatable {
        public var limitBytes: Int
        public var singleEntryLimitBytes: Int

        public init(limitBytes: Int, singleEntryLimitBytes: Int) {
            self.limitBytes = limitBytes
            self.singleEntryLimitBytes = singleEntryLimitBytes
        }
    }

    public struct DiskBudget: Sendable, Equatable {
        public var limitBytes: Int64
        public var singleFileLimitBytes: Int64
        public var temporaryOvershootBytes: Int64

        public init(limitBytes: Int64, singleFileLimitBytes: Int64, temporaryOvershootBytes: Int64) {
            self.limitBytes = limitBytes
            self.singleFileLimitBytes = singleFileLimitBytes
            self.temporaryOvershootBytes = temporaryOvershootBytes
        }
    }

    public var memory: MemoryBudget
    public var disk: DiskBudget

    public init(memory: MemoryBudget, disk: DiskBudget) {
        self.memory = memory
        self.disk = disk
    }

    /// 256 Mio, 8 Mio, 1 Gio, 2 Mio, 16 Mio.
    public static let initial = ThumbnailCacheBudget(
        memory: MemoryBudget(limitBytes: 268_435_456, singleEntryLimitBytes: 8_388_608),
        disk: DiskBudget(limitBytes: 1_073_741_824, singleFileLimitBytes: 2_097_152, temporaryOvershootBytes: 16_777_216)
    )
}

/// `PurgeOutcome` de `data-model.md`.
public enum ThumbnailPurgeOutcome: String, Sendable, Equatable {
    case withinBudget
    case purged
    case blockedByForeign
    case refused
    case incomplete
}

struct ThumbnailMemoryAdmission: Equatable {
    var retain: Bool
    var evict: [String]
}

enum ThumbnailPathDecision: Equatable {
    case allow
    case obstacle
    case refuseAll
}

/// `ThumbnailCost.decodedBytes` = `bytesPerRow × height` du tampon retenu.
enum ThumbnailDecodedCost {
    static func decodedBytes(bytesPerRow: Int, height: Int) -> Int {
        guard bytesPerRow > 0, height > 0 else { return 0 }
        let (product, overflow) = bytesPerRow.multipliedReportingOverflow(by: height)
        return overflow ? Int.max : product
    }
}

/// Règles pures. `ThumbnailLoader` ne les réécrit pas.
enum ThumbnailCacheRules {
    static func isHexKey(_ key: String) -> Bool {
        key.count == 64 && key.allSatisfy(\.isHexDigit)
    }

    /// `CacheEntry.relativeName` = clé + `.jpg`.
    static func isManagedJPEGName(_ name: String) -> Bool {
        guard isSingleComponent(name), name.hasSuffix(".jpg") else { return false }
        return isHexKey(String(name.dropLast(4)))
    }

    static func isRecordedTempName(_ name: String) -> Bool {
        guard isSingleComponent(name), name.hasSuffix(".jpg.writing") else { return false }
        return isManagedJPEGName(String(name.dropLast(".writing".count)))
    }

    static func isSingleComponent(_ name: String) -> Bool {
        !name.isEmpty && name != "." && name != ".." && !name.contains("/") && !name.contains("\0")
    }

    /// Accepte si `ThumbnailCost.decodedBytes` tient dans `MemoryBudget`.
    /// Ne lâche des clés que lorsque la nouvelle entrée sera réellement retenue.
    static func admitMemory(
        cost: Int,
        residentBytes: Int,
        limitBytes: Int,
        singleEntryLimitBytes: Int,
        oldestFirst: [String],
        costs: [String: Int],
        pinned: Set<String>
    ) -> ThumbnailMemoryAdmission {
        if cost < 0 || cost > singleEntryLimitBytes || cost > limitBytes {
            return ThumbnailMemoryAdmission(retain: false, evict: [])
        }
        var resident = residentBytes
        var evict: [String] = []
        var index = 0
        while resident > limitBytes - cost {
            guard index < oldestFirst.count else {
                return ThumbnailMemoryAdmission(retain: false, evict: [])
            }
            let key = oldestFirst[index]
            index += 1
            if pinned.contains(key) { continue }
            resident -= costs[key] ?? 0
            evict.append(key)
        }
        return ThumbnailMemoryAdmission(retain: true, evict: evict)
    }

    /// Vrai si lancer cette écriture laisse la somme dans
    /// `DiskBudget.limitBytes` + `DiskBudget.temporaryOvershootBytes`.
    static func mayStartWrite(
        fileBytes: Int64,
        managedBytes: Int64,
        inFlightBytes: Int64,
        limitBytes: Int64,
        overshootBytes: Int64,
        singleFileLimitBytes: Int64
    ) -> Bool {
        guard fileBytes > 0, fileBytes <= singleFileLimitBytes else { return false }
        let (sum, overflow) = managedBytes.addingReportingOverflow(inFlightBytes)
        if overflow { return false }
        let (projected, overflow2) = sum.addingReportingOverflow(fileBytes)
        if overflow2 { return false }
        let (ceiling, overflow3) = limitBytes.addingReportingOverflow(overshootBytes)
        if overflow3 { return false }
        return projected <= ceiling
    }

    /// Clés à retirer, les plus anciennes d'abord. Les entrées épinglées
    /// ou en cours d'écriture ne sont pas des victimes.
    static func diskVictims(
        keysOldestFirst: [String],
        byteCounts: [String: Int64],
        managedBytes: Int64,
        limitBytes: Int64,
        pinned: Set<String>,
        inFlight: Set<String>
    ) -> [String] {
        guard managedBytes > limitBytes else { return [] }
        var total = managedBytes
        var chosen: [String] = []
        for key in keysOldestFirst {
            if total <= limitBytes { break }
            if pinned.contains(key) || inFlight.contains(key) { continue }
            chosen.append(key)
            total -= byteCounts[key] ?? 0
        }
        return chosen
    }

    /// `PathGuard` : dossier illégal, obstacle, ou suppression permise.
    static func pathDecision(
        rootIsSymbolicLink: Bool,
        rootIsLegitimate: Bool,
        candidateIsSymbolicLink: Bool,
        candidateIsRegularFile: Bool,
        resolvedCandidatePath: String,
        resolvedRootPath: String,
        candidateName: String,
        recordedTempNames: Set<String>
    ) -> ThumbnailPathDecision {
        if rootIsSymbolicLink || !rootIsLegitimate {
            return .refuseAll
        }
        let rootPrefix = resolvedRootPath.hasSuffix("/") ? resolvedRootPath : resolvedRootPath + "/"
        if !resolvedCandidatePath.hasPrefix(rootPrefix) {
            return .obstacle
        }
        if !isSingleComponent(candidateName) || candidateIsSymbolicLink || !candidateIsRegularFile {
            return .obstacle
        }
        let managed = isManagedJPEGName(candidateName)
        let temp = recordedTempNames.contains(candidateName) || isRecordedTempName(candidateName)
        if managed || temp {
            return .allow
        }
        return .obstacle
    }
}
