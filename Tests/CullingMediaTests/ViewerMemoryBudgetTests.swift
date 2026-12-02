import CullingMedia
import XCTest

/// Slice 010 (T006) : le budget partagé des pleines résolutions, **avec des chiffres**, sans aucun décodage.
/// Il compte des pixels pondérés ; il ne prétend pas mesurer la mémoire réelle (voir `ViewerMemoryBudget`).
final class ViewerMemoryBudgetTests: XCTestCase {
    private func granted(_ outcome: ViewerMemoryBudget.Outcome, file: StaticString = #filePath, line: UInt = #line) -> ViewerMemoryBudget.Ticket? {
        guard case let .granted(ticket) = outcome else {
            XCTFail("réservation refusée : \(outcome)", file: file, line: line)
            return nil
        }
        return ticket
    }

    func testAReservationWithinTheBudgetIsGrantedAndCounted() {
        let budget = ViewerMemoryBudget(total: 100)
        XCTAssertTrue(budget.isEmpty)
        XCTAssertNotNil(granted(budget.reserve(48, owner: .left)))
        XCTAssertEqual(budget.inUse, 48)
        XCTAssertNotNil(granted(budget.reserve(52, owner: .right)), "48 + 52 = 100 : exactement le budget")
        XCTAssertEqual(budget.inUse, 100)
        XCTAssertEqual(budget.peakInUse, 100)
    }

    func testAReservationBeyondTheBudgetIsRefusedWithTheFiguresAndChangesNothing() {
        let budget = ViewerMemoryBudget(total: 100)
        _ = granted(budget.reserve(48, owner: .left))
        let outcome = budget.reserve(56, owner: .right)
        XCTAssertEqual(outcome, .refused(requested: 56, others: 48, total: 100), "48 + 56 = 104 > 100")
        XCTAssertEqual(budget.inUse, 48, "un refus ne réserve rien et n'évince rien")
        XCTAssertEqual(budget.current.map(\.owner), [.left], "jamais d'éviction silencieuse de l'autre volet")
    }

    func testTheRefusalCanBePredictedWithoutReservingFromTheImagesTheOtherPaneKeeps() throws {
        let budget = ViewerMemoryBudget(total: 100)
        let kept = try XCTUnwrap(granted(budget.reserve(48, owner: .left)))
        XCTAssertNil(
            budget.refusal(forWeight: 56, owner: .right),
            "un décodage en cours n'est pas une image conservée : il finira avant celui-ci (un seul décodage à la fois)"
        )
        budget.settle(kept)
        let refusal = budget.refusal(forWeight: 56, owner: .right)
        XCTAssertEqual(refusal?.requested, 56)
        XCTAssertEqual(refusal?.others, 48)
        XCTAssertEqual(refusal?.total, 100)
        XCTAssertNil(budget.refusal(forWeight: 52, owner: .right))
        XCTAssertNil(budget.refusal(forWeight: 90, owner: .left), "son propre billet conservé serait remplacé")
        XCTAssertEqual(budget.inUse, 48, "le pré-contrôle ne réserve rien")
    }

    func testAPaneNeverHoldsTwoSettledFullResolutionsItsNewReservationReplacesTheOldOne() throws {
        let budget = ViewerMemoryBudget(total: 100)
        let first = try XCTUnwrap(granted(budget.reserve(60, owner: .left)))
        budget.settle(first)
        _ = granted(budget.reserve(30, owner: .right))
        // Le volet gauche demande une autre photo de 65 : 60 est remplacé (60 → 65), 65 + 30 = 95 ≤ 100.
        XCTAssertNotNil(granted(budget.reserve(65, owner: .left)))
        XCTAssertEqual(budget.inUse, 95)
        XCTAssertEqual(budget.current.filter { $0.owner == .left }.count, 1)
        // Le remplacement n'est pas un moyen de tout accorder : 75 + 30 = 105 > 100 est refusé.
        let outcome = budget.reserve(75, owner: .left)
        XCTAssertEqual(outcome, .refused(requested: 75, others: 30 + 65, total: 100), "le décodage en cours de ce volet compte")
    }

    func testAnInFlightDecodeOfThePaneCountsAndIsNeverReplaced() throws {
        let budget = ViewerMemoryBudget(total: 100)
        // Décodage annulé mais encore en cours (ImageIO ne s'interrompt pas) : le billet reste.
        let inFlight = try XCTUnwrap(granted(budget.reserve(60, owner: .left)))
        XCTAssertEqual(budget.reserve(50, owner: .left), .refused(requested: 50, others: 60, total: 100))
        XCTAssertEqual(budget.inUse, 60)
        budget.release(inFlight) // sa fin réelle
        XCTAssertNotNil(granted(budget.reserve(50, owner: .left)))
    }

    func testReleaseGivesTheWeightBackAndIsIdempotent() throws {
        let budget = ViewerMemoryBudget(total: 100)
        let ticket = try XCTUnwrap(granted(budget.reserve(40, owner: .left)))
        _ = granted(budget.reserve(40, owner: .right))
        budget.release(ticket)
        XCTAssertEqual(budget.inUse, 40)
        budget.release(ticket)
        budget.release(nil)
        XCTAssertEqual(budget.inUse, 40, "rendre deux fois, ou rendre rien, ne change rien")
        XCTAssertNotNil(granted(budget.reserve(60, owner: .left)), "40 + 60 = 100 : le poids rendu est de nouveau disponible")
    }

    func testReleasingTheSettledTicketsOfAPaneKeepsItsDecodesInFlightAndTheOtherPane() throws {
        let budget = ViewerMemoryBudget(total: 1_000)
        let settled = try XCTUnwrap(granted(budget.reserve(100, owner: .left)))
        budget.settle(settled)
        let inFlight = try XCTUnwrap(granted(budget.reserve(200, owner: .right)))
        _ = inFlight
        budget.releaseSettled(owner: .left)
        XCTAssertEqual(budget.current.map(\.owner), [.right], "le billet conservé du volet gauche est rendu, pas celui de l'autre volet")
        XCTAssertEqual(budget.inUse, 200)
    }

    func testAStaleSettleDoesNothingOnceTheTicketWasReleased() throws {
        let budget = ViewerMemoryBudget(total: 100)
        let ticket = try XCTUnwrap(granted(budget.reserve(40, owner: .left)))
        budget.release(ticket)
        budget.settle(ticket)
        XCTAssertTrue(budget.isEmpty, "un billet rendu ne revient pas à la vie")
    }

    func testTheWeightNeverOverflows() {
        let budget = ViewerMemoryBudget(total: Int.max)
        _ = granted(budget.reserve(Int.max - 1, owner: .left))
        XCTAssertEqual(budget.reserve(Int.max, owner: .right), .refused(requested: Int.max, others: Int.max - 1, total: Int.max))
    }

    func testTheJournalNeverShowsMoreThanTheBudgetInUseAndEndsEmpty() throws {
        let budget = ViewerMemoryBudget(total: 100)
        var tickets: [ViewerMemoryBudget.Ticket] = []
        for (weight, owner) in [(40, ViewerPane.left), (50, .right), (30, .left), (70, .right), (10, .left)] {
            if case let .granted(ticket) = budget.reserve(weight, owner: owner) {
                budget.settle(ticket)
                tickets.append(ticket)
            }
        }
        for event in budget.journal {
            switch event {
            case let .reserved(_, _, _, inUse), let .released(_, inUse): XCTAssertLessThanOrEqual(inUse, 100)
            default: break
            }
        }
        XCTAssertLessThanOrEqual(budget.peakInUse, 100)
        tickets.forEach { budget.release($0) }
        XCTAssertTrue(budget.isEmpty, "registre vide à la fin")
        XCTAssertEqual(budget.inUse, 0)
    }

    func testTheSharedResourcesUseTheDocumentedDefaults() {
        let shared = ViewerSharedResources()
        XCTAssertEqual(shared.budget.total, ViewerImageLoader.defaultPixelLimit, "100 millions de pixels pondérés")
        XCTAssertEqual(shared.fitDecodes, 2, "au plus deux décodages ajustés à la fois pour les deux volets")
    }
}
