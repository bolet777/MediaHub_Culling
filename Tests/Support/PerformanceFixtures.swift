import CullingCore
import CullingMedia
import Foundation

// Slice 012, T004 : harnais de mesure (`specs/012-large-library-performance/measures.md`).
//
// Tout est **sur demande** (`CULLING_PERF_MEASURE=1`), **sans assertion de durée**, **temporaire** (catalogues
// et dossiers créés dans le répertoire temporaire, supprimés par chemin exact) et n'emploie que l'API publique
// qui existe déjà à `9c7918e` : le même harnais mesure l'état « avant » et l'état « après ».

/// Réglages du harnais, lus dans l'environnement. Les valeurs par défaut sont celles du protocole ;
/// les variables servent à **réduire** une campagne (essai de fumée, budget), jamais à changer un critère.
public enum PerfConfig {
    private static let environment = ProcessInfo.processInfo.environment

    public static var enabled: Bool { environment["CULLING_PERF_MEASURE"] == "1" }

    /// Passes de chauffe écartées, puis passes retenues (protocole : 1 puis 5).
    public static var warmups: Int { int("CULLING_PERF_WARMUPS", default: 1) }
    public static var passes: Int { max(1, int("CULLING_PERF_PASSES", default: 5)) }

    /// Tailles de M-A (photos, sans fichier ni catalogue). Protocole : 10 000, 20 000, 50 000.
    public static var gridSizes: [Int] { ints("CULLING_PERF_GRID_SIZES", default: [10_000, 20_000, 50_000]) }

    /// Taille des jeux de catalogue (M-B, M-C, M-D). Protocole : 20 000.
    public static var catalogSize: Int { int("CULLING_PERF_CATALOG_SIZE", default: 20_000) }

    /// Taille de l'échantillon de lecture réelle des fichiers (M-C, sous-mesure). Protocole : 2 000.
    public static var readerSample: Int { int("CULLING_PERF_READER_SAMPLE", default: 2_000) }

    /// Scénarios demandés (`MA`, `MB`, `MC`, `MD`), tous par défaut.
    public static func wants(_ scenario: String) -> Bool {
        guard let only = environment["CULLING_PERF_ONLY"], !only.isEmpty else { return true }
        return only.split(separator: ",").map(String.init).contains(scenario)
    }

    /// Budget total de la campagne, en secondes : au-delà, **aucune nouvelle passe** ne démarre et le scénario
    /// le dit (`budget-épuisé`). Ce n'est pas un critère, c'est une limite de sécurité (« aucune campagne sans limite »).
    public static var budgetSeconds: TimeInterval { TimeInterval(int("CULLING_PERF_BUDGET_SECONDS", default: 1_200)) }

    private static let launchedAt = Date()
    public static var budgetExhausted: Bool { Date().timeIntervalSince(launchedAt) > budgetSeconds }

    /// Budget **par passe** d'un scénario lent (secondes). Une passe commencée n'est pas interrompue,
    /// mais si la **première** passe dépasse ce budget, les suivantes ne sont pas lancées (protocole réduit, dit).
    public static var slowPassSeconds: TimeInterval { TimeInterval(int("CULLING_PERF_SLOW_PASS_SECONDS", default: 120)) }

    private static func int(_ name: String, default value: Int) -> Int {
        environment[name].flatMap { Int($0) } ?? value
    }

    private static func ints(_ name: String, default value: [Int]) -> [Int] {
        guard let raw = environment[name] else { return value }
        let parsed = raw.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        return parsed.isEmpty ? value : parsed
    }

    public static var output: URL? {
        guard let path = environment["CULLING_PERF_OUTPUT"], !path.isEmpty else { return nil }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }
}

/// Lignes `PERF|scénario|taille|variante|métrique|valeur|unité` (mesures.md, § 7).
public enum PerfReport {
    private static let lock = NSLock()

    public static func emit(_ scenario: String, size: Int, variant: String, metric: String, value: Double, unit: String) {
        let text = value == value.rounded() && abs(value) < 1e12
            ? String(Int64(value)) : String(format: "%.6f", value)
        line("PERF|\(scenario)|\(size)|\(variant)|\(metric)|\(text)|\(unit)")
    }

    public static func note(_ scenario: String, size: Int, variant: String, text: String) {
        line("PERF|\(scenario)|\(size)|\(variant)|note|\(text)|")
    }

    private static func line(_ text: String) {
        lock.lock()
        defer { lock.unlock() }
        print(text)
        guard let directory = PerfConfig.output else { return }
        let file = directory.appendingPathComponent("perf.tsv")
        let row = Data((text.replacingOccurrences(of: "|", with: "\t") + "\n").utf8)
        if let handle = try? FileHandle(forWritingTo: file) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: row)
        } else {
            try? row.write(to: file)
        }
    }

    /// Conditions de la campagne (mesures.md, § 2), émises une fois au début.
    public static func conditions(commit: String? = nil) {
        let info = ProcessInfo.processInfo
        note("conditions", size: 0, variant: "machine", text: "mémoire=\(info.physicalMemory / 1_073_741_824) Go; cœurs=\(info.activeProcessorCount); système=\(info.operatingSystemVersionString)")
        note("conditions", size: 0, variant: "alimentation", text: "thermique=\(info.thermalState.rawValue); économie d'énergie=\(info.isLowPowerModeEnabled)")
        note("conditions", size: 0, variant: "protocole", text: "chauffe=\(PerfConfig.warmups); passes=\(PerfConfig.passes); taille catalogue=\(PerfConfig.catalogSize); tailles grille=\(PerfConfig.gridSizes); échantillon lecture=\(PerfConfig.readerSample)")
        #if DEBUG
        note("conditions", size: 0, variant: "build", text: "DEBUG (non optimisé)")
        #else
        note("conditions", size: 0, variant: "build", text: "optimisé (release)")
        #endif
    }
}

public struct PerfStats {
    public let values: [Double]
    public init(_ values: [Double]) { self.values = values.sorted() }
    public var minimum: Double { values.first ?? 0 }
    public var maximum: Double { values.last ?? 0 }
    public var median: Double {
        guard !values.isEmpty else { return 0 }
        let mid = values.count / 2
        return values.count % 2 == 1 ? values[mid] : (values[mid - 1] + values[mid]) / 2
    }
    public func percentile(_ p: Double) -> Double {
        guard !values.isEmpty else { return 0 }
        let rank = Int((p * Double(values.count - 1)).rounded(.up))
        return values[min(max(rank, 0), values.count - 1)]
    }
    /// Écart relatif max / min (mesures.md, § 2 : au-delà de 25 %, la mesure est signalée).
    public var spread: Double { minimum > 0 ? (maximum - minimum) / minimum : 0 }

    public func emit(_ scenario: String, size: Int, variant: String, metric: String, unit: String) {
        PerfReport.emit(scenario, size: size, variant: variant, metric: "\(metric).médiane", value: median, unit: unit)
        PerfReport.emit(scenario, size: size, variant: variant, metric: "\(metric).min", value: minimum, unit: unit)
        PerfReport.emit(scenario, size: size, variant: variant, metric: "\(metric).max", value: maximum, unit: unit)
        if values.count >= 2, spread > 0.25 {
            PerfReport.note(scenario, size: size, variant: variant, text: "\(metric) : écart max/min = \(String(format: "%.0f", spread * 100)) % (> 25 %, à répéter)")
        }
    }
}

public enum PerfClock {
    /// Durée d'un bloc, en secondes (horloge monotone).
    public static func seconds(_ body: () throws -> Void) rethrows -> Double {
        let start = DispatchTime.now().uptimeNanoseconds
        try body()
        return Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9
    }

    public static func now() -> UInt64 { DispatchTime.now().uptimeNanoseconds }
    public static func seconds(from start: UInt64) -> Double { Double(now() - start) / 1e9 }
}

/// Jeux synthétiques, graine fixe, sans fichier réel.
public enum PerfFixtures {
    public static func photos(_ count: Int, libraryID: Int64 = 1, firstID: Int64 = 1) -> [Photo] {
        (0..<count).map { index in
            Photo(
                id: firstID + Int64(index), libraryId: libraryID,
                relativePath: String(format: "%04d/%02d/IMG_%07d.jpg", 2000 + index / 600 % 25, index / 50 % 12 + 1, index),
                fileExtension: "jpg", byteSize: 10_000 + Int64(index % 997),
                modifiedAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(index)), state: .unavailable
            )
        }
    }

    public static func discovered(_ count: Int, state: PhotoState = .present) -> [DiscoveredPhoto] {
        (0..<count).map { index in
            DiscoveredPhoto(
                relativePath: relativePath(index), fileExtension: "jpg", byteSize: 10_000 + Int64(index % 997),
                modifiedAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(index)), state: state
            )
        }
    }

    /// `AAAA/MM/IMG_0000000.jpg` : 50 photos par dossier de mois, mois sur 12, années à partir de 2000.
    public static func relativePath(_ index: Int) -> String {
        String(format: "%04d/%02d/IMG_%07d.jpg", 2000 + index / 600 % 25, index / 50 % 12 + 1, index)
    }

    public static func index(ofFileNamed name: String) -> Int {
        Int(name.filter(\.isNumber)) ?? 0
    }

    // MARK: Dossiers temporaires

    /// Racine temporaire neuve, supprimée par chemin exact (`remove`).
    public final class Folder {
        public let root: URL
        init(rootURL: URL) { root = rootURL }

        public init(prefix: String = "culling-perf") throws {
            root = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
                .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        }

        public func remove() { try? FileManager.default.removeItem(at: root) }

        /// `count` fichiers aux chemins de `PerfFixtures.relativePath`, tous porteurs des **mêmes octets**
        /// (`contents`) : des petites images valides pour la découverte, des fichiers vides pour l'indexeur.
        public func populate(count: Int, contents: Data) throws {
            let fileManager = FileManager.default
            var made = Set<String>()
            for index in 0..<count {
                let relative = PerfFixtures.relativePath(index)
                let url = root.appendingPathComponent(relative)
                let directory = url.deletingLastPathComponent().path
                if made.insert(directory).inserted {
                    try fileManager.createDirectory(atPath: directory, withIntermediateDirectories: true)
                }
                try contents.write(to: url)
            }
        }
    }

    /// Une petite image JPEG valide (8 × 8), écrite une fois et recopiée.
    public static func tinyJPEG() throws -> Data {
        let library = try TemporaryLibrary(prefix: "culling-perf-tiny")
        defer { library.remove() }
        let url = try library.addImage("tiny.jpg", format: .jpeg, width: 8, height: 8, shade: 0.4)
        return try Data(contentsOf: url)
    }

    // MARK: Lectures synthétiques (M-C)

    public enum KeywordSet: String { case uniform = "uniforme", varied = "varié" }

    /// Lecteur à coût nul : rend, d'après le numéro de la photo dans son nom de fichier, une lecture déterministe.
    public final class SyntheticReader: KeywordMetadataReading, @unchecked Sendable {
        public let set: KeywordSet
        public init(_ set: KeywordSet) { self.set = set }

        public func readImage(at url: URL, fileExtension: String) -> ImageKeywordResult {
            ImageKeywordResult(status: .read, keywords: keywords(forIndex: PerfFixtures.index(ofFileNamed: url.lastPathComponent)))
        }

        public func readSidecar(at url: URL) -> SidecarKeywordResult { .ok([]) }

        public func readImageWithPeople(at url: URL, fileExtension: String) -> (keywords: ImageKeywordResult, people: PeopleExtraction?) {
            let index = PerfFixtures.index(ofFileNamed: url.lastPathComponent)
            let image = ImageKeywordResult(status: .read, keywords: keywords(forIndex: index))
            guard set == .varied, index % 7 == 0 else { return (image, PeopleExtraction()) }
            let name = "Personne \(index % 12)"
            return (image, PeopleExtraction(people: [RawPerson(container: .image, schema: .iptc, ord: 0, value: name, isRegion: false)]))
        }

        public func readSidecarWithPeople(at url: URL) -> (keywords: SidecarKeywordResult, people: PeopleExtraction?) {
            (.ok([]), PeopleExtraction())
        }

        func keywords(forIndex index: Int) -> [RawKeyword] {
            switch set {
            case .uniform:
                return [
                    RawKeyword(container: .image, field: .hierarchicalSubject, ord: 0, value: "Lieux|Architecture|Moderne"),
                    RawKeyword(container: .image, field: .dcSubject, ord: 0, value: "Moderne"),
                ]
            case .varied:
                // 300 mots-clés distincts (profondeur 1 à 3), 1 à 5 par photo, graine fixe par photo.
                var state = UInt64(index) &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                func next(_ bound: Int) -> Int {
                    state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                    return Int((state >> 33) % UInt64(bound))
                }
                let count = 1 + next(5)
                var result: [RawKeyword] = []
                for ord in 0..<count {
                    let leaf = next(300)
                    let depth = 1 + leaf % 3
                    let path = (0..<depth).map { "K\($0)-\(leaf / (depth == 1 ? 1 : 3) % 100)" }
                    result.append(RawKeyword(container: .image, field: .hierarchicalSubject, ord: ord, value: path.joined(separator: "|")))
                }
                return result
            }
        }
    }

    /// Parts de bibliothèque couvertes par les collections manuelles de chaque jeu.
    public static func collectionShares(for set: KeywordSet) -> [Double] {
        set == .uniform ? [0.97, 0.95] : [0.05, 0.40, 0.95]
    }
}

/// Dossier `Scripts/demo-library.sh --performance` : beaucoup de **très petites images** synthétiques rangées en
/// `AAAA/MM`, et quelques sidecars XMP avec mots-clés. Jamais une vraie image. Le plafond évite qu'une faute de
/// frappe remplisse un disque temporaire.
public enum PerformanceDemo {
    public static let defaultCount = 5_000
    public static let maximumCount = 50_000
    public static let sidecarEvery = 100

    /// `count` borné entre 1 et `maximumCount`.
    public static func clamped(_ count: Int) -> Int { min(max(1, count), maximumCount) }

    /// Écrit les photos et les sidecars dans `library` (dossier vide). Renvoie le nombre de photos écrites.
    @discardableResult
    public static func populate(_ library: TemporaryLibrary, count requested: Int = defaultCount) throws -> Int {
        let count = clamped(requested)
        let jpeg = try PerfFixtures.tinyJPEG()
        let xmp = """
            <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"><rdf:Description xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:subject><rdf:Bag><rdf:li>Mesure</rdf:li></rdf:Bag></dc:subject></rdf:Description></rdf:RDF></x:xmpmeta>
            """
        let folder = PerfFixtures.Folder(existing: library.root)
        try folder.populate(count: count, contents: jpeg)
        for index in stride(from: 0, to: count, by: sidecarEvery) {
            try Data(xmp.utf8).write(to: library.root.appendingPathComponent(PerfFixtures.relativePath(index) + ".xmp"))
        }
        return count
    }
}

extension PerfFixtures.Folder {
    /// Dossier déjà créé (et vide) par l'appelant : `remove()` ne doit pas être appelé par un test sur un tel dossier.
    public convenience init(existing root: URL) {
        self.init(rootURL: root)
    }
}
