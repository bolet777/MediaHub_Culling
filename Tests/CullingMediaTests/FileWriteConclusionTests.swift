import CullingCore
import XCTest
@testable import CullingMedia

/// La conclusion d'une écriture ne dit « vérifiée » que si la relecture confirme la valeur demandée.
final class FileWriteConclusionTests: XCTestCase {
    func testAMatchingRereadVerifiesTheRequestedStars() {
        let result = FileWriteCoordination.conclusion(
            writerVerified: true, resume: .octetsPrepares, reread: .stars(2),
            requested: ValeurEcrite(etoiles: 2)!, writerFailure: nil
        )
        XCTAssertEqual(result.kind, .verified)
        XCTAssertNil(result.failure)
        XCTAssertEqual(result.imageToken, .stars(2))
    }

    func testADivergentRereadIsAPreservationFailureWithoutAToken() {
        let result = FileWriteCoordination.conclusion(
            writerVerified: true, resume: .octetsPrepares, reread: .stars(1),
            requested: ValeurEcrite(etoiles: 2)!, writerFailure: nil
        )
        XCTAssertEqual(result.kind, .failed)
        XCTAssertEqual(result.failure, .preservation)
        XCTAssertNil(result.imageToken)
    }

    func testAnUnreadableRereadIsNotVerified() {
        let result = FileWriteCoordination.conclusion(
            writerVerified: true, resume: .octetsPrepares, reread: .unreadable,
            requested: ValeurEcrite(etoiles: 2)!, writerFailure: nil
        )
        XCTAssertEqual(result.kind, .failed)
        XCTAssertEqual(result.failure, .unreadable)
        XCTAssertNil(result.imageToken)
    }

    func testAnExternalConflictStaysExternalEvenWhenTheRereadMatches() {
        let result = FileWriteCoordination.conclusion(
            writerVerified: true, resume: .externalConflict, reread: .stars(2),
            requested: ValeurEcrite(etoiles: 2)!, writerFailure: nil
        )
        XCTAssertEqual(result.kind, .failed)
        XCTAssertEqual(result.failure, .externalChange)
        XCTAssertNil(result.imageToken)
    }
}
