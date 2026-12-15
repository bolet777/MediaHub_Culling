import CullingCore
import XCTest

final class FileRatingRulesTests: XCTestCase {
    func testOldAbsenceIsNotAnExplicitClear() {
        let absent = ExternalNote.none
        let shown = ExternalRatingRules.display(stars: nil, clearIdentity: nil, external: absent)
        XCTAssertEqual(shown, .unrated(provenance: .none, differs: false, review: nil))
        XCTAssertFalse(ExternalRatingRules.recordsClear(stars: nil, clearIdentity: nil, external: absent))
    }

    func testAFileStarIsShownUntilAnExplicitClearAndAReleaseReturnsIt() {
        let file = ExternalRatingRules.external(from: FileRatingRead(
            imageToken: .stars(4), imageFailed: false, sidecarToken: nil, sidecarFailed: false
        ))
        XCTAssertEqual(
            ExternalRatingRules.display(stars: nil, clearIdentity: nil, external: file),
            .stars(4, provenance: .file, differs: false, review: nil)
        )
        XCTAssertTrue(ExternalRatingRules.recordsClear(stars: nil, clearIdentity: nil, external: file))
        let cleared = ExternalRatingRules.display(stars: nil, clearIdentity: file.identity, external: file)
        XCTAssertEqual(cleared, .unrated(provenance: .culling, differs: false, review: nil))
        let changed = ExternalRatingRules.external(from: FileRatingRead(
            imageToken: .stars(2), imageFailed: false, sidecarToken: nil, sidecarFailed: false
        ))
        let conflict = ExternalRatingRules.display(stars: nil, clearIdentity: file.identity, external: changed)
        XCTAssertEqual(conflict, .unrated(provenance: .culling, differs: true, review: nil))
        XCTAssertEqual(
            ExternalRatingRules.display(stars: nil, clearIdentity: nil, external: changed),
            .stars(2, provenance: .file, differs: false, review: nil)
        )
    }

    func testReviewStatesStayOutOfBothOrdinaryFilters() {
        let cases: [(ExternalRatingToken, ReviewKind)] = [
            (.rejected, .rejected),
            (.invalid, .invalid),
            (.contradictory, .contradictory),
            (.unreadable, .unreadable),
            (.unsupported, .unsupported),
        ]
        for (token, kind) in cases {
            let external = ExternalRatingRules.external(from: FileRatingRead(
                imageToken: token, imageFailed: token == .unreadable, sidecarToken: nil, sidecarFailed: false
            ))
            let shown = ExternalRatingRules.display(stars: nil, clearIdentity: nil, external: external)
            XCTAssertEqual(shown.reviewKind, kind)
            XCTAssertNil(shown.starValue)
            XCTAssertFalse(NoteFilterChoice.unrated.matches(shown))
            XCTAssertFalse(NoteFilterChoice.atLeast(1).matches(shown))
            XCTAssertTrue(NoteFilterChoice.review.matches(shown))
        }
    }

    /// Slice 072 : un fichier annexe ne compte pas ; la note est celle de l'image.
    func testTheImageWinsOverASidecarAndAZeroIsUnratedWithFileProvenance() {
        let image = ExternalRatingRules.external(from: FileRatingRead(
            imageToken: .stars(3), imageFailed: false, sidecarToken: .stars(5), sidecarFailed: false
        ))
        XCTAssertEqual(image.source, .file)
        XCTAssertEqual(
            ExternalRatingRules.display(stars: nil, clearIdentity: nil, external: image).starValue, 3
        )
        let zero = ExternalRatingRules.external(from: FileRatingRead(
            imageToken: .zero, imageFailed: false, sidecarToken: nil, sidecarFailed: false
        ))
        let shown = ExternalRatingRules.display(stars: nil, clearIdentity: nil, external: zero)
        XCTAssertEqual(shown, .unrated(provenance: .file, differs: false, review: nil))
        XCTAssertTrue(NoteFilterChoice.unrated.matches(shown))
        XCTAssertFalse(ExternalRatingRules.recordsClear(stars: nil, clearIdentity: nil, external: zero))
    }

    /// Slice 072 : un annexe illisible ne rend pas la note de l'image « à vérifier ».
    func testAnUnreadableSidecarDoesNotHideTheImageNote() {
        let read = FileRatingRead(
            imageToken: .stars(4), imageFailed: false, sidecarToken: .unreadable, sidecarFailed: true
        )
        let external = ExternalRatingRules.external(from: read)
        XCTAssertEqual(external.source, .file)
        XCTAssertNil(external.review)
        XCTAssertEqual(ExternalRatingRules.display(stars: nil, clearIdentity: nil, external: external).starValue, 4)
    }

    func testCountsKeepReviewSeparateFromUnrated() {
        let notes = [
            DisplayedNote.unrated(provenance: .none, differs: false, review: nil),
            DisplayedNote.stars(4, provenance: .file, differs: false, review: nil),
            DisplayedNote.stars(4, provenance: .file, differs: false, review: .contradictory),
            DisplayedNote.review(.rejected),
        ]
        let counts = NoteFilterCounts.tally(notes)
        XCTAssertEqual(counts.unrated, 1)
        XCTAssertEqual(counts.atLeast[1], 1)
        XCTAssertEqual(counts.atLeast[4], 1)
        XCTAssertNil(counts.atLeast[5])
        XCTAssertEqual(counts.review, 2)
    }

    func testControlsOnlyContradictTheXMPRating() {
        XCTAssertEqual(ExternalRatingRules.token(xmp: "3", microsoft: "50", acdsee: "3"), .stars(3))
        XCTAssertEqual(ExternalRatingRules.token(xmp: "3", microsoft: "1", acdsee: "3"), .contradictory)
        XCTAssertEqual(ExternalRatingRules.token(xmp: "3", microsoft: "50", acdsee: "4"), .contradictory)
        XCTAssertEqual(ExternalRatingRules.token(xmp: nil, microsoft: "50", acdsee: nil), .contradictory)
        XCTAssertEqual(ExternalRatingRules.token(xmp: nil, microsoft: "0", acdsee: nil), .absent)
        XCTAssertEqual(ExternalRatingRules.token(xmp: "-1", microsoft: nil, acdsee: nil), .rejected)
        XCTAssertEqual(ExternalRatingRules.token(xmp: "-1", microsoft: "-1", acdsee: "-1"), .contradictory)
        XCTAssertEqual(ExternalRatingRules.token(xmp: "-1", microsoft: nil, acdsee: "-1"), .rejected)
        XCTAssertEqual(ExternalRatingRules.token(xmp: "9", microsoft: nil, acdsee: nil), .invalid)
        XCTAssertEqual(ExternalRatingRules.token(xmp: "0", microsoft: "0", acdsee: "0"), .zero)
    }
}
