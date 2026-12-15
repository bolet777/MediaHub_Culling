import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 070 : la note d'un couple est celle de sa vignette, dans la grille comme dans l'inspecteur.
@MainActor
final class NoteDisplayFlowTests: XCTestCase {
    func testACoupleShowsTheJPEGRatingInTheGridAndTheInspector() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>2</xmp:Rating>"), shade: 0.4)
            .write(to: host.library.url("IMG_1001.jpg"))
        try host.library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        await host.open(photos: 2, displayed: 1)
        let jpeg = try host.id("IMG_1001.jpg")
        let dng = try host.id("IMG_1001.dng")
        host.model.selectedPhotoID = jpeg
        // Les montages de test n'indexent pas : la lecture du fichier est enregistrée comme le ferait l'indexeur.
        try XCTUnwrap(host.model.catalog).recordReadRatings([jpeg: Self.read(.stars(2))])
        await host.waitUntil { host.model.displayedRatingKey(jpeg) == 2 }
        XCTAssertNotEqual(host.model.displayedRatingKey(dng), 2, "le DNG n'a pas la note du JPEG")

        let grid = host.model.displayedRatingKeys[jpeg]
        let panel = inspector(host.model, couple: jpeg)
        XCTAssertEqual(grid, 2, "la vignette montre la note du JPEG")
        XCTAssertEqual(panel.rating, PhotoRating(2), "l'inspecteur montre la même note que la vignette")
        XCTAssertFalse(panel.ratingMixed)
        XCTAssertTrue(panel.ratingCaption.contains("DNG"), "l'écart avec le DNG est dit : \(panel.ratingCaption)")

        host.model.rate(PhotoRating(4))
        await host.waitUntil { host.model.displayedRatingKey(jpeg) == 4 && host.model.displayedRatingKey(dng) == 4 }
        let after = inspector(host.model, couple: jpeg)
        XCTAssertEqual(after.rating, PhotoRating(4))
        XCTAssertEqual(after.ratingCaption, CoreModelL10n.groupRatingStateName(PhotoRating(4)))
        XCTAssertEqual(host.model.displayedRatingKeys[jpeg], 4)
    }

    static func read(_ token: ExternalRatingToken) -> FileRatingRead {
        FileRatingRead(imageToken: token, imageFailed: false, sidecarToken: nil, sidecarFailed: false)
    }

    /// Même construction que `GroupActionPanel` pour un couple sélectionné seul.
    private func inspector(_ model: AppModel, couple identity: Int64) -> DecisionPanelState {
        DecisionPanelState.group(
            ids: model.actionTargetPhotoIDs(), decisions: model.decisions,
            ratingKeys: model.displayedRatingKeys, coupleIdentity: identity,
            canRelease: false, writeReport: nil
        )
    }
}
