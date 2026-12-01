import CullingTestSupport
import XCTest
@testable import CullingCore

/// Décisions du catalogue (`data-model.md`) sur catalogue et dossiers temporaires.
final class DecisionTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var photos: [Photo] = []

    private var catalog: Catalog { store.catalog }

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary(name: "A")
        photos = try store.insertPhotos(30, inLibrary: library.id)
    }

    override func tearDown() {
        store.remove()
    }

    private func date(_ seconds: Double) -> Date { Date(timeIntervalSince1970: 1_800_000_000 + seconds) }

    private func discovered(_ path: String, size: Int64 = 10, mtime: Double = 1_700_000_000,
                            state: PhotoState = .present) -> DiscoveredPhoto {
        DiscoveredPhoto(relativePath: path, fileExtension: "jpg", byteSize: size,
                        modifiedAt: Date(timeIntervalSince1970: mtime), state: state)
    }

    // MARK: - Transitions

    func testAllSixteenActionAndStateCombinations() throws {
        let states: [PhotoDecision?] = [nil, .keep, .maybe, .reject]
        let actions: [PhotoDecision?] = [.keep, .maybe, .reject, nil]
        var changed = 0
        var unchanged = 0
        for (index, before) in states.enumerated() {
            for (offset, action) in actions.enumerated() {
                let photo = photos[index * 4 + offset]
                try catalog.setDecision(before, forPhoto: photo.id, at: date(1))
                let rowsBefore = try store.rawDecisionRows().filter { $0.photoId == photo.id }

                let result = try catalog.setDecision(action, forPhoto: photo.id, at: date(2))

                XCTAssertEqual(try catalog.decision(forPhoto: photo.id), action, "\(String(describing: before)) puis \(String(describing: action))")
                let rowsAfter = try store.rawDecisionRows().filter { $0.photoId == photo.id }
                XCTAssertEqual(rowsAfter.count, action == nil ? 0 : 1, "jamais deux lignes pour une photo")
                if before == action {
                    unchanged += 1
                    XCTAssertEqual(result, .unchanged)
                    XCTAssertEqual(rowsAfter, rowsBefore, "inchangé : ni la valeur ni updated_at ne sont réécrits")
                } else {
                    changed += 1
                    XCTAssertEqual(result, .changed)
                    if action != nil {
                        XCTAssertEqual(rowsAfter.first?.updatedAt, date(2).timeIntervalSince1970)
                    }
                }
            }
        }
        XCTAssertEqual(changed, 12)
        XCTAssertEqual(unchanged, 4)
    }

    func testReapplyingTheSameDecisionNeitherRemovesItNorTouchesItsDate() throws {
        let photo = photos[0]
        try catalog.setDecision(.keep, forPhoto: photo.id, at: date(1))
        XCTAssertEqual(try catalog.setDecision(.keep, forPhoto: photo.id, at: date(99)), .unchanged)
        XCTAssertEqual(try catalog.decision(forPhoto: photo.id), .keep)
        XCTAssertEqual(try store.rawDecisionRows().map(\.updatedAt), [date(1).timeIntervalSince1970])
    }

    func testClearingDeletesTheRowAndLooksLikeAPhotoNeverEvaluated() throws {
        let decided = photos[0], neverEvaluated = photos[1]
        try catalog.setDecision(.maybe, forPhoto: decided.id)
        try catalog.setDecision(nil, forPhoto: decided.id)
        XCTAssertNil(try catalog.decision(forPhoto: decided.id))
        XCTAssertEqual(try catalog.decision(forPhoto: decided.id), try catalog.decision(forPhoto: neverEvaluated.id))
        XCTAssertEqual(try store.rawDecisionRows(), [], "« Sans décision » n'est jamais écrit")
        XCTAssertEqual(try catalog.setDecision(nil, forPhoto: neverEvaluated.id), .unchanged)
    }

    func testTenSuccessiveChangesLeaveExactlyTheLastOne() throws {
        let photo = photos[3]
        let script: [PhotoDecision?] = [.keep, .maybe, .reject, nil, .keep, .reject, .maybe, nil, .reject, .keep]
        for (step, decision) in script.enumerated() {
            try catalog.setDecision(decision, forPhoto: photo.id, at: date(Double(step)))
        }
        XCTAssertEqual(try catalog.decision(forPhoto: photo.id), .keep)
        XCTAssertEqual(try store.rawDecisionRows().filter { $0.photoId == photo.id }.count, 1)
    }

    // MARK: - Schéma

    func testValuesOutsideTheEnumerationAreRefusedBySchema() throws {
        let photo = photos[0]
        let insert = { (flag: String) in
            try self.store.rawExecute("""
                INSERT INTO cull_decision (asset_id, flag, updated_at, lib_id, rel_path)
                VALUES (\(photo.id), '\(flag)', 1, \(self.library.id), 'p/x.jpg')
                """)
        }
        XCTAssertThrowsError(try insert("trash"))
        XCTAssertThrowsError(try insert("none"))
        XCTAssertThrowsError(try insert(""))
        XCTAssertThrowsError(try store.rawExecute("""
            INSERT INTO cull_decision (asset_id, flag, updated_at, lib_id, rel_path)
            VALUES (\(photo.id), NULL, 1, \(library.id), 'p/x.jpg')
            """))
        XCTAssertThrowsError(try store.rawExecute("""
            INSERT INTO cull_decision (asset_id, flag, updated_at, lib_id, rel_path)
            VALUES (\(photo.id), 'keep', 1, 0, 'p/x.jpg')
            """), "lib_id doit être positif")
        XCTAssertThrowsError(try store.rawExecute("""
            INSERT INTO cull_decision (asset_id, flag, updated_at, lib_id, rel_path)
            VALUES (\(photo.id), 'keep', 1, \(library.id), '/absolu.jpg')
            """), "rel_path ne commence pas par une barre oblique")
        XCTAssertNoThrow(try insert("keep"), "la valeur valide passe, donc les refus ci-dessus viennent bien du schéma")
        XCTAssertThrowsError(try insert("maybe"), "une seule ligne par photo (clé primaire)")
        XCTAssertEqual(try store.rawDecisionRows().count, 1)
    }

    func testWritingForAMissingPhotoWritesNothing() throws {
        XCTAssertEqual(try catalog.setDecision(.keep, forPhoto: 987_654), .photoNotFound)
        XCTAssertEqual(try catalog.setDecision(nil, forPhoto: 987_654), .photoNotFound)
        XCTAssertEqual(try store.rawDecisionRows(), [])
    }

    // MARK: - Persistance

    func testClosingAndReopeningTheCatalogFindsTheSameDecisionsOnTheSamePhotos() throws {
        try catalog.setDecision(.keep, forPhoto: photos[2].id)
        try catalog.setDecision(.maybe, forPhoto: photos[7].id)
        try catalog.setDecision(.reject, forPhoto: photos[11].id)
        try catalog.setDecision(.reject, forPhoto: photos[20].id)
        try catalog.setDecision(nil, forPhoto: photos[20].id)
        let before = try catalog.decisions(inLibrary: library.id)

        let reopened = try store.reopen()

        XCTAssertEqual(try reopened.decisions(inLibrary: library.id), before)
        XCTAssertEqual(before, [photos[2].id: .keep, photos[7].id: .maybe, photos[11].id: .reject])
        XCTAssertNil(try reopened.decision(forPhoto: photos[20].id), "ramenée à « Sans décision », elle le reste")
        XCTAssertNil(try reopened.decision(forPhoto: photos[0].id))
    }

    // MARK: - Décisions préservées par la relecture

    func testRescanWithChangedSizeAndDateKeepsIdentifierAndDecision() throws {
        let photo = photos[5]
        try catalog.setDecision(.keep, forPhoto: photo.id)
        try catalog.upsertPhotos(
            [discovered(photo.relativePath, size: 99_999, mtime: 1_750_000_000)], inLibrary: library.id
        )
        let after = try XCTUnwrap(catalog.photo(id: photo.id))
        XCTAssertEqual(after.relativePath, photo.relativePath)
        XCTAssertEqual(after.byteSize, 99_999)
        XCTAssertEqual(try catalog.decision(forPhoto: photo.id), .keep)
        XCTAssertEqual(try catalog.photos(inLibrary: library.id).count, 30)
    }

    func testRemovingOtherPhotosChangesNoDecisionRow() throws {
        try catalog.setDecision(.keep, forPhoto: photos[0].id)
        try catalog.setDecision(.reject, forPhoto: photos[1].id)
        let before = try store.rawDecisionRows()
        let seen = Set(photos.map(\.relativePath)).subtracting([photos[10].relativePath, photos[11].relativePath])

        XCTAssertEqual(try catalog.removePhotos(inLibrary: library.id, notIn: seen), 2)

        XCTAssertEqual(try store.rawDecisionRows(), before)
        XCTAssertEqual(try catalog.decisions(inLibrary: library.id), [photos[0].id: .keep, photos[1].id: .reject])
    }

    func testAddingTheSameFolderTwiceKeepsLibraryAndDecisions() throws {
        let path = library.lastPath
        try catalog.setDecision(.maybe, forPhoto: photos[4].id)
        let again = try catalog.addOrUpdateLibrary(path: path, name: "A bis", bookmark: Data([2]), volumeUUID: nil)
        XCTAssertEqual(again.id, library.id)
        XCTAssertEqual(try catalog.libraries().count, 1)
        XCTAssertEqual(try catalog.decisions(inLibrary: library.id), [photos[4].id: .maybe])
    }

    // MARK: - Indépendance

    func testDecidingOnePhotoAmongThirtyChangesNoneOfTheTwentyNineOthers() throws {
        let before = try catalog.photos(inLibrary: library.id)
        try catalog.setDecision(.reject, forPhoto: photos[14].id)
        XCTAssertEqual(try catalog.decisions(inLibrary: library.id), [photos[14].id: .reject])
        for other in photos where other.id != photos[14].id {
            XCTAssertNil(try catalog.decision(forPhoto: other.id))
        }
        XCTAssertEqual(try catalog.photos(inLibrary: library.id), before, "src_asset n'est pas modifiée par une décision")
        XCTAssertEqual(try store.rawDecisionRows().count, 1)
    }

    func testSameFileNameInTwoFoldersAndTwoLibrariesGivesIndependentDecisions() throws {
        let other = try store.addLibrary(name: "B")
        try catalog.upsertPhotos(
            [discovered("x/IMG.jpg"), discovered("y/IMG.jpg")], inLibrary: library.id
        )
        try catalog.upsertPhotos([discovered("x/IMG.jpg")], inLibrary: other.id)
        let inA = try catalog.photos(inLibrary: library.id)
        let inB = try catalog.photos(inLibrary: other.id)
        let ax = try XCTUnwrap(inA.first { $0.relativePath == "x/IMG.jpg" })
        let ay = try XCTUnwrap(inA.first { $0.relativePath == "y/IMG.jpg" })
        let bx = try XCTUnwrap(inB.first)
        XCTAssertEqual(Set([ax.id, ay.id, bx.id]).count, 3)

        try catalog.setDecision(.keep, forPhoto: ax.id)
        XCTAssertNil(try catalog.decision(forPhoto: ay.id))
        XCTAssertNil(try catalog.decision(forPhoto: bx.id))
        try catalog.setDecision(.reject, forPhoto: bx.id)

        XCTAssertEqual(try catalog.decision(forPhoto: ax.id), .keep)
        XCTAssertNil(try catalog.decision(forPhoto: ay.id))
        XCTAssertEqual(try catalog.decisions(inLibrary: other.id), [bx.id: .reject])
        XCTAssertEqual(try catalog.decisions(inLibrary: library.id)[ax.id], .keep)
        XCTAssertNil(try catalog.decisions(inLibrary: library.id)[bx.id], "la grille d'une bibliothèque ne montre pas l'autre")
    }

    func testPhotosOfAnyStateReceiveDecisionsLikeAnyOther() throws {
        let other = try store.addLibrary(name: "B")
        try catalog.upsertPhotos([
            discovered("ok.jpg"), discovered("broken.jpg", state: .unreadable), discovered("gone.jpg", state: .unavailable),
        ], inLibrary: other.id)
        for photo in try catalog.photos(inLibrary: other.id) {
            XCTAssertEqual(try catalog.setDecision(.maybe, forPhoto: photo.id), .changed, photo.relativePath)
            XCTAssertEqual(try catalog.decision(forPhoto: photo.id), .maybe)
        }
        XCTAssertEqual(Set(try catalog.photos(inLibrary: other.id).map(\.state)), [.present, .unreadable, .unavailable])
    }

    func testDecisionsRemainReadableWhenTheLibraryIsMissing() throws {
        try catalog.setDecision(.keep, forPhoto: photos[0].id)
        try catalog.setState(.missing, forLibrary: library.id)
        XCTAssertEqual(try catalog.decisions(inLibrary: library.id), [photos[0].id: .keep])
        XCTAssertEqual(try catalog.setDecision(.reject, forPhoto: photos[1].id), .changed,
                       "décider reste possible sur une photo indisponible")
    }

    // MARK: - Photo disparue : la décision reste, rattachée à rien d'autre

    func testIdentifiersAreNeverReusedSoAnOrphanNeverAttachesToAnotherPhoto() throws {
        let lost = photos[29]
        try catalog.setDecision(.reject, forPhoto: lost.id)
        let seen = Set(photos.map(\.relativePath)).subtracting([lost.relativePath])
        try catalog.removePhotos(inLibrary: library.id, notIn: seen)

        // Plusieurs nouvelles photos, dont une au chemin exact de la photo perdue.
        try catalog.upsertPhotos(
            [discovered(lost.relativePath), discovered("p/new-1.jpg"), discovered("p/new-2.jpg")],
            inLibrary: library.id
        )
        let all = try catalog.photos(inLibrary: library.id)
        let reborn = try XCTUnwrap(all.first { $0.relativePath == lost.relativePath })

        XCTAssertGreaterThan(reborn.id, lost.id, "AUTOINCREMENT : l'identifiant perdu n'est jamais réattribué")
        XCTAssertFalse(all.contains { $0.id == lost.id })
        XCTAssertNil(try catalog.decision(forPhoto: lost.id), "orpheline : pas lue")
        XCTAssertNil(try catalog.decision(forPhoto: reborn.id), "pas réattribuée au nouveau fichier du même chemin")
        XCTAssertEqual(try catalog.decisions(inLibrary: library.id), [:])
        XCTAssertEqual(try catalog.setDecision(.keep, forPhoto: lost.id), .photoNotFound)
        XCTAssertEqual(try store.rawDecisionRows().map(\.photoId), [lost.id], "la ligne orpheline est intacte")
    }

    // MARK: - lib_id et rel_path : contexte de récupération, cohérent avec la photo

    func testContextColumnsCopyTheReferencedPhotoAndStayConsistentThroughAllWrites() throws {
        let other = try store.addLibrary(name: "B")
        let inOther = try store.insertPhotos(3, inLibrary: other.id, folder: "z")
        let targets = [photos[0], photos[17], inOther[1]]
        for (index, photo) in targets.enumerated() {
            try catalog.setDecision([PhotoDecision.keep, .maybe, .reject][index], forPhoto: photo.id)
        }
        // Remplacements, retour à « Sans décision » puis nouvelle décision, relecture du dossier.
        try catalog.setDecision(.reject, forPhoto: photos[0].id)
        try catalog.setDecision(nil, forPhoto: photos[17].id)
        try catalog.setDecision(.keep, forPhoto: photos[17].id)
        try catalog.upsertPhotos([discovered(photos[0].relativePath, size: 5, mtime: 1_760_000_000)], inLibrary: library.id)

        let rows = try store.rawDecisionRows()
        XCTAssertEqual(rows.count, 3)
        for row in rows {
            let photo = try XCTUnwrap(catalog.photo(id: row.photoId), "chaque ligne désigne une photo existante")
            XCTAssertEqual(row.libraryId, photo.libraryId, "lib_id = Photo.libraryId")
            XCTAssertEqual(row.relativePath, photo.relativePath, "rel_path = Photo.relativePath")
        }
        XCTAssertEqual(Set(rows.map(\.libraryId)), [library.id, other.id])
    }

    func testContextColumnsAreNeverUsedToReattachADecisionToAnotherFile() throws {
        // Une ligne orpheline dont lib_id et rel_path désignent EXACTEMENT une photo
        // existante ne s'attache pas à elle : seule asset_id compte.
        let target = photos[8]
        try store.rawExecute("""
            INSERT INTO cull_decision (asset_id, flag, updated_at, lib_id, rel_path)
            VALUES (888888, 'reject', 1, \(target.libraryId), '\(target.relativePath)')
            """)
        XCTAssertNil(try catalog.decision(forPhoto: target.id))
        XCTAssertEqual(try catalog.decisions(inLibrary: library.id), [:])
        XCTAssertNil(try catalog.decision(forPhoto: 888_888))
        // Et une décision posée sur la vraie photo n'emprunte rien à la ligne orpheline.
        try catalog.setDecision(.keep, forPhoto: target.id)
        XCTAssertEqual(try catalog.decisions(inLibrary: library.id), [target.id: .keep])
        XCTAssertEqual(try store.rawDecisionRows().count, 2)
    }

    // MARK: - Aucune écriture dans les photos

    func testPhotoFolderFingerprintIsIdenticalAfterASeriesOfDecisions() throws {
        let folder = try TemporaryLibrary(prefix: "culling-decision-fp")
        defer { folder.remove() }
        try folder.populateStandardLibrary()
        let access = LibraryAccess(catalog: catalog)
        let added = try access.add(folder: folder.root)
        let discoveredPhotos = (try folder.snapshot()).keys.filter { $0.hasSuffix(".jpg") || $0.hasSuffix(".png") }
            .sorted().map { DiscoveredPhoto(relativePath: $0, fileExtension: ($0 as NSString).pathExtension,
                                            byteSize: 1, modifiedAt: Date(), state: .present) }
        try catalog.upsertPhotos(discoveredPhotos, inLibrary: added.id)
        let before = try folder.snapshot()

        for (index, photo) in try catalog.photos(inLibrary: added.id).enumerated() {
            let cycle: [PhotoDecision?] = [.keep, .maybe, .reject, nil]
            for decision in cycle { try catalog.setDecision(decision, forPhoto: photo.id) }
            try catalog.setDecision(cycle[index % 4], forPhoto: photo.id)
        }

        XCTAssertEqual(try folder.snapshot(), before, "noms, tailles et dates du dossier de photos")
        XCTAssertFalse(try catalog.decisions(inLibrary: added.id).isEmpty)
    }
}
