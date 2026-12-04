import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class FileWriteModelTests: XCTestCase {
    func testVerifiedCaptionStatesTheWrittenValueAndALaterDivergence() {
        let record = FileWriteRecord(
            assetID: 1, kind: .verified, failureReason: nil, stars: 4, requestedClear: false,
            backupName: "a.octets", writtenSHA256: "abc", contentSHA256: "def",
            adoptedSize: 20, adoptedMTimeNs: 2_000_000_000, updatedAt: Date()
        )
        XCTAssertEqual(
            FileWriteCopy.caption(record, localStars: 4, localClear: false, photoSize: 20, photoMTime: 2),
            "4 étoiles écrites dans le fichier."
        )
        let diverge = FileWriteCopy.caption(record, localStars: 1, localClear: false, photoSize: 20, photoMTime: 2)
        XCTAssertTrue(diverge.hasPrefix("4 étoiles écrites dans le fichier."))
        XCTAssertTrue(diverge.contains("La note de Culling est différente."))
        XCTAssertFalse(diverge.contains("Écriture vérifiée"))
        let retour = FileWriteCopy.caption(record, localStars: 4, localClear: false, photoSize: 20, photoMTime: 2)
        XCTAssertEqual(retour, "4 étoiles écrites dans le fichier.")
        XCTAssertEqual(
            FileWriteCopy.caption(record, localStars: nil, localClear: false, photoSize: 20, photoMTime: 2),
            "4 étoiles écrites dans le fichier. Culling n'a pas d'intention."
        )
        XCTAssertEqual(
            FileWriteCopy.caption(record, localStars: nil, localClear: true, photoSize: 20, photoMTime: 2),
            "4 étoiles écrites dans le fichier. La note de Culling est un effacement."
        )
        XCTAssertEqual(
            FileWriteCopy.caption(record, localStars: 4, localClear: true, photoSize: 20, photoMTime: 2),
            "4 étoiles écrites dans le fichier."
        )
        let perime = FileWriteCopy.caption(record, localStars: 4, localClear: false, photoSize: 99, photoMTime: 2)
        XCTAssertTrue(perime.contains("Le fichier a changé depuis cette écriture."))
        XCTAssertFalse(perime.contains("différente"))
        let efface = FileWriteRecord(
            assetID: 1, kind: .verified, failureReason: nil, stars: nil, requestedClear: true,
            backupName: "a.octets", writtenSHA256: "abc", contentSHA256: "def",
            adoptedSize: 20, adoptedMTimeNs: 2_000_000_000, updatedAt: Date()
        )
        XCTAssertEqual(
            FileWriteCopy.caption(efface, localStars: nil, localClear: true, photoSize: 20, photoMTime: 2),
            "Sans note écrit dans le fichier."
        )
    }

    /// 4 écrites, intention 2, puis intention 4. Les observations du vrai modèle
    /// décident la ligne. Revenir à 4 n'annonce plus d'écart et ne fabrique pas `verified`.
    func testWrittenFourThenLocalTwoThenLocalFourClearsTheDifference() async throws {
        let support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-write-seq-\(UUID().uuidString)")
        let preferencesName = "culling-write-seq-\(UUID().uuidString)"
        let library = try TemporaryLibrary(prefix: "culling-write-seq-lib")
        let backups = try TemporaryLibrary(prefix: "culling-write-seq-bak")
        defer {
            library.remove()
            backups.remove()
            try? FileManager.default.removeItem(at: support)
            UserDefaults().removePersistentDomain(forName: preferencesName)
        }
        let jpeg = library.url("note.jpg")
        try KeywordFixtures.jpeg(shade: 0.33).write(to: jpeg)
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil }
        )
        defer { model.shutDown() }
        await model.start()?.value
        await model.add(folder: library.root)
        await wait(model) { $0.photos.count == 1 && $0.activeRun == nil }
        let id = try XCTUnwrap(model.photos.first).id
        model.applySelection(SelectionState(order: [id], anchor: id))
        model.rate(PhotoRating(4))
        await wait(model) { $0.ratings[id]?.value == 4 }

        let catalog = try XCTUnwrap(model.catalog)
        let etat = try FileWriteCoordination.ecrireUnePhoto(
            catalog: catalog, assetID: id, url: jpeg,
            valeur: try XCTUnwrap(ValeurEcrite(etoiles: 4)),
            backups: backups.root,
            empreinte: try XCTUnwrap(RatingFileWrite.observer(jpeg)),
            observer: SystemFileObserver(), root: library.root
        )
        XCTAssertEqual(etat.kind, .verified)
        await wait(model) {
            $0.fileWrites[id]?.kind == .verified && $0.fileWrites[id]?.stars == 4
                && $0.photos.first?.byteSize == $0.fileWrites[id]?.adoptedSize
        }

        XCTAssertEqual(model.selectedFileWriteCaption, "4 étoiles écrites dans le fichier.")
        XCTAssertFalse(model.selectedNoteCaption.contains("Différente"))
        XCTAssertEqual(model.fileWrites[id]?.kind, .verified)

        model.rate(PhotoRating(2))
        await wait(model) { $0.ratings[id]?.value == 2 && $0.ratingClears[id] == nil }
        XCTAssertEqual(
            model.selectedFileWriteCaption,
            "4 étoiles écrites dans le fichier. La note de Culling est différente."
        )
        XCTAssertTrue(model.selectedNoteCaption.contains("Différente"))
        XCTAssertEqual(model.fileWrites[id]?.kind, .verified, "changer la note locale ne vérifie pas le fichier")

        model.rate(PhotoRating(4))
        await wait(model) { $0.ratings[id]?.value == 4 && $0.ratingClears[id] == nil }
        XCTAssertEqual(model.selectedFileWriteCaption, "4 étoiles écrites dans le fichier.")
        XCTAssertFalse(model.selectedNoteCaption.contains("Différente"))
        XCTAssertEqual(model.fileWrites[id]?.kind, .verified)
        XCTAssertEqual(model.fileWrites[id]?.stars, 4)

        model.releaseNote()
        await wait(model) { $0.ratings[id] == nil && $0.ratingClears[id] == nil }
        XCTAssertEqual(
            model.selectedFileWriteCaption,
            "4 étoiles écrites dans le fichier. Culling n'a pas d'intention."
        )
        XCTAssertFalse(model.selectedNoteCaption.contains("Différente"))
        XCTAssertEqual(model.fileWrites[id]?.kind, .verified)

        model.rate(nil)
        await wait(model) { $0.ratings[id] == nil && $0.ratingClears[id] != nil }
        XCTAssertEqual(
            model.selectedFileWriteCaption,
            "4 étoiles écrites dans le fichier. La note de Culling est un effacement."
        )
        XCTAssertEqual(model.fileWrites[id]?.kind, .verified)
    }

    private func wait(_ model: AppModel, _ condition: @MainActor (AppModel) -> Bool) async {
        let deadline = Date().addingTimeInterval(8)
        while !condition(model), Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(condition(model), "condition non atteinte — ligne « \(model.selectedFileWriteCaption) » note « \(model.selectedNoteCaption) »")
    }

    func testASecondClickDoesNotStartAnotherWriteAndRatingStaysLocal() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        try host.select(["2024/03/a.jpg"])
        let id = try host.id("2024/03/a.jpg")
        host.model.rate(PhotoRating(4))
        await host.waitUntil { host.model.ratings[id]?.value == 4 }
        host.model.releaseNote()
        XCTAssertEqual(host.model.fileWriteLaunches, 0)
        let libraryID = try XCTUnwrap(host.model.selectedLibraryID)
        try host.model.catalog?.updateWriteBookmark(Data([7]), forLibrary: libraryID)
        await host.waitUntil { host.model.selectedLibrary?.writeBookmark != nil }
        host.model.rate(PhotoRating(3))
        await host.waitUntil { host.model.ratings[id]?.value == 3 }
        XCTAssertEqual(host.model.fileWriteLaunches, 0)
        host.model.writeSelectedFileRating()
        host.model.writeSelectedFileRating()
        host.model.restoreSelectedFileRating()
        XCTAssertEqual(host.model.fileWriteLaunches, 1)
        XCTAssertTrue(host.model.fileWriteInFlight)
        XCTAssertFalse(host.model.canWriteSelectedFile)
        XCTAssertEqual(try TestCatalog.rawQuery("SELECT COUNT(*) FROM cull_file_write", at: host.databaseURL), [["0"]])
    }
}
