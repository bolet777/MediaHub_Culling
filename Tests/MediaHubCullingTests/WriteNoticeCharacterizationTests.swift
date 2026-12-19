import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier des types, W2 : comportements de l'avis d'autorisation gardés pendant l'extraction de son type.
@MainActor
final class WriteNoticeCharacterizationTests: XCTestCase {
    func testTheNoticeFollowsTheLastGestureAndIsPublishedAtOnce() async throws {
        let box = try AuthorizationBox(access: AuthorizationTwoBookmarks())
        defer { box.close() }
        try KeywordFixtures.jpeg(shade: 0.2).write(to: box.url("a.jpg"))
        try await box.open()
        let id = try box.select("a.jpg")
        box.model.rate(PhotoRating(3))
        await box.wait { $0.notes.ratings[id]?.value == 3 }
        await box.settle()
        XCTAssertEqual(box.model.writeAccess.notice?.kind, .notes)

        var changes = 0
        let sink = box.model.objectWillChange.sink { changes += 1 }
        defer { sink.cancel() }
        box.model.decide(.maybe)
        await box.wait { $0.writeAccess.notice?.kind == .decisions }
        XCTAssertGreaterThan(changes, 0)
        XCTAssertEqual(box.windows.total, 0)
    }

    func testAnotherLibraryDropsTheNoticeAndTheReturnDoesNotRaiseItAgain() async throws {
        let box = try AuthorizationBox(access: AuthorizationTwoBookmarks())
        let other = try TemporaryLibrary(prefix: "culling-w2-other")
        defer {
            box.close()
            other.remove()
        }
        try KeywordFixtures.jpeg(shade: 0.2).write(to: box.url("a.jpg"))
        try KeywordFixtures.jpeg(shade: 0.4).write(to: other.url("z.jpg"))
        try await box.open()
        let first = try XCTUnwrap(box.model.selectedLibraryID)
        let id = try box.select("a.jpg")
        box.model.rate(PhotoRating(2))
        await box.wait { $0.notes.ratings[id]?.value == 2 }
        await box.settle()
        XCTAssertEqual(box.model.writeAccess.notice?.libraryID, first)

        await box.model.add(folder: other.root)
        await box.wait { $0.selectedLibraryID != first }
        XCTAssertNil(box.model.writeAccess.notice, "l'avis ne vaut que pour la bibliothèque affichée")
        box.model.select(libraryID: first)
        await box.wait { $0.selectedLibraryID == first && !$0.photos.isEmpty }
        await box.settle()
        XCTAssertNil(box.model.writeAccess.notice, "le retour ne repose pas l'avis sans nouveau geste")
        XCTAssertEqual(box.windows.total, 0)
    }

    /// Ajouté après l'extraction : l'avis vit dans un objet à part, que la vue suit par le modèle de l'app.
    func testTheAppRelaysANoticeChangeOfItsSubModel() async throws {
        let box = try AuthorizationBox(access: AuthorizationTwoBookmarks())
        defer { box.close() }
        try KeywordFixtures.jpeg(shade: 0.2).write(to: box.url("a.jpg"))
        try await box.open()
        let id = try box.select("a.jpg")
        box.model.rate(PhotoRating(3))
        await box.wait { $0.notes.ratings[id]?.value == 3 }
        await box.settle()
        XCTAssertNotNil(box.model.writeAccess.notice)
        var changes = 0
        let sink = box.model.objectWillChange.sink { changes += 1 }
        defer { sink.cancel() }
        box.model.writeAccess.dismiss()
        XCTAssertNil(box.model.writeAccess.notice)
        XCTAssertEqual(changes, 1)
    }
}
