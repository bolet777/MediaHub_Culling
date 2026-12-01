import XCTest
@testable import CullingCore

/// Recherche dans la liste des mots-clés (slice 003, story 2) : fonction pure,
/// aucun catalogue.
final class KeywordListSearchTests: XCTestCase {
    private func keyword(_ components: [String], _ count: Int = 1) -> LibraryKeyword {
        LibraryKeyword(pathKey: KeywordNormalization.key(of: components), components: components, photoCount: count)
    }

    private lazy var list: [LibraryKeyword] = [
        keyword(["Architecture"], 6),
        keyword(["Lieux"], 9),
        keyword(["Lieux", "Architecture"], 8),
        keyword(["Lieux", "Paris"], 2),
        keyword(["Styles"], 2),
        keyword(["Styles", "Architecture"], 2),
        keyword(["\u{00C9}glise"], 1),
        keyword(["Eglise"], 1),
    ]

    private func texts(_ query: String) -> [String] {
        KeywordListSearch.filter(list, by: query).map(\.displayText)
    }

    func testEmptyOrBlankSearchKeepsTheWholeListInItsOrder() {
        XCTAssertEqual(KeywordListSearch.filter(list, by: ""), list)
        XCTAssertEqual(KeywordListSearch.filter(list, by: "   "), list)
        XCTAssertFalse(KeywordListSearch.isSearching("  "))
        XCTAssertTrue(KeywordListSearch.isSearching("a"))
    }

    func testAPathMatchesWhenOneOfItsComponentsContainsTheText() {
        XCTAssertEqual(texts("arch"), ["Architecture", "Lieux › Architecture", "Styles › Architecture"])
        XCTAssertEqual(texts("lieux"), ["Lieux", "Lieux › Architecture", "Lieux › Paris"],
                       "un parent trouvé ramène ses descendants : leur chemin contient le composant")
        XCTAssertEqual(texts("par"), ["Lieux › Paris"])
        XCTAssertEqual(texts("rien"), [])
    }

    func testCaseAndUnicodeFormsAreIgnoredButAccentsAreKept() {
        XCTAssertEqual(texts("ARCHI"), texts("archi"))
        XCTAssertEqual(texts("\u{00E9}glise"), ["\u{00C9}glise"], "accent conservé : « église » ne trouve pas « Eglise »")
        XCTAssertEqual(texts("e\u{0301}glise"), ["\u{00C9}glise"], "forme décomposée = forme composée")
        XCTAssertEqual(texts("eglise"), ["Eglise"], "« eglise » ne trouve pas « Église »")
    }

    func testTheSearchNeverChangesTheCountsAndDoesNotMatchTheSeparator() {
        let found = KeywordListSearch.filter(list, by: "arch")
        XCTAssertEqual(found.map(\.photoCount), [6, 8, 2])
        XCTAssertEqual(texts("\u{1F}"), list.map(\.displayText), "le séparateur interne est nettoyé : texte vide")
        XCTAssertEqual(texts("\u{203A}"), [], "le symbole d'affichage n'est pas un composant")
    }
}
