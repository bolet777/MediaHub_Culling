import Combine
import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier des types, W3 : comportements de l'état des notes (sources, épingles, index de la grille) gardés pendant
/// l'extraction de son type.
@MainActor
final class NoteStateCharacterizationTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() { host?.close() }

    private func changes(_ action: () -> Void) -> Int {
        var count = 0
        let sink = host.model.objectWillChange.sink { count += 1 }
        action()
        sink.cancel()
        return count
    }

    func testAClickShowsTheNoteAtOnceKeepsTheIndexAndIsPublishedAsBefore() async throws {
        let model = host.model!
        let path = "2024/03/a.jpg"
        try host.select([path])
        let id = try host.id(path)
        XCTAssertEqual(model.noteFilterCounts.unrated, SelectionTestHost.paths.count, "index construit avant le clic")

        let clicked = changes { model.rate(PhotoRating(4)) }
        XCTAssertEqual(model.notes.ratings[id]?.value, 4, "la note est montrée avant la relecture de la bibliothèque")
        XCTAssertEqual(model.displayedRatingKeys[id], 4)
        XCTAssertEqual(model.noteFilterCounts.unrated, SelectionTestHost.paths.count - 1)
        XCTAssertEqual(model.noteFilterCounts.atLeast[4], 1)
        XCTAssertEqual(model.selectedStarValue, PhotoRating(4))
        XCTAssertTrue(model.canReleaseSelectedNote)
        await host.waitUntil { model.notes.fileWrites[id] != nil || model.notes.ratingSync[id] != nil }
        XCTAssertEqual(model.notes.ratings[id]?.value, 4, "la relecture ne ramène pas l'ancienne note")

        let again = changes { model.rate(PhotoRating(2)) }
        XCTAssertEqual(model.displayedRatingKeys[id], 2)
        XCTAssertNil(model.noteFilterCounts.atLeast[4])

        let released = changes { model.releaseNote() }
        await host.waitUntil { model.notes.ratings[id] == nil && model.notes.ratingClears[id] == nil }
        XCTAssertFalse(model.canReleaseSelectedNote)
        XCTAssertEqual(model.noteFilterCounts.unrated, SelectionTestHost.paths.count)
        XCTAssertEqual([clicked, again, released], [5, 5, 2], "chaque geste prévient la fenêtre")
    }

    func testChangingLibraryDropsTheNotesAndTheReturnReadsThemBack() async throws {
        let model = host.model!
        let path = "vrac/e.jpg"
        try host.select([path])
        let id = try host.id(path)
        model.rate(PhotoRating(5))
        await host.waitUntil { model.notes.ratings[id]?.value == 5 && (model.notes.fileWrites[id] != nil || model.notes.ratingSync[id] != nil) }
        let library = try XCTUnwrap(model.selectedLibraryID)
        await model.add(folder: host.other.root)
        await host.waitUntil { model.selectedLibraryID != library && model.libraryRun.activeRun == nil }
        XCTAssertTrue(model.notes.ratings.isEmpty)
        XCTAssertTrue(model.notes.ratingClears.isEmpty)
        XCTAssertNil(model.notes.fileRatings[id])
        XCTAssertNil(model.notes.ratingSync[id])
        XCTAssertNil(model.notes.fileWrites[id])
        XCTAssertNil(model.displayedRatingKeys[id])
        model.select(libraryID: library)
        await host.waitUntil { model.photos.count == SelectionTestHost.paths.count && model.notes.ratings[id] != nil }
        XCTAssertEqual(model.notes.ratings[id]?.value, 5, "la note vient du catalogue au retour")
        XCTAssertEqual(model.displayedRatingKeys[id], 5)
        XCTAssertEqual(model.noteFilterCounts.atLeast[5], 1)
    }

    func testAClearedFileNoteCanBeReleasedAndANewPhotoEntersTheIndex() async throws {
        let model = host.model!
        let path = "2024/03/c.jpg"
        try host.select([path])
        let id = try host.id(path)
        let read = PhotoKeywordRead(
            imageSize: 10, imageMTime: 1, imageStatus: .read, keywords: [],
            fileRating: FileRatingRead(imageToken: .stars(3), imageFailed: false)
        )
        XCTAssertEqual(try model.catalog?.writeKeywordRead(read, forPhoto: id), .written)
        await host.waitUntil { model.notes.fileRatings[id] != nil }
        XCTAssertFalse(model.canReleaseSelectedNote, "la note du fichier seule n'a rien à reprendre")
        model.rate(nil)
        await host.waitUntil { model.notes.ratingClears[id] != nil }
        XCTAssertNil(model.notes.ratings[id])
        XCTAssertTrue(model.canReleaseSelectedNote, "un effacement posé dans Culling se reprend")
        XCTAssertTrue(model.canReleaseGroupNote(ids: [id]))

        let unrated = model.noteFilterCounts.unrated
        try host.library.addImage("2024/04/z.jpg", shade: 0.9)
        model.refresh()
        await host.waitUntil { model.photos.count == SelectionTestHost.paths.count + 1 && model.libraryRun.activeRun == nil }
        XCTAssertEqual(model.noteFilterCounts.unrated, unrated + 1, "une photo arrivée entre dans l'index")
        XCTAssertNil(model.notes.fileRatings[try host.id("2024/04/z.jpg")], "aucune note n'a changé : seul l'index suit les photos")
    }
}
