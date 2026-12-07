import XCTest
@testable import CullingCore

final class CapturePairRulesTests: XCTestCase {
    private func photo(_ id: Int64, _ path: String, library: Int64 = 1, ext: String? = nil) -> Photo {
        Photo(
            id: id, libraryId: library, relativePath: path,
            fileExtension: ext ?? (path as NSString).pathExtension.lowercased(),
            byteSize: 10, modifiedAt: Date(timeIntervalSince1970: 50), state: .present
        )
    }

    func testOneJPEGAndOneDNGInTheSameFolderAreACandidate() {
        let groups = CapturePairing.groups(photos: [
            photo(1, "prise/IMG_1001.JPG"), photo(2, "prise/IMG_1001.DNG"),
        ])
        XCTAssertEqual(groups.count, 1)
        XCTAssertTrue(groups[0].structurallyEligible)
        XCTAssertEqual(groups[0].jpegIDs, [1])
        XCTAssertEqual(groups[0].dngIDs, [2])
    }

    func testJPEGAndJpgAreTheSameFamilyAndTwoJPEGsAreNotACouple() {
        let groups = CapturePairing.groups(photos: [
            photo(1, "p/nom.jpg"), photo(2, "p/nom.jpeg"), photo(3, "p/nom.dng"),
        ])
        XCTAssertEqual(groups.count, 1)
        XCTAssertFalse(groups[0].structurallyEligible)
        XCTAssertEqual(Set(groups[0].jpegIDs), [1, 2])
    }

    func testTwoDNGsAreNotACouple() {
        let groups = CapturePairing.groups(photos: [
            photo(1, "p/nom.jpg"), photo(2, "p/nom.dng"), photo(3, "p/NOM.DNG"),
        ])
        XCTAssertFalse(groups[0].structurallyEligible)
        XCTAssertEqual(groups[0].dngIDs.count, 2)
    }

    func testAnotherFolderIsAnotherGroup() {
        let groups = CapturePairing.groups(photos: [
            photo(1, "a/nom.jpg"), photo(2, "b/nom.dng"),
        ])
        XCTAssertEqual(groups.count, 2)
        XCTAssertTrue(groups.allSatisfy { !$0.structurallyEligible })
    }

    func testStemIgnoresCaseAndUnicodeFormButFolderCaseStays() {
        let groups = CapturePairing.groups(photos: [
            photo(1, "Été/Photo.JPG"),
            photo(2, "Été/photo.dng"),
            photo(3, "été/photo.jpg", ext: "jpg"),
        ])
        let same = groups.filter { $0.folderKey == "Été".precomposedStringWithCanonicalMapping }
        XCTAssertEqual(same.count, 1)
        XCTAssertTrue(same[0].structurallyEligible)
    }

    func testFileModificationTimeIsNotAKey() {
        var early = photo(1, "p/a.jpg")
        var late = photo(2, "p/a.dng")
        early.modifiedAt = Date(timeIntervalSince1970: 1)
        late.modifiedAt = Date(timeIntervalSince1970: 9_000)
        XCTAssertTrue(CapturePairing.groups(photos: [late, early])[0].structurallyEligible)
    }

    func testInstantsTwoSecondsApartDoNotContradictAndALargerGapDoes() {
        let base = CaptureInstantParser.parse("2020:01:02 03:04:05")
        let exact = CaptureInstantParser.parse("2020:01:02 03:04:07")
        let over = CaptureInstantParser.parse("2020:01:02 03:04:07.001")
        XCTAssertEqual(CaptureFactsRules.relation(base, exact), .comparable(contradicts: false))
        XCTAssertEqual(CaptureFactsRules.relation(base, over), .comparable(contradicts: true))
        XCTAssertFalse(CaptureFactsRules.contradicts(
            CaptureFacts(instant: base), CaptureFacts(instant: exact)
        ))
        XCTAssertTrue(CaptureFactsRules.contradicts(
            CaptureFacts(instant: base), CaptureFacts(instant: over)
        ))
    }

    func testAMissingFieldIsNotAContradiction() {
        let instant = CaptureInstantParser.parse("2020:01:02 03:04:05")
        XCTAssertEqual(CaptureFactsRules.relation(instant, nil), .absent)
        XCTAssertFalse(CaptureFactsRules.contradicts(
            CaptureFacts(instant: instant, serial: "A"),
            CaptureFacts(uniqueID: "U")
        ))
    }

    func testNaiveAndOffsetClocksAreIncomparableAndNotAVeto() {
        let naive = CaptureInstantParser.parse("2020:01:02 03:04:05")
        let zoned = CaptureInstantParser.parse("2020:01:02 03:04:05+01:00")
        XCTAssertEqual(CaptureFactsRules.relation(naive, zoned), .incomparable)
        XCTAssertFalse(CaptureFactsRules.contradicts(
            CaptureFacts(instant: naive), CaptureFacts(instant: zoned)
        ))
    }

    func testEqualOffsetsAreComparableWithoutUsingTheMachineTimeZone() {
        let utc = CaptureInstantParser.parse("2020:01:02 03:04:05Z")
        let plus = CaptureInstantParser.parse("2020:01:02 04:04:05+01:00")
        XCTAssertEqual(CaptureFactsRules.relation(utc, plus), .comparable(contradicts: false))
        let far = CaptureInstantParser.parse("2020:01:02 03:04:08+00:00")
        XCTAssertEqual(CaptureFactsRules.relation(utc, far), .comparable(contradicts: true))
    }

    func testSerialAndUniqueIDContradictOnlyWhenBothSidesDiffer() {
        XCTAssertTrue(CaptureFactsRules.contradicts(
            CaptureFacts(serial: "ABC"), CaptureFacts(serial: "abc")
        ))
        XCTAssertFalse(CaptureFactsRules.contradicts(
            CaptureFacts(serial: "  "), CaptureFacts(serial: "ABC")
        ))
        XCTAssertTrue(CaptureFactsRules.contradicts(
            CaptureFacts(uniqueID: "U1"), CaptureFacts(uniqueID: "U2")
        ))
        XCTAssertFalse(CaptureFactsRules.contradicts(
            CaptureFacts(uniqueID: "U1"), CaptureFacts(serial: "U1")
        ))
    }

    func testCivilEpochDoesNotInventAZone() {
        let epoch = CaptureInstantParser.parse("1970:01:01 00:00:00")
        XCTAssertEqual(epoch, CaptureInstant(kind: .naive(milliseconds: 0)))
        XCTAssertNil(CaptureInstantParser.parse("2020:13:01 00:00:00"))
        XCTAssertNil(CaptureInstantParser.parse("pas une date"))
    }

    func testPublicationHidesTheDNGAndDescendingIsTheReverseOfEntries() {
        let photos = [
            photo(1, "a.jpg"), photo(2, "b.jpg"), photo(3, "c.dng"), photo(4, "c.jpg"),
        ]
        let pairs = [StoredCapturePair(
            libraryID: 1, folderKey: "", stemKey: "c", jpegAssetID: 4, dngAssetID: 3, separated: false
        )]
        let entries = BrowsePublication.entries(orderedPhotos: photos, pairs: pairs)
        XCTAssertEqual(entries.map(\.identity), [1, 2, 4])
        XCTAssertEqual(entries[2].kind, .couple)
        XCTAssertEqual(entries[2].memberIDs, [4, 3])
        let descending = BrowsePublication.entries(orderedPhotos: photos.reversed(), pairs: pairs)
        XCTAssertEqual(descending.map(\.identity), entries.map(\.identity).reversed())
    }

    func testASeparatedOrPartialPairIsNotGrouped() {
        let photos = [photo(1, "c.jpg"), photo(2, "c.dng")]
        let separated = StoredCapturePair(
            libraryID: 1, folderKey: "", stemKey: "c", jpegAssetID: 1, dngAssetID: 2, separated: true
        )
        let entries = BrowsePublication.entries(orderedPhotos: photos, pairs: [separated])
        XCTAssertEqual(entries.map(\.kind), [.single, .single])
        let jpegOnly = BrowsePublication.entries(
            orderedPhotos: [photos[0]], pairs: [StoredCapturePair(
                libraryID: 1, folderKey: "", stemKey: "c", jpegAssetID: 1, dngAssetID: 2, separated: false
            )]
        )
        XCTAssertEqual(jpegOnly.map(\.identity), [1])
        XCTAssertEqual(jpegOnly[0].kind, .single)
    }
}
