import CullingMedia
import CullingTestSupport
import XCTest
@testable import MediaHubCulling

@MainActor
final class TechnicalReadingAppTests: XCTestCase {
    func testTheReadingStaysWithItsPhotoAndLeavesDecisionsUntouched() async throws {
        let host = try SelectionTestHost()
        defer { host.close() }
        await host.open()
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"])
        host.model.decide(.keep)
        let decisions = try host.decisions()
        let members = try host.members()
        XCTAssertEqual(decisions.count, 3)

        host.model.requestTechnicalReading()
        let selected = try ["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"].map { try host.id($0) }
        await host.waitUntil {
            selected.allSatisfy { self.hostReady(host, $0) } && host.model.technicalJob?.phase != .running
        }
        XCTAssertEqual(try host.decisions(), decisions)
        XCTAssertEqual(try host.members(), members)

        let primary = try host.photo("2024/03/c.jpg")
        XCTAssertTrue(host.model.technicalPresentation(for: primary).showsNumbers)
        XCTAssertEqual(host.model.technicalReadingAction(), .reread)
        try host.select(["vrac/e.jpg", "2024/03/c.jpg"])
        XCTAssertEqual(host.model.technicalReadingAction(), .reread)
        let unread = try host.photo("vrac/e.jpg")
        try host.select(["vrac/e.jpg"])
        XCTAssertEqual(host.model.technicalReadingAction(), .read)
        XCTAssertEqual(host.model.technicalPresentation(for: unread).lines, [TechnicalCopy.absent])

        host.model.applySelection(SelectionState.empty)
        host.model.requestTechnicalReading()
        XCTAssertEqual(host.model.technicalNotice, TechnicalCopy.refusal(.empty))

        let url = host.library.url(primary.relativePath)
        let bytes = try Data(contentsOf: url)
        try (bytes + Data([1])).write(to: url)
        XCTAssertEqual(host.model.technicalPresentation(for: primary).lines, [TechnicalCopy.stale])
        XCTAssertFalse(host.model.technicalPresentation(for: primary).showsNumbers)

        let firstLibrary = try XCTUnwrap(host.model.selectedLibraryID)
        let readID = primary.id
        await host.model.add(folder: host.other.root)
        await host.waitUntil { host.model.selectedLibraryID != firstLibrary }
        XCTAssertNil(host.model.technicalReadings[readID])
        host.model.select(libraryID: firstLibrary)
        await host.waitUntil { host.model.technicalReadings[readID]?.state == .ready }
        XCTAssertEqual(try host.decisions(), decisions)
    }

    private func hostReady(_ host: SelectionTestHost, _ id: Int64) -> Bool {
        host.model.technicalReadings[id]?.state == .ready
    }
}
