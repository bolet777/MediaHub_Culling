import CullingCore
import CullingTestSupport
import XCTest

/// Slice 007, T004 : l'index des périodes (`data-model.md`) : les nombres de SC-001 sur la bibliothèque de
/// référence, les sept invariants sur cette bibliothèque **et** sur des listes de chemins tirées au hasard (graine
/// fixe), l'ordre (années de la plus récente à la plus ancienne, mois de janvier à décembre), le filtre par période
/// dans l'ordre de la liste, et l'absence de toute table ou migration en plus.
final class PeriodIndexTests: XCTestCase {
    private func photos(_ paths: [String], firstID: Int64 = 1) -> [Photo] {
        paths.enumerated().map { index, path in
            Photo(
                id: firstID + Int64(index), libraryId: 1, relativePath: path,
                fileExtension: (path as NSString).pathExtension, byteSize: 1, modifiedAt: Date(timeIntervalSince1970: 0), state: .present
            )
        }
    }

    private func tree(_ index: PeriodIndex) -> [PeriodExpectedYear] {
        index.years.map { year in
            PeriodExpectedYear(
                year: year.year, months: year.months.map { PeriodExpectedMonth(month: $0.month, count: $0.count) },
                withoutMonth: year.withoutMonthCount
            )
        }
    }

    // MARK: - La bibliothèque de référence (SC-001)

    func testTheReferenceLibraryGivesTheFrozenNumbers() {
        let ordered = PeriodLibraryFixtures.libraryOrder(PeriodLibraryFixtures.photoPaths)
        let index = PeriodIndex.build(from: photos(ordered))
        XCTAssertEqual(tree(index), PeriodLibraryFixtures.expectedYears)
        XCTAssertEqual(index.outsideCount, PeriodLibraryFixtures.expectedOutside)
        XCTAssertEqual(index.total, PeriodLibraryFixtures.photoCount)
        XCTAssertEqual(index.years.map(\.year), [2160, 2024, 2023, 2022, 1080], "la plus récente d'abord")
        XCTAssertEqual(index.years.map(\.count), [1, 11, 11, 2, 1])
        XCTAssertEqual(index.years[1].months.map(\.month), [3, 11], "les mois du calendrier, janvier d'abord")
        XCTAssertEqual(index.years[2].months.map(\.month), [1, 7])
        XCTAssertEqual(index.years[2].withoutMonthCount, 2, "2023/13 et 2023/3")
        XCTAssertEqual(index.years[1].withoutMonthCount, 2, "2024/racine.jpg et 2024/Divers")
        XCTAssertTrue(index.hasRecognizedYear)
        XCTAssertEqual(index.years.map(\.count).reduce(0, +) + index.outsideCount, 29)
    }

    func testTheRefreshAdditionsGiveTheFrozenNumbersAfterwards() {
        let paths = PeriodLibraryFixtures.photoPaths + PeriodLibraryFixtures.refreshAdditions
        let index = PeriodIndex.build(from: photos(PeriodLibraryFixtures.libraryOrder(paths)))
        XCTAssertEqual(tree(index), PeriodLibraryFixtures.expectedYearsAfterRefresh)
        XCTAssertEqual(index.total, PeriodLibraryFixtures.refreshedPhotoCount)
        XCTAssertEqual(index.years.map(\.year), [2160, 2025, 2024, 2023, 2022, 1080])
        XCTAssertEqual(index.years[2].count, 14)
        XCTAssertEqual(index.years[2].months.map(\.month), [3, 4, 11], "avril s'insère entre mars et novembre")
        XCTAssertEqual(index.years[1].count, 1)
    }

    func testAnEmptyFolderAndUnsupportedFilesHaveNoPhotoSoNoLine() {
        // Le catalogue ne connaît que des photos : `2023/09` (vide) et `2024/06` (fichiers non pris en charge) n'y sont pas.
        let index = PeriodIndex.build(from: photos(PeriodLibraryFixtures.photoPaths))
        XCTAssertFalse(index.years.contains { $0.year == 2023 && $0.months.contains { $0.month == 9 } })
        XCTAssertFalse(index.years.contains { $0.year == 2024 && $0.months.contains { $0.month == 6 } })
        for year in index.years {
            XCTAssertGreaterThan(year.count, 0)
            for month in year.months { XCTAssertGreaterThan(month.count, 0) }
        }
    }

    func testAPhotoTakenInAnotherYearStaysWhereItsFolderPutsIt() {
        // Pas de date de prise de vue : seul le chemin compte.
        let index = PeriodIndex.build(from: photos(["2024/03/prise-en-2019.jpg"]))
        XCTAssertEqual(index.years.map(\.year), [2024])
        XCTAssertEqual(index.years[0].months, [MonthNode(month: 3, count: 1)])
    }

    // MARK: - Bibliothèque sans année reconnue, ou choisie au niveau d'une année

    func testALibraryWithoutAYearHasNoTree() {
        let index = PeriodIndex.build(from: photos(["a.jpg", "b/c.jpg", "Archive/2021/05/d.jpg", "0000/e.jpg", "2024-05/f.jpg"]))
        XCTAssertFalse(index.hasRecognizedYear)
        XCTAssertEqual(index.years, [])
        XCTAssertEqual(index.outsideCount, 5)
        XCTAssertEqual(index.total, 5)
        XCTAssertFalse(PeriodIndex.empty.hasRecognizedYear)
        XCTAssertEqual(PeriodIndex.build(from: []), PeriodIndex.empty)
    }

    func testAFolderChosenAtTheLevelOfAYearIsEntirelyOutsideTheStructure() {
        // Le dossier ajouté est `…/2024` : l'année n'est pas dans les chemins relatifs. Elle n'est **pas** déduite du nom
        // de la racine ; il faut choisir le dossier parent qui contient les années.
        let index = PeriodIndex.build(from: photos(["01/a.jpg", "01/x/b.jpg", "02/c.jpg", "12/d.jpg", "racine.jpg"]))
        XCTAssertFalse(index.hasRecognizedYear)
        XCTAssertEqual(index.outsideCount, 5)
        XCTAssertTrue(index.placements.values.allSatisfy { $0 == .outside })
    }

    // MARK: - Invariants, sur des listes fixes et aléatoires

    /// Générateur à graine fixe : les mêmes listes à chaque exécution.
    private struct SplitMix: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    private func randomPaths(count: Int, seed: UInt64) -> [String] {
        var rng = SplitMix(state: seed)
        let firsts = ["2024", "2023", "2022", "1080", "2160", "0001", "9999", "0000", "10000", "2024 ", "Archive", "vrac", "2024-05", "\u{FF12}\u{FF10}\u{FF12}\u{FF14}"]
        let seconds = ["01", "03", "07", "12", "13", "00", "3", "Mars", "03-Vacances", "Divers", "\u{00C9}t\u{00E9}", "E\u{0301}te\u{0301}"]
        let deeper = ["Export", "Retouchees", "x", "2024", "03"]
        var paths: Set<String> = []
        while paths.count < count {
            var segments: [String] = []
            let depth = Int.random(in: 0 ... 4, using: &rng)
            if depth >= 1 { segments.append(firsts.randomElement(using: &rng)!) }
            if depth >= 2 { segments.append(seconds.randomElement(using: &rng)!) }
            if depth >= 3 { segments.append(deeper.randomElement(using: &rng)!) }
            if depth >= 4 { segments.append(deeper.randomElement(using: &rng)!) }
            segments.append("photo-\(paths.count).jpg")
            paths.insert(segments.joined(separator: "/"))
        }
        return Array(paths)
    }

    private func assertInvariants(_ paths: [String], _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let list = photos(paths)
        let index = PeriodIndex.build(from: list)
        // 1.
        for year in index.years {
            XCTAssertEqual(year.months.map(\.count).reduce(0, +) + year.withoutMonthCount, year.count, "\(label) : \(year.year)", file: file, line: line)
        }
        // 2.
        XCTAssertEqual(index.years.map(\.count).reduce(0, +) + index.outsideCount, index.total, label, file: file, line: line)
        XCTAssertEqual(index.total, list.count, label, file: file, line: line)
        // 3.
        XCTAssertEqual(index.placements.count, index.total, label, file: file, line: line)
        XCTAssertTrue(list.allSatisfy { index.placements[$0.id] != nil }, label, file: file, line: line)
        // 4.
        XCTAssertTrue(index.years.allSatisfy { $0.count > 0 && $0.months.allSatisfy { $0.count > 0 } }, "\(label) : aucune ligne à zéro", file: file, line: line)
        // 5.
        XCTAssertEqual(index.years.map(\.year), index.years.map(\.year).sorted(by: >), "\(label) : années décroissantes", file: file, line: line)
        XCTAssertEqual(Set(index.years.map(\.year)).count, index.years.count, "\(label) : aucune année en double", file: file, line: line)
        for year in index.years {
            XCTAssertEqual(year.months.map(\.month), year.months.map(\.month).sorted(), "\(label) : mois croissants", file: file, line: line)
            XCTAssertTrue(year.months.allSatisfy { (1 ... 12).contains($0.month) }, label, file: file, line: line)
        }
        // 6.
        XCTAssertEqual(PeriodIndex.build(from: list), index, "\(label) : pas d'état caché", file: file, line: line)
        // 7. Ni l'ordre de la liste, ni la casse ou la forme Unicode des sous-dossiers profonds n'y changent rien.
        var rng = SplitMix(state: 99)
        XCTAssertEqual(tree(PeriodIndex.build(from: photos(paths.shuffled(using: &rng)))), tree(index), "\(label) : ordre de la liste", file: file, line: line)
        let varied = paths.map { path -> String in
            var segments = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
            for position in segments.indices where position >= 2 && position < segments.count - 1 {
                segments[position] = segments[position].uppercased().decomposedStringWithCanonicalMapping
            }
            return segments.joined(separator: "/")
        }
        XCTAssertEqual(tree(PeriodIndex.build(from: photos(varied))), tree(index), "\(label) : casse et forme Unicode des sous-dossiers profonds", file: file, line: line)
        // Chaque période montre exactement ses photos, dans l'ordre de la liste, et chaque photo est dans une seule période de dernier niveau.
        var seen = 0
        for year in index.years {
            XCTAssertEqual(index.photos(in: .year(year.year), of: list).count, year.count, label, file: file, line: line)
            XCTAssertEqual(index.photos(in: .yearWithoutMonth(year.year), of: list).count, year.withoutMonthCount, label, file: file, line: line)
            seen += year.withoutMonthCount
            for month in year.months {
                let shown = index.photos(in: .month(year: year.year, month: month.month), of: list)
                XCTAssertEqual(shown.count, month.count, label, file: file, line: line)
                let shownIDs = Set(shown.map(\.id))
                XCTAssertEqual(shown.map(\.id), list.filter { shownIDs.contains($0.id) }.map(\.id), "\(label) : ordre de la liste", file: file, line: line)
                seen += month.count
            }
        }
        XCTAssertEqual(index.photos(in: .outside, of: list).count, index.outsideCount, label, file: file, line: line)
        XCTAssertEqual(seen + index.outsideCount, list.count, "\(label) : chaque photo dans exactement une période de dernier niveau", file: file, line: line)
    }

    func testTheSevenInvariantsHoldOnTheReferenceLibrary() {
        assertInvariants(PeriodLibraryFixtures.photoPaths, "bibliothèque de référence")
        assertInvariants(PeriodLibraryFixtures.photoPaths + PeriodLibraryFixtures.refreshAdditions, "après actualisation")
        assertInvariants([], "liste vide")
        assertInvariants(["a.jpg"], "une photo à la racine")
    }

    func testTheSevenInvariantsHoldOnRandomListsWithAFixedSeed() {
        for seed in [1, 2, 3, 4, 5, 6, 7, 8] as [UInt64] {
            assertInvariants(randomPaths(count: 300, seed: seed), "liste aléatoire (graine \(seed))")
        }
    }

    // MARK: - Filtre d'une période

    func testTheFilterOfAPeriodKeepsTheOrderOfTheList() {
        let ordered = PeriodLibraryFixtures.libraryOrder(PeriodLibraryFixtures.photoPaths)
        let list = photos(ordered)
        let index = PeriodIndex.build(from: list)
        func paths(_ selection: PeriodSelection) -> [String] { index.photos(in: selection, of: list).map(\.relativePath) }
        let march = paths(.month(year: 2024, month: 3))
        XCTAssertEqual(march.count, 8)
        XCTAssertEqual(march, ordered.filter { $0.hasPrefix("2024/03/") }, "dans l'ordre de la bibliothèque, sous-dossiers compris")
        XCTAssertTrue(march.contains("2024/03/Export/Retouchees/r2.jpg"))
        XCTAssertEqual(paths(.year(2024)).count, 11, "mois + « Sans mois »")
        XCTAssertEqual(paths(.year(2024)), ordered.filter { $0.hasPrefix("2024/") })
        XCTAssertEqual(Set(paths(.yearWithoutMonth(2024))), ["2024/racine.jpg", "2024/Divers/d1.jpg"])
        XCTAssertEqual(Set(paths(.yearWithoutMonth(2023))), ["2023/13/mois-invalide.jpg", "2023/3/un-chiffre.jpg"])
        XCTAssertEqual(Set(paths(.outside)), ["vrac.jpg", "Archive/2021/05/ancien.jpg", "2024-05/autre-forme.jpg"])
        XCTAssertEqual(paths(.year(1080)), ["1080/video-1080.jpg"])
        XCTAssertEqual(paths(.year(2160)), ["2160/ecran.jpg"])
        XCTAssertEqual(paths(.year(2025)), [], "une année absente ne montre rien")
        for selection in [PeriodSelection.year(2024), .month(year: 2024, month: 3), .yearWithoutMonth(2023), .outside, .year(2022)] {
            XCTAssertEqual(index.count(of: selection), paths(selection).count, "le nombre de la ligne est celui de la grille : \(selection)")
        }
    }

    func testAPhotoUnknownToTheIndexIsInNoPeriod() {
        let list = photos(["2024/03/a.jpg"])
        let index = PeriodIndex.build(from: list)
        let stranger = photos(["2024/03/b.jpg"], firstID: 99)
        XCTAssertEqual(index.photos(in: .year(2024), of: list + stranger).map(\.relativePath), ["2024/03/a.jpg"])
    }

    // MARK: - Aucune table, aucune migration

    func testThePeriodSliceAddsNoMigrationAndTheCatalogIsAtV7() throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let identifiers = try store.rawQuery("SELECT identifier FROM grdb_migrations ORDER BY identifier").map(\.[0])
        XCTAssertEqual(identifiers.count, 27, "v1 à v9, v10 à v27 ; la période n'ajoute rien (v20 = identité catalogue, slice 041 ; v21 = conflits de note, slice 072 ; v22 = retrait du stockage `.xmp`, slice 075 ; v24 = date de prise de vue, slice 080 ; v25 = position GPS, slice 085 ; v23 = texte de recherche d'une collection, slice 079 ; v26 = conflits de décision, slice 092 ; v27 = mots-clés connus, slice 098) : \(identifiers)")
        XCTAssertEqual(identifiers.last, "v9-src-root-hidden", "l'ordre lexicographique garde v9 en dernier")
        XCTAssertTrue(identifiers.contains("v10-cull-rating"))
        XCTAssertTrue(identifiers.contains("v11-file-rating"))
        XCTAssertTrue(identifiers.contains("v12-cull-file-write"))
        XCTAssertTrue(identifiers.contains("v13-cull-pick"))
        XCTAssertTrue(identifiers.contains("v14-file-write-reason"))
        XCTAssertTrue(identifiers.contains("v15-notes-write-choice"))
        XCTAssertTrue(identifiers.contains("v16-decisions-write-choice"))
        XCTAssertTrue(identifiers.contains("v17-rating-sync"))
        XCTAssertTrue(identifiers.contains("v18-cull-keyword"))
        XCTAssertTrue(identifiers.contains("v19-dng-couple"))
        XCTAssertTrue(identifiers.contains("v20-catalog-instance-id"))
        XCTAssertEqual(identifiers.first?.hasPrefix("v1"), true)
        let tables = try SQLiteInspector.tableNames(at: store.catalog.databaseURL)
            .filter { !$0.hasPrefix("sqlite_") && $0 != "grdb_migrations" }.sorted()
        XCTAssertEqual(tables, ["ai_technical", "cull_capture_pair", "cull_catalog_meta", "cull_collection", "cull_decision", "cull_file_write", "cull_keyword", "cull_keyword_file", "cull_keyword_known", "cull_member", "cull_pick_sync", "cull_rating", "cull_rating_clear", "cull_rating_sync", "cull_relocation", "cull_relocation_veto", "src_asset", "src_capture", "src_file_obs", "src_file_rating", "src_keyword", "src_location", "src_meta", "src_person", "src_person_read", "src_root", "src_tag"],
                       "aucune table de période : elle est dérivée du chemin, jamais stockée")
    }
}
