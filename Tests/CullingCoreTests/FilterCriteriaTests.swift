import CullingTestSupport
import XCTest
@testable import CullingCore

/// Slice 024 : filtres combinables. Logique pure (ET entre catégories, OU dans une catégorie, nom, format,
/// étoiles), règle enregistrée (version 2, version 1 intacte, lecture stricte) et nombres du catalogue.
/// Photos et catalogues fictifs, aucun fichier.
final class FilterCriteriaTests: XCTestCase {
    private func photo(_ id: Int64, _ path: String, ext: String = "jpg") -> Photo {
        Photo(
            id: id, libraryId: 1, relativePath: path, fileExtension: ext, byteSize: 10,
            modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .present
        )
    }

    private func context(_ photos: [Photo], decisions: [Int64: PhotoDecision] = [:], ratings: [Int64: Int] = [:]) -> FilterContext {
        FilterContext(
            photos: photos, decisions: decisions,
            ratings: ratings.compactMapValues { PhotoRating($0) }, ratingClears: [:], fileRatings: [:]
        )
    }

    private func ids(_ criteria: FilterCriteria, in context: FilterContext, keyword: Set<Int64> = []) -> [Int64] {
        context.matching(criteria, keywordIDs: keyword).map(\.id)
    }

    // MARK: - Combinaisons

    func testCategoriesCombineByAndAndSeveralDecisionsByOr() {
        let photos = (1 ... 6).map { photo(Int64($0), "p/IMG_\($0).jpg") }
        let ctx = context(
            photos,
            decisions: [1: .keep, 2: .keep, 3: .maybe, 4: .reject],
            ratings: [1: 5, 2: 3, 3: 5, 5: 5]
        )
        XCTAssertEqual(ids(FilterCriteria(), in: ctx), [1, 2, 3, 4, 5, 6], "aucun critère : tout")
        XCTAssertEqual(ids(FilterCriteria(decisions: [.keep]), in: ctx), [1, 2])
        XCTAssertEqual(ids(FilterCriteria(decisions: [.keep, .maybe]), in: ctx), [1, 2, 3], "OU dans la catégorie")
        XCTAssertEqual(ids(FilterCriteria(decisions: [.undecided]), in: ctx), [5, 6], "Sans décision est un état à part entière")
        XCTAssertEqual(ids(FilterCriteria(decisions: [.undecided, .reject]), in: ctx), [4, 5, 6])
        XCTAssertEqual(ids(FilterCriteria(decisions: [.keep, .maybe], stars: .atLeast(4)), in: ctx), [1, 3], "ET entre catégories")
        XCTAssertEqual(ids(FilterCriteria(decisions: [.keep], stars: .atLeast(4), keyword: ["A"]), in: ctx, keyword: [1, 2, 5]), [1])
        XCTAssertEqual(ids(FilterCriteria(stars: .unrated), in: ctx), [4, 6])
        XCTAssertEqual(ids(FilterCriteria(keyword: ["A"]), in: ctx, keyword: []), [], "mot-clé posé, aucune photo ne le porte")
    }

    func testTheNameMatchesTheFileNameOnlyIgnoringCaseAndKeepingAccents() {
        let photos = [
            photo(1, "2024/Tour-Eiffel.JPG"), photo(2, "2024/tour_mont.jpg"), photo(3, "tour/IMG_3.jpg"),
            photo(4, "2024/été.jpg"), photo(5, "IMG_5.jpg"),
        ]
        let ctx = context(photos)
        XCTAssertEqual(ids(FilterCriteria(name: "tour"), in: ctx), [1, 2], "le dossier « tour » ne compte pas")
        XCTAssertEqual(ids(FilterCriteria(name: "EIFFEL"), in: ctx), [1])
        XCTAssertEqual(ids(FilterCriteria(name: ".jpg"), in: ctx), [1, 2, 3, 4, 5], "l'extension fait partie du nom")
        XCTAssertEqual(ids(FilterCriteria(name: "ete"), in: ctx), [], "les accents sont conservés")
        XCTAssertEqual(ids(FilterCriteria(name: "été"), in: ctx), [4])
        XCTAssertEqual(ids(FilterCriteria(name: "2024"), in: ctx), [], "le chemin n'est pas cherché")
    }

    func testFormatsAreFamiliesAndAnUnknownExtensionNeverMatches() {
        let photos = [
            photo(1, "a.jpg", ext: "jpg"), photo(2, "b.jpeg", ext: "JPEG"), photo(3, "c.heic", ext: "heic"),
            photo(4, "d.png", ext: "png"), photo(5, "e.xyz", ext: "xyz"),
        ]
        let ctx = context(photos)
        XCTAssertEqual(ids(FilterCriteria(formats: [.jpeg]), in: ctx), [1, 2], "jpg et jpeg sont un seul format")
        XCTAssertEqual(ids(FilterCriteria(formats: [.heic, .png]), in: ctx), [3, 4], "OU entre formats")
        XCTAssertEqual(FileFormat(extension: "TIF"), .tiff)
        XCTAssertEqual(FileFormat(extension: "dng"), .dng)
        XCTAssertEqual(FileFormat(extension: "DNG"), .dng)
        XCTAssertEqual(FileFormat.dng.title, "DNG")
        XCTAssertNil(FileFormat(extension: "xyz"))
        XCTAssertNil(FileFormat(extension: "cr2"))
    }

    func testTheNoteIsOnlyComputedWhenTheStarsAreFiltered() {
        let ctx = context([photo(1, "a.jpg")])
        var calls = 0
        let note = { () -> DisplayedNote in calls += 1; return ctx.displayedNote(for: 1) }
        _ = FilterCriteria(decisions: [.keep]).matches(photo: photo(1, "a.jpg"), decision: .keep, hasKeyword: false, note: note)
        XCTAssertEqual(calls, 0)
        _ = FilterCriteria(stars: .unrated).matches(photo: photo(1, "a.jpg"), decision: nil, hasKeyword: false, note: note)
        XCTAssertEqual(calls, 1)
    }

    func testNormalizedNameTrimsAndBoundsTheText() {
        XCTAssertEqual(FilterCriteria.normalizedName("  tour \n"), "tour")
        XCTAssertEqual(FilterCriteria.normalizedName("   "), "")
        let decomposed = "e\u{301}te\u{301}"
        XCTAssertEqual(FilterCriteria.normalizedName(decomposed), "été", "forme NFC")
        let long = String(repeating: "a", count: 300)
        XCTAssertEqual(FilterCriteria.normalizedName(long).unicodeScalars.count, FilterCriteria.maxNameLength)
    }

    func testSummaryListsOnlyThePostedCriteriaInAFixedOrder() {
        XCTAssertEqual(FilterCriteria().summary, "")
        let all = FilterCriteria(
            decisions: [.maybe, .keep], stars: .atLeast(4), keyword: ["Lieux", "Architecture"], name: "tour", formats: [.heic, .jpeg]
        )
        XCTAssertEqual(
            all.summary,
            "Décisions : Conserver, À revoir · Étoiles : Au moins 4 étoiles · Mot-clé : Lieux › Architecture · Nom : « tour » · Format : JPEG, HEIC"
        )
        XCTAssertEqual(FilterCriteria(stars: .atLeast(1)).summary, "Étoiles : Au moins 1 étoile")
    }

    // MARK: - Règle enregistrée

    private let samples: [FilterCriteria] = [
        FilterCriteria(decisions: [.keep]),
        FilterCriteria(decisions: [.keep, .maybe, .reject, .undecided]),
        FilterCriteria(stars: .atLeast(4)),
        FilterCriteria(stars: .unrated),
        FilterCriteria(stars: .review),
        FilterCriteria(name: "tour « Eiffel » / \"x\""),
        FilterCriteria(formats: [.jpeg, .webp]),
        FilterCriteria(decisions: [.keep], stars: .atLeast(4), keyword: ["Lieux", "Architecture"], name: "tour", formats: [.heic]),
        FilterCriteria(decisions: [.undecided], keyword: ["Été"]),
        FilterCriteria(keyword: ["Lieux", "Architecture"], formats: [.png]),
    ]

    func testEveryCombinationSurvivesAnEncodeAndParseRoundTripWithAStableText() throws {
        for criteria in samples {
            let encoding = try XCTUnwrap(CollectionRule.encoding(of: criteria), criteria.summary)
            XCTAssertEqual(encoding.version, CollectionRule.combinedVersion)
            XCTAssertEqual(CollectionRule.parse(version: encoding.version, json: encoding.json), .combined(criteria), criteria.summary)
            XCTAssertEqual(CollectionRule.encoding(of: criteria)?.json, encoding.json, "même critères, même texte")
        }
        // L'ordre d'insertion des décisions et des formats ne change pas le texte.
        XCTAssertEqual(
            CollectionRule.encoding(of: FilterCriteria(decisions: [.reject, .keep]))?.json,
            CollectionRule.encoding(of: FilterCriteria(decisions: [.keep, .reject]))?.json
        )
    }

    func testAKeywordAloneIsStillTheVersionOneRuleByteForByte() throws {
        let criteria = FilterCriteria(keyword: ["Lieux", "Architecture"])
        let encoding = try XCTUnwrap(CollectionRule.encoding(of: criteria))
        XCTAssertEqual(encoding.version, 1)
        XCTAssertEqual(encoding.json, CollectionRule.canonicalJSON(components: ["Lieux", "Architecture"]))
        XCTAssertEqual(CollectionRule.parse(version: 1, json: encoding.json), .keyword(components: ["Lieux", "Architecture"]))
    }

    func testEmptyOrUnusableCriteriaAreNeverEncoded() {
        XCTAssertNil(CollectionRule.encoding(of: FilterCriteria()))
        XCTAssertNil(CollectionRule.encoding(of: FilterCriteria(keyword: [])))
        XCTAssertNil(CollectionRule.encoding(of: FilterCriteria(keyword: ["  "])))
        XCTAssertNil(CollectionRule.encoding(of: FilterCriteria(name: " tour ")), "un nom doit être normalisé")
    }

    func testTheVersionTwoReaderIsStrict() {
        func parse(_ rules: String, version: Int = 2, extra: String = "") -> CollectionRule {
            CollectionRule.parse(
                version: version,
                json: "{\"match\":\"all\",\"rules\":[\(rules)],\"version\":\(version)\(extra)}"
            )
        }
        let decision = "{\"field\":\"cull.decision\",\"op\":\"in\",\"value\":[\"keep\"]}"
        XCTAssertEqual(parse(decision), .combined(FilterCriteria(decisions: [.keep])))
        let unrecognized: [(String, CollectionRule)] = [
            ("aucune règle", parse("")),
            ("version 3", parse(decision, version: 3)),
            ("clé en trop", parse(decision, extra: ",\"x\":1")),
            ("champ répété", parse(decision + "," + decision)),
            ("champ inconnu", parse("{\"field\":\"cull.color\",\"op\":\"is\",\"value\":\"red\"}")),
            ("décision inconnue", parse("{\"field\":\"cull.decision\",\"op\":\"in\",\"value\":[\"love\"]}")),
            ("décision répétée", parse("{\"field\":\"cull.decision\",\"op\":\"in\",\"value\":[\"keep\",\"keep\"]}")),
            ("décisions vides", parse("{\"field\":\"cull.decision\",\"op\":\"in\",\"value\":[]}")),
            ("opérateur", parse("{\"field\":\"cull.decision\",\"op\":\"is\",\"value\":[\"keep\"]}")),
            ("note hors bornes", parse("{\"field\":\"cull.rating\",\"op\":\"is\",\"value\":\"atLeast:9\"}")),
            ("note mal écrite", parse("{\"field\":\"cull.rating\",\"op\":\"is\",\"value\":\"atLeast:04\"}")),
            ("nom vide", parse("{\"field\":\"file.name\",\"op\":\"contains\",\"value\":\"\"}")),
            ("nom non normalisé", parse("{\"field\":\"file.name\",\"op\":\"contains\",\"value\":\" a \"}")),
            ("format inconnu", parse("{\"field\":\"file.format\",\"op\":\"in\",\"value\":[\"raw\"]}")),
            ("mot-clé sans descendants", parse("{\"descendants\":false,\"field\":\"file.tag\",\"op\":\"is\",\"value\":[\"A\"]}")),
            ("pas du JSON", CollectionRule.parse(version: 2, json: "{")),
        ]
        for (label, rule) in unrecognized { XCTAssertEqual(rule, .unrecognized, label) }
        XCTAssertEqual(
            CollectionRule.parse(version: 1, json: "{\"match\":\"all\",\"rules\":[\(decision)],\"version\":1}"), .unrecognized,
            "une règle de la version 2 sous le numéro 1 n'est pas lue"
        )
    }

    // MARK: - Catalogue

    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var photos: [Photo] = []

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary()
        photos = try store.insertPhotos(6, inLibrary: library.id)
    }

    override func tearDown() { store?.remove() }

    private func tag(_ photo: Photo, _ values: [String]) throws {
        let keywords = values.enumerated().map { RawKeyword(container: .image, field: .digiKamTagsList, ord: $0, value: $1) }
        try store.catalog.writeKeywordRead(PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970,
            imageStatus: .read, sidecars: [], keywords: keywords
        ), forPhoto: photo.id)
    }

    private func count(_ id: Int64) throws -> Int? {
        try store.catalog.collectionSummaries(inLibrary: library.id).first { $0.id == id }?.photoCount
    }

    func testACombinedCollectionIsSavedReadAgainAfterReopeningAndCountedLive() throws {
        try tag(photos[0], ["Lieux/Architecture"])
        try tag(photos[1], ["Lieux/Architecture"])
        try tag(photos[2], ["Lieux/Architecture"])
        try tag(photos[3], ["Portrait"])
        try store.catalog.setDecision(.keep, forPhoto: photos[0].id)
        try store.catalog.setDecision(.keep, forPhoto: photos[1].id)
        try store.catalog.setDecision(.reject, forPhoto: photos[3].id)
        try store.catalog.setRating(PhotoRating(5), forPhoto: photos[0].id)
        try store.catalog.setRating(PhotoRating(2), forPhoto: photos[1].id)

        let criteria = FilterCriteria(decisions: [.keep], stars: .atLeast(4), keyword: ["Lieux", "Architecture"])
        let created = try store.catalog.createSmartCollection(libraryID: library.id, name: "Archi 4+", criteria: criteria)
        XCTAssertEqual(created.rule, .combined(criteria))
        XCTAssertEqual(try store.rawQuery("SELECT rule_version FROM cull_collection WHERE id = \(created.id)"), [["2"]])
        XCTAssertEqual(try count(created.id), 1, "seule la photo 0 : conservée, 5 étoiles, mot-clé")

        // Son contenu évolue avec les données.
        try store.catalog.setRating(PhotoRating(4), forPhoto: photos[1].id)
        XCTAssertEqual(try count(created.id), 2)
        try store.catalog.setDecision(.maybe, forPhoto: photos[0].id)
        XCTAssertEqual(try count(created.id), 1)
        try store.catalog.setDecision(.keep, forPhoto: photos[2].id)
        try store.catalog.setRating(PhotoRating(5), forPhoto: photos[2].id)
        XCTAssertEqual(try count(created.id), 2)

        // Relancement : la règle revient identique, avec le même nombre.
        let reopened = try store.reopen()
        let summary = try XCTUnwrap(reopened.collectionSummaries(inLibrary: library.id).first)
        XCTAssertEqual(summary.collection.rule, .combined(criteria))
        XCTAssertEqual(summary.collection.name, "Archi 4+")
        XCTAssertEqual(summary.photoCount, 2)
        XCTAssertEqual(summary.collection.rule.displayText, criteria.summary)
    }

    func testTheCountEqualsTheListThatTheScreenComputesFromTheSameData() throws {
        try tag(photos[0], ["Lieux/Architecture"])
        try tag(photos[4], ["Lieux/Architecture"])
        try store.catalog.setDecision(.reject, forPhoto: photos[4].id)
        try store.catalog.setDecision(.keep, forPhoto: photos[1].id)
        let criteria = FilterCriteria(decisions: [.undecided, .reject], keyword: ["Lieux", "Architecture"], name: "img_000")
        let created = try store.catalog.createSmartCollection(libraryID: library.id, name: "Mélange", criteria: criteria)

        let context = try store.catalog.pool.read { db in try Catalog.fetchFilterContext(libraryId: self.library.id, db: db) }
        let pathKey = try XCTUnwrap(criteria.keywordPathKey)
        let keywordIDs = Set(try store.catalog.pool.read { db in
            try Catalog.fetchPhotoIDs(libraryId: self.library.id, pathKey: pathKey, db: db)
        })
        let expected = context.matching(criteria, keywordIDs: keywordIDs).map(\.id)
        XCTAssertEqual(Set(expected), [photos[0].id, photos[4].id])
        XCTAssertEqual(try count(created.id), expected.count)
    }

    func testAVersionOneCollectionIsNeitherRewrittenNorConvertedByTheNewKind() throws {
        let old = try store.catalog.createSmartCollection(libraryID: library.id, name: "Architecture", components: ["Lieux", "Architecture"])
        let before = try store.rawQuery("SELECT * FROM cull_collection WHERE id = \(old.id)")
        XCTAssertEqual(before.first?[5], "1")

        // Un mot-clé seul, par la nouvelle porte : toujours la version 1.
        let alone = try store.catalog.createSmartCollection(
            libraryID: library.id, name: "Seul", criteria: FilterCriteria(keyword: ["Portrait"])
        )
        XCTAssertEqual(alone.rule, .keyword(components: ["Portrait"]))
        _ = try store.catalog.createSmartCollection(
            libraryID: library.id, name: "Mixte", criteria: FilterCriteria(decisions: [.keep], keyword: ["Portrait"])
        )
        _ = try store.catalog.renameCollection(id: old.id, to: "Bâtiments")
        try store.catalog.deleteCollection(id: alone.id)

        let after = try store.rawQuery("SELECT * FROM cull_collection WHERE id = \(old.id)")
        XCTAssertEqual(after.first?[2], "Bâtiments")
        XCTAssertEqual(Array(after.first!.dropFirst(4)), Array(before.first!.dropFirst(4)), "règle, version et date : octet pour octet")
        let reopened = try store.reopen()
        XCTAssertEqual(
            try reopened.collections(inLibrary: library.id).first { $0.id == old.id }?.rule,
            .keyword(components: ["Lieux", "Architecture"])
        )
    }

    func testAnUnrecognizedVersionTwoRuleIsKeptAsIsWithoutACountAndRenameStaysPossible() throws {
        let bad = "{\"match\":\"all\",\"rules\":[{\"field\":\"cull.color\",\"op\":\"is\",\"value\":\"red\"}],\"version\":2}"
        try store.rawExecute("""
            INSERT INTO cull_collection (library_id, name, name_key, kind, rule_version, rule_json, created_at)
            VALUES (\(library.id), 'Futur', 'futur', 'smart', 2, '\(bad)', 1700000000)
            """)
        let summary = try XCTUnwrap(store.catalog.collectionSummaries(inLibrary: library.id).first)
        XCTAssertEqual(summary.collection.rule, .unrecognized)
        XCTAssertNil(summary.photoCount)
        _ = try store.catalog.renameCollection(id: summary.id, to: "Plus tard")
        XCTAssertEqual(try store.rawQuery("SELECT rule_version, rule_json FROM cull_collection"), [["2", bad]])
    }

    func testEmptyCriteriaAndTakenNamesWriteNothing() throws {
        XCTAssertThrowsError(try store.catalog.createSmartCollection(libraryID: library.id, name: "Vide", criteria: FilterCriteria())) {
            XCTAssertEqual($0 as? CollectionError, .emptyRule)
        }
        _ = try store.catalog.createSmartCollection(libraryID: library.id, name: "Une", criteria: FilterCriteria(decisions: [.keep]))
        XCTAssertThrowsError(try store.catalog.createSmartCollection(libraryID: library.id, name: "UNE", criteria: FilterCriteria(decisions: [.reject]))) {
            XCTAssertEqual($0 as? CollectionError, .nameTaken)
        }
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_collection"), [["1"]])
    }
}
