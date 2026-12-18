import CullingCore
import CullingTestSupport
import XCTest

/// Slice 092 : ce qui ne change pas quand les conflits de décision disparaissent.
/// Vert sur le code d'avant la slice, vert après.
final class PickLastChangeCharacterizationTests: XCTestCase {
    private var store: TestCatalog!
    private var photo: Photo!

    private var catalog: Catalog { store.catalog }

    override func setUpWithError() throws {
        store = try TestCatalog()
        let library = try store.addLibrary()
        photo = try store.insertPhotos(1, inLibrary: library.id)[0]
    }

    override func tearDown() { store?.remove() }

    /// Un échec d'écriture reste affiché tant que la relecture ne change pas la décision.
    func testAFailureSurvivesAReadThatKeepsTheDecision() throws {
        try catalog.setDecision(.keep, forPhoto: photo.id)
        try catalog.notePickWritten(
            assetID: photo.id, label: .keep, decision: .keep,
            observedSize: photo.byteSize, observedMTime: photo.modifiedAt, adoption: nil
        )
        try catalog.setDecision(.maybe, forPhoto: photo.id)
        try catalog.notePickLocalChange(
            assetID: photo.id, writable: true, size: photo.byteSize, mtime: photo.modifiedAt.timeIntervalSince1970
        )
        try catalog.notePickFailure(assetID: photo.id, failure: "access")
        try catalog.applyPickReads([read(.keep)])
        XCTAssertEqual(try catalog.decision(forPhoto: photo.id), .maybe)
        let status = try XCTUnwrap(catalog.pickStatus(forPhoto: photo.id))
        XCTAssertEqual(status.relation, .writeFailed)
        XCTAssertEqual(status.failure, "access")
        XCTAssertEqual(try catalog.photosAwaitingPickWrite(inLibrary: photo.libraryId), [photo.id])
    }

    /// Le fichier seul a bougé : sa valeur explicite devient la décision ; l'absence ne retire rien.
    func testAFileOnlyChangeIsAdoptedAndAbsenceRemovesNothing() throws {
        try catalog.setDecision(.keep, forPhoto: photo.id)
        try catalog.notePickWritten(
            assetID: photo.id, label: .keep, decision: .keep,
            observedSize: photo.byteSize, observedMTime: photo.modifiedAt, adoption: nil
        )
        try catalog.applyPickReads([read(.reject)])
        XCTAssertEqual(try catalog.decision(forPhoto: photo.id), .reject)
        XCTAssertEqual(try catalog.pickStatus(forPhoto: photo.id)?.relation, .synced)
        try catalog.applyPickReads([read(.absent)])
        XCTAssertEqual(try catalog.decision(forPhoto: photo.id), .reject)
        XCTAssertEqual(try catalog.pickStatus(forPhoto: photo.id)?.relation, .offerWrite)
    }

    /// Une valeur invalide n'est pas une décision, même quand Culling a changé aussi.
    func testAnInvalidLabelNeverReplacesTheLocalDecision() throws {
        try catalog.setDecision(.keep, forPhoto: photo.id)
        try catalog.notePickWritten(
            assetID: photo.id, label: .keep, decision: .keep,
            observedSize: photo.byteSize, observedMTime: photo.modifiedAt, adoption: nil
        )
        try catalog.setDecision(.maybe, forPhoto: photo.id)
        try catalog.notePickLocalChange(
            assetID: photo.id, writable: true, size: photo.byteSize, mtime: photo.modifiedAt.timeIntervalSince1970
        )
        try catalog.applyPickReads([read(.invalid)])
        XCTAssertEqual(try catalog.decision(forPhoto: photo.id), .maybe)
        XCTAssertEqual(try catalog.pickStatus(forPhoto: photo.id)?.relation, .invalid)
    }

    private func read(_ label: PickFileLabel) -> PickReadApply {
        PickReadApply(
            assetID: photo.id, kind: .label(label),
            size: photo.byteSize, mtime: photo.modifiedAt.timeIntervalSince1970
        )
    }
}
