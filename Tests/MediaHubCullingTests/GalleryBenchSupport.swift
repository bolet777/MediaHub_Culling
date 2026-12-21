import AppKit
import CullingCore
@testable import CullingMedia
import Darwin
import Foundation
import QuartzCore
@testable import MediaHubCulling
import SwiftUI

// Slice 099 : outils du banc de fluidité de la galerie. Aucune assertion de durée.

/// Réglages lus dans l'environnement. Voir `specs/099-banc-fluidite-galerie/quickstart.md`.
struct GalleryBenchSettings {
    let sizes: [Int]
    let output: URL
    let runLabel: String
    let endurancePasses: Int
    let speed: Double
    /// Phases à exécuter (toutes si vide), pour un enregistrement Instruments ciblé.
    let onlyPhases: Set<String>
    /// Si posé : le banc y écrit son pid puis attend `<marker>.go` avant la première phase mesurée.
    let marker: URL?
    let realPhotosPerRegion: Int
    let analysisPhotosPerSecond: Double
    /// Intervalle de l'avancement publié (slice 100) ; défaut de l'application si absent.
    let progressInterval: TimeInterval?
    /// Étiquette de la variante de code mesurée (slice 101 : versions de l'application alternées par le script).
    let variant: String?

    static func fromEnvironment() -> GalleryBenchSettings {
        let env = ProcessInfo.processInfo.environment
        let sizes = env["MEDIAHUB_BENCH_N"].map {
            $0.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        } ?? [10_000, 100_000, 500_000]
        let output = env["MEDIAHUB_BENCH_OUTPUT"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("gallery-bench-\(UUID().uuidString).jsonl")
        return GalleryBenchSettings(
            sizes: sizes,
            output: output,
            runLabel: env["MEDIAHUB_BENCH_RUN"] ?? "run",
            endurancePasses: env["MEDIAHUB_BENCH_ENDURANCE"].flatMap(Int.init) ?? 10,
            speed: env["MEDIAHUB_BENCH_SPEED"].flatMap(Double.init) ?? 1_600,
            onlyPhases: Set((env["MEDIAHUB_BENCH_ONLY"] ?? "").split(separator: ",").map(String.init)),
            marker: env["MEDIAHUB_BENCH_MARKER"].map { URL(fileURLWithPath: $0) },
            realPhotosPerRegion: env["MEDIAHUB_BENCH_REAL"].flatMap(Int.init) ?? 240,
            // Débit de l'indexeur de production mesuré par la 044 (M6/M8 : 17,7 à 19,5 photos/s).
            analysisPhotosPerSecond: env["MEDIAHUB_BENCH_ANALYSIS_RATE"].flatMap(Double.init) ?? 20,
            progressInterval: env["MEDIAHUB_BENCH_PROGRESS_INTERVAL"].flatMap(Double.init),
            variant: env["MEDIAHUB_BENCH_VARIANT"]
        )
    }

    func runs(_ phase: String) -> Bool { onlyPhases.isEmpty || onlyPhases.contains(phase) }
}

/// Conditions de machine et d'écran, relevées au début et à la fin de chaque taille.
enum BenchConditions {
    @MainActor
    static func snapshot(window: NSWindow? = nil) -> [String: Any] {
        let info = ProcessInfo.processInfo
        let screen = window?.screen ?? NSScreen.main
        var asleep = false
        asleep = CGDisplayIsAsleep(CGMainDisplayID()) != 0
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        let locked = (session?["CGSSessionScreenIsLocked"] as? Bool) ?? false
        return [
            "model": sysctlString("hw.model") ?? "?",
            "chip": sysctlString("machdep.cpu.brand_string") ?? "?",
            "cores": info.activeProcessorCount,
            "memoryGB": Double(info.physicalMemory) / 1_073_741_824,
            "os": info.operatingSystemVersionString,
            "thermal": thermalName(info.thermalState),
            "lowPower": info.isLowPowerModeEnabled,
            "screenMaxFPS": screen?.maximumFramesPerSecond ?? 0,
            "screenScale": screen?.backingScaleFactor ?? 0,
            "screenName": screen?.localizedName ?? "?",
            "displayAsleep": asleep,
            "screenLocked": locked,
            "traceEnabled": GalleryTrace.isEnabled,
        ]
    }

    private static func thermalName(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "nominal"
        case .fair: return "fair"
        case .serious: return "serious"
        case .critical: return "critical"
        @unknown default: return "unknown"
        }
    }

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }
}

/// Empreinte physique du processus (`phys_footprint`, ce que montre le Moniteur d'activité), en Mio.
enum ProcessMemory {
    static func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return -1 }
        return Double(info.phys_footprint) / 1_048_576
    }
}

/// Cache du système de fichiers : écriture sans cache et part des pages résidentes, sans `sudo`.
enum FileSystemCache {
    /// Écrit avec `F_NOCACHE` : les pages ne restent pas dans le cache du système après l'écriture.
    static func writeUncached(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let fd = open(url.path, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
        guard fd >= 0 else { throw CocoaError(.fileWriteUnknown) }
        defer { close(fd) }
        _ = fcntl(fd, F_NOCACHE, 1)
        try data.withUnsafeBytes { raw in
            var offset = 0
            while offset < raw.count {
                let written = write(fd, raw.baseAddress!.advanced(by: offset), raw.count - offset)
                guard written > 0 else { throw CocoaError(.fileWriteUnknown) }
                offset += written
            }
        }
    }

    /// Retire du cache du système les pages de fichiers du banc (`msync(MS_INVALIDATE)` sur une projection du
    /// fichier, sans `sudo`). Mesuré sur APFS : l'écriture `F_NOCACHE` seule laisse les pages en cache ; ceci les
    /// retire. Ne touche que les fichiers nommés, jamais le cache des autres fichiers.
    static func evict(_ urls: [URL]) {
        for url in urls {
            let fd = open(url.path, O_RDONLY)
            guard fd >= 0 else { continue }
            defer { close(fd) }
            var info = stat()
            guard fstat(fd, &info) == 0, info.st_size > 0 else { continue }
            let length = Int(info.st_size)
            guard let mapped = mmap(nil, length, PROT_READ, MAP_SHARED, fd, 0), mapped != MAP_FAILED else { continue }
            _ = msync(mapped, length, MS_INVALIDATE)
            munmap(mapped, length)
        }
    }

    /// Part des pages des fichiers présentes dans le cache du système (0 à 1), lue par `mincore` sans rien charger.
    static func residentFraction(_ urls: [URL]) -> Double {
        let page = Int(getpagesize())
        var resident = 0, total = 0
        for url in urls {
            let fd = open(url.path, O_RDONLY)
            guard fd >= 0 else { continue }
            defer { close(fd) }
            var info = stat()
            guard fstat(fd, &info) == 0, info.st_size > 0 else { continue }
            let length = Int(info.st_size)
            guard let mapped = mmap(nil, length, PROT_READ, MAP_SHARED, fd, 0), mapped != MAP_FAILED else { continue }
            defer { munmap(mapped, length) }
            let pages = (length + page - 1) / page
            var vector = [CChar](repeating: 0, count: pages)
            guard mincore(mapped, length, &vector) == 0 else { continue }
            resident += vector.reduce(0) { $0 + (($1 & 1) != 0 ? 1 : 0) }
            total += pages
        }
        return total == 0 ? 0 : Double(resident) / Double(total)
    }
}

/// Hôte SwiftUI de la fenêtre : compte le temps passé dans sa mise en page (mesure de toute la fenêtre).
final class CountingHostingView: NSHostingView<AnyView> {
    static var layouts = 0
    static var layoutNanoseconds: UInt64 = 0
    static var longestLayoutNanoseconds: UInt64 = 0

    static func reset() {
        layouts = 0
        layoutNanoseconds = 0
        longestLayoutNanoseconds = 0
    }

    override func layout() {
        let start = DispatchTime.now().uptimeNanoseconds
        super.layout()
        let spent = DispatchTime.now().uptimeNanoseconds - start
        Self.layouts += 1
        Self.layoutNanoseconds += spent
        Self.longestLayoutNanoseconds = max(Self.longestLayoutNanoseconds, spent)
    }
}

/// Plus long intervalle entre deux réveils d'une tâche du fil principal qui dort 1 ms, et temps occupé.
@MainActor
/// Retard de reprise d'une tâche `@MainActor` qui dort 1 ms en boucle. Ce n'est pas une mesure directe d'un
/// blocage : la reprise attend aussi la file principale (autres tâches, publications) et la minuterie du système.
/// Comparer au plancher relevé sans défilement (phases `idle`).
final class BenchStallTicker {
    private var task: Task<Void, Never>?
    private(set) var longest: Double = 0
    private(set) var busy: Double = 0
    private(set) var over17 = 0
    private(set) var over32 = 0

    func start() {
        task = Task { @MainActor [weak self] in
            var last = DispatchTime.now().uptimeNanoseconds
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000)
                let now = DispatchTime.now().uptimeNanoseconds
                let gap = Double(now - last) / 1e6
                if let self {
                    self.longest = max(self.longest, gap)
                    self.busy += max(0, gap - 1.2)
                    if gap > 16.7 { self.over17 += 1 }
                    if gap > 32 { self.over32 += 1 }
                }
                last = now
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }
}

/// Suit, à chaque image, les cellules entièrement ou partiellement visibles : présence de l'image à leur
/// apparition, délai avant l'image, cellules sorties sans image, et entrées sans fichier affichées.
@MainActor
final class ThumbnailWatch {
    private struct Seen { var appeared: CFTimeInterval; var imaged: CFTimeInterval?; var hadImageAtAppear: Bool; var left = false }
    private var seen: [Int64: Seen] = [:]
    private let fileless: Set<Int64>
    private(set) var filelessDisplayed = 0

    init(fileless: Set<Int64>) { self.fileless = fileless }

    func observe(_ grid: PhotoGridView, now: CFTimeInterval) {
        let visibleRect = grid.collectionView.visibleRect
        var visibleNow = Set<Int64>()
        for item in grid.collectionView.visibleItems() {
            guard let cell = item as? PhotoItem, let id = cell.photoIDForTesting,
                  cell.view.frame.intersects(visibleRect) else { continue }
            visibleNow.insert(id)
            let hasImage = cell.hasImageForTesting
            if var entry = seen[id] {
                if entry.imaged == nil, hasImage, !entry.left { entry.imaged = now; seen[id] = entry }
            } else {
                if fileless.contains(id) { filelessDisplayed += 1 }
                seen[id] = Seen(appeared: now, imaged: hasImage ? now : nil, hadImageAtAppear: hasImage)
            }
        }
        for (id, entry) in seen where entry.imaged == nil && !entry.left && !visibleNow.contains(id) {
            seen[id]?.left = true
        }
    }

    func summary() -> [String: Any] {
        let appeared = seen.count
        let atAppear = seen.values.filter(\.hadImageAtAppear).count
        let latencies = seen.values.compactMap { entry -> Double? in
            guard !entry.hadImageAtAppear, let imaged = entry.imaged else { return nil }
            return (imaged - entry.appeared) * 1_000
        }.sorted()
        let leftWithout = seen.values.filter { $0.imaged == nil && $0.left }.count
        let stillWithout = seen.values.filter { $0.imaged == nil && !$0.left }.count
        return [
            "cellsSeen": appeared,
            "imageAtAppearPct": appeared == 0 ? 0 : Double(atAppear) * 100 / Double(appeared),
            "latencyP50ms": BenchStats.percentile(latencies, 0.5),
            "latencyP95ms": BenchStats.percentile(latencies, 0.95),
            "latencyMaxms": latencies.last ?? 0,
            "leftWithoutImage": leftWithout,
            "visibleWithoutImageAtEnd": stillWithout,
            "filelessDisplayed": filelessDisplayed,
        ]
    }
}

enum BenchStats {
    static func percentile(_ sorted: [Double], _ p: Double) -> Double {
        guard !sorted.isEmpty else { return 0 }
        return sorted[min(sorted.count - 1, Int((Double(sorted.count - 1) * p).rounded()))]
    }
}

/// Fait défiler la grille à vitesse constante, de haut en bas sur `distance`, puis de bas en haut, au rythme des
/// images de l'écran (`CADisplayLink`). La position suit le temps écoulé : un fil principal bloqué fait sauter
/// le défilement, comme un geste réel. Relève les intervalles entre images.
@MainActor
final class ScrollDriver: NSObject {
    private let grid: PhotoGridView
    private let distance: CGFloat
    private let speed: Double
    private let onFrame: (CFTimeInterval) -> Void
    private var link: CADisplayLink?
    private var start: CFTimeInterval?
    private var last: CFTimeInterval?
    private(set) var gaps: [Double] = []
    private(set) var period: Double = 0
    private var continuation: CheckedContinuation<Void, Never>?

    init(grid: PhotoGridView, distance: CGFloat, speed: Double, onFrame: @escaping (CFTimeInterval) -> Void) {
        self.grid = grid
        self.distance = distance
        self.speed = speed
        self.onFrame = onFrame
    }

    func run() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            self.continuation = continuation
            let link = grid.displayLink(target: self, selector: #selector(step(_:)))
            link.add(to: .main, forMode: .common)
            self.link = link
        }
    }

    @objc private func step(_ link: CADisplayLink) {
        let now = link.timestamp
        period = link.duration
        if let last { gaps.append((now - last) * 1_000) }
        last = now
        if start == nil { start = now }
        let elapsed = now - (start ?? now)
        let travel = CGFloat(elapsed * speed)
        let finished = travel >= distance * 2
        let y = finished ? 0 : (travel <= distance ? travel : distance * 2 - travel)
        let clip = grid.contentView
        clip.scroll(to: NSPoint(x: 0, y: max(0, y)))
        grid.reflectScrolledClipView(clip)
        onFrame(CACurrentMediaTime())
        if finished {
            link.invalidate()
            self.link = nil
            continuation?.resume()
            continuation = nil
        }
    }

    func summary() -> [String: Any] {
        let sorted = gaps.sorted()
        let periodMs = period * 1_000
        return [
            "frames": gaps.count,
            "periodMs": periodMs,
            "over1_5P": gaps.filter { $0 > periodMs * 1.5 }.count,
            "over2P": gaps.filter { $0 > periodMs * 2 }.count,
            "over32ms": gaps.filter { $0 > 32 }.count,
            "gapP50ms": BenchStats.percentile(sorted, 0.5),
            "gapP95ms": BenchStats.percentile(sorted, 0.95),
            "gapMaxms": sorted.last ?? 0,
        ]
    }
}

/// Simule les publications de l'analyse sémantique en cours, à la cadence de l'indexeur réel : pour chaque photo,
/// une publication « encodage » puis une publication « en cours », comme `SemanticIndexer+Workers`.
@MainActor
final class AnalysisPublisher {
    private var task: Task<Void, Never>?

    /// `frozenProgress` : même cadence et mêmes publications, mais compte d'avancement figé (le texte affiché ne
    /// change plus). Sert à séparer le coût de la publication de celui du texte qui change de largeur.
    func start(model: AppModel, total: Int, photosPerSecond: Double, frozenProgress: Bool = false) {
        let interval = UInt64(1e9 / max(1, photosPerSecond))
        task = Task { @MainActor [weak model] in
            var done = 0
            while !Task.isCancelled {
                guard let model else { return }
                done += 1
                let shown = frozenProgress ? total / 2 : done
                // Même entrée que les rappels de l'indexeur (slice 100 : cadence bornée de l'avancement intermédiaire).
                model.semanticSession.publishProgress(SemanticIndexingStatus(phase: .encoding(assetID: Int64(done), completed: shown, total: total)))
                model.semanticSession.publishProgress(SemanticIndexingStatus(phase: .running(completed: shown, total: total)))
                try? await Task.sleep(nanoseconds: interval)
            }
        }
    }

    func stop(model: AppModel) {
        task?.cancel()
        task = nil
        model.semanticSession.publish(SemanticIndexingStatus(phase: .idle))
    }
}

/// Lignes JSON, une par passage, dans le fichier de sortie du banc.
final class BenchOutput {
    private let url: URL

    init(url: URL) {
        self.url = url
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
    }

    func append(_ record: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(record),
              let data = try? JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]),
              let handle = try? FileHandle(forWritingTo: url)
        else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        handle.write(data)
        handle.write(Data("\n".utf8))
    }
}

/// Compteurs `GalleryTrace` d'un passage, en nombres et millisecondes.
enum TraceSummary {
    static func make() -> [String: Any] {
        var out: [String: Any] = [:]
        for (counter, stat) in GalleryTrace.snapshot() {
            out[counter.rawValue] = ["n": stat.count, "totalMs": stat.totalMilliseconds, "maxMs": stat.maxMilliseconds]
        }
        return out
    }
}

extension NSView {
    func firstDescendant<T: NSView>(of type: T.Type) -> T? {
        if let match = self as? T { return match }
        for subview in subviews {
            if let match = subview.firstDescendant(of: type) { return match }
        }
        return nil
    }
}
