import CullingMedia
import CullingTestSupport
import XCTest
@testable import MediaHubCulling

/// Slice 015 : cache, changements rapides, échec, priorité explicite, aucune écriture après départ.
@MainActor
final class TechnicalAutomaticAppTests: XCTestCase {
    func testTheSwitchIsOnByDefaultAndRememberedWithoutChangingDecisions() async throws {
        let host = try SelectionTestHost()
        defer { host.close() }
        await host.open()
        XCTAssertTrue(host.model.presentation.automaticTechnicalReading)
        let decisions = try host.decisions()
        host.model.setAutomaticTechnicalReading(false)
        XCTAssertFalse(host.model.presentation.automaticTechnicalReading)
        let prefs = UserDefaults(suiteName: host.preferencesName)!
        let again = AppModel(
            catalogDirectory: host.support.appendingPathComponent("catalog-remembered"),
            cacheDirectory: host.support.appendingPathComponent("cache-remembered"),
            folders: OpenFolderAccess(), preferences: prefs,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil }
        )
        XCTAssertFalse(again.presentation.automaticTechnicalReading)
        again.setAutomaticTechnicalReading(true)
        XCTAssertTrue(UserDefaults(suiteName: host.preferencesName)!.bool(forKey: TechnicalAutomaticRules.preferenceKey))
        again.shutDown()
        XCTAssertEqual(try host.decisions(), decisions)
        XCTAssertEqual(try host.members(), [])
    }

    func testAValidReadingAppearsImmediatelyAndIsNotDecodedAgain() async throws {
        let host = try SelectionTestHost()
        defer { host.close() }
        await host.open()
        let log = MeasureLog()
        host.model.technicalMeasureHook = log.measure
        let first = try host.id("2024/03/a.jpg")
        try host.select(["2024/03/a.jpg"])
        await host.waitUntil { host.model.technicalReadings[first]?.state == .ready }
        XCTAssertEqual(log.names, ["a.jpg"])
        let shown = host.model.technicalPresentation(for: try host.photo("2024/03/a.jpg"))
        XCTAssertTrue(shown.showsNumbers)
        log.reset()
        try host.select(["2024/03/b.jpg"])
        try host.select(["2024/03/a.jpg"])
        try await Task.sleep(nanoseconds: 600_000_000)
        XCTAssertEqual(log.names, [], "une lecture valide ne relance aucun décodage")
        XCTAssertEqual(
            host.model.technicalPresentation(for: try host.photo("2024/03/a.jpg")).rows.map(\.value),
            shown.rows.map(\.value)
        )
        XCTAssertEqual(host.model.technicalReadingAction(), .reread)
    }

    func testRapidChangesAnalyzeOnlyThePhotoThatStays() async throws {
        let host = try SelectionTestHost()
        defer { host.close() }
        await host.open()
        let log = MeasureLog()
        host.model.technicalMeasureHook = log.measure
        for path in SelectionTestHost.paths {
            try host.select([path])
        }
        let last = try host.id("vrac/h.jpg")
        await host.waitUntil {
            host.model.technicalReadings[last]?.state == .ready && host.model.technicalJob?.phase != .running
        }
        XCTAssertEqual(log.names, ["h.jpg"])
        for path in SelectionTestHost.paths where path != "vrac/h.jpg" {
            XCTAssertNil(host.model.technicalReadings[try host.id(path)], path)
        }
    }

    func testAStaleReadingHidesItsNumbersAndALeftPhotoIsNotWritten() async throws {
        let host = try SelectionTestHost()
        defer { host.close() }
        await host.open()
        let hold = MeasureHold()
        let log = MeasureLog()
        host.model.technicalMeasureHook = { url in
            log.add(url)
            hold.enter()
            return try TechnicalReading.measure(file: url)
        }
        let first = try host.id("2024/03/a.jpg")
        try host.select(["2024/03/a.jpg"])
        await host.waitUntil { hold.calls >= 1 }
        try host.select(["2024/03/b.jpg"])
        hold.release()
        let second = try host.id("2024/03/b.jpg")
        await host.waitUntil {
            host.model.technicalReadings[second]?.state == .ready && host.model.technicalJob?.phase != .running
        }
        XCTAssertNil(host.model.technicalReadings[first], "la photo quittée pendant le calcul n'est pas écrite")
        let secondPhoto = try host.photo("2024/03/b.jpg")
        XCTAssertTrue(host.model.technicalPresentation(for: secondPhoto).showsNumbers)
        XCTAssertFalse(host.model.technicalPresentation(for: try host.photo("2024/03/a.jpg")).showsNumbers)

        let kept = try XCTUnwrap(host.model.technicalReadings[second])
        let currentValues = host.model.technicalPresentation(for: secondPhoto).rows.map(\.value)
        XCTAssertFalse(currentValues.isEmpty)
        let url = host.library.url(secondPhoto.relativePath)
        let bytes = try Data(contentsOf: url)
        try (bytes + Data([7])).write(to: url)
        try host.select(["2024/03/c.jpg"])
        let other = host.model.technicalPresentation(for: try host.photo("2024/03/c.jpg"))
        XCTAssertNotEqual(other.rows.map(\.value), currentValues)
        try host.select(["2024/03/b.jpg"])
        let stale = host.model.technicalPresentation(for: try host.photo("2024/03/b.jpg"))
        XCTAssertFalse(stale.showsNumbers)
        XCTAssertEqual(stale.lines, [TechnicalL10n.stale])
        XCTAssertNotEqual(stale.rows.map(\.value), currentValues)
        XCTAssertEqual(host.model.technicalReadings[second]?.laplacianVariance, kept.laplacianVariance)
    }

    func testAnExplicitGroupReplacesTheAutomaticReadAndKeepsItsOwnSelection() async throws {
        let host = try SelectionTestHost()
        defer { host.close() }
        await host.open()
        host.model.setAutomaticTechnicalReading(false)
        try host.select(["2024/03/a.jpg"])
        host.model.decide(.keep)
        let decisions = try host.decisions()
        XCTAssertEqual(decisions.count, 1)
        host.model.setAutomaticTechnicalReading(true)
        let hold = MeasureHold()
        hold.blockAll = true
        host.model.technicalMeasureHook = { url in
            hold.enter()
            return try TechnicalReading.measure(file: url)
        }
        try host.select(["2024/03/b.jpg"])
        try host.select(["2024/03/a.jpg"])
        await host.waitUntil { hold.calls >= 1 }
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"])
        XCTAssertTrue(host.model.technicalReadingAction().isEnabled)
        host.model.requestTechnicalReading()
        let group = try ["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"].map { try host.id($0) }
        XCTAssertEqual(host.model.technicalJob?.assetIDs, group)
        XCTAssertFalse(host.model.technicalJobIsAutomatic)
        try host.select(["vrac/e.jpg"])
        hold.release()
        await host.waitUntil {
            group.allSatisfy { host.model.technicalReadings[$0]?.state == .ready }
                && host.model.technicalJob?.phase != .running
        }
        XCTAssertNil(host.model.technicalReadings[try host.id("vrac/e.jpg")])
        XCTAssertEqual(try host.decisions(), decisions)
        XCTAssertEqual(try host.members(), [])
    }

    func testOnlyThePrimaryPhotoIsReadAutomatically() async throws {
        let host = try SelectionTestHost()
        defer { host.close() }
        await host.open()
        let log = MeasureLog()
        host.model.technicalMeasureHook = log.measure
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"])
        let primary = try host.id("2024/03/c.jpg")
        await host.waitUntil { host.model.technicalReadings[primary]?.state == .ready }
        XCTAssertEqual(log.names, ["c.jpg"])
        XCTAssertNil(host.model.technicalReadings[try host.id("2024/03/a.jpg")])
        XCTAssertNil(host.model.technicalReadings[try host.id("2024/03/b.jpg")])
        XCTAssertEqual(host.model.technicalReadingAction(), .reread)
    }

    func testAFailureIsNotRepeatedUntilAnExplicitReread() async throws {
        let host = try SelectionTestHost()
        defer { host.close() }
        await host.open()
        let log = MeasureLog()
        host.model.technicalMeasureHook = { url in
            log.add(url)
            throw TechnicalReading.Failure.unsupported
        }
        let id = try host.id("vrac/e.jpg")
        try host.select(["vrac/e.jpg"])
        await host.waitUntil { host.model.technicalReadings[id]?.state == .failed }
        XCTAssertEqual(log.names, ["e.jpg"])
        try await Task.sleep(nanoseconds: 600_000_000)
        try host.select(["2024/03/a.jpg"])
        try host.select(["vrac/e.jpg"])
        try await Task.sleep(nanoseconds: 600_000_000)
        XCTAssertEqual(log.names, ["e.jpg"])
        XCTAssertEqual(host.model.technicalPresentation(for: try host.photo("vrac/e.jpg")).lines.first, TechnicalL10n.failedLead)
        host.model.technicalMeasureHook = { url in
            log.add(url)
            return try TechnicalReading.measure(file: url)
        }
        host.model.requestTechnicalReading()
        await host.waitUntil { host.model.technicalReadings[id]?.state == .ready }
        XCTAssertEqual(log.names, ["e.jpg", "e.jpg"])
    }

    func testTheSwitchStopsSchedulingAndLeavesStoredReadingsAndExplicitRequests() async throws {
        let host = try SelectionTestHost()
        defer { host.close() }
        await host.open()
        let decisions = try host.decisions()
        let log = MeasureLog()
        let hold = MeasureHold()
        hold.blockAll = true
        host.model.technicalMeasureHook = { url in
            log.add(url)
            hold.enter()
            return try TechnicalReading.measure(file: url)
        }
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg"])
        host.model.requestTechnicalReading()
        XCTAssertEqual(host.model.technicalJob?.assetIDs.count, 2)
        host.model.setAutomaticTechnicalReading(false)
        XCTAssertEqual(host.model.technicalJob?.phase, .running, "couper l'automatisme n'annule pas l'explicite")
        hold.release()
        let ids = try ["2024/03/a.jpg", "2024/03/b.jpg"].map { try host.id($0) }
        await host.waitUntil {
            ids.allSatisfy { host.model.technicalReadings[$0]?.state == .ready }
                && host.model.technicalJob?.phase != .running
        }
        let stored = host.model.technicalPresentation(for: try host.photo("2024/03/b.jpg"))
        XCTAssertTrue(stored.showsNumbers)
        log.reset()
        try host.select(["vrac/e.jpg"])
        try await Task.sleep(nanoseconds: 600_000_000)
        XCTAssertEqual(log.names, [])
        XCTAssertNil(host.model.technicalReadings[try host.id("vrac/e.jpg")])
        try host.select(["2024/03/b.jpg"])
        XCTAssertEqual(
            host.model.technicalPresentation(for: try host.photo("2024/03/b.jpg")).rows.map(\.value),
            stored.rows.map(\.value)
        )
        host.model.requestTechnicalReading()
        await host.waitUntil { host.model.technicalJob?.phase != .running && log.names == ["b.jpg"] }
        XCTAssertEqual(try host.decisions(), decisions)
    }

    func testComparisonAndTheEnlargedViewFollowOnlyTheActivePhoto() async throws {
        let host = try SelectionTestHost()
        defer { host.close() }
        await host.open()
        let log = MeasureLog()
        host.model.technicalMeasureHook = log.measure
        try host.select(["2024/03/a.jpg"])
        host.model.markOrCompare()
        try host.select(["2024/03/b.jpg"])
        host.model.markOrCompare()
        XCTAssertTrue(host.model.isComparing)
        let active = try host.id("2024/03/b.jpg")
        let other = try host.id("2024/03/a.jpg")
        XCTAssertEqual(host.model.selectedPhotoID, active)
        await host.waitUntil { host.model.technicalReadings[active]?.state == .ready }
        XCTAssertNil(host.model.technicalReadings[other])
        XCTAssertEqual(log.names, ["b.jpg"])
        host.model.activateComparisonPane(.left)
        XCTAssertEqual(host.model.selectedPhotoID, other)
        await host.waitUntil { host.model.technicalReadings[other]?.state == .ready }
        XCTAssertEqual(host.model.technicalReadings[active]?.state, .ready)
        host.model.closeComparison()

        log.reset()
        try host.select(["2024/03/c.jpg"])
        host.model.openViewer()
        XCTAssertTrue(host.model.isViewerOpen)
        let viewed = try host.id("2024/03/c.jpg")
        await host.waitUntil { host.model.technicalReadings[viewed]?.state == .ready }
        let shown = host.model.technicalPresentation(for: try host.photo("2024/03/c.jpg"))
        host.model.stepViewer(1)
        let stepped = try XCTUnwrap(host.model.selectedPhotoID)
        XCTAssertNotEqual(stepped, viewed)
        let steppedPhoto = try XCTUnwrap(host.model.photos.first { $0.id == stepped })
        let moved = host.model.technicalPresentation(for: steppedPhoto)
        XCTAssertFalse(moved.showsNumbers)
        XCTAssertNotEqual(moved.rows.map(\.value), shown.rows.map(\.value))
    }
}

private final class MeasureLog: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [String] = []

    var names: [String] {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    func add(_ url: URL) {
        lock.lock()
        stored.append(url.lastPathComponent)
        lock.unlock()
    }

    func reset() {
        lock.lock()
        stored = []
        lock.unlock()
    }

    var measure: @Sendable (URL) throws -> TechnicalReading.Indicators {
        { url in
            self.add(url)
            return try TechnicalReading.measure(file: url)
        }
    }
}

private final class MeasureHold: @unchecked Sendable {
    private let lock = NSLock()
    private var open = false
    private var seen = 0
    var blockAll = false

    var calls: Int {
        lock.lock()
        defer { lock.unlock() }
        return seen
    }

    func enter() {
        lock.lock()
        seen += 1
        let blocks = !open && (blockAll || seen == 1)
        lock.unlock()
        guard blocks else { return }
        while true {
            lock.lock()
            let go = open
            lock.unlock()
            if go { return }
            Thread.sleep(forTimeInterval: 0.01)
        }
    }

    func release() {
        lock.lock()
        open = true
        lock.unlock()
    }
}
