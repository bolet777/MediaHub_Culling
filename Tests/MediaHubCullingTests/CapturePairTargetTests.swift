import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class CapturePairTargetTests: XCTestCase {
    func testRegroupSeparateAndAOneMemberFilterRetargetThePublishedEntries() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("a.jpg")
        try host.library.addFile("a.dng", contents: "pas un DNG d'appareil")
        try host.library.addImage("seul.jpg")
        await host.open(photos: 3, displayed: 2)
        let jpeg = try host.id("a.jpg")
        let dng = try host.id("a.dng")

        host.model.selectedPhotoID = jpeg
        host.model.showSeparately()
        XCTAssertEqual(Set(host.model.selection.order), [jpeg, dng])
        XCTAssertEqual(host.model.selection.order.last, jpeg)

        host.model.applySelection(SelectionState(order: [dng], anchor: dng))
        host.model.regroup()
        XCTAssertFalse(host.model.displayedPhotos.contains { $0.id == dng })
        XCTAssertEqual(host.model.selection.order, [jpeg])
        XCTAssertEqual(Set(host.model.actionTargetPhotoIDs()), [jpeg, dng])

        host.model.toggleFormatFilter(.jpeg)
        XCTAssertEqual(host.model.selection.order, [jpeg])
        XCTAssertEqual(host.model.actionTargetPhotoIDs(), [jpeg])
        host.model.decide(.keep)
        await host.waitUntil { host.model.decisionState.decisions[jpeg] == .keep }
        XCTAssertNil(host.model.decisionState.decisions[dng])
    }

    func testAFilterThatKeepsOnlyTheDNGDoesNotKeepTheJPEGAsATarget() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("a.jpg")
        try host.library.addFile("a.dng", contents: "pas un DNG d'appareil")
        await host.open(photos: 2, displayed: 1)
        let jpeg = try host.id("a.jpg")
        let dng = try host.id("a.dng")
        host.model.selectedPhotoID = jpeg
        host.model.toggleFormatFilter(.dng)
        XCTAssertEqual(host.model.displayedPhotos.map(\.id), [dng])
        XCTAssertEqual(host.model.selection.order, [dng])
        XCTAssertEqual(host.model.actionTargetPhotoIDs(), [dng])
        XCTAssertFalse(host.model.actionTargetPhotoIDs().contains(jpeg))
    }

    func testASearchThatKeepsBothMembersDoesNotSplitTheTarget() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("a.jpg")
        try host.library.addFile("a.dng", contents: "pas un DNG d'appareil")
        try host.library.addImage("seul.jpg")
        await host.open(photos: 3, displayed: 2)
        let jpeg = try host.id("a.jpg")
        let dng = try host.id("a.dng")
        host.model.selectedPhotoID = jpeg
        host.model.setFilterSearchText("a")
        XCTAssertEqual(host.model.displayedPhotos.map(\.id), [jpeg])
        XCTAssertEqual(Set(host.model.actionTargetPhotoIDs()), [jpeg, dng])
    }

    func testRegroupKeepsDistinctRatingsAndANewRatingReachesBothFiles() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("a.jpg")
        try host.library.addFile("a.dng", contents: "pas un DNG d'appareil")
        await host.open(photos: 2, displayed: 1)
        let jpeg = try host.id("a.jpg")
        let dng = try host.id("a.dng")
        host.model.selectedPhotoID = jpeg
        host.model.showSeparately()
        host.model.rate(PhotoRating(2))
        host.model.selectedPhotoID = dng
        host.model.rate(PhotoRating(5))
        await host.waitUntil { host.model.notes.ratings[jpeg]?.value == 2 && host.model.notes.ratings[dng]?.value == 5 }
        host.model.regroup()
        XCTAssertEqual(host.model.notes.ratings[jpeg]?.value, 2)
        XCTAssertEqual(host.model.notes.ratings[dng]?.value, 5)
        host.model.selectedPhotoID = jpeg
        host.model.rate(PhotoRating(4))
        await host.waitUntil { host.model.notes.ratings[jpeg]?.value == 4 && host.model.notes.ratings[dng]?.value == 4 }
    }

    func testSelectAllExpandsCouplesWithoutDuplicatingFiles() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        for stem in ["a", "b", "c"] {
            try host.library.addImage("\(stem).jpg")
            try host.library.addFile("\(stem).dng", contents: "pas un DNG d'appareil")
        }
        for stem in ["d", "e", "f", "g"] { try host.library.addImage("\(stem).jpg") }
        await host.open(photos: 10, displayed: 7)
        host.model.selectAllDisplayed()
        XCTAssertEqual(host.model.selectionCount, 7)
        let target = host.model.actionTargetPhotoIDs()
        XCTAssertEqual(target.count, 10)
        XCTAssertEqual(Set(target).count, 10)
    }
}
