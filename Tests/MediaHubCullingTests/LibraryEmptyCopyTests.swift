import XCTest
@testable import MediaHubCulling

final class LibraryEmptyCopyTests: XCTestCase {
    func testTheEmptyFolderMentionsDNGAndRefusesOtherRAW() {
        XCTAssertEqual(
            LibraryText.emptyFolderDetail,
            "Ce dossier ne contient aucune photo JPEG, HEIC, PNG, TIFF, GIF, WebP ou DNG. Les autres fichiers RAW ne sont pas pris en charge."
        )
    }
}
