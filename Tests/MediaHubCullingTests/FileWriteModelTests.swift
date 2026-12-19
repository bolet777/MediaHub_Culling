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
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true }
        )
        defer { model.shutDown() }
        await model.start()?.value
        await model.add(folder: library.root)
        await wait(model) { $0.photos.count == 1 && $0.libraryRun.activeRun == nil }
        let id = try XCTUnwrap(model.photos.first).id
        model.applySelection(SelectionState(order: [id], anchor: id))
        model.rate(PhotoRating(4))
        await wait(model) { $0.notes.ratings[id]?.value == 4 }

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
            $0.notes.fileWrites[id]?.kind == .verified && $0.notes.fileWrites[id]?.stars == 4
                && $0.photos.first?.byteSize == $0.notes.fileWrites[id]?.adoptedSize
        }

        XCTAssertEqual(model.selectedFileWriteCaption, "4 étoiles écrites dans le fichier.")
        XCTAssertFalse(model.selectedNoteCaption.contains("Différente"))
        XCTAssertEqual(model.notes.fileWrites[id]?.kind, .verified)

        model.rate(PhotoRating(2))
        await wait(model) { $0.notes.ratings[id]?.value == 2 && $0.notes.ratingClears[id] == nil }
        XCTAssertEqual(
            model.selectedFileWriteCaption,
            "4 étoiles écrites dans le fichier. La note de Culling est différente."
        )
        XCTAssertTrue(model.selectedNoteCaption.contains("Différente"))
        XCTAssertEqual(model.notes.fileWrites[id]?.kind, .verified, "changer la note locale ne vérifie pas le fichier")

        model.rate(PhotoRating(4))
        await wait(model) { $0.notes.ratings[id]?.value == 4 && $0.notes.ratingClears[id] == nil }
        XCTAssertEqual(model.selectedFileWriteCaption, "4 étoiles écrites dans le fichier.")
        XCTAssertFalse(model.selectedNoteCaption.contains("Différente"))
        XCTAssertEqual(model.notes.fileWrites[id]?.kind, .verified)
        XCTAssertEqual(model.notes.fileWrites[id]?.stars, 4)

        model.releaseNote()
        await wait(model) { $0.notes.ratings[id] == nil && $0.notes.ratingClears[id] == nil }
        XCTAssertEqual(
            model.selectedFileWriteCaption,
            "4 étoiles écrites dans le fichier. Culling n'a pas d'intention."
        )
        XCTAssertFalse(model.selectedNoteCaption.contains("Différente"))
        XCTAssertEqual(model.notes.fileWrites[id]?.kind, .verified)

        model.rate(nil)
        await wait(model) { $0.notes.ratings[id] == nil && $0.notes.ratingClears[id] != nil }
        XCTAssertEqual(
            model.selectedFileWriteCaption,
            "4 étoiles écrites dans le fichier. La note de Culling est un effacement."
        )
        XCTAssertEqual(model.notes.fileWrites[id]?.kind, .verified)
    }

    /// La note affichée diffère de celle du fichier (marque du modèle, plus montrée depuis 071).
    private func noteDiffers(_ model: AppModel, _ id: Int64) -> Bool {
        switch model.notes.displayedNote(for: id) {
        case let .stars(_, _, differs, _): return differs
        case let .unrated(_, differs, _): return differs
        case .review: return false
        }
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
        await host.waitUntil { host.model.notes.ratings[id]?.value == 4 }
        host.model.releaseNote()
        XCTAssertEqual(host.model.noteWriting.fileWriteLaunches, 0, "sans signet d'écriture, noter et reprendre n'écrivent pas")
        let libraryID = try XCTUnwrap(host.model.selectedLibraryID)
        try host.model.catalog?.updateWriteBookmark(Data([7]), forLibrary: libraryID)
        try host.model.catalog?.setNotesWriteEnabled(true, forLibrary: libraryID)
        await host.waitUntil {
            host.model.selectedLibrary?.writeBookmark != nil
                && host.model.selectedLibrary?.notesWriteEnabled == true
        }
        host.model.rate(PhotoRating(3))
        await host.waitUntil { host.model.notes.ratings[id]?.value == 3 && host.model.noteWriting.fileWriteInFlight == false }
        XCTAssertEqual(host.model.notes.ratings[id]?.value, 3)
        XCTAssertEqual(host.model.noteWriting.fileWriteLaunches, 1)
        let seen = host.model.noteWriting.fileWriteLaunches
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(host.model.noteWriting.fileWriteLaunches, seen, "un signet perdu ne relance pas l'écriture")
        // Slice 091 : un signet qui ne s'ouvre pas n'est plus un échec. La note reste en attente dans Culling,
        // l'avis propose de réparer, et aucune autre écriture ne part sur ce signet.
        await host.waitUntil { host.model.notes.fileWrites[id]?.kind == .pending }
        XCTAssertNil(host.model.notes.fileWrites[id]?.failureReason)
        XCTAssertEqual(host.model.writeAccess.notice?.kind, .notes)
        XCTAssertEqual(host.model.notes.ratings[id]?.value, 3)
        try host.select(["2024/03/b.jpg"])
        let other = try host.id("2024/03/b.jpg")
        host.model.rate(PhotoRating(1))
        await host.waitUntil { host.model.notes.ratings[other]?.value == 1 && host.model.noteWriting.fileWriteInFlight == false }
        XCTAssertEqual(host.model.noteWriting.fileWriteLaunches, seen, "signet perdu : la note suivante n'est pas lancée")
        XCTAssertEqual(host.model.notes.fileWrites[id]?.kind, .pending)
        XCTAssertEqual(host.model.notes.ratings[id]?.value, 3)
        try host.select(["2024/03/a.jpg"])
        XCTAssertTrue(host.model.selectedFileWriteCaption.contains(WriteAuthorizationText.noteNotice))
    }

    func testTheQueueKeepsTheLastPendingIntentionForEachPhoto() {
        var queue = DirectFileWriteQueue()
        let first = DirectFileTarget(assetID: 1, relativePath: "a.jpg", libraryID: 8)
        let second = DirectFileTarget(assetID: 2, relativePath: "b.jpg", libraryID: 8)
        queue.stage(.write(first, ValeurEcrite(etoiles: 4)!, 0))
        queue.stage(.write(first, ValeurEcrite(etoiles: 2)!, 0))
        queue.stage(.write(first, ValeurEcrite(etoiles: 4)!, 0))
        queue.stage(.write(second, ValeurEcrite(etoiles: 1)!, 0))
        let taken = queue.takeNext()
        XCTAssertEqual(taken, .write(first, ValeurEcrite(etoiles: 4)!, 0))
        queue.finish(1)
        XCTAssertEqual(queue.takeNext(), .write(second, ValeurEcrite(etoiles: 1)!, 0))
    }

    func testStarChangesWriteTheLastIntentionAndLeaveTheOtherPhotoUntouched() async throws {
        let box = try DirectWriteBox()
        defer { box.close() }
        let model = box.model
        let first = box.url("a.jpg")
        let second = box.url("b.jpg")
        try KeywordFixtures.jpeg(shade: 0.2).write(to: first)
        try KeywordFixtures.jpeg(shade: 0.8).write(to: second)
        try await box.open()
        try await box.authorize()
        let photos = model.photos.sorted { $0.relativePath < $1.relativePath }
        let low = try XCTUnwrap(photos.first { $0.relativePath == "a.jpg" })
        let high = try XCTUnwrap(photos.first { $0.relativePath == "b.jpg" })
        model.applySelection(SelectionState(order: [low.id], anchor: low.id))
        model.rate(PhotoRating(4))
        model.rate(PhotoRating(2))
        model.rate(PhotoRating(4))
        model.applySelection(SelectionState(order: [high.id], anchor: high.id))
        await wait(model) { RatingFileWrite.relectureApplication(first) == .stars(4) && $0.noteWriting.fileWriteInFlight == false }
        XCTAssertEqual(model.noteWriting.fileWriteLaunches, 1)
        XCTAssertEqual(RatingFileWrite.relectureApplication(second), .absent)
        XCTAssertEqual(model.notes.ratings[low.id]?.value, 4)
        XCTAssertEqual(model.notes.fileWrites[low.id]?.kind, .verified)
    }

    func testReleaseKeepsTheFileAndAnExplicitClearRemovesTheStar() async throws {
        let box = try DirectWriteBox()
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        try KeywordFixtures.jpeg(shade: 0.4).write(to: jpeg)
        try await box.open()
        try await box.authorize()
        let id = try XCTUnwrap(box.model.photos.first).id
        box.model.applySelection(SelectionState(order: [id], anchor: id))
        box.model.rate(PhotoRating(4))
        await wait(box.model) {
            RatingFileWrite.relectureApplication(jpeg) == .stars(4) && $0.notes.fileRatings[id] != nil
        }
        let launches = box.model.noteWriting.fileWriteLaunches
        box.model.releaseNote()
        try await Task.sleep(nanoseconds: 80_000_000)
        XCTAssertEqual(RatingFileWrite.relectureApplication(jpeg), .stars(4))
        XCTAssertEqual(box.model.noteWriting.fileWriteLaunches, launches)
        XCTAssertNil(box.model.notes.ratings[id])
        box.model.rate(nil)
        await wait(box.model) {
            RatingFileWrite.relectureApplication(jpeg) == .absent
                && $0.notes.ratingClears[id] != nil
                && $0.notes.fileWrites[id]?.kind == .verified
                && $0.noteWriting.fileWriteInFlight == false
        }
        XCTAssertNil(box.model.notes.ratings[id])
        XCTAssertEqual(box.model.notes.fileWrites[id]?.kind, .verified)
        XCTAssertEqual(box.model.notes.fileWrites[id]?.requestedClear, true)
    }

    /// Slice 073 : l'annulation d'une écriture en attente (« restaurer ») est retirée ; l'interface ne la
    /// proposait plus depuis 071.
    func testARefusedFormatAndAGroupDoNotWrite() async throws {
        let box = try DirectWriteBox()
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        let other = box.url("autre.jpg")
        let png = box.url("format-refuse.gif")
        let pngBytes = try KeywordFixtures.jpeg(shade: 0.1)
        try pngBytes.write(to: png)
        try KeywordFixtures.jpeg(shade: 0.3).write(to: jpeg)
        try KeywordFixtures.jpeg(shade: 0.6).write(to: other)
        try await box.open()
        try await box.authorize()
        let model = box.model
        let jpegID = try XCTUnwrap(model.photos.first { $0.relativePath == "note.jpg" }).id
        let otherID = try XCTUnwrap(model.photos.first { $0.relativePath == "autre.jpg" }).id
        let pngID = try XCTUnwrap(model.photos.first { $0.relativePath == "format-refuse.gif" }).id
        model.applySelection(SelectionState(order: [pngID], anchor: pngID))
        model.rate(PhotoRating(3))
        await wait(model) { $0.notes.fileWrites[pngID]?.failureReason == .formatRefused }
        XCTAssertTrue(model.selectedFileWriteCaption.contains("format-refuse.gif"))
        XCTAssertTrue(model.selectedFileWriteCaption.contains("pas encore pris en charge"))
        XCTAssertNil(model.decisionState.decisionError, "slice 071 : un format non écrit n'est pas un échec annoncé")
        XCTAssertEqual(model.noteCompactPresentation.status?.id, .note)
        XCTAssertEqual(try Data(contentsOf: png), pngBytes)
        XCTAssertEqual(model.notes.ratings[pngID]?.value, 3)

        model.applySelection(SelectionState(order: [jpegID, otherID], anchor: jpegID))
        model.rate(PhotoRating(5))
        await wait(model) {
            RatingFileWrite.relectureApplication(jpeg) == .stars(5)
                && RatingFileWrite.relectureApplication(other) == .stars(5)
                && $0.noteWriting.fileWriteInFlight == false
        }
        XCTAssertEqual(model.notes.ratings[jpegID]?.value, 5)
        XCTAssertEqual(model.notes.ratings[otherID]?.value, 5)
        // Slice 071 : une écriture de groupe réussie n'ajoute aucun bilan au bandeau.
        XCTAssertFalse(model.groupActions.groupResult?.text.contains("écrite") ?? false, model.groupActions.groupResult?.text ?? "")
    }

    /// Slice 071 : un échec d'écriture dans un groupe garde son bilan ; une écriture réussie n'en ajoute pas.
    func testAGroupFailureIsTheOnlyBalanceShown() async throws {
        let box = try DirectWriteBox()
        defer { box.close() }
        let locked = box.url("verrou.jpg")
        let free = box.url("libre.jpg")
        try KeywordFixtures.jpeg(shade: 0.3).write(to: locked)
        try KeywordFixtures.jpeg(shade: 0.6).write(to: free)
        try await box.open()
        try await box.authorize()
        let model = box.model
        let lockedID = try XCTUnwrap(model.photos.first { $0.relativePath == "verrou.jpg" }).id
        let freeID = try XCTUnwrap(model.photos.first { $0.relativePath == "libre.jpg" }).id
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: locked.path) }
        model.applySelection(SelectionState(order: [lockedID, freeID], anchor: lockedID))
        model.rate(PhotoRating(3))
        await wait(model) {
            $0.notes.fileWrites[lockedID]?.kind == .failed && $0.notes.fileWrites[freeID]?.kind == .verified
                && $0.noteWriting.fileWriteInFlight == false
        }
        try await Task.sleep(nanoseconds: 100_000_000)
        let text = model.groupActions.groupResult?.text ?? ""
        XCTAssertTrue(text.contains("verrou.jpg"), text)
        XCTAssertTrue(text.contains("1 échec"), text)
        XCTAssertFalse(text.contains("libre.jpg"), "une écriture réussie n'est pas nommée : \(text)")
    }

    func testASupportedHEICIsWrittenAndAnUnsupportedOneStaysLocal() async throws {
        let box = try DirectWriteBox()
        defer { box.close() }
        let gain: Data
        do { gain = try HEICWriteFixtures.heic(shade: 0.3, xmp: false, gainMap: true) }
        catch { throw XCTSkip("encodeur HEIC avec carte de gain indisponible") }
        let supported = box.url("prise.heic")
        let simple = box.url("simple.heic")
        let simpleBytes = try HEICWriteFixtures.heic(shade: 0.6, xmp: false, gainMap: false)
        try gain.write(to: supported)
        try simpleBytes.write(to: simple)
        try await box.open()
        try await box.authorize()
        let model = box.model
        let supportedID = try XCTUnwrap(model.photos.first { $0.relativePath == "prise.heic" }).id
        let simpleID = try XCTUnwrap(model.photos.first { $0.relativePath == "simple.heic" }).id
        let pixels = try XCTUnwrap(HEICWriteFixtures.pixels(gain))

        model.applySelection(SelectionState(order: [supportedID], anchor: supportedID))
        model.rate(PhotoRating(4))
        await wait(model) {
            RatingFileWrite.relectureApplication(supported) == .stars(4) && $0.notes.fileWrites[supportedID]?.kind == .verified && $0.noteWriting.fileWriteInFlight == false
        }
        let written = try Data(contentsOf: supported)
        XCTAssertEqual(HEICWriteFixtures.pixels(written), pixels)
        XCTAssertEqual(HEICWriteFixtures.gainMapBytes(written), HEICWriteFixtures.gainMapBytes(gain))
        XCTAssertEqual(model.notes.ratings[supportedID]?.value, 4)

        model.rate(nil)
        await wait(model) {
            RatingFileWrite.relectureApplication(supported) == .absent && $0.notes.fileWrites[supportedID]?.kind == .verified && $0.noteWriting.fileWriteInFlight == false
        }
        XCTAssertEqual(HEICWriteFixtures.pixels(try Data(contentsOf: supported)), pixels)

        model.applySelection(SelectionState(order: [simpleID], anchor: simpleID))
        model.rate(PhotoRating(2))
        await wait(model) { $0.notes.fileWrites[simpleID]?.kind == .failed && $0.noteWriting.fileWriteInFlight == false }
        XCTAssertEqual(model.notes.fileWrites[simpleID]?.failureReason, .structure)
        XCTAssertEqual(model.notes.ratings[simpleID]?.value, 2)
        XCTAssertEqual(try Data(contentsOf: simple), simpleBytes)
    }

    func testAReadFolderIsNotPromotedAndAnExistingNoteIsNotWrittenOnRefresh() async throws {
        var asked = 0
        let box = try DirectWriteBox(chooseWriteFolder: {
            asked += 1
            return nil
        })
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        try KeywordFixtures.jpeg(shade: 0.5).write(to: jpeg)
        try await box.open()
        let model = box.model
        let id = try XCTUnwrap(model.photos.first).id
        let readBookmark = try XCTUnwrap(model.selectedLibrary?.bookmark)
        model.applySelection(SelectionState(order: [id], anchor: id))
        model.rate(PhotoRating(2))
        await wait(model) { $0.notes.ratings[id]?.value == 2 }
        XCTAssertEqual(asked, 0, "slice 091 : le geste n'ouvre plus le sélecteur")
        XCTAssertNil(model.selectedLibrary?.writeBookmark)
        XCTAssertEqual(model.selectedLibrary?.bookmark, readBookmark)
        XCTAssertEqual(RatingFileWrite.relectureApplication(jpeg), .absent)
        XCTAssertTrue(model.selectedFileWriteCaption.contains(WriteAuthorizationText.noteNotice))
        XCTAssertEqual(model.noteWriting.fileWriteLaunches, 0)

        try await box.authorize()
        try model.catalog?.setRating(PhotoRating(4), forPhoto: id)
        await wait(model) { $0.notes.ratings[id]?.value == 4 }
        model.refresh()
        await wait(model) { $0.libraryRun.activeRun == nil && $0.noteWriting.fileWriteInFlight == false }
        XCTAssertEqual(RatingFileWrite.relectureApplication(jpeg), .absent)
        XCTAssertEqual(model.notes.ratings[id]?.value, 4)
    }

    /// Slice 072 : un fichier remplacé ailleurs après le geste, note inconnue de Culling au geste,
    /// est plus récent. Ses octets restent, sa note (aucune) devient celle de Culling, sans échec.
    func testAFileReplacedWhileTheWriteWaitsKeepsTheNewBytesAndItsNote() async throws {
        let box = try DirectWriteBox()
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        try KeywordFixtures.jpeg(shade: 0.2).write(to: jpeg)
        try await box.open()
        try await box.authorize()
        let model = box.model
        let id = try XCTUnwrap(model.photos.first).id
        model.applySelection(SelectionState(order: [id], anchor: id))
        let gate = SuspendGate()
        let holder = Task.detached {
            await FileActivitySerializer.shared.run { await gate.enter() }
        }
        let entered = await gate.waitUntilEntered()
        XCTAssertTrue(entered)
        defer { gate.release() }
        model.rate(PhotoRating(4))
        let replacement = try KeywordFixtures.jpeg(shade: 0.91)
        try replacement.write(to: jpeg)
        let frozen = try Data(contentsOf: jpeg)
        gate.release()
        _ = await holder.value
        await wait(model) { $0.noteWriting.fileWriteInFlight == false && $0.notes.ratings[id] == nil }
        XCTAssertEqual(try Data(contentsOf: jpeg), frozen)
        XCTAssertNotEqual(model.notes.fileWrites[id]?.kind, .failed)
        XCTAssertNil(model.decisionState.decisionError)
        XCTAssertNotEqual(RatingFileWrite.relectureApplication(jpeg), .stars(4))
    }

    func testASuspendedWriteRunsOffTheMainThreadAndKeepsTheLastIntention() async throws {
        let box = try DirectWriteBox()
        defer { box.close() }
        let first = box.url("a.jpg")
        let second = box.url("b.jpg")
        try KeywordFixtures.jpeg(shade: 0.2).write(to: first)
        try KeywordFixtures.jpeg(shade: 0.8).write(to: second)
        try await box.open()
        try await box.authorize()
        let model = box.model
        let low = try XCTUnwrap(model.photos.first { $0.relativePath == "a.jpg" })
        let high = try XCTUnwrap(model.photos.first { $0.relativePath == "b.jpg" })
        let gate = SuspendGate()
        DirectFileWriteProbe.shared.resetObservation()
        DirectFileWriteProbe.shared.setHook { await gate.enter() }
        defer {
            DirectFileWriteProbe.shared.setHook(nil)
            gate.release()
        }
        model.applySelection(SelectionState(order: [low.id], anchor: low.id))
        model.rate(PhotoRating(2))
        let entered = await gate.waitUntilEntered()
        XCTAssertTrue(entered)
        model.rate(PhotoRating(4))
        model.applySelection(SelectionState(order: [high.id], anchor: high.id))
        XCTAssertEqual(model.selectedPhotoID, high.id)
        gate.release()
        model.applySelection(SelectionState(order: [low.id], anchor: low.id))
        await wait(model) {
            RatingFileWrite.relectureApplication(first) == .stars(4) && $0.noteWriting.fileWriteInFlight == false
        }
        let launches = model.noteWriting.fileWriteLaunches
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(model.noteWriting.fileWriteLaunches, launches)
        XCTAssertEqual(model.notes.ratings[low.id]?.value, 4)
        XCTAssertEqual(RatingFileWrite.relectureApplication(second), .absent)
        XCTAssertEqual(DirectFileWriteProbe.shared.offMainAtWrite(), true)
    }

    func testAGroupAndAReleaseDropWritesThatHaveNotReplacedTheFile() async throws {
        let box = try DirectWriteBox()
        defer { box.close() }
        let jpeg = box.url("a.jpg")
        let other = box.url("b.jpg")
        let original = try KeywordFixtures.jpeg(shade: 0.3)
        let otherBytes = try KeywordFixtures.jpeg(shade: 0.6)
        try original.write(to: jpeg)
        try otherBytes.write(to: other)
        try await box.open()
        try await box.authorize()
        let model = box.model
        let jpegID = try XCTUnwrap(model.photos.first { $0.relativePath == "a.jpg" }).id
        let otherID = try XCTUnwrap(model.photos.first { $0.relativePath == "b.jpg" }).id
        let gate = SuspendGate()
        DirectFileWriteProbe.shared.resetObservation()
        DirectFileWriteProbe.shared.setHook { await gate.enter() }
        defer {
            DirectFileWriteProbe.shared.setHook(nil)
            gate.release()
        }
        model.applySelection(SelectionState(order: [jpegID], anchor: jpegID))
        model.rate(PhotoRating(4))
        let groupEntered = await gate.waitUntilEntered()
        XCTAssertTrue(groupEntered)
        model.rate(PhotoRating(2))
        model.applySelection(SelectionState(order: [jpegID, otherID], anchor: jpegID))
        model.rate(PhotoRating(1))
        gate.release()
        await wait(model) { $0.noteWriting.fileWriteInFlight == false && $0.notes.ratings[jpegID]?.value == 1 }
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(RatingFileWrite.relectureApplication(jpeg), .stars(1))
        XCTAssertEqual(RatingFileWrite.relectureApplication(other), .stars(1))
        XCTAssertNotEqual(try Data(contentsOf: jpeg), original)
        XCTAssertNotEqual(try Data(contentsOf: other), otherBytes)
        XCTAssertEqual(model.notes.ratings[otherID]?.value, 1)
        let written = try Data(contentsOf: jpeg)
        model.performGroupUndo()
        await wait(model) { $0.notes.ratings[jpegID]?.value == 2 && $0.notes.ratings[otherID] == nil }
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(try Data(contentsOf: jpeg), written)
        XCTAssertEqual(RatingFileWrite.relectureApplication(jpeg), .stars(1))

        model.applySelection(SelectionState(order: [jpegID], anchor: jpegID))
        let releaseGate = SuspendGate()
        DirectFileWriteProbe.shared.setHook { await releaseGate.enter() }
        model.rate(PhotoRating(5))
        let releaseEntered = await releaseGate.waitUntilEntered()
        XCTAssertTrue(releaseEntered)
        let during = try Data(contentsOf: jpeg)
        model.releaseNote()
        releaseGate.release()
        await wait(model) { $0.notes.ratings[jpegID] == nil && $0.noteWriting.fileWriteInFlight == false }
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(try Data(contentsOf: jpeg), during)
        XCTAssertEqual(RatingFileWrite.relectureApplication(jpeg), .stars(1))
        XCTAssertNil(model.notes.ratings[jpegID])
    }

    func testAnAcceptedFolderWritesTheIntentionJustAuthorized() async throws {
        let chosen = ChosenFolder()
        let box = try DirectWriteBox(chooseWriteFolder: { chosen.choose() })
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        try KeywordFixtures.jpeg(shade: 0.4).write(to: jpeg)
        try await box.open()
        chosen.url = URL(fileURLWithPath: try XCTUnwrap(box.model.selectedLibrary).lastPath)
        let model = box.model
        let id = try XCTUnwrap(model.photos.first).id
        let readBookmark = try XCTUnwrap(model.selectedLibrary?.bookmark)
        model.applySelection(SelectionState(order: [id], anchor: id))
        model.rate(PhotoRating(4))
        await wait(model) { $0.notes.ratings[id]?.value == 4 && $0.noteWriting.fileWriteInFlight == false }
        XCTAssertEqual(chosen.count, 0, "slice 091 : le geste n'ouvre pas le sélecteur")
        model.authorizeFromNotice()
        await wait(model) {
            RatingFileWrite.relectureApplication(jpeg) == .stars(4) && $0.noteWriting.fileWriteInFlight == false
        }
        XCTAssertEqual(chosen.count, 1)
        XCTAssertEqual(model.selectedLibrary?.bookmark, readBookmark)
        XCTAssertNotNil(model.selectedLibrary?.writeBookmark)
        XCTAssertNotEqual(model.selectedLibrary?.writeBookmark, Data())
        model.rate(PhotoRating(2))
        await wait(model) {
            RatingFileWrite.relectureApplication(jpeg) == .stars(2) && $0.noteWriting.fileWriteInFlight == false
        }
        XCTAssertEqual(chosen.count, 1)
        XCTAssertEqual(model.selectedLibrary?.bookmark, readBookmark)
    }

    func testAWrongFolderLeavesTheNoteLocalAndTheReadBookmarkUntouched() async throws {
        let chosen = ChosenFolder()
        let box = try DirectWriteBox(chooseWriteFolder: { chosen.choose() })
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        try KeywordFixtures.jpeg(shade: 0.4).write(to: jpeg)
        try await box.open()
        chosen.url = URL(fileURLWithPath: "/tmp/culling-autre-dossier-\(UUID().uuidString)")
        let model = box.model
        let id = try XCTUnwrap(model.photos.first).id
        let readBookmark = try XCTUnwrap(model.selectedLibrary?.bookmark)
        model.applySelection(SelectionState(order: [id], anchor: id))
        model.rate(PhotoRating(4))
        await wait(model) { $0.notes.ratings[id]?.value == 4 && $0.noteWriting.fileWriteInFlight == false }
        XCTAssertEqual(chosen.count, 0, "slice 091 : le geste n'ouvre pas le sélecteur")
        model.authorizeFromNotice()
        XCTAssertEqual(chosen.count, 1)
        XCTAssertNil(model.selectedLibrary?.writeBookmark)
        XCTAssertEqual(model.selectedLibrary?.bookmark, readBookmark)
        XCTAssertEqual(RatingFileWrite.relectureApplication(jpeg), .absent)
        XCTAssertEqual(model.notes.ratings[id]?.value, 4)
        XCTAssertEqual(model.noteWriting.fileWriteLaunches, 0)
    }

    func testAnUnreadableFileKeepsTheFailureOnThatPhoto() async throws {
        let box = try DirectWriteBox()
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        let other = box.url("autre.jpg")
        try KeywordFixtures.jpeg(shade: 0.2).write(to: jpeg)
        try KeywordFixtures.jpeg(shade: 0.7).write(to: other)
        try await box.open()
        try await box.authorize()
        let model = box.model
        let id = try XCTUnwrap(model.photos.first { $0.relativePath == "note.jpg" }).id
        let otherID = try XCTUnwrap(model.photos.first { $0.relativePath == "autre.jpg" }).id
        try FileManager.default.removeItem(at: jpeg)
        model.applySelection(SelectionState(order: [id], anchor: id))
        model.rate(PhotoRating(4))
        await wait(model) { $0.notes.fileWrites[id]?.kind == .failed && $0.noteWriting.fileWriteInFlight == false }
        XCTAssertEqual(model.notes.fileWrites[id]?.failureReason, .missing)
        XCTAssertEqual(model.notes.ratings[id]?.value, 4)
        let launches = model.noteWriting.fileWriteLaunches
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(model.noteWriting.fileWriteLaunches, launches)
        model.applySelection(SelectionState(order: [otherID], anchor: otherID))
        model.rate(PhotoRating(3))
        await wait(model) {
            RatingFileWrite.relectureApplication(other) == .stars(3) && $0.noteWriting.fileWriteInFlight == false
        }
        XCTAssertEqual(model.notes.fileWrites[id]?.kind, .failed)
        XCTAssertEqual(model.notes.fileWrites[id]?.failureReason, .missing)
        XCTAssertEqual(model.notes.ratings[id]?.value, 4)
        XCTAssertNil(model.decisionState.decisionError)
        model.applySelection(SelectionState(order: [id], anchor: id))
        XCTAssertTrue(model.selectedFileWriteCaption.contains(FileWriteCopy.failed(.missing)))
    }

    func testWritingOneStarToTwoClearsTheCardAndARepeatDoesNotRewrite() async throws {
        let box = try DirectWriteBox()
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>1</xmp:Rating>"), shade: 0.4).write(to: jpeg)
        try await box.open()
        try await box.authorize()
        let model = box.model
        let id = try XCTUnwrap(model.photos.first).id
        model.applySelection(SelectionState(order: [id], anchor: id))
        try model.catalog?.recordReadRatings([
            id: FileRatingRead(imageToken: .stars(1), imageFailed: false),
        ])
        await wait(model) { $0.notes.fileRatings[id]?.imageToken == .stars(1) }
        model.rate(PhotoRating(2))
        await wait(model) {
            RatingFileWrite.relectureApplication(jpeg) == .stars(2)
                && $0.notes.fileRatings[id]?.imageToken == .stars(2)
                && $0.notes.fileWrites[id]?.kind == .verified
                && $0.notes.ratingSync[id]?.relation == .synced
                && $0.notes.ratings[id]?.value == 2
                && $0.noteWriting.fileWriteInFlight == false
        }
        XCTAssertEqual(model.notes.fileRatings[id]?.imageToken, .stars(2))
        XCTAssertFalse(noteDiffers(model, id))
        XCTAssertEqual(model.notes.ratingSync[id]?.relation, .synced)
        let launches = model.noteWriting.fileWriteLaunches
        let bytes = try Data(contentsOf: jpeg)
        model.writeSelectedFileRating()
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertFalse(model.noteWriting.fileWriteInFlight)
        XCTAssertEqual(model.noteWriting.fileWriteLaunches, launches)
        XCTAssertEqual(try Data(contentsOf: jpeg), bytes)
        XCTAssertFalse(noteDiffers(model, id))
        XCTAssertEqual(model.notes.ratings[id]?.value, 2)
    }

    func testRepeatedResolveClicksWhileAWriteRunsDoNotQueueAnother() async throws {
        let box = try DirectWriteBox()
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>1</xmp:Rating>"), shade: 0.45).write(to: jpeg)
        try await box.open()
        try await box.authorize()
        let model = box.model
        let id = try XCTUnwrap(model.photos.first).id
        model.applySelection(SelectionState(order: [id], anchor: id))
        let gate = SuspendGate()
        DirectFileWriteProbe.shared.resetObservation()
        DirectFileWriteProbe.shared.setHook { await gate.enter() }
        defer {
            DirectFileWriteProbe.shared.setHook(nil)
            gate.release()
        }
        model.rate(PhotoRating(2))
        let entered = await gate.waitUntilEntered()
        XCTAssertTrue(entered)
        model.writeSelectedFileRating()
        model.writeSelectedFileRating()
        gate.release()
        await wait(model) {
            RatingFileWrite.relectureApplication(jpeg) == .stars(2) && $0.noteWriting.fileWriteInFlight == false
        }
        XCTAssertEqual(model.noteWriting.fileWriteLaunches, 1)
        XCTAssertEqual(RatingFileWrite.relectureApplication(jpeg), .stars(2))
        XCTAssertEqual(model.notes.ratings[id]?.value, 2)
    }

    /// Slice 072 (US2.3) : le fichier a changé ailleurs avant le geste, sans relecture par Culling ;
    /// le geste (écrire à nouveau) est le dernier changement et il est écrit.
    func testAnExternalFileChangeCanBeWrittenAgain() async throws {
        let box = try DirectWriteBox()
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>1</xmp:Rating>"), shade: 0.2).write(to: jpeg)
        try await box.open()
        try await box.authorize()
        let model = box.model
        let id = try XCTUnwrap(model.photos.first).id
        model.applySelection(SelectionState(order: [id], anchor: id))
        model.rate(PhotoRating(2))
        await wait(model) {
            RatingFileWrite.relectureApplication(jpeg) == .stars(2)
                && $0.notes.fileWrites[id]?.kind == .verified
                && $0.noteWriting.fileWriteInFlight == false
        }
        try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>1</xmp:Rating>"), shade: 0.9).write(to: jpeg)
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(30)], ofItemAtPath: jpeg.path
        )
        XCTAssertEqual(RatingFileWrite.relectureApplication(jpeg), .stars(1))
        let launches = model.noteWriting.fileWriteLaunches
        model.writeSelectedFileRating()
        await wait(model) {
            RatingFileWrite.relectureApplication(jpeg) == .stars(2) && $0.noteWriting.fileWriteInFlight == false
        }
        XCTAssertGreaterThan(model.noteWriting.fileWriteLaunches, launches)
        XCTAssertEqual(RatingFileWrite.relectureApplication(jpeg), .stars(2))
        XCTAssertEqual(model.notes.ratings[id]?.value, 2)
        XCTAssertEqual(model.notes.fileRatings[id]?.imageToken, .stars(2))
        XCTAssertFalse(noteDiffers(model, id))
    }

    /// Slice 072 : un fichier annexe n'est ni lu pour la note, ni réécrit. La note est celle de l'image.
    func testASidecarIsIgnoredAndNotRewritten() async throws {
        let box = try DirectWriteBox()
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        let sidecar = box.url("note.jpg.xmp")
        try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>1</xmp:Rating>"), shade: 0.3).write(to: jpeg)
        let sidecarBytes = KeywordFixtures.xmpData(XMPFields(extra: "<xmp:Rating>5</xmp:Rating>"))
        try sidecarBytes.write(to: sidecar)
        try await box.open()
        try await box.authorize()
        let model = box.model
        let id = try XCTUnwrap(model.photos.first { $0.relativePath == "note.jpg" }).id
        model.applySelection(SelectionState(order: [id], anchor: id))
        try model.catalog?.recordReadRatings([
            id: FileRatingRead(imageToken: .stars(1), imageFailed: false),
        ])
        await wait(model) { $0.notes.fileRatings[id]?.imageToken == .stars(1) }
        XCTAssertEqual(model.notes.displayedNote(for: id).starValue, 1, "l'annexe à 5 étoiles ne compte pas")
        model.rate(PhotoRating(2))
        await wait(model) {
            RatingFileWrite.relectureApplication(jpeg) == .stars(2)
                && $0.notes.fileWrites[id]?.kind == .verified
                && $0.notes.ratingSync[id]?.relation == .synced
                && $0.noteWriting.fileWriteInFlight == false
        }
        XCTAssertEqual(try Data(contentsOf: sidecar), sidecarBytes)
        XCTAssertEqual(model.notes.displayedNote(for: id).starValue, 2)
        XCTAssertFalse(noteDiffers(model, id))
    }

    func testAFalseConflictOfTwoAgainstTwoClearsWithoutWriting() async throws {
        let box = try DirectWriteBox()
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>2</xmp:Rating>"), shade: 0.4).write(to: jpeg)
        try await box.open()
        try await box.authorize()
        let model = box.model
        let id = try XCTUnwrap(model.photos.first).id
        model.applySelection(SelectionState(order: [id], anchor: id))
        let bytes = try Data(contentsOf: jpeg)
        try model.catalog?.recordReadRatings([
            id: FileRatingRead(imageToken: .stars(1), imageFailed: false),
        ])
        await wait(model) { $0.notes.fileRatings[id]?.imageToken == .stars(1) }
        _ = try model.catalog?.setRating(PhotoRating(2), forPhoto: id)
        await wait(model) { $0.notes.ratings[id]?.value == 2 && $0.notes.ratingSync[id]?.relation == .needsWrite }
        XCTAssertTrue(noteDiffers(model, id))
        let launches = model.noteWriting.fileWriteLaunches
        try model.catalog?.recordReadRatings([
            id: FileRatingRead(imageToken: .stars(2), imageFailed: false),
        ])
        await wait(model) {
            $0.notes.fileRatings[id]?.imageToken == .stars(2)
                && $0.notes.ratingSync[id]?.relation == .synced
                && !self.noteDiffers($0, id)
        }
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(model.noteWriting.fileWriteLaunches, launches)
        XCTAssertEqual(try Data(contentsOf: jpeg), bytes)
        XCTAssertEqual(model.notes.ratings[id]?.value, 2)
        XCTAssertFalse(noteDiffers(model, id))
    }

    func testAnExternalChangeCarryingTheSameNoteDoesNotWrite() async throws {
        let box = try DirectWriteBox()
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>2</xmp:Rating>"), shade: 0.2).write(to: jpeg)
        try await box.open()
        try await box.authorize()
        let model = box.model
        let id = try XCTUnwrap(model.photos.first).id
        model.applySelection(SelectionState(order: [id], anchor: id))
        let seen = Date().addingTimeInterval(5)
        try model.catalog?.recordReadRatings([
            id: FileRatingRead(imageToken: .stars(2), imageFailed: false),
        ], at: seen)
        let ready = Date().addingTimeInterval(2)
        while model.notes.fileRatings[id]?.imageToken != .stars(2) || model.notes.fileRatings[id]?.readAt == nil, Date() < ready {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        let read = try XCTUnwrap(model.notes.fileRatings[id], "aucune lecture — note « \(model.selectedNoteCaption) »")
        XCTAssertEqual(read.imageToken, .stars(2))
        XCTAssertEqual(
            read.readAt?.timeIntervalSince1970 ?? 0, seen.timeIntervalSince1970, accuracy: 0.001
        )
        let launches = model.noteWriting.fileWriteLaunches
        let original = try Data(contentsOf: jpeg)
        model.rate(PhotoRating(2))
        let rated = Date().addingTimeInterval(2)
        while (model.notes.ratings[id]?.value != 2 || model.noteWriting.fileWriteInFlight), Date() < rated {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(model.notes.ratings[id]?.value, 2)
        XCTAssertFalse(model.noteWriting.fileWriteInFlight)
        XCTAssertEqual(model.noteWriting.fileWriteLaunches, launches)
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
        XCTAssertEqual(model.notes.ratingSync[id]?.relation, .synced)
        XCTAssertFalse(noteDiffers(model, id))

        try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>2</xmp:Rating>"), shade: 0.85).write(to: jpeg)
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(30)], ofItemAtPath: jpeg.path
        )
        let externalBytes = try Data(contentsOf: jpeg)
        XCTAssertNotEqual(externalBytes, original)
        let reread = Date().addingTimeInterval(90)
        try model.catalog?.recordReadRatings([
            id: FileRatingRead(imageToken: .stars(2), imageFailed: false),
        ], at: reread)
        await wait(model) {
            let stamp = $0.notes.fileRatings[id]?.readAt?.timeIntervalSince1970 ?? 0
            return stamp + 0.001 >= reread.timeIntervalSince1970
                && $0.notes.ratingSync[id]?.relation == .synced
                && !self.noteDiffers($0, id)
        }
        model.writeSelectedFileRating()
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertFalse(model.noteWriting.fileWriteInFlight)
        XCTAssertEqual(model.noteWriting.fileWriteLaunches, launches)
        XCTAssertEqual(try Data(contentsOf: jpeg), externalBytes)
        XCTAssertEqual(model.notes.ratings[id]?.value, 2)
        XCTAssertFalse(noteDiffers(model, id))
    }

    /// Portée active, écriture retenue, puis une autre bibliothèque.
    /// L'intention reste celle de la photo d'origine et n'écrit pas la seconde copie.
    func testAnActiveScopeWithAPendingNoteWriteKeepsThatPhotoWhenTheLibraryChanges() async throws {
        let support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-note-switch-\(UUID().uuidString)")
        let preferencesName = "culling-note-switch-\(UUID().uuidString)"
        let firstLibrary = try TemporaryLibrary(prefix: "culling-note-switch-a")
        let secondLibrary = try TemporaryLibrary(prefix: "culling-note-switch-b")
        let backups = try TemporaryLibrary(prefix: "culling-note-switch-bak")
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true },
            fileWriteBackups: backups.root
        )
        let gate = SuspendGate()
        defer {
            DirectFileWriteProbe.shared.setHook(nil)
            gate.release()
            model.shutDown()
            firstLibrary.remove()
            secondLibrary.remove()
            backups.remove()
            try? FileManager.default.removeItem(at: support)
            UserDefaults().removePersistentDomain(forName: preferencesName)
        }
        let firstJPEG = firstLibrary.url("note.jpg")
        let secondJPEG = secondLibrary.url("note.jpg")
        let firstOriginal = try KeywordFixtures.jpeg(shade: 0.21)
        let secondOriginal = try KeywordFixtures.jpeg(shade: 0.79)
        try firstOriginal.write(to: firstJPEG)
        try secondOriginal.write(to: secondJPEG)

        await model.start()?.value
        await model.add(folder: firstLibrary.root)
        await wait(model) { $0.photos.count == 1 && $0.libraryRun.activeRun == nil }
        let firstLibraryID = try XCTUnwrap(model.selectedLibraryID)
        let firstPhotoID = try XCTUnwrap(model.photos.first).id
        let listed = try XCTUnwrap(model.selectedLibrary)
        try model.catalog?.updateWriteBookmark(Data(listed.lastPath.utf8), forLibrary: firstLibraryID)
        try model.catalog?.setNotesWriteEnabled(true, forLibrary: firstLibraryID)
        await wait(model) { $0.selectedLibrary?.notesWriteEnabled == true && $0.selectedLibrary?.writeBookmark != nil }

        await model.add(folder: secondLibrary.root)
        await wait(model) { $0.selectedLibraryID != firstLibraryID && $0.photos.count == 1 && $0.libraryRun.activeRun == nil }
        let secondLibraryID = try XCTUnwrap(model.selectedLibraryID)
        let secondPhotoID = try XCTUnwrap(model.photos.first).id
        XCTAssertNotEqual(firstPhotoID, secondPhotoID)

        model.select(libraryID: firstLibraryID)
        await wait(model) {
            $0.selectedLibraryID == firstLibraryID && $0.photos.contains { $0.id == firstPhotoID } && $0.libraryRun.activeRun == nil
        }
        DirectFileWriteProbe.shared.setHook { await gate.enter() }
        model.applySelection(SelectionState(order: [firstPhotoID], anchor: firstPhotoID))
        model.rate(PhotoRating(4))
        let entered = await gate.waitUntilEntered()
        XCTAssertTrue(entered)
        await wait(model) { $0.notes.ratings[firstPhotoID]?.value == 4 }
        model.applyNoteFilter(.atLeast(4))
        XCTAssertEqual(model.viewScope.activeNoteFilter, .atLeast(4))
        XCTAssertTrue(model.displayedPhotos.contains { $0.id == firstPhotoID })

        model.select(libraryID: secondLibraryID)
        await wait(model) {
            $0.selectedLibraryID == secondLibraryID && $0.photos.contains { $0.id == secondPhotoID }
        }
        XCTAssertTrue(model.noteWriting.fileWriteInFlight)
        XCTAssertEqual(try Data(contentsOf: secondJPEG), secondOriginal)
        XCTAssertNil(model.notes.ratings[secondPhotoID])
        XCTAssertNil(model.notes.fileWrites[secondPhotoID])
        XCTAssertEqual(model.libraryList.libraries.first { $0.id == firstLibraryID }?.notesWriteEnabled, true)

        gate.release()
        await wait(model) { $0.noteWriting.fileWriteInFlight == false }
        XCTAssertEqual(RatingFileWrite.relectureApplication(firstJPEG), .stars(4))
        XCTAssertEqual(try Data(contentsOf: secondJPEG), secondOriginal)
        let records = try XCTUnwrap(model.catalog).fileWrites(inLibrary: firstLibraryID)
        XCTAssertEqual(records[firstPhotoID]?.kind, .verified)
        XCTAssertNil(model.notes.ratings[secondPhotoID])
        XCTAssertNil(model.notes.fileWrites[secondPhotoID])
    }
}

@MainActor
private final class DirectWriteBox {
    let model: AppModel
    let library: TemporaryLibrary
    let backups: TemporaryLibrary
    let support: URL
    let preferencesName: String

    init(chooseWriteFolder: @escaping @MainActor () -> URL? = { nil }) throws {
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-direct-\(UUID().uuidString)")
        preferencesName = "culling-direct-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-direct-lib")
        backups = try TemporaryLibrary(prefix: "culling-direct-bak")
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: chooseWriteFolder,
            confirmWriteAuthorization: { _ in true },
            fileWriteBackups: backups.root
        )
    }

    func url(_ name: String) -> URL { library.url(name) }

    func open() async throws {
        await model.start()?.value
        await model.add(folder: library.root)
        let deadline = Date().addingTimeInterval(8)
        while model.photos.isEmpty || model.libraryRun.activeRun != nil, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertFalse(model.photos.isEmpty)
        XCTAssertNil(model.libraryRun.activeRun)
    }

    func authorize() async throws {
        let listed = try XCTUnwrap(model.selectedLibrary)
        try model.catalog?.updateWriteBookmark(Data(listed.lastPath.utf8), forLibrary: listed.id)
        try model.catalog?.setNotesWriteEnabled(true, forLibrary: listed.id)
        let deadline = Date().addingTimeInterval(8)
        while model.selectedLibrary?.writeBookmark == nil
            || model.selectedLibrary?.notesWriteEnabled != true, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertNotNil(model.selectedLibrary?.writeBookmark)
        XCTAssertEqual(model.selectedLibrary?.notesWriteEnabled, true)
    }

    func close() {
        model.shutDown()
        library.remove()
        backups.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }
}

private final class ChosenFolder: @unchecked Sendable {
    var url: URL?
    var count = 0

    func choose() -> URL? {
        count += 1
        return url
    }
}

private final class SuspendGate: @unchecked Sendable {
    private let lock = NSLock()
    private var releaseContinuation: CheckedContinuation<Void, Never>?
    private var isEntered = false
    private var isReleased = false

    func enter() async {
        if markEntered() { return }
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            if !storeOrResume(cont) { cont.resume() }
        }
    }

    func waitUntilEntered(timeout: TimeInterval = 5) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if entered { return true }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return false
    }

    func release() {
        resumeRelease()
    }

    private func markEntered() -> Bool {
        lock.lock()
        isEntered = true
        let already = isReleased
        lock.unlock()
        return already
    }

    private var entered: Bool {
        lock.lock()
        let done = isEntered
        lock.unlock()
        return done
    }

    /// `true` si l'attente reste en place. `false` si le relâchement a déjà eu lieu.
    private func storeOrResume(_ cont: CheckedContinuation<Void, Never>) -> Bool {
        lock.lock()
        let already = isReleased
        if !already { releaseContinuation = cont }
        lock.unlock()
        return !already
    }

    private func resumeRelease() {
        lock.lock()
        isReleased = true
        let waiter = releaseContinuation
        releaseContinuation = nil
        lock.unlock()
        waiter?.resume()
    }
}
