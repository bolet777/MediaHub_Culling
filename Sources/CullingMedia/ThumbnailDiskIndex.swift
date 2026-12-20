import Darwin
import Foundation

/// Magasin partagé par tous les `ThumbnailLoader` d'un même dossier.
/// Mémoire, index, écritures en cours et limiteur de décodage sont uniques.
/// Un accès à une clé connue met à jour `CacheEntry.lastUsed` sans lister le dossier.
/// L'index est un fichier du dossier de cache, pas une table du catalogue.
final class ThumbnailDiskIndex: @unchecked Sendable {
    static let indexName = "recency-index.json"
    private static let indexTempName = "recency-index.json.writing"

    private struct MemorySlot {
        var image: LoadedImage
        var cost: Int
        var lastUsed: Date
    }

    /// `CacheEntry.byteCount` et `CacheEntry.lastUsed`.
    private struct DiskSlot {
        var byteCount: Int64
        var lastUsed: Date
    }

    private final class Registry: @unchecked Sendable {
        let lock = NSLock()
        var stores: [String: ThumbnailDiskIndex] = [:]
    }

    private static let registry = Registry()
    private static let queueKey = DispatchSpecificKey<UInt8>()

    let directory: URL
    let budget: ThumbnailCacheBudget
    let registryKey: String
    private let limiter: ConcurrencyLimiter
    private let maintenanceQueue = DispatchQueue(label: "MediaHubCulling.thumbnail-cache")
    private let lock = NSLock()

    private var users = 0
    private var memory: [String: MemorySlot] = [:]
    private var memoryBytes = 0
    private var entries: [String: DiskSlot] = [:]
    private var managedBytes: Int64 = 0
    private var inFlightBytes: Int64 = 0
    private var inFlight: [String: Int64] = [:]
    private var abandoned: Set<String> = []
    private var oversized: Set<String> = []
    private var pins: [String: Int] = [:]
    private var doomed: Set<String> = []
    private var adopted = false
    private var directoryListCount = 0
    private var peakTrackedBytes: Int64 = 0
    private var lastOutcome: ThumbnailPurgeOutcome = .withinBudget
    private var purgeRanOnMainThread = false
    private var didPurge = false
    private var closed = false
    private var foreignBytes: Int64 = 0
    private let purgeAllowed: Bool
    private let resolvedRoot: String

    var deleteFile: (URL) throws -> Void = { try FileManager.default.removeItem(at: $0) }

    private init(directory: URL, budget: ThumbnailCacheBudget, concurrentDecodes: Int, registryKey: String) {
        self.directory = directory
        self.budget = budget
        self.registryKey = registryKey
        self.limiter = ConcurrencyLimiter(limit: concurrentDecodes)
        self.purgeAllowed = !Self.isSymbolicLink(registryKey)
        self.resolvedRoot = URL(fileURLWithPath: registryKey).resolvingSymlinksInPath().path
        maintenanceQueue.setSpecific(key: Self.queueKey, value: 1)
    }

    /// Le premier chargeur fixe le budget et le nombre de décodages.
    static func shared(directory: URL, budget: ThumbnailCacheBudget, concurrentDecodes: Int) -> ThumbnailDiskIndex {
        let key = registryKey(for: directory)
        registry.lock.lock()
        if let existing = registry.stores[key] {
            existing.users += 1
            registry.lock.unlock()
            return existing
        }
        let created = ThumbnailDiskIndex(
            directory: directory, budget: budget, concurrentDecodes: concurrentDecodes, registryKey: key
        )
        created.users = 1
        registry.stores[key] = created
        registry.lock.unlock()
        created.start()
        return created
    }

    func releaseUser() {
        var shouldClose = false
        Self.registry.lock.lock()
        users -= 1
        if users <= 0 {
            users = 0
            Self.registry.stores[registryKey] = nil
            shouldClose = true
        }
        Self.registry.lock.unlock()
        if shouldClose { close() }
    }

    func acquireDecoder() async { await limiter.acquire() }

    func releaseDecoder() async { await limiter.release() }

    var accountedDecodedBytes: Int { withLock { memoryBytes } }
    var retainedImageCount: Int { withLock { memory.count } }
    var managedDiskBytes: Int64 { withLock { managedBytes } }
    var peakReservedDiskBytes: Int64 { withLock { peakTrackedBytes } }
    var observedDirectoryListCount: Int { withLock { directoryListCount } }
    var observedPurgeOutcome: ThumbnailPurgeOutcome { withLock { lastOutcome } }
    var observedPurgeOnMainThread: Bool { withLock { purgeRanOnMainThread } }
    var observedDidPurge: Bool { withLock { didPurge } }

    func memoryImage(forKey key: String) -> LoadedImage? {
        let lookup = GalleryTrace.isEnabled && Thread.isMainThread ? GalleryTrace.begin(.cacheMainLookup) : nil
        defer { GalleryTrace.end(lookup) }
        return withLock {
            guard var slot = memory[key] else { return nil }
            slot.lastUsed = Date()
            memory[key] = slot
            if var disk = entries[key] {
                disk.lastUsed = Date()
                entries[key] = disk
            }
            return slot.image
        }
    }

    func discardMemory() {
        withLock {
            memory.removeAll()
            memoryBytes = 0
        }
    }

    func ensureAdopted() {
        onMaintenance { self.ensureAdoptedOnQueue() }
    }

    /// Épingle le fichier le temps de la lecture. Pas de liste du dossier :
    /// le chemin se déduit de `CacheEntry.relativeName`.
    func beginDiskRead(key: String) -> URL? {
        let name = key + ".jpg"
        guard ThumbnailCacheRules.isManagedJPEGName(name) else { return nil }
        let url = directory.appendingPathComponent(name)
        guard let size = Self.regularFileSize(url.path) else { return nil }
        if size > budget.disk.singleFileLimitBytes {
            _ = withLock { oversized.insert(key) }
            schedulePurge()
            return nil
        }
        let opened = withLock { () -> Bool in
            if doomed.contains(key) { return false }
            pins[key] = (pins[key] ?? 0) + 1
            return true
        }
        return opened ? url : nil
    }

    func endDiskRead(key: String, fileBytes: Int64?) {
        withLock {
            if let count = pins[key] {
                if count <= 1 { pins[key] = nil } else { pins[key] = count - 1 }
            }
            if let fileBytes, fileBytes >= 0 {
                if let previous = entries[key] { managedBytes -= previous.byteCount }
                entries[key] = DiskSlot(byteCount: fileBytes, lastUsed: Date())
                managedBytes += fileBytes
            }
        }
    }

    @discardableResult
    func retain(key: String, image: LoadedImage) -> Bool {
        let cost = ThumbnailDecodedCost.decodedBytes(
            bytesPerRow: image.cgImage.bytesPerRow, height: image.cgImage.height
        )
        return withLock {
            var resident = memoryBytes
            var costs: [String: Int] = [:]
            var oldest: [(Date, String)] = []
            if let existing = memory[key] {
                resident -= existing.cost
            }
            for (other, slot) in memory where other != key {
                costs[other] = slot.cost
                oldest.append((slot.lastUsed, other))
            }
            oldest.sort { $0.0 < $1.0 }
            let decision = ThumbnailCacheRules.admitMemory(
                cost: cost,
                residentBytes: resident,
                limitBytes: budget.memory.limitBytes,
                singleEntryLimitBytes: budget.memory.singleEntryLimitBytes,
                oldestFirst: oldest.map(\.1),
                costs: costs,
                pinned: Set(pins.keys)
            )
            guard decision.retain else { return false }
            for evicted in decision.evict {
                if let slot = memory.removeValue(forKey: evicted) {
                    memoryBytes -= slot.cost
                }
            }
            if let existing = memory.removeValue(forKey: key) {
                memoryBytes -= existing.cost
            }
            memory[key] = MemorySlot(image: image, cost: cost, lastUsed: Date())
            memoryBytes += cost
            return true
        }
    }

    /// Réserve, écrit, puis publie. Le dépassement temporaire est commun
    /// à tous les chargeurs du dossier.
    func storeJPEG(key: String, data: Data) {
        guard purgeAllowed else { return }
        let name = key + ".jpg"
        let tempName = name + ".writing"
        guard ThumbnailCacheRules.isManagedJPEGName(name) else { return }
        let size = Int64(data.count)
        let reserved = withLock { () -> Bool in
            if inFlight[key] != nil { return false }
            let allowed = ThumbnailCacheRules.mayStartWrite(
                fileBytes: size,
                managedBytes: managedBytes,
                inFlightBytes: inFlightBytes,
                limitBytes: budget.disk.limitBytes,
                overshootBytes: budget.disk.temporaryOvershootBytes,
                singleFileLimitBytes: budget.disk.singleFileLimitBytes
            )
            guard allowed else { return false }
            inFlight[key] = size
            inFlightBytes += size
            abandoned.insert(tempName)
            pins[key] = (pins[key] ?? 0) + 1
            touchPeakLocked()
            return true
        }
        guard reserved else {
            if managedDiskBytes > budget.disk.limitBytes { schedulePurge() }
            return
        }
        persistIndex()
        let temp = directory.appendingPathComponent(tempName)
        let final = directory.appendingPathComponent(name)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: temp, options: [])
            if Self.isSymbolicLink(final.path) {
                throw CocoaError(.fileWriteUnknown)
            }
            if Self.regularFileSize(final.path) != nil {
                _ = try FileManager.default.replaceItemAt(final, withItemAt: temp)
            } else {
                try FileManager.default.moveItem(at: temp, to: final)
            }
            let actual = Self.regularFileSize(final.path) ?? size
            withLock {
                releasePinLocked(key)
                inFlight[key] = nil
                inFlightBytes -= size
                abandoned.remove(tempName)
                if let previous = entries[key] {
                    managedBytes -= previous.byteCount
                }
                entries[key] = DiskSlot(byteCount: actual, lastUsed: Date())
                managedBytes += actual
                oversized.remove(key)
                touchPeakLocked()
            }
        } catch {
            try? FileManager.default.removeItem(at: temp)
            withLock {
                releasePinLocked(key)
                inFlight[key] = nil
                inFlightBytes -= size
                if Self.regularFileSize(temp.path) == nil {
                    abandoned.remove(tempName)
                }
                touchPeakLocked()
            }
        }
        persistIndex()
        if managedDiskBytes > budget.disk.limitBytes || !abandoned.isEmpty || !oversized.isEmpty {
            schedulePurge()
        }
    }

    func finishMaintenance() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            maintenanceQueue.async {
                continuation.resume()
            }
        }
    }

    func testingPin(_ key: String) {
        withLock { pins[key] = (pins[key] ?? 0) + 1 }
    }

    func testingUnpin(_ key: String) {
        withLock { releasePinLocked(key) }
    }

    func testingAddManaged(key: String, bytes: Int, lastUsed: Date) throws {
        let url = directory.appendingPathComponent(key + ".jpg")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(repeating: 0x61, count: bytes).write(to: url)
        withLock {
            if let previous = entries[key] { managedBytes -= previous.byteCount }
            entries[key] = DiskSlot(byteCount: Int64(bytes), lastUsed: lastUsed)
            managedBytes += Int64(bytes)
        }
    }

    func testingPurgeNow() {
        onMaintenance { self.performPurgeOnQueue() }
    }

    private func start() {
        maintenanceQueue.async {
            if self.closed { return }
            self.ensureAdoptedOnQueue()
            self.performPurgeOnQueue()
        }
    }

    private func close() {
        withLock { closed = true }
        maintenanceQueue.sync {}
    }

    private func schedulePurge() {
        maintenanceQueue.async {
            if self.closed { return }
            self.performPurgeOnQueue()
        }
    }

    private func ensureAdoptedOnQueue() {
        if adopted { return }
        adopted = true
        // Un lien n'est pas un dossier de cache : ne pas lister ni écrire dans la cible.
        if !purgeAllowed { return }
        if !FileManager.default.fileExists(atPath: directory.path) { return }
        if loadIndex() { return }
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else { return }
        withLock { directoryListCount += 1 }
        var adoptedEntries: [String: DiskSlot] = [:]
        var adoptedBytes: Int64 = 0
        var adoptedAbandoned: Set<String> = []
        var adoptedOversized: Set<String> = []
        var adoptedForeign: Int64 = 0
        for name in names {
            if name == Self.indexName || name == Self.indexTempName { continue }
            let path = directory.appendingPathComponent(name).path
            if ThumbnailCacheRules.isRecordedTempName(name) {
                adoptedAbandoned.insert(name)
                continue
            }
            if ThumbnailCacheRules.isManagedJPEGName(name), let size = Self.regularFileSize(path) {
                let key = String(name.dropLast(4))
                if size > budget.disk.singleFileLimitBytes {
                    adoptedOversized.insert(key)
                } else {
                    adoptedEntries[key] = DiskSlot(byteCount: size, lastUsed: Self.modifiedDate(path))
                    adoptedBytes += size
                }
                continue
            }
            if let size = Self.fileByteLength(path) {
                adoptedForeign += size
            }
        }
        withLock {
            entries = adoptedEntries
            managedBytes = adoptedBytes
            abandoned = adoptedAbandoned
            oversized = adoptedOversized
            foreignBytes = adoptedForeign
        }
        persistIndexOnQueue()
    }

    /// FR-008 : l'indisponibilité d'une bibliothèque n'est pas lue ici.
    /// Le choix ne dépend que de `CacheEntry.lastUsed`, des épingles et des obstacles.
    private func performPurgeOnQueue() {
        let onMain = Thread.isMainThread
        withLock {
            didPurge = true
            if onMain { purgeRanOnMainThread = true }
        }
        guard purgeAllowed else {
            withLock { lastOutcome = .refused }
            return
        }
        var removed = false
        var failed = false
        let temps = withLock { abandoned.filter { name in
            let key = String(name.dropLast(".jpg.writing".count))
            return inFlight[key] == nil
        } }
        for name in temps {
            if !removeCandidate(name, key: nil, kindTemp: true) {
                failed = true
                break
            }
            removed = true
            _ = withLock { abandoned.remove(name) }
        }
        if !failed {
            let tooBig = withLock { oversized.filter { pins[$0] == nil && inFlight[$0] == nil } }
            for key in tooBig {
                if !removeCandidate(key + ".jpg", key: key, kindTemp: false) {
                    failed = true
                    break
                }
                removed = true
                _ = withLock { oversized.remove(key) }
            }
        }
        if !failed {
            let plan = withLock { () -> [String] in
                let oldest = entries.sorted { $0.value.lastUsed < $1.value.lastUsed }.map(\.key)
                var counts: [String: Int64] = [:]
                for (key, slot) in entries { counts[key] = slot.byteCount }
                return ThumbnailCacheRules.diskVictims(
                    keysOldestFirst: oldest,
                    byteCounts: counts,
                    managedBytes: managedBytes,
                    limitBytes: budget.disk.limitBytes,
                    pinned: Set(pins.keys),
                    inFlight: Set(inFlight.keys)
                )
            }
            for key in plan {
                let skip = withLock { () -> Bool in
                    if pins[key] != nil || inFlight[key] != nil { return true }
                    doomed.insert(key)
                    return false
                }
                if skip { continue }
                if !removeCandidate(key + ".jpg", key: key, kindTemp: false) {
                    _ = withLock { doomed.remove(key) }
                    failed = true
                    break
                }
                removed = true
                withLock {
                    if let slot = entries.removeValue(forKey: key) { managedBytes -= slot.byteCount }
                    doomed.remove(key)
                }
            }
        }
        let outcome: ThumbnailPurgeOutcome = withLock {
            if failed { return .incomplete }
            let over = managedBytes + foreignBytes > budget.disk.limitBytes
            if foreignBytes > 0 && over { return .blockedByForeign }
            return removed ? .purged : .withinBudget
        }
        withLock { lastOutcome = outcome }
        persistIndexOnQueue()
    }

    private func removeCandidate(_ name: String, key: String?, kindTemp: Bool) -> Bool {
        guard ThumbnailCacheRules.isSingleComponent(name) else { return true }
        let url = directory.appendingPathComponent(name)
        let resolved = URL(fileURLWithPath: url.path).resolvingSymlinksInPath().path
        let recorded = kindTemp ? Set([name]) : abandoned
        let decision = ThumbnailCacheRules.pathDecision(
            rootIsSymbolicLink: !purgeAllowed,
            rootIsLegitimate: purgeAllowed,
            candidateIsSymbolicLink: Self.isSymbolicLink(url.path),
            candidateIsRegularFile: Self.regularFileSize(url.path) != nil,
            resolvedCandidatePath: resolved,
            resolvedRootPath: resolvedRoot,
            candidateName: name,
            recordedTempNames: recorded
        )
        switch decision {
        case .refuseAll:
            return false
        case .obstacle:
            return true
        case .allow:
            break
        }
        do {
            try deleteFile(url)
            return true
        } catch CocoaError.fileNoSuchFile, CocoaError.fileReadNoSuchFile {
            return true
        } catch {
            return false
        }
    }

    private func loadIndex() -> Bool {
        let url = directory.appendingPathComponent(Self.indexName)
        guard let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (object["version"] as? NSNumber)?.intValue == 1,
              let rows = object["entries"] as? [[String: Any]]
        else { return false }
        var loaded: [String: DiskSlot] = [:]
        var bytes: Int64 = 0
        for row in rows {
            guard let key = row["key"] as? String, ThumbnailCacheRules.isHexKey(key),
                  let count = row["byteCount"] as? NSNumber,
                  let used = row["lastUsed"] as? NSNumber
            else { continue }
            let size = count.int64Value
            guard size >= 0, size <= budget.disk.singleFileLimitBytes else { continue }
            loaded[key] = DiskSlot(byteCount: size, lastUsed: Date(timeIntervalSince1970: used.doubleValue))
            bytes += size
        }
        var temps: Set<String> = []
        if let names = object["abandoned"] as? [String] {
            for name in names where ThumbnailCacheRules.isRecordedTempName(name) {
                temps.insert(name)
            }
        }
        withLock {
            entries = loaded
            managedBytes = bytes
            abandoned = temps
        }
        return true
    }

    private func persistIndex() {
        onMaintenance { self.persistIndexOnQueue() }
    }

    private func persistIndexOnQueue() {
        let persisting = GalleryTrace.begin(.cachePersistIndex)
        defer { GalleryTrace.end(persisting) }
        let payload = withLock { indexPayloadLocked() }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard JSONSerialization.isValidJSONObject(payload),
              let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
        else { return }
        let temp = directory.appendingPathComponent(Self.indexTempName)
        let final = directory.appendingPathComponent(Self.indexName)
        do {
            try data.write(to: temp, options: [])
            if Self.regularFileSize(final.path) != nil {
                _ = try FileManager.default.replaceItemAt(final, withItemAt: temp)
            } else if FileManager.default.fileExists(atPath: final.path) {
                try? FileManager.default.removeItem(at: temp)
            } else {
                try FileManager.default.moveItem(at: temp, to: final)
            }
        } catch {
            try? FileManager.default.removeItem(at: temp)
        }
    }

    private func indexPayloadLocked() -> [String: Any] {
        let rows: [[String: Any]] = entries.map { key, slot in
            [
                "key": key,
                "byteCount": NSNumber(value: slot.byteCount),
                "lastUsed": NSNumber(value: slot.lastUsed.timeIntervalSince1970),
            ]
        }
        return ["version": 1, "entries": rows, "abandoned": Array(abandoned).sorted()]
    }

    private func touchPeakLocked() {
        let (sum, overflow) = managedBytes.addingReportingOverflow(inFlightBytes)
        let total = overflow ? Int64.max : sum
        if total > peakTrackedBytes { peakTrackedBytes = total }
    }

    private func releasePinLocked(_ key: String) {
        guard let count = pins[key] else { return }
        if count <= 1 { pins[key] = nil } else { pins[key] = count - 1 }
    }

    private func onMaintenance(_ body: () -> Void) {
        if DispatchQueue.getSpecific(key: Self.queueKey) != nil {
            body()
        } else {
            maintenanceQueue.sync(execute: body)
        }
    }

    private func withLock<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    private static func registryKey(for directory: URL) -> String {
        var path = directory.path
        if !path.hasPrefix("/") {
            path = FileManager.default.currentDirectoryPath + "/" + path
        }
        var stack: [String] = []
        for part in path.split(separator: "/") {
            if part == "." { continue }
            if part == ".." {
                if !stack.isEmpty { stack.removeLast() }
                continue
            }
            stack.append(String(part))
        }
        return "/" + stack.joined(separator: "/")
    }

    private static func isSymbolicLink(_ path: String) -> Bool {
        var info = stat()
        return lstat(path, &info) == 0 && (info.st_mode & S_IFMT) == S_IFLNK
    }

    private static func regularFileSize(_ path: String) -> Int64? {
        var info = stat()
        guard lstat(path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else { return nil }
        return Int64(info.st_size)
    }

    private static func fileByteLength(_ path: String) -> Int64? {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        let kind = info.st_mode & S_IFMT
        guard kind == S_IFREG || kind == S_IFLNK else { return nil }
        return Int64(info.st_size)
    }

    private static func modifiedDate(_ path: String) -> Date {
        var info = stat()
        guard lstat(path, &info) == 0 else { return .distantPast }
        return Date(timeIntervalSince1970: TimeInterval(info.st_mtimespec.tv_sec) + TimeInterval(info.st_mtimespec.tv_nsec) / 1_000_000_000)
    }
}
