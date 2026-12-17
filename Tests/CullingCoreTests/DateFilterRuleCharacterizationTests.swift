import XCTest
@testable import CullingCore

/// Slice 081, caractérisation (écrite et verte **avant** tout changement de `Sources/`).
/// CT-1 : le JSON des règles sans date est figé octet pour octet ; la version 3 ne doit jamais le changer.
/// CT-2 : ce qu'une version de l'app sans la v3 fait d'une règle de date : non reconnue, conservée.
final class DateFilterRuleCharacterizationTests: XCTestCase {
    private func json(_ criteria: FilterCriteria) -> String? { CollectionRule.encoding(of: criteria)?.json }
    private func version(_ criteria: FilterCriteria) -> Int? { CollectionRule.encoding(of: criteria)?.version }

    // MARK: - CT-1 Encodage v1 et v2 figé

    func testCT1_EachFieldAloneIsEncodedExactlyAsBefore() {
        XCTAssertEqual(version(FilterCriteria(decisions: [.reject, .keep])), 2)
        XCTAssertEqual(
            json(FilterCriteria(decisions: [.reject, .keep])),
            #"{"match":"all","rules":[{"field":"cull.decision","op":"in","value":["keep","reject"]}],"version":2}"#
        )
        XCTAssertEqual(
            json(FilterCriteria(stars: .atLeast(3))),
            #"{"match":"all","rules":[{"field":"cull.rating","op":"is","value":"atLeast:3"}],"version":2}"#
        )
        XCTAssertEqual(
            json(FilterCriteria(stars: .unrated)),
            #"{"match":"all","rules":[{"field":"cull.rating","op":"is","value":"unrated"}],"version":2}"#
        )
        XCTAssertEqual(
            json(FilterCriteria(name: "tour/eiffel")),
            #"{"match":"all","rules":[{"field":"file.name","op":"contains","value":"tour/eiffel"}],"version":2}"#
        )
        XCTAssertEqual(
            json(FilterCriteria(formats: [.dng, .jpeg])),
            #"{"match":"all","rules":[{"field":"file.format","op":"in","value":["jpeg","dng"]}],"version":2}"#
        )
        XCTAssertEqual(version(FilterCriteria(keyword: ["Lieux", "Paris"])), 1, "un mot-clé seul reste la v1")
        XCTAssertEqual(
            json(FilterCriteria(keyword: ["Lieux", "Paris"])),
            #"{"match":"all","rules":[{"descendants":true,"field":"file.tag","op":"is","value":["Lieux","Paris"]}],"version":1}"#
        )
    }

    func testCT1_AllFieldsTogetherAreEncodedExactlyAsBefore() {
        let criteria = FilterCriteria(
            decisions: [.undecided, .maybe], stars: .review, keyword: ["Lieux"], name: "IMG", formats: [.heic, .png]
        )
        XCTAssertEqual(version(criteria), 2)
        XCTAssertEqual(
            json(criteria),
            #"{"match":"all","rules":["#
                + #"{"field":"cull.decision","op":"in","value":["maybe","none"]},"#
                + #"{"field":"cull.rating","op":"is","value":"review"},"#
                + #"{"descendants":true,"field":"file.tag","op":"is","value":["Lieux"]},"#
                + #"{"field":"file.name","op":"contains","value":"IMG"},"#
                + #"{"field":"file.format","op":"in","value":["heic","png"]}"#
                + #"],"version":2}"#
        )
    }

    // MARK: - CT-2 Lecture stricte

    func testCT2_ADateFieldInAVersionTwoRuleIsUnrecognized() {
        let json = #"{"match":"all","rules":[{"field":"file.captureDay","op":"between","value":{"from":"2024-07-28","to":"2024-08-09"}}],"version":2}"#
        XCTAssertEqual(CollectionRule.parse(version: 2, json: json), .unrecognized)
    }

    func testCT2_AVersionThreeRuleWithoutADateIsUnrecognized() {
        let dated = #"{"match":"all","rules":[{"field":"file.captureDay","op":"between","value":{"from":"2024-07-28","to":"2024-08-09"}}],"version":3}"#
        let plain = #"{"match":"all","rules":[{"field":"cull.decision","op":"in","value":["keep"]}],"version":3}"#
        XCTAssertEqual(CollectionRule.parse(version: 3, json: plain), .unrecognized, "v3 sans date")
        XCTAssertEqual(
            CollectionRule.parse(version: 2, json: plain.replacingOccurrences(of: "\"version\":3", with: "\"version\":2")),
            .combined(FilterCriteria(decisions: [.keep])), "témoin : la même règle en v2 est reconnue"
        )
        // Avant la slice 081, une app **sans** la v3 laissait cette collection non reconnue, conservée, jamais évaluée
        // (assertion verte sur le code d'avant). La slice la reconnaît : seule assertion changée, voir verification.md.
        XCTAssertEqual(
            CollectionRule.parse(version: 3, json: dated),
            .combined(FilterCriteria(captureDays: CaptureDayRange(CaptureDay(isoText: "2024-07-28")!, CaptureDay(isoText: "2024-08-09")!)))
        )
    }
}
