import Combine
import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 089 : l'étoile d'un clic est visible au retour du clic, sans attendre la relecture
/// de toute la bibliothèque, et une relecture plus ancienne ne la remplace jamais.
@MainActor
final class StarClickDisplayModelTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() { host?.close() }

    func testTheStarIsShownWhenTheClickReturns() async throws {
        try host.select(["2024/03/a.jpg"])
        let id = try host.id("2024/03/a.jpg")
        host.model.rate(PhotoRating(4))
        XCTAssertEqual(host.model.selectedStarValue, PhotoRating(4), "aucune attente après le clic")
        host.model.rate(PhotoRating(2))
        XCTAssertEqual(host.model.selectedStarValue, PhotoRating(2))
        host.model.rate(nil)
        XCTAssertNil(host.model.selectedStarValue, "le retrait aussi")
        host.model.rate(PhotoRating(5))
        try await Task.sleep(nanoseconds: 400_000_000)
        XCTAssertEqual(host.model.selectedStarValue, PhotoRating(5))
        XCTAssertEqual(try host.model.catalog?.ratings(inLibrary: XCTUnwrap(host.model.selectedLibraryID))[id], PhotoRating(5))
    }

    func testQuickClicksNeverShowAnOlderNoteAgain() async throws {
        try host.select(["2024/03/a.jpg"])
        let id = try host.id("2024/03/a.jpg")
        var shown: [Int?] = []
        let watch = host.model.notes.$ratings.sink { shown.append($0[id]?.value) }
        defer { watch.cancel() }
        for stars in [1, 2, 3, 4, 5] { host.model.rate(PhotoRating(stars)) }
        try await Task.sleep(nanoseconds: 600_000_000)
        let firstFive = try XCTUnwrap(shown.firstIndex(of: 5))
        XCTAssertEqual(Array(shown[firstFive...]).filter { $0 != 5 }, [], "vu : \(shown)")
        XCTAssertEqual(host.model.notes.ratings[id], PhotoRating(5))
    }

    /// Slice 090 : clés de la grille et décomptes du filtre suivent le clic et la relecture, sans recalcul complet.
    func testGridKeysAndNoteCountsFollowTheClickAndTheReread() async throws {
        try host.select(["2024/03/a.jpg"])
        let id = try host.id("2024/03/a.jpg")
        _ = host.model.noteFilterCounts
        host.model.rate(PhotoRating(4))
        XCTAssertEqual(host.model.displayedRatingKeys[id], 4)
        XCTAssertEqual(host.model.noteFilterCounts.atLeast[4], 1)
        host.model.rate(PhotoRating(2))
        XCTAssertEqual(host.model.displayedRatingKeys[id], 2)
        XCTAssertNil(host.model.noteFilterCounts.atLeast[4])
        let libraryID = try XCTUnwrap(host.model.selectedLibraryID)
        let other = try host.id("2024/03/b.jpg")
        try host.model.catalog?.setRating(PhotoRating(5), forPhoto: other)
        await host.waitUntil { self.host.model.notes.ratings[other]?.value == 5 }
        let full = NoteFilterCounts.tally(host.model.photos.map { host.model.notes.displayedNote(for: $0.id) })
        XCTAssertEqual(host.model.noteFilterCounts.atLeast, full.atLeast)
        XCTAssertEqual(host.model.noteFilterCounts.unrated, full.unrated)
        XCTAssertEqual(host.model.displayedRatingKeys[other], 5, "relecture appliquée photo par photo")
        XCTAssertEqual(try host.model.catalog?.ratings(inLibrary: libraryID)[other], PhotoRating(5))
    }

    /// Règle de la 072, vérification partielle de la 090 : un fichier relu qui porte la note de Culling
    /// fait enregistrer l'accord, sans réécriture.
    func testAFileReadThatAgreesWithTheLocalNoteRecordsTheAgreement() async throws {
        try host.select(["2024/03/a.jpg"])
        let id = try host.id("2024/03/a.jpg")
        XCTAssertEqual(try host.model.catalog?.writeKeywordRead(fileRead(.absent), forPhoto: id), .written)
        await host.waitUntil { self.host.model.notes.fileRatings[id]?.imageToken == .absent }
        host.model.rate(PhotoRating(3))
        await host.waitUntil { self.host.model.notes.ratingSync[id]?.relation == .needsWrite }
        XCTAssertEqual(host.model.notes.ratingSync[id]?.relation, .needsWrite, "écriture non activée : la note reste à écrire")
        XCTAssertEqual(try host.model.catalog?.writeKeywordRead(fileRead(.stars(3)), forPhoto: id), .written)
        await host.waitUntil { self.host.model.notes.ratingSync[id]?.relation == .synced }
        XCTAssertEqual(host.model.notes.ratingSync[id]?.relation, .synced)
        XCTAssertEqual(host.model.notes.ratings[id], PhotoRating(3))

        // Accord resté faux (comme une ligne ancienne) : seule la vérification de l'application le refait,
        // à la relecture suivante, même si cette relecture vient d'une autre photo.
        try TestCatalog.rawExecute(
            "UPDATE cull_rating_sync SET relation = 'needsWrite', agreed = 0 WHERE asset_id = \(id)",
            at: host.databaseURL
        )
        let other = try host.id("2024/03/b.jpg")
        try host.model.catalog?.setRating(PhotoRating(1), forPhoto: other)
        await host.waitUntil { self.host.model.notes.ratings[other] == PhotoRating(1) }
        func storedRelation() throws -> String? {
            try TestCatalog.rawQuery(
                "SELECT relation FROM cull_rating_sync WHERE asset_id = \(id)", at: host.databaseURL
            ).first?.first
        }
        let deadline = Date().addingTimeInterval(3)
        while try storedRelation() != "synced", Date() < deadline { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertEqual(try storedRelation(), "synced", "l'accord est enregistré sans réécriture")
        XCTAssertEqual(host.model.notes.ratings[id], PhotoRating(3))
    }

    private func fileRead(_ token: ExternalRatingToken) -> PhotoKeywordRead {
        PhotoKeywordRead(
            imageSize: 10, imageMTime: 1, imageStatus: .read, keywords: [],
            fileRating: FileRatingRead(imageToken: token, imageFailed: false)
        )
    }

    func testAnotherPhotoRatedRightAfterKeepsBothNotes() async throws {
        try host.select(["2024/03/a.jpg"])
        let first = try host.id("2024/03/a.jpg")
        host.model.rate(PhotoRating(3))
        try host.select(["2024/03/b.jpg"])
        let second = try host.id("2024/03/b.jpg")
        host.model.rate(PhotoRating(1))
        XCTAssertEqual(host.model.notes.ratings[first], PhotoRating(3))
        XCTAssertEqual(host.model.notes.ratings[second], PhotoRating(1))
        try await Task.sleep(nanoseconds: 400_000_000)
        XCTAssertEqual(host.model.notes.ratings[first], PhotoRating(3))
        XCTAssertEqual(host.model.notes.ratings[second], PhotoRating(1))
    }
}
