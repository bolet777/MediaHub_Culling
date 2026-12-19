import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class NoteFilterModelTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() { host?.close() }

    func testTheFilterFollowsTheDisplayedNoteAndReviewStaysVisibleInTheLibrary() async throws {
        let rated = "2024/03/a.jpg"
        let review = "2024/03/b.jpg"
        try host.select([rated])
        let ratedID = try host.id(rated)
        let reviewID = try host.id(review)
        host.model.rate(PhotoRating(4))
        await host.waitUntil { self.host.model.notes.ratings[ratedID]?.value == 4 }
        try writeRating(.rejected, for: reviewID)
        // Slice 089 : l'étoile ne sert plus de point d'attente ; la lecture du fichier arrive par l'observation.
        await host.waitUntil { self.host.model.notes.fileRatings[reviewID] != nil }

        host.model.applyNoteFilter(.atLeast(4))
        XCTAssertEqual(host.model.displayedPhotos.map(\.id), [ratedID])
        XCTAssertEqual(host.model.selectedPhotoID, ratedID)
        XCTAssertFalse(host.model.displayedPhotos.contains { $0.id == reviewID })

        host.model.rate(nil)
        await host.waitUntil { self.host.model.notes.ratingClears[ratedID] == "absent" }
        XCTAssertTrue(host.model.displayedPhotos.isEmpty)
        XCTAssertNil(host.model.selectedPhotoID)

        host.model.applyNoteFilter(.unrated)
        XCTAssertTrue(host.model.displayedPhotos.contains { $0.id == ratedID })
        XCTAssertFalse(host.model.displayedPhotos.contains { $0.id == reviewID })
        XCTAssertEqual(host.model.noteFilterCounts.review, 1)

        host.model.applyNoteFilter(.review)
        XCTAssertEqual(host.model.displayedPhotos.map(\.id), [reviewID])
        host.model.clearNoteFilter()
        XCTAssertNil(host.model.viewScope.activeNoteFilter)
        XCTAssertTrue(host.model.displayedPhotos.contains { $0.id == reviewID })
        XCTAssertTrue(host.model.displayedPhotos.contains { $0.id == ratedID })
    }

    func testReleaseRestoresTheFileNoteWithoutTouchingTheFile() async throws {
        let path = "2024/03/c.jpg"
        try host.select([path])
        let id = try host.id(path)
        try writeRating(.stars(5), for: id)
        await host.waitUntil { self.host.model.notes.fileRatings[id]?.imageToken == .stars(5) }
        host.model.rate(PhotoRating(2))
        await host.waitUntil { self.host.model.notes.ratings[id]?.value == 2 }
        XCTAssertEqual(host.model.selectedStarValue, PhotoRating(2))
        let before = try host.library.snapshot()
        host.model.releaseNote()
        await host.waitUntil { self.host.model.notes.ratings[id] == nil && self.host.model.notes.ratingClears[id] == nil }
        XCTAssertEqual(host.model.notes.displayedNote(for: id).starValue, 5)
        XCTAssertEqual(try host.library.snapshot(), before)
        XCTAssertEqual(host.model.decisionState.decisions[id], .keep, "reprendre la note du fichier ne retire pas la conservation créée par les étoiles")
        XCTAssertEqual(try host.decisions().map { $0[1] }, ["keep"])
    }

    func testAnotherViewLeavesTheNoteFilterAndAChangeKeepsOnlyVisiblePhotos() async throws {
        let first = "2024/03/a.jpg"
        let second = "2024/03/b.jpg"
        try host.select([first, second])
        let firstID = try host.id(first)
        let secondID = try host.id(second)
        host.model.rate(PhotoRating(5))
        await host.waitUntil {
            self.host.model.notes.ratings[firstID]?.value == 5 && self.host.model.notes.ratings[secondID]?.value == 5
        }
        host.model.openViewer()
        host.model.applyNoteFilter(.atLeast(5))
        XCTAssertFalse(host.model.viewerSession.isViewerOpen)
        XCTAssertEqual(Set(host.model.displayedPhotos.map(\.id)), [firstID, secondID])

        host.model.applyKeywordFilter(pathKey: "absent", components: ["Absent"])
        XCTAssertNil(host.model.viewScope.activeNoteFilter)
        XCTAssertNotNil(host.model.viewScope.keywordFilter)
        host.model.selectPeriod(.year(2024))
        XCTAssertNil(host.model.viewScope.keywordFilter)
        XCTAssertEqual(host.model.viewScope.activePeriod, .year(2024))
        host.model.applyNoteFilter(.atLeast(5))
        XCTAssertNil(host.model.viewScope.activePeriod)

        try host.select([first])
        host.model.rate(PhotoRating(1))
        await host.waitUntil { self.host.model.notes.ratings[firstID]?.value == 1 }
        XCTAssertFalse(host.model.displayedPhotos.contains { $0.id == firstID })
        XCTAssertTrue(host.model.displayedPhotos.contains { $0.id == secondID })
        XCTAssertNil(host.model.selectedPhotoID)
    }

    func testARelaunchDoesNotRestoreTheFilter() async throws {
        try host.select(["2024/03/a.jpg"])
        let id = try host.id("2024/03/a.jpg")
        host.model.rate(PhotoRating(3))
        await host.waitUntil { self.host.model.notes.ratings[id]?.value == 3 }
        host.model.applyNoteFilter(.atLeast(1))
        XCTAssertEqual(host.model.displayedPhotos.map(\.id), [id])
        let libraryID = try XCTUnwrap(host.model.selectedLibraryID)
        host.model.shutDown()
        let again = AppModel(
            catalogDirectory: host.support.appendingPathComponent("catalog"),
            cacheDirectory: host.support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: host.preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil }
        )
        await again.start()?.value
        again.select(libraryID: libraryID)
        await host.waitUntil {
            again.photos.count == SelectionTestHost.paths.count && again.notes.ratings[id]?.value == 3
        }
        XCTAssertNil(again.viewScope.activeNoteFilter)
        XCTAssertEqual(again.notes.ratings[id]?.value, 3)
        again.shutDown()
    }

    private func writeRating(_ token: ExternalRatingToken, for photoID: Int64) throws {
        let read = PhotoKeywordRead(
            imageSize: 10, imageMTime: 1, imageStatus: .read, keywords: [],
            fileRating: FileRatingRead(
                imageToken: token, imageFailed: false
            )
        )
        XCTAssertEqual(try host.model.catalog?.writeKeywordRead(read, forPhoto: photoID), .written)
    }
}
