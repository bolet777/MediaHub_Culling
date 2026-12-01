import XCTest
@testable import CullingCore

/// Normalisation et consolidation des mots-clés sur des valeurs brutes, sans
/// fichier ni base (`contracts/lecture-mots-cles.md`, sections 5 à 8).
final class KeywordNormalizationTests: XCTestCase {
    private func raw(
        _ field: KeywordField, _ value: String, _ container: KeywordContainer = .image, ord: Int = 0
    ) -> RawKeyword {
        RawKeyword(container: container, field: field, ord: ord, value: value)
    }

    private func assigned(_ raws: [RawKeyword]) -> [String] {
        KeywordConsolidator.consolidate(raws).assigned
            .map { "\($0.displayText) [\($0.sources.text)]" }.sorted()
    }

    // MARK: - Doublons entre champs et entre valeurs (F01, F19)

    func testSamePathWrittenInFourFieldsIsOneKeywordAndItsAncestorIsNotAssigned() {
        let result = KeywordConsolidator.consolidate([
            raw(.dcSubject, "Architecture"),
            raw(.hierarchicalSubject, "Lieux|Architecture"),
            raw(.digiKamTagsList, "Lieux/Architecture"),
            raw(.microsoftLastKeyword, "Lieux/Architecture"),
        ])
        XCTAssertEqual(result.assigned.map(\.displayText), ["Lieux › Architecture"])
        XCTAssertEqual(result.tags.count, 2, "le chemin lu et son ancêtre « Lieux »")
        let ancestor = result.tags.first { $0.components == ["Lieux"] }
        XCTAssertEqual(ancestor?.assigned, false)
        XCTAssertEqual(result.anomalies, 0)
    }

    func testDuplicateValuesAndWhitespaceVariantsAreOneKeyword() {
        XCTAssertEqual(assigned([
            raw(.dcSubject, "Paris", ord: 0), raw(.dcSubject, "Paris", ord: 1), raw(.dcSubject, "  Paris  ", ord: 2),
            raw(.digiKamTagsList, "Paris"),
            raw(.dcSubject, "Pa\tris", ord: 3),
        ]), ["Pa ris [image]", "Paris [image]"], "l'espace interne compte : « Pa ris » est un autre mot")
        XCTAssertEqual(assigned([raw(.dcSubject, "Paris  Nord"), raw(.dcSubject, "Paris Nord", ord: 1)]), ["Paris Nord [image]"],
                       "espaces doublés réduits")
    }

    // MARK: - Casse, Unicode, accents

    func testCaseDoesNotDistinguishAndTiesFavorTheCapitalLetter() {
        XCTAssertEqual(assigned([raw(.dcSubject, "architecture"), raw(.dcSubject, "ARCHITECTURE", ord: 1)]),
                       ["ARCHITECTURE [image]"], "orthographes également fréquentes : comparaison binaire, majuscule d'abord")
        XCTAssertEqual(assigned([raw(.dcSubject, "Architecture"), raw(.dcSubject, "architecture", ord: 1), raw(.dcSubject, "Architecture", ord: 2)]),
                       ["Architecture [image]"], "la plus fréquente d'abord")
        XCTAssertEqual(assigned([raw(.dcSubject, "architecture"), raw(.dcSubject, "Architecture", ord: 1)]),
                       ["Architecture [image]"], "« Architecture » avant « architecture »")
    }

    func testComposedAndDecomposedFormsAreOneKeywordButAccentsAreKept() {
        let composed = "\u{00C9}glise", decomposed = "E\u{0301}glise"
        XCTAssertNotEqual(Array(composed.utf8), Array(decomposed.utf8), "les octets diffèrent")
        let both = KeywordConsolidator.consolidate([raw(.dcSubject, composed), raw(.dcSubject, decomposed, ord: 1)])
        XCTAssertEqual(both.assigned.count, 1)
        XCTAssertEqual(both.assigned[0].components, [composed], "stockée en forme NFC")
        XCTAssertEqual(Array(both.assigned[0].components[0].utf8), Array(composed.utf8))

        let accents = KeywordConsolidator.consolidate([raw(.dcSubject, "Eglise"), raw(.dcSubject, composed, ord: 1)])
        XCTAssertEqual(accents.assigned.count, 2, "« Eglise » et « Église » sont deux mots-clés")
        XCTAssertEqual(
            KeywordNormalization.key(of: ["église"]), KeywordNormalization.key(of: [composed]),
            "casse et forme Unicode ignorées ensemble"
        )
        XCTAssertNotEqual(KeywordNormalization.key(of: ["eglise"]), KeywordNormalization.key(of: [composed]))
    }

    // MARK: - Séparateurs : aucune hiérarchie déduite d'un champ plat (F07)

    func testFlatKeywordContainingSeparatorsIsASingleComponent() {
        let result = KeywordConsolidator.consolidate([
            raw(.dcSubject, "Lieux/Architecture"), raw(.dcSubject, "a|b", ord: 1),
        ])
        XCTAssertEqual(result.assigned.map(\.components).sorted { $0[0] < $1[0] }, [["Lieux/Architecture"], ["a|b"]])
        XCTAssertEqual(result.tags.count, 2, "aucun ancêtre : rien n'a été découpé")
        XCTAssertNotEqual(result.assigned[0].pathKey, KeywordNormalization.key(of: ["Lieux", "Architecture"]))
        XCTAssertEqual(result.assigned[0].depth, 1)
    }

    func testFlatKeywordIsNeverMergedByItsContentWithTheHierarchicalPathItNames() {
        // « Lieux/Architecture » à plat et le chemin Lieux › Architecture : deux mots-clés.
        let result = KeywordConsolidator.consolidate([
            raw(.dcSubject, "Lieux/Architecture"), raw(.digiKamTagsList, "Lieux/Architecture"),
        ])
        XCTAssertEqual(
            result.assigned.map { "\($0.displayText) [\($0.sources.text)]" }.sorted(),
            ["Lieux › Architecture [image]", "Lieux/Architecture [image]"]
        )
    }

    func testEachFieldUsesItsOwnSeparator() {
        XCTAssertEqual(assigned([raw(.hierarchicalSubject, "Lieux|Architecture")]), ["Lieux › Architecture [image]"])
        XCTAssertEqual(assigned([raw(.hierarchicalSubject, "Lieux/Architecture")]), ["Lieux/Architecture [image]"],
                       "« / » n'est pas le séparateur de lr:hierarchicalSubject")
        XCTAssertEqual(assigned([raw(.digiKamTagsList, "Lieux|Architecture")]), ["Lieux|Architecture [image]"],
                       "« | » n'est pas le séparateur de digiKam:TagsList")
        XCTAssertEqual(assigned([raw(.microsoftLastKeyword, "Lieux/Architecture")]), ["Lieux › Architecture [image]"])
    }

    // MARK: - Valeurs invalides (F18)

    func testEmptyComponentsAndBlankValuesAreIgnoredAndCounted() {
        let result = KeywordConsolidator.consolidate([
            raw(.hierarchicalSubject, "Lieux||Architecture"), raw(.hierarchicalSubject, "|", ord: 1),
            raw(.dcSubject, "   "), raw(.dcSubject, "Paris", ord: 1), raw(.dcSubject, "\u{1F}\t", ord: 2),
        ])
        XCTAssertEqual(result.assigned.map(\.displayText), ["Paris"])
        XCTAssertEqual(result.anomalies, 4)
        XCTAssertEqual(result.tags.count, 1, "un chemin invalide ne laisse aucun ancêtre")
    }

    func testControlCharactersAreRemovedAndWhitespaceControlsBecomeSpaces() {
        XCTAssertEqual(KeywordNormalization.components(of: "Lieux\u{1F}Architecture", separator: nil), ["LieuxArchitecture"],
                       "U+001F est retiré : il ne peut pas fabriquer une séparation")
        XCTAssertEqual(KeywordNormalization.components(of: "a\nb", separator: nil), ["a b"])
        XCTAssertEqual(KeywordNormalization.components(of: "a\u{0007}b", separator: nil), ["ab"])
    }

    // MARK: - Absorption d'un mot-clé plat : correspondance non ambiguë seulement

    func testFlatKeywordIsAbsorbedByTheOnlyPathEndingWithItsName() {
        XCTAssertEqual(
            assigned([raw(.dcSubject, "architecture"), raw(.digiKamTagsList, "Lieux/Architecture")]),
            ["Lieux › Architecture [image]"]
        )
    }

    func testFlatKeywordIsKeptWhenSeveralPathsEndWithItsName() {
        let result = KeywordConsolidator.consolidate([
            raw(.dcSubject, "Architecture"),
            raw(.digiKamTagsList, "Lieux/Architecture"), raw(.digiKamTagsList, "Styles/Architecture", ord: 1),
        ])
        XCTAssertEqual(
            result.assigned.map(\.displayText).sorted(),
            ["Architecture", "Lieux › Architecture", "Styles › Architecture"],
            "deux chemins finissent par « Architecture » : aucune correspondance non ambiguë, les distinctions sont conservées"
        )
    }

    func testFlatKeywordMatchingOnlyAnIntermediateComponentStaysFirstLevel() {
        let result = KeywordConsolidator.consolidate([
            raw(.dcSubject, "Lieux"), raw(.digiKamTagsList, "Lieux/Architecture"),
        ])
        XCTAssertEqual(result.assigned.map(\.displayText).sorted(), ["Lieux", "Lieux › Architecture"])
        XCTAssertEqual(KeywordConsolidator.consolidate([raw(.dcSubject, "Paris"), raw(.digiKamTagsList, "Lieux/Paris/Gare")])
            .assigned.map(\.displayText).sorted(), ["Lieux › Paris › Gare", "Paris"],
                       "« Paris » n'est que la composante intermédiaire de Lieux › Paris › Gare")
    }

    func testFlatKeywordMatchingAFirstLevelHierarchicalPathIsThatPathNotAnAbsorption() {
        let result = KeywordConsolidator.consolidate([
            raw(.dcSubject, "Architecture"), raw(.hierarchicalSubject, "Architecture"),
            raw(.hierarchicalSubject, "Lieux|Architecture", ord: 1), raw(.hierarchicalSubject, "Styles|Architecture", ord: 2),
        ])
        XCTAssertEqual(result.assigned.map(\.displayText).sorted(), ["Architecture", "Lieux › Architecture", "Styles › Architecture"])
    }

    // MARK: - Réunion de l'image et du sidecar, provenance conservée

    func testSourcesAreUnitedAndEveryKeywordKeepsItsOwnProvenance() {
        XCTAssertEqual(assigned([
            raw(.dcSubject, "Architecture", .image),
            raw(.dcSubject, "Paris", .sidecar),
        ]), ["Architecture [image]", "Paris [sidecar]"], "un sidecar ne masque pas l'image")
    }

    func testAKeywordInBothSourcesIsShownOnceWithBothProvenances() {
        let result = KeywordConsolidator.consolidate([
            raw(.dcSubject, "Paris", .image), raw(.dcSubject, "paris", .sidecar),
            raw(.digiKamTagsList, "Lieux/Architecture", .sidecar),
        ])
        XCTAssertEqual(result.assigned.map { "\($0.displayText) [\($0.sources.text)]" }.sorted(),
                       ["Lieux › Architecture [sidecar]", "Paris [image et sidecar]"])
    }

    func testFlatKeywordOfTheImageIsAbsorbedByAUniquePathOfTheSidecarAndKeepsBothSources() {
        XCTAssertEqual(
            assigned([raw(.dcSubject, "Architecture", .image), raw(.digiKamTagsList, "Lieux/Architecture", .sidecar)]),
            ["Lieux › Architecture [image et sidecar]"]
        )
        XCTAssertEqual(
            assigned([
                raw(.dcSubject, "Architecture", .image),
                raw(.digiKamTagsList, "Lieux/Architecture", .sidecar), raw(.digiKamTagsList, "Styles/Architecture", .image),
            ]),
            ["Architecture [image]", "Lieux › Architecture [sidecar]", "Styles › Architecture [image]"],
            "deux chemins, toutes sources réunies : pas d'absorption"
        )
    }

    func testAncestorsCarryTheSourcesOfTheirDescendants() {
        let result = KeywordConsolidator.consolidate([
            raw(.digiKamTagsList, "Lieux/Architecture/Gothique", .image),
            raw(.digiKamTagsList, "Lieux/Paris", .sidecar),
        ])
        XCTAssertEqual(result.tags.first { $0.components == ["Lieux"] }?.sources, .both)
        XCTAssertEqual(result.tags.first { $0.components == ["Lieux", "Architecture"] }?.sources, .image)
    }

    // MARK: - Hiérarchie et ancêtres (F06, F20)

    func testAncestorsOfAPathAreAddedUnassignedUnlessAlsoRead() {
        let only = KeywordConsolidator.consolidate([raw(.digiKamTagsList, "Lieux/Architecture/Gothique")])
        XCTAssertEqual(only.tags.map { "\($0.displayText):\($0.assigned)" },
                       ["Lieux:false", "Lieux › Architecture:false", "Lieux › Architecture › Gothique:true"])
        let both = KeywordConsolidator.consolidate([
            raw(.digiKamTagsList, "Lieux/Architecture/Gothique"), raw(.digiKamTagsList, "Lieux/Architecture", ord: 1),
        ])
        XCTAssertEqual(both.tags.first { $0.components == ["Lieux", "Architecture"] }?.assigned, true)
        XCTAssertEqual(both.tags.count, 3)
    }

    func testTwoBranchesWithTheSameNameAreTwoKeywords() {
        let result = KeywordConsolidator.consolidate([
            raw(.digiKamTagsList, "Lieux/Architecture"), raw(.digiKamTagsList, "Styles/Architecture", ord: 1),
        ])
        XCTAssertEqual(result.assigned.map(\.displayText).sorted(), ["Lieux › Architecture", "Styles › Architecture"])
        XCTAssertNotEqual(result.assigned[0].pathKey, result.assigned[1].pathKey)
    }

    func testResultDoesNotDependOnTheOrderOfTheValues() {
        let values = [
            raw(.dcSubject, "Architecture", .image), raw(.hierarchicalSubject, "Lieux|Architecture", .sidecar),
            raw(.dcSubject, "paris", .image, ord: 1), raw(.dcSubject, "Paris", .sidecar, ord: 1),
            raw(.digiKamTagsList, "Styles/Gothique", .image), raw(.dcSubject, "   ", .image, ord: 2),
        ]
        let reference = KeywordConsolidator.consolidate(values)
        for _ in 0..<20 {
            XCTAssertEqual(KeywordConsolidator.consolidate(values.shuffled()), reference)
        }
    }

    // MARK: - États de lecture

    private func keyword(_ path: [String], _ sources: KeywordSources) -> PhotoKeyword {
        PhotoKeyword(pathKey: KeywordNormalization.key(of: path), components: path, sources: sources)
    }

    private func sidecar(_ name: String, _ state: SidecarState) -> SidecarRecord {
        SidecarRecord(relativePath: name, naming: .full, size: 1, mtime: 1, state: state)
    }

    func testAnUnreadableImageIsNeverPresentedAsNoKeyword() {
        let unreadable = PhotoKeywordInfo.resolve(imageStatus: .unreadable, sidecars: [], keywords: [], anomalies: 0)
        XCTAssertEqual(unreadable.state, .unread)
        XCTAssertEqual(unreadable.notices, [.imageUnreadable])
        let unsupported = PhotoKeywordInfo.resolve(imageStatus: .unsupported, sidecars: [], keywords: [], anomalies: 0)
        XCTAssertEqual(unsupported.state, .unread)
        XCTAssertEqual(unsupported.notices, [.imageFormatUnsupported])
        XCTAssertNotEqual(unreadable.state, .noKeyword)
        XCTAssertNotEqual(PhotoKeywordInfo.pending.state, .noKeyword, "lecture à venir : jamais « Aucun mot-clé »")
    }

    func testAnUnreadableSidecarWithoutKeywordsIsNotNoKeyword() {
        let info = PhotoKeywordInfo.resolve(
            imageStatus: .read, sidecars: [sidecar("a.jpg.xmp", .unreadable)], keywords: [], anomalies: 0
        )
        XCTAssertEqual(info.state, .unread, "le sidecar peut contenir ce qu'on ne sait pas lire")
        XCTAssertEqual(info.notices, [.sidecarUnreadable("a.jpg.xmp")])
    }

    func testReadWithoutKeywordIsNoKeywordEvenWithAnAmbiguousOrSupersededSidecar() {
        XCTAssertEqual(PhotoKeywordInfo.resolve(imageStatus: .read, sidecars: [], keywords: [], anomalies: 0).state, .noKeyword)
        let ambiguous = PhotoKeywordInfo.resolve(
            imageStatus: .read, sidecars: [sidecar("ambigu.xmp", .ambiguous)], keywords: [], anomalies: 0
        )
        XCTAssertEqual(ambiguous.state, .noKeyword)
        XCTAssertEqual(ambiguous.notices, [.sidecarAmbiguous("ambigu.xmp")])
    }

    func testKeywordsFromTheSidecarStayVisibleWhenTheImageIsUnreadableOrUnsupported() {
        let info = PhotoKeywordInfo.resolve(
            imageStatus: .unreadable, sidecars: [sidecar("a.jpg.xmp", .ok)],
            keywords: [keyword(["Paris"], .sidecar)], anomalies: 0
        )
        XCTAssertEqual(info.state, .withKeywords)
        XCTAssertEqual(info.notices, [.imageUnreadable])
        let gif = PhotoKeywordInfo.resolve(
            imageStatus: .unsupported, sidecars: [sidecar("a.gif.xmp", .ok)],
            keywords: [keyword(["Paris"], .sidecar)], anomalies: 0
        )
        XCTAssertEqual(gif.notices, [.imageFormatUnsupported])
    }

    func testKeywordsAreSortedIgnoringCase() {
        let info = PhotoKeywordInfo.resolve(
            imageStatus: .read, sidecars: [],
            keywords: [keyword(["paris"], .image), keyword(["Architecture"], .image), keyword(["Lieux", "Eglise"], .image)],
            anomalies: 0
        )
        XCTAssertEqual(info.keywords.map(\.displayText), ["Architecture", "Lieux › Eglise", "paris"])
    }

    func testProvenanceTextsAreWordsNotColors() {
        XCTAssertEqual(KeywordSources.image.text, "image")
        XCTAssertEqual(KeywordSources.sidecar.text, "sidecar")
        XCTAssertEqual(KeywordSources.both.text, "image et sidecar")
    }
}
