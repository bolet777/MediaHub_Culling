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
        let watch = host.model.$ratings.sink { shown.append($0[id]?.value) }
        defer { watch.cancel() }
        for stars in [1, 2, 3, 4, 5] { host.model.rate(PhotoRating(stars)) }
        try await Task.sleep(nanoseconds: 600_000_000)
        let firstFive = try XCTUnwrap(shown.firstIndex(of: 5))
        XCTAssertEqual(Array(shown[firstFive...]).filter { $0 != 5 }, [], "vu : \(shown)")
        XCTAssertEqual(host.model.ratings[id], PhotoRating(5))
    }

    func testAnotherPhotoRatedRightAfterKeepsBothNotes() async throws {
        try host.select(["2024/03/a.jpg"])
        let first = try host.id("2024/03/a.jpg")
        host.model.rate(PhotoRating(3))
        try host.select(["2024/03/b.jpg"])
        let second = try host.id("2024/03/b.jpg")
        host.model.rate(PhotoRating(1))
        XCTAssertEqual(host.model.ratings[first], PhotoRating(3))
        XCTAssertEqual(host.model.ratings[second], PhotoRating(1))
        try await Task.sleep(nanoseconds: 400_000_000)
        XCTAssertEqual(host.model.ratings[first], PhotoRating(3))
        XCTAssertEqual(host.model.ratings[second], PhotoRating(1))
    }
}
