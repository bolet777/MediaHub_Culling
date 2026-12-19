import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class CapturePairConsultationTests: XCTestCase {
    func testViewingTheDNGOpensThatFileAndKeepsTheEntry() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("IMG_1001.jpg")
        try host.library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        try host.library.addImage("seul.jpg")
        await host.open(photos: 3, displayed: 2)
        let jpeg = try host.id("IMG_1001.jpg")
        let dng = try host.id("IMG_1001.dng")
        let lone = try host.id("seul.jpg")
        host.model.selectedPhotoID = jpeg
        let target = host.model.actionTargetPhotoIDs()

        XCTAssertEqual(CoreModelL10n.capturePair(.viewJPEG), "Voir le JPEG")
        XCTAssertEqual(CoreModelL10n.capturePair(.viewDNG), "Voir le DNG")
        XCTAssertEqual(CoreModelL10n.capturePair(.separate), "Afficher séparément")
        XCTAssertEqual(CoreModelL10n.capturePair(.regroup), "Revenir au regroupement")
        XCTAssertEqual(CoreModelL10n.capturePair(.consultedDNG), "Consulté : DNG")

        host.model.consultDNG()
        XCTAssertEqual(host.model.selectedPhotoID, jpeg)
        XCTAssertEqual(host.model.actionTargetPhotoIDs(), target)
        XCTAssertEqual(host.model.consultedFile(forEntry: jpeg)?.id, dng)
        XCTAssertEqual(host.model.preview.photoID, dng)
        if case .failed = host.model.preview.phase {} else {
            XCTFail("le DNG illisible ne doit pas être remplacé par le JPEG")
        }

        host.model.openViewer()
        XCTAssertEqual(host.model.viewer.photoID, dng)
        host.model.consultJPEG()
        XCTAssertEqual(host.model.viewer.photoID, jpeg)
        XCTAssertEqual(host.model.preview.photoID, jpeg)
        host.model.consultDNG()
        XCTAssertEqual(host.model.viewer.photoID, dng)

        host.model.closeViewer()
        host.model.selectedPhotoID = lone
        host.model.markOrCompare()
        host.model.selectedPhotoID = jpeg
        host.model.consultDNG()
        host.model.markOrCompare()
        XCTAssertTrue(host.model.viewerSession.isComparing)
        XCTAssertEqual(host.model.comparison.photoID(of: .right), dng)
        XCTAssertFalse(host.model.comparison.isRemoved(.right))

        host.model.toggleFormatFilter(.jpeg)
        XCTAssertFalse(host.model.displayedPhotos.contains { $0.id == dng })
        if host.model.viewerSession.isComparing {
            XCTAssertTrue(host.model.comparison.isRemoved(.right))
            XCTAssertEqual(host.model.comparison.photoID(of: .right), dng)
        }
        host.model.closeComparison()
        host.model.clearAllFilters()
        host.model.selectedPhotoID = jpeg
        host.model.showSeparately()
        XCTAssertTrue(host.model.displayedPhotos.contains { $0.id == dng })
        XCTAssertEqual(host.model.selection.order.last, jpeg)
        host.model.regroup()
        XCTAssertFalse(host.model.displayedPhotos.contains { $0.id == dng })
        XCTAssertEqual(host.model.selectedPhotoID, jpeg)
    }
}
