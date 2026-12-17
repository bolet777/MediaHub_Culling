import XCTest
@testable import CullingCore

/// Slice 081 : `CaptureDayRange`, critère de date dans `FilterCriteria`, règle de collection v3.
final class DateFilterRuleTests: XCTestCase {
    private func day(_ text: String) -> CaptureDay { CaptureDay(isoText: text)! }

    private func photo(_ id: Int64, ext: String = "jpg") -> Photo {
        Photo(
            id: id, libraryId: 1, relativePath: "p/IMG_\(id).\(ext)", fileExtension: ext, byteSize: 10,
            modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .present
        )
    }

    // MARK: - T-Range

    func testTRange_OneBoundTwoBoundsSwappedBoundsAndInclusiveMembership() {
        let single = CaptureDayRange(from: day("2024-03-17"), to: nil)
        XCTAssertEqual(single, CaptureDayRange(day: day("2024-03-17")))
        XCTAssertEqual(CaptureDayRange(from: nil, to: day("2024-03-17")), single, "« au » seul : ce jour-là")
        XCTAssertNil(CaptureDayRange(from: nil, to: nil))
        XCTAssertTrue(single?.isSingleDay == true)

        let swapped = CaptureDayRange(day("2024-08-09"), day("2024-07-28"))
        XCTAssertEqual(swapped.from, day("2024-07-28"), "bornes inversées : échangées (Q3)")
        XCTAssertEqual(swapped.to, day("2024-08-09"))
        XCTAssertFalse(swapped.contains(day("2024-07-27")))
        XCTAssertTrue(swapped.contains(day("2024-07-28")), "borne « du » incluse")
        XCTAssertTrue(swapped.contains(day("2024-08-01")))
        XCTAssertTrue(swapped.contains(day("2024-08-09")), "borne « au » incluse")
        XCTAssertFalse(swapped.contains(day("2024-08-10")))
    }

    func testTRange_LeapYears() {
        let leap = CaptureDayRange(day("2024-02-28"), day("2024-03-01"))
        XCTAssertTrue(leap.contains(day("2024-02-29")))
        XCTAssertNil(CaptureDay(isoText: "2023-02-29"), "pas de 29 février hors année bissextile")
        XCTAssertNil(CaptureDay(isoText: "1900-02-29"), "1900 n'est pas bissextile")
        XCTAssertNotNil(CaptureDay(isoText: "2000-02-29"), "2000 l'est")
    }

    // MARK: - T-Match

    func testTMatch_APhotoWithoutDayNeverMatchesADateAndTheDayIsReadOnlyWhenNeeded() {
        let criteria = FilterCriteria(captureDays: CaptureDayRange(day("2024-07-28"), day("2024-08-09")))
        var reads = 0
        let dated = criteria.matches(
            photo: photo(1), decision: nil, hasKeyword: false, note: { .unrated(provenance: .none, differs: false, review: nil) },
            captureDate: { reads += 1; return .day(self.day("2024-08-09")) }
        )
        XCTAssertTrue(dated)
        XCTAssertFalse(criteria.matches(
            photo: photo(2), decision: nil, hasKeyword: false, note: { .unrated(provenance: .none, differs: false, review: nil) },
            captureDate: { reads += 1; return nil }
        ), "sans jour : jamais retenue")
        XCTAssertEqual(reads, 2)

        let none = FilterCriteria(decisions: [.keep])
        XCTAssertTrue(none.matches(
            photo: photo(3), decision: .keep, hasKeyword: false, note: { .unrated(provenance: .none, differs: false, review: nil) },
            captureDate: { reads += 1; return nil }
        ))
        XCTAssertEqual(reads, 2, "sans critère de date, le jour n'est pas lu")
    }

    func testTMatch_TheDateCountsInEmptinessSavabilityAndKeywordOnly() {
        let date = CaptureDayRange(day: day("2024-03-17"))
        XCTAssertFalse(FilterCriteria(captureDays: date).isEmpty)
        XCTAssertTrue(FilterCriteria(captureDays: date).isSavable)
        XCTAssertFalse(FilterCriteria(keyword: ["Lieux"], captureDays: date).isKeywordOnly, "mot-clé + date : pas la v1")
    }

    func testTMatch_TheContextCombinesTheDateWithTheOtherCriteria() {
        let context = FilterContext(
            photos: (1 ... 5).map { photo(Int64($0)) }, decisions: [1: .keep, 2: .keep, 3: .keep, 4: .reject],
            ratings: [:], ratingClears: [:], fileRatings: [:],
            captureDays: CaptureDaySnapshot(days: [1: day("2024-07-27"), 2: day("2024-07-28"), 3: day("2024-08-09"), 4: day("2024-08-01")])
        )
        let criteria = FilterCriteria(decisions: [.keep], captureDays: CaptureDayRange(day("2024-07-28"), day("2024-08-09")))
        XCTAssertEqual(context.matching(criteria, keywordIDs: []).map(\.id), [2, 3], "ET ; 5 n'a pas de jour")
    }

    // MARK: - T-Rule

    func testTRule_VersionThreeOnlyWithADateAndReadBackIdentically() throws {
        let criteria = FilterCriteria(
            decisions: [.keep], stars: .atLeast(3), keyword: ["Lieux"], name: "IMG", formats: [.jpeg],
            captureDays: CaptureDayRange(day("2024-07-28"), day("2024-08-09"))
        )
        let encoding = try XCTUnwrap(CollectionRule.encoding(of: criteria))
        XCTAssertEqual(encoding.version, CollectionRule.combinedWithDateVersion)
        XCTAssertEqual(encoding.version, 3)
        XCTAssertEqual(
            encoding.json,
            #"{"match":"all","rules":["#
                + #"{"field":"cull.decision","op":"in","value":["keep"]},"#
                + #"{"field":"cull.rating","op":"is","value":"atLeast:3"},"#
                + #"{"descendants":true,"field":"file.tag","op":"is","value":["Lieux"]},"#
                + #"{"field":"file.name","op":"contains","value":"IMG"},"#
                + #"{"field":"file.format","op":"in","value":["jpeg"]},"#
                + #"{"field":"file.captureDay","op":"between","value":{"from":"2024-07-28","to":"2024-08-09"}}"#
                + #"],"version":3}"#
        )
        XCTAssertEqual(CollectionRule.parse(version: 3, json: encoding.json), .combined(criteria))

        let alone = FilterCriteria(captureDays: CaptureDayRange(day: day("2024-03-17")))
        let aloneEncoding = try XCTUnwrap(CollectionRule.encoding(of: alone))
        XCTAssertEqual(aloneEncoding.version, 3)
        XCTAssertEqual(
            aloneEncoding.json,
            #"{"match":"all","rules":[{"field":"file.captureDay","op":"between","value":{"from":"2024-03-17","to":"2024-03-17"}}],"version":3}"#
        )
        XCTAssertEqual(CollectionRule.parse(version: 3, json: aloneEncoding.json), .combined(alone))

        let keywordAndDate = FilterCriteria(keyword: ["Lieux"], captureDays: CaptureDayRange(day: day("2024-03-17")))
        XCTAssertEqual(CollectionRule.encoding(of: keywordAndDate)?.version, 3, "mot-clé + date : v3, pas la v1")
    }

    func testTRule_MalformedVersionThreeRulesAreUnrecognized() {
        func rule(_ value: String, extra: String = "") -> String {
            #"{"match":"all","rules":[{"field":"file.captureDay","op":"between","value":"# + value + extra + #"}],"version":3}"#
        }
        let malformed = [
            rule(#"{"from":"2024-02-30","to":"2024-03-01"}"#),
            rule(#"{"from":"2024-08-09","to":"2024-07-28"}"#),
            rule(#"{"from":"2024-07-28"}"#),
            rule(#"{"from":"2024-07-28","to":"2024-08-09","tz":"UTC"}"#),
            rule(#"{"from":"2024-7-28","to":"2024-08-09"}"#),
            rule(#"{"from":20240728,"to":"2024-08-09"}"#),
            rule(#"["2024-07-28","2024-08-09"]"#),
            rule(#"{"from":"2024-07-28","to":"2024-08-09"}"#, extra: #","descendants":true"#),
            #"{"match":"all","rules":[{"field":"file.captureDay","op":"is","value":{"from":"2024-07-28","to":"2024-08-09"}}],"version":3}"#,
            #"{"match":"all","rules":[{"field":"file.captureDate","op":"between","value":{"from":"2024-07-28","to":"2024-08-09"}}],"version":3}"#,
            #"{"match":"all","rules":[{"field":"file.captureDay","op":"between","value":{"from":"2024-07-28","to":"2024-08-09"}},{"field":"file.captureDay","op":"between","value":{"from":"2024-07-28","to":"2024-08-09"}}],"version":3}"#,
            #"{"match":"all","rules":[{"field":"file.captureDay","op":"between","value":{"from":"2024-07-28","to":"2024-08-09"}}],"version":3,"x":1}"#,
            #"{"match":"any","rules":[{"field":"file.captureDay","op":"between","value":{"from":"2024-07-28","to":"2024-08-09"}}],"version":3}"#,
            #"{"match":"all","rules":[{"field":"cull.decision","op":"in","value":["keep"]}],"version":3}"#,
            #"{"match":"all","rules":[],"version":3}"#,
        ]
        for json in malformed {
            XCTAssertEqual(CollectionRule.parse(version: 3, json: json), .unrecognized, json)
        }
        let valid = rule(#"{"from":"2024-07-28","to":"2024-08-09"}"#)
        XCTAssertEqual(CollectionRule.parse(version: 2, json: valid.replacingOccurrences(of: "\"version\":3", with: "\"version\":2")), .unrecognized, "une date n'existe pas en v2")
        XCTAssertEqual(CollectionRule.parse(version: 2, json: valid), .unrecognized, "version déclarée et version du JSON doivent coïncider")
        XCTAssertEqual(
            CollectionRule.parse(version: 3, json: valid),
            .combined(FilterCriteria(captureDays: CaptureDayRange(day("2024-07-28"), day("2024-08-09"))))
        )
    }

    func testTRule_WithoutADateNothingChanges() {
        XCTAssertEqual(CollectionRule.encoding(of: FilterCriteria(decisions: [.keep]))?.version, 2)
        XCTAssertEqual(CollectionRule.encoding(of: FilterCriteria(keyword: ["Lieux"]))?.version, 1)
    }
}
