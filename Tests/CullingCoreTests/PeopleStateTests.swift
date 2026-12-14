import CullingTestSupport
import XCTest
@testable import CullingCore

/// Les règles pures des personnes (slice 006) : consolidation, validation de zone, état d'une photo,
/// liste de la bibliothèque. Aucune base, aucun fichier.
final class PeopleStateTests: XCTestCase {
    override func setUp() {
        super.setUp()
        AppLocale.useFrenchForTests()
    }

    private func person(
        _ value: String, _ schema: PersonSchema = .mwg, _ container: KeywordContainer = .image, ord: Int = 0,
        region: RawRegion? = nil, isRegion: Bool? = nil
    ) -> RawPerson {
        RawPerson(container: container, schema: schema, ord: ord, value: value, isRegion: isRegion ?? (schema != .iptc), region: region)
    }

    private func consolidate(_ people: [RawPerson], regionsNotInterpreted: Bool = false, mwgNamesUnsupported: Bool = false) -> PeopleConsolidation {
        PeopleConsolidator.consolidate(PeopleExtraction(
            people: people, regionsNotInterpreted: regionsNotInterpreted, mwgNamesUnsupported: mwgNamesUnsupported))
    }

    // MARK: - Noms

    func testANameIsAFlatStringNeverSplit() {
        let result = consolidate([
            person("Famille/Camille", .iptc, ord: 0), person("A|B", .iptc, ord: 1), person("Camille, Thomas", .iptc, ord: 2),
            person("Personne › Sophie", .iptc, ord: 3), person("a;b", .iptc, ord: 4),
        ])
        XCTAssertEqual(result.people.map(\.displayName), ["Famille/Camille", "A|B", "Camille, Thomas", "Personne › Sophie", "a;b"])
    }

    func testComparisonFormIgnoresCaseAndNormalizationButKeepsAccentsAndInnerSpaces() {
        let result = consolidate([
            person("CAMILLE", .iptc, ord: 0), person("camille", .iptc, ord: 1), person("  Camille\t", .iptc, ord: 2),
            person("\u{00C9}lo\u{00EF}se", .iptc, ord: 3), person("E\u{0301}loi\u{0308}se", .iptc, ord: 4),
            person("Eloise", .iptc, ord: 5), person("Camille  Durand", .iptc, ord: 6), person("Camille Durand", .iptc, ord: 7),
        ])
        let keys = result.people.map(\.nameKey)
        XCTAssertEqual(Set(keys[0...2]).count, 1, "casse et espaces de bord ignorés")
        XCTAssertEqual(keys[3], keys[4], "NFC et NFD : même forme")
        XCTAssertNotEqual(keys[3], keys[5], "les accents sont conservés : Éloïse ≠ Eloise")
        XCTAssertEqual(result.people[2].displayName, "Camille", "la forme d'affichage est nettoyée")
        XCTAssertEqual(keys[6], PeopleConsolidator.consolidate(PeopleExtraction(people: [person("camille  durand", .iptc)])).people[0].nameKey)
        XCTAssertNotEqual(keys[0], keys[7], "un nom avec prénom et nom n'est pas le prénom seul")
    }

    func testNameLengthBoundAndEmptyNames() {
        let long200 = String(repeating: "a", count: PeopleConsolidator.maxNameLength)
        let long201 = long200 + "a"
        let result = consolidate([person(long200, .iptc, ord: 0), person(long201, .iptc, ord: 1), person("   ", .iptc, ord: 2), person("", .iptc, ord: 3)])
        XCTAssertEqual(result.people.map(\.displayName), [long200], "200 caractères : accepté ; 201, vide ou blanc : ignoré")
        XCTAssertEqual(result.unnamedFaces, 0, "un PersonInImage vide n'est pas un visage sans nom")
    }

    func testUnnamedFacesCountOnlyRegionsWithoutAUsableName() {
        let result = consolidate([
            person("Camille", ord: 0), person("", ord: 1), person("  ", ord: 2), person("Thomas", .mp, ord: 0), person("", .mp, ord: 1),
        ])
        XCTAssertEqual(result.unnamedFaces, 3)
        XCTAssertEqual(result.people.count, 2)
    }

    func testALimitedReadNeverConcludesUnnamedFaces() {
        let unnamed = [person("", ord: 0), person("Camille", ord: 1)]
        XCTAssertEqual(consolidate(unnamed).unnamedFaces, 1)
        XCTAssertEqual(consolidate(unnamed, regionsNotInterpreted: true).unnamedFaces, 0)
        XCTAssertEqual(consolidate(unnamed, mwgNamesUnsupported: true).unnamedFaces, 0)
        XCTAssertEqual(consolidate(unnamed, mwgNamesUnsupported: true).people.map(\.displayName), ["Camille"], "les noms bien lus sont conservés")
    }

    func testNothingIsDeduplicatedAtConsolidationSoProvenanceStaysComplete() {
        let result = consolidate([person("Camille", .mwg, .image), person("Camille", .mp, .image), person("Camille", .iptc, .sidecar)])
        XCTAssertEqual(result.people.count, 3)
    }

    // MARK: - Zones

    private func center(_ x: Double?, _ y: Double?, _ w: Double?, _ h: Double?) -> RawRegion { RawRegion(anchor: .center, x: x, y: y, w: w, h: h) }
    private func corner(_ x: Double?, _ y: Double?, _ w: Double?, _ h: Double?) -> RawRegion { RawRegion(anchor: .corner, x: x, y: y, w: w, h: h) }

    func testRegionValidationTable() {
        let cases: [(String, RawRegion, Bool)] = [
            ("centre valide", center(0.5, 0.5, 0.2, 0.2), true),
            ("centre : bord gauche exact", center(0.1, 0.5, 0.2, 0.2), true),
            ("centre : dépasse de plus que ε", center(0.05, 0.5, 0.2, 0.2), false),
            ("centre : dépasse de moins que ε", center(0.0995, 0.5, 0.2, 0.2), true),
            ("centre : dépasse à droite", center(0.95, 0.5, 0.2, 0.2), false),
            ("centre : dépasse en bas", center(0.5, 0.95, 0.2, 0.2), false),
            ("angle valide", corner(0.2, 0.2, 0.3, 0.3), true),
            ("angle : x négatif", corner(-0.1, 0.2, 0.3, 0.3), false),
            ("angle : dépasse à droite", corner(0.8, 0.2, 0.3, 0.3), false),
            ("angle : bord droit exact", corner(0.7, 0.2, 0.3, 0.3), true),
            ("largeur nulle", center(0.5, 0.5, 0, 0.2), false),
            ("hauteur négative", center(0.5, 0.5, 0.2, -0.2), false),
            ("valeur absente", center(0.5, nil, 0.2, 0.2), false),
            ("NaN", center(.nan, 0.5, 0.2, 0.2), false),
            ("infini", center(0.5, 0.5, .infinity, 0.2), false),
            ("toute l'image (centre)", center(0.5, 0.5, 1, 1), true),
        ]
        for (label, region, expected) in cases {
            XCTAssertEqual(PeopleConsolidator.isValid(region), expected, label)
            let result = consolidate([person("Camille", region: region)])
            XCTAssertEqual(result.people.first?.region, expected ? .valid : .invalid, label)
            XCTAssertEqual(result.invalidRegions, expected ? 0 : 1, label)
            XCTAssertEqual(result.people.count, 1, "une zone invalide ne retire jamais le nom (\(label))")
        }
    }

    func testANameWithoutAZoneAndAPersonInImageHaveNoRegionState() {
        let result = consolidate([person("Camille", .mp, region: nil), person("Thomas", .iptc, ord: 0)])
        XCTAssertEqual(result.people.map(\.region), [.none, .none])
        XCTAssertEqual(result.invalidRegions, 0)
    }

    // MARK: - État d'une photo

    private func row(_ name: String, _ schema: PersonSchema = .mwg, _ container: KeywordContainer = .image, ord: Int = 0, region: PersonRegionState = .valid) -> ConsolidatedPerson {
        ConsolidatedPerson(container: container, schema: schema, ord: ord, nameKey: KeywordNormalization.comparisonForm(name), displayName: name, region: region)
    }

    private func sidecar(_ state: SidecarState, _ name: String = "a.jpg.xmp") -> SidecarRecord {
        SidecarRecord(relativePath: name, naming: .full, size: 1, mtime: 1, state: state)
    }

    private func resolve(
        _ status: ImageMetadataStatus = .read, sidecars: [SidecarRecord] = [], rows: [ConsolidatedPerson] = [],
        unnamed: Int = 0, invalid: Int = 0, regions: Bool = false, mwg: Bool = false
    ) -> PhotoPeopleInfo {
        PhotoPeopleInfo.resolve(imageStatus: status, sidecars: sidecars, rows: rows, unnamedFaces: unnamed, invalidRegions: invalid,
                                regionsNotInterpreted: regions, mwgNamesUnsupported: mwg)
    }

    func testResolveStates() {
        XCTAssertEqual(resolve().state, .noPerson)
        XCTAssertEqual(resolve(rows: [row("Camille")]).state, .withPeople)
        XCTAssertEqual(resolve(.unreadable).state, .unread)
        XCTAssertEqual(resolve(.unsupported).state, .unread, "GIF ou WebP sans nom de sidecar : non lu, pas « aucune personne »")
        XCTAssertEqual(resolve(.unsupported, sidecars: [sidecar(.ok)]).state, .unread, "GIF : le sidecar lu sans nom ne permet pas de conclure pour l'image, dont rien n'est lu")
        XCTAssertEqual(resolve(.unsupported, sidecars: [sidecar(.ok)], rows: [row("Camille", .mwg, .sidecar)]).state, .withPeople)
        XCTAssertEqual(resolve(sidecars: [sidecar(.unreadable)]).state, .unread, "un sidecar illisible empêche de conclure « aucune personne »")
        XCTAssertEqual(resolve(sidecars: [sidecar(.unreadable)], rows: [row("Camille")]).state, .withPeople, "les noms lus restent affichés")
        XCTAssertEqual(PhotoPeopleInfo.pending.state, .pending)
    }

    func testResolveNotices() {
        XCTAssertEqual(resolve(.unreadable).notices, [.imageUnreadable])
        XCTAssertEqual(resolve(.unsupported).notices, [.imageFormatUnsupported])
        XCTAssertEqual(resolve(sidecars: [sidecar(.unreadable, "z.xmp"), sidecar(.unreadable, "a.xmp")]).notices,
                       [.sidecarUnreadable("a.xmp"), .sidecarUnreadable("z.xmp")], "ordre stable")
        XCTAssertEqual(resolve(regions: true).notices, [.namesPotentiallyIncomplete(.regionsNotInterpreted)])
        XCTAssertEqual(resolve(mwg: true).notices, [.namesPotentiallyIncomplete(.mwgNamesUnsupported)])
        XCTAssertTrue(resolve(mwg: true).isPotentiallyIncomplete)
        XCTAssertFalse(resolve().isPotentiallyIncomplete)
        XCTAssertFalse(resolve(.unreadable).isPotentiallyIncomplete, "une image illisible n'est pas une lecture « potentiellement incomplète »")
    }

    func testLimitedNoPersonReadIsStillNoPersonStateButCarriesTheLimitation() {
        let info = resolve(mwg: true)
        XCTAssertEqual(info.state, .noPerson, "l'état reste « lue, rien retenu » ; le texte dira « Aucune personne lue » et la limitation")
        XCTAssertTrue(info.isPotentiallyIncomplete)
    }

    func testPeopleOfAPhotoGroupByNameWithProvenanceAndMostFrequentSpelling() {
        let info = resolve(rows: [
            row("camille", .mwg, .image, ord: 0), row("Camille", .mp, .image, ord: 0, region: .invalid), row("Camille", .iptc, .sidecar, ord: 0, region: .none),
            row("Thomas", .iptc, .image, ord: 1, region: .none), row("éloïse", .mp, .image, ord: 1),
        ])
        XCTAssertEqual(info.people.map(\.displayName), ["Camille", "Thomas", "éloïse"], "tri binaire sur la forme minuscule : les accents suivent « z », comme la liste des mots-clés")
        let camille = info.people[0]
        XCTAssertEqual(camille.sources, [.image, .sidecar])
        XCTAssertTrue(camille.hasZone)
        XCTAssertEqual(camille.schemas, [.mwg, .mp, .iptc])
        XCTAssertEqual(camille.provenanceLabel, "image et sidecar · zone de visage")
        XCTAssertEqual(info.people[1].provenanceLabel, "image · nom seul")
        XCTAssertEqual(info.people.count, 3, "une personne par forme de comparaison")
    }

    // MARK: - Liste de la bibliothèque

    func testLibraryPeopleSort() {
        let sorted = LibraryPerson.sort([
            LibraryPerson(nameKey: "b", displayName: "Béa", photoCount: 3), LibraryPerson(nameKey: "a", displayName: "Zoé", photoCount: 8),
            LibraryPerson(nameKey: "c", displayName: "alice", photoCount: 3), LibraryPerson(nameKey: "d", displayName: "Éloïse", photoCount: 3),
        ])
        XCTAssertEqual(sorted.map(\.displayName), ["Zoé", "alice", "Béa", "Éloïse"], "décroissant, puis nom casse ignorée, accents conservés")
    }

    func testLimitsStartAtZero() {
        XCTAssertEqual(PeopleReadLimits.none, PeopleReadLimits(photosUnread: 0, photosPotentiallyIncomplete: 0))
    }
}
