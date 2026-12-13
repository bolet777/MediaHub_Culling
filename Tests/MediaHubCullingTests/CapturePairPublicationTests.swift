import AppKit
import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class CapturePairPublicationTests: XCTestCase {
    func testACoupleIsOneEntryWithTheJPEGAndTheBadge() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("IMG_1001.jpg")
        try host.library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        for index in 0..<10 { try host.library.addImage("seul-\(index).jpg") }
        await host.open(photos: 12, displayed: 11)

        let jpeg = try host.id("IMG_1001.jpg")
        let dng = try host.id("IMG_1001.dng")
        XCTAssertEqual(host.model.headerCountText, "11 prises de vue · 12 fichiers")
        XCTAssertTrue(host.model.coupleIdentities.contains(jpeg))
        XCTAssertFalse(host.model.coupleIdentities.contains(dng))
        XCTAssertFalse(host.model.displayedPhotos.contains { $0.id == dng })
        XCTAssertEqual(host.model.displayedPhotos.first { $0.id == jpeg }?.relativePath, "IMG_1001.jpg")

        let ascending = host.model.displayedPhotos.map(\.id)
        host.model.setSortDirection(.descending)
        XCTAssertEqual(host.model.displayedPhotos.map(\.id), ascending.reversed())

        let item = PhotoItem()
        _ = item.view
        item.setCoupleBadge(true)
        let shown = badgeFields(in: item.view).filter { $0.stringValue == CoreModelL10n.capturePair(.badge) && !$0.isHidden }
        XCTAssertEqual(shown.count, 1)
        item.setCoupleBadge(false)
        XCTAssertTrue(badgeFields(in: item.view).filter { $0.stringValue == CoreModelL10n.capturePair(.badge) }.allSatisfy(\.isHidden))
    }

    private func badgeFields(in view: NSView) -> [NSTextField] {
        let own = view.subviews.compactMap { $0 as? NSTextField }
        return own + view.subviews.flatMap { badgeFields(in: $0) }
    }
}
