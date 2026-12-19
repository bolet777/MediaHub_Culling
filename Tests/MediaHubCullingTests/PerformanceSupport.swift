import AppKit
import Combine
@testable import CullingCore
import CullingMedia
import CullingTestSupport
import Foundation
import GRDB
@testable import MediaHubCulling
import XCTest

// Slice 012, T004 : aides du harnais de mesure (observateur de transactions, attentes bornées, monde de test).
// Rien ici n'est du code de production, rien ne lit une bibliothèque réelle.

/// Enregistre, **côté test**, les transactions d'écriture d'un catalogue : nombre, durée (premier changement →
/// validation), lignes `src_meta` rangées, et l'ordre relatif des annonces de progression (mesures.md, § 4, M-C).
final class TransactionRecorder: TransactionObserver, @unchecked Sendable {
    struct Commit {
        var seconds: Double
        var metaInserts: Int
    }

    private let lock = NSLock()
    private var firstChange: UInt64?
    private var pendingMeta = 0
    private var commits: [Commit] = []
    private var committedMeta = 0
    private(set) var progressCalls = 0
    private(set) var progressViolations = 0
    private(set) var maximumExcess = 0

    func reset() {
        lock.lock()
        defer { lock.unlock() }
        firstChange = nil
        pendingMeta = 0
        commits = []
        committedMeta = 0
        progressCalls = 0
        progressViolations = 0
        maximumExcess = 0
    }

    var snapshot: [Commit] {
        lock.lock()
        defer { lock.unlock() }
        return commits
    }

    /// À appeler à **chaque** annonce de progression : `done` ne doit jamais dépasser les lignes `src_meta` validées.
    func noteProgress(done: Int) {
        lock.lock()
        defer { lock.unlock() }
        progressCalls += 1
        if done > committedMeta {
            progressViolations += 1
            maximumExcess = max(maximumExcess, done - committedMeta)
        }
    }

    func observes(eventsOfKind eventKind: DatabaseEventKind) -> Bool { true }

    func databaseDidChange(with event: DatabaseEvent) {
        lock.lock()
        defer { lock.unlock() }
        if firstChange == nil { firstChange = PerfClock.now() }
        if event.tableName == "src_meta", event.kind == .insert { pendingMeta += 1 }
    }

    func databaseWillCommit() throws {}

    func databaseDidCommit(_ db: Database) {
        lock.lock()
        defer { lock.unlock() }
        if let start = firstChange {
            commits.append(Commit(seconds: PerfClock.seconds(from: start), metaInserts: pendingMeta))
        }
        committedMeta += pendingMeta
        firstChange = nil
        pendingMeta = 0
    }

    func databaseDidRollback(_ db: Database) {
        lock.lock()
        defer { lock.unlock() }
        firstChange = nil
        pendingMeta = 0
    }
}

@MainActor
enum PerfModel {
    /// Le catalogue **du modèle** : les observations de l'application ne voient que les écritures de leur propre
    /// connexion. Lecture par réflexion : aucun accès n'est ajouté à la production.
    static func catalog(of model: AppModel) -> Catalog? {
        for child in Mirror(reflecting: model).children where child.label == "catalog" {
            if let catalog = child.value as? Catalog { return catalog }
        }
        return nil
    }

    /// Attente **bornée** avec échec explicite (constitution, principe VI).
    static func wait(
        _ what: String, timeout: TimeInterval, file: StaticString = #filePath, line: UInt = #line,
        _ condition: @MainActor () -> Bool
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try await Task.sleep(nanoseconds: 10_000_000) }
        if !condition() {
            XCTFail("délai dépassé (\(timeout) s) : \(what)", file: file, line: line)
            throw PerfError.timeout(what)
        }
    }

    /// Attend que le nombre de publications ne bouge plus pendant `quiet` secondes (borné par `timeout`).
    static func settle(_ counter: @MainActor () -> Int, quiet: TimeInterval = 0.4, timeout: TimeInterval = 60) async {
        var last = counter()
        var since = Date()
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            try? await Task.sleep(nanoseconds: 20_000_000)
            let now = counter()
            if now != last { last = now; since = Date() } else if Date().timeIntervalSince(since) >= quiet { return }
        }
    }
}

enum PerfError: Error { case timeout(String) }

/// Compte les publications du modèle (liste des photos et toutes les propriétés publiées).
@MainActor
final class PublicationCounter {
    private(set) var photos = 0
    private(set) var everything = 0
    private var cancellables: [AnyCancellable] = []

    init(_ model: AppModel) {
        cancellables.append(model.$photos.dropFirst().sink { [unowned self] _ in photos += 1 })
        cancellables.append(model.objectWillChange.sink { [unowned self] _ in everything += 1 })
    }

    func reset() { photos = 0; everything = 0 }
}

/// Un modèle réel, son catalogue, un dossier temporaire peuplé et une bibliothèque découverte.
@MainActor
final class PerfWorld {
    let model: AppModel
    let catalog: Catalog
    let library: PerfFixtures.Folder
    let support: URL
    let libraryID: Int64
    let bibliotheque: Bibliotheque
    let recorder = TransactionRecorder()
    let counter: PublicationCounter
    private let preferences: String

    static func make(count: Int, contents: Data) async throws -> PerfWorld {
        let library = try PerfFixtures.Folder(prefix: "culling-perf-lib")
        try library.populate(count: count, contents: contents)
        let support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-perf-\(UUID().uuidString)")
        let preferences = "culling-perf-\(UUID().uuidString)"
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferences)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil }
        )
        await model.start()?.value
        await model.add(folder: library.root)
        try await PerfModel.wait("photos découvertes (\(count))", timeout: 300) {
            model.photos.count == count && model.libraryRun.activeRun == nil
        }
        guard let catalog = PerfModel.catalog(of: model), let libraryID = model.selectedLibraryID,
              let bibliotheque = try catalog.library(id: libraryID) else { throw PerfError.timeout("catalogue du modèle") }
        let world = PerfWorld(
            model: model, catalog: catalog, library: library, support: support, libraryID: libraryID,
            bibliotheque: bibliotheque, preferences: preferences
        )
        catalog.pool.add(transactionObserver: world.recorder)
        return world
    }

    private init(
        model: AppModel, catalog: Catalog, library: PerfFixtures.Folder, support: URL, libraryID: Int64,
        bibliotheque: Bibliotheque, preferences: String
    ) {
        self.model = model
        self.catalog = catalog
        self.library = library
        self.support = support
        self.libraryID = libraryID
        self.bibliotheque = bibliotheque
        self.preferences = preferences
        counter = PublicationCounter(model)
    }

    func tearDown() {
        catalog.pool.remove(transactionObserver: recorder)
        model.shutDown()
        library.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferences)
    }

    /// Photos de la bibliothèque, dans l'ordre du catalogue.
    func photos() throws -> [Photo] { try catalog.photos(inLibrary: libraryID) }
}

/// Pose une décision toutes les `interval` secondes sur le fil principal (écriture **synchrone**, comme
/// `AppModel.decide`) et note l'écart maximal entre deux passages du fil principal (minuterie de 10 ms).
@MainActor
final class DecisionDriver {
    private let catalog: Catalog
    private let photoIDs: [Int64]
    private let interval: TimeInterval
    private var decisionTimer: Timer?
    private var gapTimer: Timer?
    private var lastTick = PerfClock.now()
    private(set) var latencies: [Double] = []
    private(set) var failures = 0
    private(set) var maximumGap = 0.0
    private var expected: [Int64: PhotoDecision] = [:]
    private var emitted = 0

    init(catalog: Catalog, photoIDs: [Int64], interval: TimeInterval) {
        self.catalog = catalog
        self.photoIDs = photoIDs
        self.interval = interval
    }

    func start() {
        lastTick = PerfClock.now()
        decisionTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.decide() }
        }
        gapTimer = Timer.scheduledTimer(withTimeInterval: 0.01, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let gap = PerfClock.seconds(from: self.lastTick)
                self.maximumGap = max(self.maximumGap, gap)
                self.lastTick = PerfClock.now()
            }
        }
    }

    func stop() {
        decisionTimer?.invalidate()
        gapTimer?.invalidate()
    }

    private func decide() {
        let id = photoIDs[emitted % photoIDs.count]
        let decision: PhotoDecision = [.keep, .maybe, .reject][(emitted / photoIDs.count + emitted) % 3]
        emitted += 1
        let start = PerfClock.now()
        do {
            _ = try catalog.setDecision(decision, forPhoto: id)
            expected[id] = decision
        } catch {
            failures += 1
        }
        latencies.append(PerfClock.seconds(from: start))
    }

    var emittedCount: Int { latencies.count }

    /// Nombre de décisions émises que le catalogue ne rend pas identiques à la fin.
    func mismatches() throws -> Int {
        let stored = try catalog.decisions(inLibrary: photoIDsLibrary())
        return expected.filter { stored[$0.key] != $0.value }.count
    }

    private func photoIDsLibrary() throws -> Int64 {
        let photo = try catalog.photo(id: photoIDs[0])
        return photo?.libraryId ?? 0
    }
}
