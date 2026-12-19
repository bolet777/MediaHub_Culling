import Combine
import CullingMedia
import CullingTestSupport
import XCTest
@testable import MediaHubCulling

/// Chantier des types, C8 : comportements de la lecture technique gardés pendant l'extraction de son type.
@MainActor
final class TechnicalReadingCharacterizationTests: XCTestCase {
    func testARefusedRequestIsPublishedAndAValidRequestClearsItsNotice() async throws {
        let host = try SelectionTestHost()
        defer { host.close() }
        await host.open()
        host.model.setAutomaticTechnicalReading(false)
        host.model.applySelection(SelectionState.empty)
        var changes = 0
        let sink = host.model.objectWillChange.sink { changes += 1 }
        defer { sink.cancel() }
        host.model.technical.request()
        XCTAssertEqual(host.model.technical.notice, TechnicalL10n.refusal(.empty))
        XCTAssertNil(host.model.technical.job)
        XCTAssertGreaterThan(changes, 0, "le refus est publié par le modèle de l'app")

        try host.select(["2024/03/a.jpg"])
        changes = 0
        host.model.technical.request()
        XCTAssertNil(host.model.technical.notice)
        XCTAssertEqual(host.model.technical.job?.phase, .running)
        XCTAssertFalse(host.model.technical.isAutomaticJob)
        XCTAssertGreaterThan(changes, 0, "la demande en cours est publiée par le modèle de l'app")
        let id = try host.id("2024/03/a.jpg")
        await host.waitUntil {
            host.model.technical.job?.phase == .completed && host.model.technical.readings[id]?.state == .ready
        }
    }

    func testACancelledAutomaticReadingWaitsForAnotherPrimary() async throws {
        let host = try SelectionTestHost()
        defer { host.close() }
        await host.open()
        let probe = CharacterizationMeasureProbe()
        host.model.technical.measureHook = probe.measure
        let a = try host.id("2024/03/a.jpg")
        let b = try host.id("2024/03/b.jpg")
        try host.select(["2024/03/b.jpg"])
        try host.select(["2024/03/a.jpg"])
        await host.waitUntil { probe.names == ["a.jpg"] }
        XCTAssertTrue(host.model.technical.isAutomaticJob)
        XCTAssertTrue(host.model.technical.isWaiting(a))
        host.model.technical.cancel()
        XCTAssertEqual(host.model.technical.job?.phase, .cancelled)
        XCTAssertFalse(host.model.technical.isWaiting(a))
        probe.release()
        try await Task.sleep(nanoseconds: 700_000_000)
        XCTAssertNil(host.model.technical.readings[a], "une lecture annulée n'est pas enregistrée")
        XCTAssertEqual(probe.names, ["a.jpg"], "pas de relance tant que la principale ne change pas")

        try host.select(["2024/03/b.jpg"])
        await host.waitUntil { host.model.technical.readings[b]?.state == .ready }
        try host.select(["2024/03/a.jpg"])
        await host.waitUntil { host.model.technical.readings[a]?.state == .ready }
        XCTAssertEqual(probe.names, ["a.jpg", "b.jpg", "a.jpg"])
    }

    func testChangingLibraryAbandonsARunningRequestWithoutStoringIt() async throws {
        let host = try SelectionTestHost()
        defer { host.close() }
        await host.open()
        host.model.setAutomaticTechnicalReading(false)
        let probe = CharacterizationMeasureProbe()
        host.model.technical.measureHook = probe.measure
        try host.select(["2024/03/a.jpg"])
        host.model.technical.request()
        await host.waitUntil { probe.names == ["a.jpg"] }
        let firstLibrary = try XCTUnwrap(host.model.selectedLibraryID)
        let a = try host.id("2024/03/a.jpg")
        await host.model.add(folder: host.other.root)
        await host.waitUntil { host.model.selectedLibraryID != firstLibrary }
        XCTAssertNil(host.model.technical.job)
        XCTAssertNil(host.model.technical.notice)
        XCTAssertFalse(host.model.technical.isAutomaticJob)
        XCTAssertTrue(host.model.technical.readings.isEmpty)
        probe.release()
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertNil(host.model.technical.job, "une demande quittée ne revient pas")
        host.model.select(libraryID: firstLibrary)
        await host.waitUntil { host.model.selectedLibraryID == firstLibrary && host.model.photos.count == 8 }
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertNil(host.model.technical.readings[a], "la lecture d'une demande quittée n'est pas enregistrée")
    }
}

/// Mesure réelle, bloquée jusqu'à `release()`, qui note les fichiers demandés.
private final class CharacterizationMeasureProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var open = false
    private var stored: [String] = []

    var names: [String] {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    func release() {
        lock.lock()
        open = true
        lock.unlock()
    }

    var measure: @Sendable (URL) throws -> TechnicalReading.Indicators {
        { url in
            self.lock.lock()
            self.stored.append(url.lastPathComponent)
            self.lock.unlock()
            while true {
                self.lock.lock()
                let go = self.open
                self.lock.unlock()
                if go { break }
                Thread.sleep(forTimeInterval: 0.01)
            }
            return try TechnicalReading.measure(file: url)
        }
    }
}
