import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class CapturePairLifecycleTests: XCTestCase {
    func testSeparationSurvivesRelaunchAndConsultationDoesNot() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("IMG_1001.jpg")
        try host.library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        await host.open(photos: 2, displayed: 1)
        let jpeg = try host.id("IMG_1001.jpg")
        let dng = try host.id("IMG_1001.dng")
        host.model.selectedPhotoID = jpeg
        host.model.consultDNG()
        XCTAssertEqual(host.model.consultedFile(forEntry: jpeg)?.id, dng)
        host.model.showSeparately()
        XCTAssertTrue(host.model.displayedPhotos.contains { $0.id == dng })
        let ascending = host.model.displayedPhotos.map(\.id)
        host.model.setSortDirection(.descending)
        XCTAssertEqual(host.model.displayedPhotos.map(\.id), ascending.reversed())
        host.model.setSortDirection(.ascending)

        await host.reopen(photos: 2)
        XCTAssertTrue(host.model.capturePairBrowsing.consultedByEntry.isEmpty)
        XCTAssertTrue(host.model.displayedPhotos.contains { $0.id == jpeg })
        XCTAssertTrue(host.model.displayedPhotos.contains { $0.id == dng })
        host.model.selectedPhotoID = jpeg
        XCTAssertEqual(host.model.consultedFile(forEntry: jpeg)?.id, jpeg)
    }

    func testALateDNGDoesNotCopyTheJPEGRatingAndAMissingDNGDropsOnlyItsLink() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("IMG_1001.jpg")
        try host.library.addImage("autre.jpg")
        await host.open(photos: 2, displayed: 2)
        let jpeg = try host.id("IMG_1001.jpg")
        host.model.selectedPhotoID = jpeg
        host.model.rate(PhotoRating(4))
        await host.waitUntil { host.model.notes.ratings[jpeg]?.value == 4 }

        try host.library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        host.model.refresh()
        await host.waitUntil { host.model.photos.count == 3 && host.model.libraryRun.activeRun == nil }
        let dng = try host.id("IMG_1001.dng")
        XCTAssertEqual(host.model.notes.ratings[jpeg]?.value, 4)
        XCTAssertNil(host.model.notes.ratings[dng])
        XCTAssertEqual(host.model.displayedPhotos.count, 2)

        try FileManager.default.removeItem(at: host.library.url("IMG_1001.dng"))
        host.model.refresh()
        await host.waitUntil {
            host.model.libraryRun.activeRun == nil && !host.model.photos.contains { $0.relativePath == "IMG_1001.dng" }
        }
        XCTAssertEqual(host.model.notes.ratings[jpeg]?.value, 4)
        let pairs = try XCTUnwrap(host.model.catalog).capturePairs(inLibrary: try libraryID(host))
        XCTAssertTrue(pairs.allSatisfy { $0.dngAssetID == nil })
    }

    func testAnotherLibraryDoesNotPairAcrossTheBoundary() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("IMG_1001.jpg")
        try host.library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        try host.other.addImage("IMG_1001.jpg")
        try host.other.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        await host.open(photos: 2, displayed: 1)
        let first = try libraryID(host)
        await host.model.add(folder: host.other.root)
        await host.waitUntil { host.model.libraryList.libraries.count == 2 && host.model.libraryRun.activeRun == nil }
        let catalog = try XCTUnwrap(host.model.catalog)
        let second = try XCTUnwrap(host.model.libraryList.libraries.map(\.id).first { $0 != first })
        let left = try catalog.capturePairs(inLibrary: first)
        let right = try catalog.capturePairs(inLibrary: second)
        let leftIDs = Set(left.flatMap { [$0.jpegAssetID, $0.dngAssetID].compactMap { $0 } })
        let rightIDs = Set(right.flatMap { [$0.jpegAssetID, $0.dngAssetID].compactMap { $0 } })
        XCTAssertEqual(leftIDs.count, 2)
        XCTAssertEqual(rightIDs.count, 2)
        XCTAssertTrue(leftIDs.isDisjoint(with: rightIDs))
    }

    func testACollectionOfOneMemberAndADropOfACoupleStayInsideTheResult() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("IMG_1001.jpg")
        try host.library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        await host.open(photos: 2, displayed: 1)
        let jpeg = try host.id("IMG_1001.jpg")
        let dng = try host.id("IMG_1001.dng")
        let library = try libraryID(host)
        host.model.beginCreatingManualCollection(addingSelectedPhoto: false)
        host.model.setCollectionDraftName("Choix")
        host.model.submitCollectionDraft()
        let collection = try XCTUnwrap(host.model.collectionLists.manualCollections.first { $0.collection.name == "Choix" }?.id)
        try XCTUnwrap(host.model.catalog).addPhotos([jpeg], toCollection: collection)
        host.model.selectManualCollection(id: collection)
        XCTAssertEqual(host.model.displayedPhotos.map(\.id), [jpeg])
        host.model.selectedPhotoID = jpeg
        XCTAssertEqual(host.model.actionTargetPhotoIDs(), [jpeg])

        host.model.leaveCollection()
        await host.waitUntil { host.model.displayedPhotos.count == 1 }
        host.model.selectedPhotoID = jpeg
        host.model.beginPhotoDrag(PhotoDrag.Payload(libraryID: library, photoIDs: [jpeg]))
        XCTAssertEqual(host.model.photoDrag.count, 2 as Int?)
        XCTAssertTrue(host.model.dropDraggedPhotos(on: collection))
        let members = try XCTUnwrap(host.model.catalog).photoIDs(inCollection: collection)
        XCTAssertEqual(Set(members), [jpeg, dng])
    }

    private func libraryID(_ host: CapturePairTestHost) throws -> Int64 {
        try XCTUnwrap(host.model.selectedLibraryID)
    }
}
