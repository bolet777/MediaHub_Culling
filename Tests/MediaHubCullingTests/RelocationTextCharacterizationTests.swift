import CullingCore
@testable import MediaHubCulling
import XCTest

/// Chantier 8 (B4) : fige ce que disent l'avis de rapprochement et ses textes avant le déplacement de
/// `RelocationNotice` et `RelocationText` dans leur propre fichier. Textes purs, sans fenêtre.
final class RelocationTextCharacterizationTests: XCTestCase {
    func testTheNoticeAppearsOnlyWhenTheDiscoveryHasSomethingToSay() {
        XCTAssertNil(RelocationNotice(.none))
        XCTAssertEqual(RelocationNotice(RelocationSummary(setAside: 2)), .summary(RelocationSummary(setAside: 2)))
        XCTAssertEqual(RelocationNotice(RelocationSummary(relocated: 3)), .summary(RelocationSummary(relocated: 3)))
        XCTAssertEqual(
            RelocationNotice(RelocationSummary(relocated: 3, skipped: .unreadableFolders)),
            .skipped(.unreadableFolders),
            "une découverte écartée l'emporte sur ses comptes"
        )
    }

    func testTheSuspectFolderNoticeGivesBothCountsInTheReadingLocale() {
        let text = RelocationText.notice(.skipped(.suspectFolder(seen: 10, known: 1234)))
        XCTAssertTrue(text.contains(1234.formatted(.number.locale(AppLocale.formatting))), text)
        XCTAssertFalse(text.contains("1234"), "le nombre connu passe par la locale : \(text)")
    }

    func testASummaryNoticeSaysTheCountsAndAnEmptySummarySaysNothing() {
        XCTAssertEqual(RelocationText.notice(.summary(.none)), "")
        let aside = RelocationText.notice(.summary(RelocationSummary(setAside: 2)))
        XCTAssertFalse(aside.isEmpty)
        XCTAssertTrue(aside.contains("2"), aside)
        let both = RelocationText.notice(.summary(RelocationSummary(relocated: 5, setAside: 1, replaced: 1)))
        XCTAssertNotEqual(both, aside)
        XCTAssertTrue(both.contains("5"), both)
    }
}
