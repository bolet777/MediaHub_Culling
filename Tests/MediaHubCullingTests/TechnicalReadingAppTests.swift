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

        host.model.technical.request()
        let selected = try ["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"].map { try host.id($0) }
        await host.waitUntil {
            selected.allSatisfy { self.hostReady(host, $0) } && host.model.technical.job?.phase != .running
        }
        XCTAssertEqual(try host.decisions(), decisions)
        XCTAssertEqual(try host.members(), members)

        let primary = try host.photo("2024/03/c.jpg")
        XCTAssertTrue(host.model.technical.presentation(for: primary).showsNumbers)
        XCTAssertEqual(host.model.technical.action(), .reread)
        try host.select(["vrac/e.jpg", "2024/03/c.jpg"])
        XCTAssertEqual(host.model.technical.action(), .reread)
        let unread = try host.photo("vrac/e.jpg")
        try host.select(["vrac/e.jpg"])
        XCTAssertEqual(host.model.technical.action(), .read)
        XCTAssertEqual(host.model.technical.presentation(for: unread).lines, [TechnicalL10n.absent])

        host.model.applySelection(SelectionState.empty)
        host.model.technical.request()
        XCTAssertEqual(host.model.technical.notice, TechnicalL10n.refusal(.empty))

        let url = host.library.url(primary.relativePath)
        let bytes = try Data(contentsOf: url)
        try (bytes + Data([1])).write(to: url)
        XCTAssertEqual(host.model.technical.presentation(for: primary).lines, [TechnicalL10n.stale])
        XCTAssertFalse(host.model.technical.presentation(for: primary).showsNumbers)

        let firstLibrary = try XCTUnwrap(host.model.selectedLibraryID)
        let readID = primary.id
        await host.model.add(folder: host.other.root)
        await host.waitUntil { host.model.selectedLibraryID != firstLibrary }
        XCTAssertNil(host.model.technical.readings[readID])
        host.model.select(libraryID: firstLibrary)
        await host.waitUntil { host.model.technical.readings[readID]?.state == .ready }
        XCTAssertEqual(try host.decisions(), decisions)
    }

    private func hostReady(_ host: SelectionTestHost, _ id: Int64) -> Bool {
        host.model.technical.readings[id]?.state == .ready
    }
}
