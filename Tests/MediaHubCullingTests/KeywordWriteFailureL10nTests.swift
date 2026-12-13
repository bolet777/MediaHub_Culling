import CullingCore
import CullingMedia
import XCTest

@testable import MediaHubCulling

final class KeywordWriteFailureL10nTests: XCTestCase {
    override func setUp() {
        super.setUp()
        AppLocale.useFrenchForTests()
        L10n.resetForTests()
    }

    func testStoredCodeRendersPriorFrenchPhrase() {
        XCTAssertEqual(
            KeywordWriteL10n.failureMessage(storedCode: "hierarchyNotWritten"),
            "la hiérarchie n'est pas écrite"
        )
    }

    func testLegacyFrenchRowStillRendersSamePhrase() {
        XCTAssertEqual(
            KeywordWriteL10n.failureMessage(storedCode: "la hiérarchie n'est pas écrite"),
            "la hiérarchie n'est pas écrite"
        )
    }

    func testUnknownStoredValueUsesGenericLocalizedMessage() {
        let message = KeywordWriteL10n.failureMessage(storedCode: "valeur-inconnue-050")
        XCTAssertFalse(message.isEmpty)
        XCTAssertFalse(message.contains("valeur-inconnue-050"))
        XCTAssertEqual(message, L10n.text("KeywordWriteFailure.unknown"))
    }
}