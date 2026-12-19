import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Deux signets à l'ajout, activation séparée, anciennes bibliothèques, redémarrage.
@MainActor
final class NotesWriteActivationTests: XCTestCase {
    func testANewLibraryKeepsBothBookmarksAndDoesNotTouchThePhoto() async throws {
        let box = try NotesBox(access: BothGrantsAccess())
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        let original = try KeywordFixtures.jpeg(shade: 0.2)
        try original.write(to: jpeg)
        try await box.open()
        let library = try XCTUnwrap(box.model.selectedLibrary)
        XCTAssertNotEqual(library.bookmark, library.writeBookmark)
        XCTAssertNil(library.notesWriteEnabled)
        XCTAssertNil(library.decisionsWriteEnabled)
        XCTAssertEqual(box.model.notesWriteMenuTitle, FileWriteCopy.activateMenu)
        XCTAssertEqual(box.model.decisionsWriteMenuTitle, FileWriteCopy.activateDecisionsMenu)
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
        XCTAssertEqual(box.prompts, 0)
    }

    /// Slice 091 : le clic ne demande plus rien. La note reste dans Culling sans réponse mémorisée,
    /// jusqu'au menu ; rien ne se rouvre au redémarrage.
    func testNoWindowThenRestartThenActivateThenDisable() async throws {
        let box = try NotesBox(access: BothGrantsAccess())
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        let original = try KeywordFixtures.jpeg(shade: 0.35)
        try original.write(to: jpeg)
        try await box.open()
        let id = try XCTUnwrap(box.model.photos.first).id
        box.model.applySelection(SelectionState(order: [id], anchor: id))
        box.model.rate(PhotoRating(4))
        await box.wait { $0.notes.ratings[id]?.value == 4 && $0.noteWriting.fileWriteInFlight == false }
        XCTAssertEqual(box.prompts, 0)
        XCTAssertNil(box.model.selectedLibrary?.notesWriteEnabled)
        XCTAssertEqual(box.model.writeAccess.notice?.kind, .notes)
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
        box.model.rate(PhotoRating(2))
        await box.wait { $0.notes.ratings[id]?.value == 2 }
        XCTAssertEqual(box.prompts, 0, "la note suivante n'ouvre rien non plus")
        XCTAssertEqual(try Data(contentsOf: jpeg), original)

        let catalog = box.support.appendingPathComponent("catalog")
        let cache = box.support.appendingPathComponent("cache")
        let preferences = box.preferencesName
        let writeBookmark = try XCTUnwrap(box.model.selectedLibrary?.writeBookmark)
        box.model.shutDown()
        let windows = PromptCount()
        let again = AppModel(
            catalogDirectory: catalog, cacheDirectory: cache,
            folders: BothGrantsAccess(), preferences: UserDefaults(suiteName: preferences)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: { windows.count += 1; return nil },
            confirmWriteAuthorization: { _ in windows.count += 1; return true },
            fileWriteBackups: box.backups.root
        )
        defer { again.shutDown() }
        await again.start()?.value
        await box.waitPhotos(again)
        XCTAssertNil(again.selectedLibrary?.notesWriteEnabled)
        XCTAssertEqual(again.selectedLibrary?.writeBookmark, writeBookmark)
        let againID = try XCTUnwrap(again.photos.first).id
        again.applySelection(SelectionState(order: [againID], anchor: againID))
        again.rate(PhotoRating(5))
        await box.wait(again) { $0.notes.ratings[againID]?.value == 5 && $0.noteWriting.fileWriteInFlight == false }
        XCTAssertEqual(windows.count, 0, "rien ne s'ouvre au redémarrage")
        XCTAssertEqual(try Data(contentsOf: jpeg), original)

        again.performNotesWriteMenu()
        await box.wait(again) {
            RatingFileWrite.relectureApplication(jpeg) == .stars(5) && $0.noteWriting.fileWriteInFlight == false
        }
        XCTAssertEqual(again.selectedLibrary?.notesWriteEnabled, true)
        XCTAssertEqual(windows.count, 0, "signet utilisable : le menu active sans fenêtre")
        again.performNotesWriteMenu()
        XCTAssertEqual(again.selectedLibrary?.notesWriteEnabled, false)
        let written = try Data(contentsOf: jpeg)
        again.rate(PhotoRating(1))
        await box.wait(again) { $0.notes.ratings[againID]?.value == 1 && $0.noteWriting.fileWriteInFlight == false }
        XCTAssertEqual(try Data(contentsOf: jpeg), written, "désactiver laisse la note déjà écrite")
        XCTAssertEqual(again.notes.ratings[againID]?.value, 1)
    }

    /// Slice 091 : une ancienne bibliothèque ne demande le dossier qu'à « Autoriser… », jamais au clic.
    func testAnOldLibraryAsksForTheFolderOnlyFromTheNotice() async throws {
        let folders = FolderAsks()
        let box = try NotesBox(access: OpenFolderAccess(), chooseWrite: { folders.choose() })
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        let original = try KeywordFixtures.jpeg(shade: 0.5)
        try original.write(to: jpeg)
        try await box.open()
        XCTAssertNil(box.model.selectedLibrary?.writeBookmark)
        let id = try XCTUnwrap(box.model.photos.first).id
        box.model.applySelection(SelectionState(order: [id], anchor: id))
        box.model.rate(PhotoRating(3))
        await box.wait { $0.notes.ratings[id]?.value == 3 && $0.noteWriting.fileWriteInFlight == false }
        XCTAssertEqual(folders.count, 0)
        XCTAssertEqual(box.prompts, 0)
        XCTAssertEqual(box.model.writeAccess.notice?.kind, .notes)
        box.model.authorizeFromNotice()
        XCTAssertEqual(box.prompts, 1, "le message préalable, puis le sélecteur")
        XCTAssertEqual(folders.count, 1)
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
        box.model.rate(PhotoRating(1))
        await box.wait { $0.notes.ratings[id]?.value == 1 }
        XCTAssertEqual(folders.count, 1, "annuler ne rouvre rien au clic suivant")
        XCTAssertNil(box.model.selectedLibrary?.writeBookmark)
    }

    func testWelcomeSaysReadingComesBeforeConsent() {
        XCTAssertFalse(LibraryText.welcomeDetail.contains("sans jamais"))
        XCTAssertTrue(LibraryText.welcomeDetail.contains("Culling les lit"))
        XCTAssertTrue(LibraryText.welcomeDetail.contains("étoiles"))
        XCTAssertTrue(LibraryText.welcomeDetail.contains("décisions"))
        XCTAssertTrue(LibraryText.welcomeDetail.contains("mots-clés"))
        XCTAssertTrue(LibraryText.welcomeDetail.contains("votre accord"))
        XCTAssertFalse(LibraryText.welcomeDetail.contains("activation séparée"))
    }

    func testADecisionWriteDoesNotLookLikeAnExternalChangeForStars() async throws {
        let box = try NotesBox(access: BothGrantsAccess())
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        let original = try KeywordFixtures.jpeg(shade: 0.42)
        try original.write(to: jpeg)
        try await box.open()
        let id = try XCTUnwrap(box.model.photos.first).id
        box.model.applySelection(SelectionState(order: [id], anchor: id))
        box.model.performDecisionsWriteMenu()
        box.model.decide(.keep)
        await box.wait { self.containsPick($0, url: jpeg, label: "3") }
        box.model.performNotesWriteMenu()
        box.model.rate(PhotoRating(4))
        await box.wait {
            RatingFileWrite.relectureApplication(jpeg) == .stars(4) && $0.noteWriting.fileWriteInFlight == false
        }
        XCTAssertFalse(box.model.selectedFileWriteCaption.contains("Le fichier a changé depuis cette écriture."))
        let catalog = try XCTUnwrap(box.model.catalog)
        XCTAssertEqual(try catalog.pickStatus(forPhoto: id)?.relation, .synced)
        XCTAssertEqual(box.model.photos.first?.byteSize, box.model.notes.fileWrites[id]?.adoptedSize)

        let foreign = try KeywordFixtures.jpeg(shade: 0.91)
        try foreign.write(to: jpeg)
        box.model.refresh()
        await box.wait { $0.photos.first?.byteSize == Int64(foreign.count) && $0.libraryRun.activeRun == nil }
        XCTAssertTrue(box.model.selectedFileWriteCaption.contains("Le fichier a changé depuis cette écriture."))
        XCTAssertEqual(try Data(contentsOf: jpeg), foreign, "le constat ne réécrit pas la modification externe")
    }

    func testACorruptWriteBookmarkAsksForTheFolderOnce() async throws {
        let folders = FolderAsks()
        let box = try NotesBox(access: BothGrantsAccess(), chooseWrite: { folders.choose() })
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        let original = try KeywordFixtures.jpeg(shade: 0.18)
        try original.write(to: jpeg)
        try await box.open()
        let libraryID = try XCTUnwrap(box.model.selectedLibrary).id
        try box.model.catalog?.updateWriteBookmark(Data("corrompu".utf8), forLibrary: libraryID)
        let catalog = box.support.appendingPathComponent("catalog")
        let cache = box.support.appendingPathComponent("cache")
        let preferences = box.preferencesName
        box.model.shutDown()
        let again = AppModel(
            catalogDirectory: catalog, cacheDirectory: cache,
            folders: BothGrantsAccess(), preferences: UserDefaults(suiteName: preferences)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: { folders.choose() },
            confirmWriteAuthorization: { _ in true },
            fileWriteBackups: box.backups.root
        )
        defer { again.shutDown() }
        await again.start()?.value
        await box.waitPhotos(again)
        again.performNotesWriteMenu()
        XCTAssertEqual(folders.count, 1)
        try await Task.sleep(nanoseconds: 150_000_000)
        XCTAssertEqual(folders.count, 1, "annuler ne rouvre pas le sélecteur")
        XCTAssertNotEqual(again.selectedLibrary?.notesWriteEnabled, true)
        again.performDecisionsWriteMenu()
        XCTAssertEqual(folders.count, 2)
        XCTAssertNotEqual(again.selectedLibrary?.decisionsWriteEnabled, true)
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
    }

    func testAFreshWriteBookmarkOpensAndACorruptOneDoesNot() throws {
        let folder = try TemporaryLibrary(prefix: "culling-notes-bookmark")
        defer { folder.remove() }
        let access = SystemFolderAccess()
        let read = try access.makeGrant(for: folder.root)
        let write = try access.makeInitialWriteGrant(for: folder.root)
        XCTAssertNotEqual(read.bookmark, write.bookmark)
        let library = Bibliotheque(
            id: 1, name: folder.root.lastPathComponent, bookmark: read.bookmark,
            writeBookmark: write.bookmark, volumeUUID: nil, lastPath: read.canonicalPath, state: .online
        )
        guard case .granted = access.openWrite(library) else {
            return XCTFail("le signet d'écriture neuf doit s'ouvrir")
        }
        var corrupt = library
        corrupt.writeBookmark = Data("pas-un-signet".utf8)
        guard case .unavailable(.inaccessible) = access.openWrite(corrupt) else {
            return XCTFail("un signet illisible reste inutilisable après les deux résolutions")
        }
    }

    /// Slice 091 : aucune fenêtre au clic ; chaque type attend son menu. Les choix restent sans réponse.
    func testStarsAndDecisionsLeaveANewLibraryUnchangedUntilEachActivation() async throws {
        let box = try NotesBox(access: BothGrantsAccess())
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        let original = try KeywordFixtures.jpeg(shade: 0.25)
        try original.write(to: jpeg)
        try await box.open()
        let id = try XCTUnwrap(box.model.photos.first).id
        box.model.applySelection(SelectionState(order: [id], anchor: id))
        box.model.rate(PhotoRating(4))
        await box.wait { $0.notes.ratings[id]?.value == 4 && $0.decisionState.decisions[id] == .keep && $0.noteWriting.fileWriteInFlight == false }
        XCTAssertEqual(box.prompts, 0, "la conservation liée aux étoiles reste une décision locale")
        box.model.decide(.maybe)
        await box.wait { $0.decisionState.decisions[id] == .maybe && $0.noteWriting.fileWriteInFlight == false }
        XCTAssertEqual(box.prompts, 0)
        XCTAssertNil(box.model.selectedLibrary?.notesWriteEnabled)
        XCTAssertNil(box.model.selectedLibrary?.decisionsWriteEnabled)
        XCTAssertEqual(box.model.writeAccess.notice?.kind, .decisions, "l'avis suit le dernier geste")
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
        box.model.rate(PhotoRating(2))
        box.model.decide(.maybe)
        await box.wait { $0.notes.ratings[id]?.value == 2 && $0.decisionState.decisions[id] == .maybe }
        XCTAssertEqual(box.prompts, 0)
        XCTAssertEqual(try Data(contentsOf: jpeg), original)

        let catalog = box.support.appendingPathComponent("catalog")
        let cache = box.support.appendingPathComponent("cache")
        let preferences = box.preferencesName
        box.model.shutDown()
        let again = AppModel(
            catalogDirectory: catalog, cacheDirectory: cache,
            folders: BothGrantsAccess(), preferences: UserDefaults(suiteName: preferences)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true },
            fileWriteBackups: box.backups.root
        )
        defer { again.shutDown() }
        await again.start()?.value
        await box.waitPhotos(again)
        XCTAssertNil(again.selectedLibrary?.notesWriteEnabled)
        XCTAssertNil(again.selectedLibrary?.decisionsWriteEnabled)
        XCTAssertNotNil(again.selectedLibrary?.writeBookmark)
        let againID = try XCTUnwrap(again.photos.first).id
        again.applySelection(SelectionState(order: [againID], anchor: againID))
        again.rate(PhotoRating(5))
        again.decide(.reject)
        await box.wait(again) {
            $0.notes.ratings[againID]?.value == 5 && $0.decisionState.decisions[againID] == .reject && $0.noteWriting.fileWriteInFlight == false
        }
        XCTAssertEqual(box.prompts, 0)
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
        XCTAssertEqual(again.notesWriteMenuTitle, FileWriteCopy.activateMenu)
        XCTAssertEqual(again.decisionsWriteMenuTitle, FileWriteCopy.activateDecisionsMenu)

        again.performNotesWriteMenu()
        await box.wait(again) {
            RatingFileWrite.relectureApplication(jpeg) == .stars(5) && $0.noteWriting.fileWriteInFlight == false
        }
        let noted = try Data(contentsOf: jpeg)
        XCTAssertNil(noted.range(of: Data("digiKam:PickLabel".utf8)))
        XCTAssertNil(again.selectedLibrary?.decisionsWriteEnabled)
        XCTAssertEqual(again.notesWriteMenuTitle, FileWriteCopy.deactivateMenu)
        XCTAssertEqual(again.decisionsWriteMenuTitle, FileWriteCopy.activateDecisionsMenu)

        again.performDecisionsWriteMenu()
        await box.wait(again) { self.containsPick($0, url: jpeg, label: "1") }
        XCTAssertEqual(RatingFileWrite.relectureApplication(jpeg), .stars(5))
        XCTAssertEqual(again.selectedLibrary?.notesWriteEnabled, true)
        XCTAssertEqual(again.decisionsWriteMenuTitle, FileWriteCopy.deactivateDecisionsMenu)
    }

    func testDisablingNotesStopsTheWriteHeldBeforeReplace() async throws {
        let box = try NotesBox(access: BothGrantsAccess())
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        let original = try KeywordFixtures.jpeg(shade: 0.45)
        try original.write(to: jpeg)
        try await box.open()
        let id = try XCTUnwrap(box.model.photos.first).id
        box.model.applySelection(SelectionState(order: [id], anchor: id))
        box.model.performNotesWriteMenu()
        XCTAssertEqual(box.model.selectedLibrary?.notesWriteEnabled, true)
        let gate = WriteHold()
        DirectFileWriteProbe.shared.setHook { await gate.enter() }
        defer {
            DirectFileWriteProbe.shared.setHook(nil)
            gate.release()
        }
        box.model.rate(PhotoRating(4))
        let entered = await gate.waitUntilEntered()
        XCTAssertTrue(entered)
        box.model.performNotesWriteMenu()
        XCTAssertEqual(box.model.selectedLibrary?.notesWriteEnabled, false)
        gate.release()
        await box.wait { $0.notes.ratings[id]?.value == 4 && $0.noteWriting.fileWriteInFlight == false }
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
        try await Task.sleep(nanoseconds: 80_000_000)
        XCTAssertEqual(try Data(contentsOf: jpeg), original, "une note désactivée ne reprend pas")
        box.model.decide(.maybe)
        await box.wait { $0.decisionState.decisions[id] == .maybe }
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
        box.model.performDecisionsWriteMenu()
        await box.wait { self.containsPick($0, url: jpeg, label: "2") }
        XCTAssertEqual(RatingFileWrite.relectureApplication(jpeg), .absent)
        box.model.performNotesWriteMenu()
        await box.wait {
            RatingFileWrite.relectureApplication(jpeg) == .stars(4) && $0.noteWriting.fileWriteInFlight == false
        }
        XCTAssertTrue(self.containsPick(box.model, url: jpeg, label: "2"))
    }

    /// Contrôle C de la slice 062, automatisé en 069, règle 072 : une note posée ailleurs pendant que
    /// l'écriture attend est plus récente. Le fichier externe est gardé, sa note devient celle de Culling,
    /// sans échec ni message.
    func testANewerNoteWrittenElsewhereWhileTheWriteIsHeldWins() async throws {
        let box = try NotesBox(access: BothGrantsAccess())
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        try KeywordFixtures.jpeg(shade: 0.45).write(to: jpeg)
        try await box.open()
        let id = try XCTUnwrap(box.model.photos.first).id
        box.model.applySelection(SelectionState(order: [id], anchor: id))
        box.model.performNotesWriteMenu()
        XCTAssertEqual(box.model.selectedLibrary?.notesWriteEnabled, true)
        let gate = WriteHold()
        DirectFileWriteProbe.shared.setHook { await gate.enter() }
        defer {
            DirectFileWriteProbe.shared.setHook(nil)
            gate.release()
        }
        box.model.rate(PhotoRating(4))
        let entered = await gate.waitUntilEntered()
        XCTAssertTrue(entered)
        let external = try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>1</xmp:Rating>"), shade: 0.8)
        try external.write(to: jpeg)
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(30)], ofItemAtPath: jpeg.path
        )
        let frozen = try Data(contentsOf: jpeg)
        gate.release()
        await box.wait { $0.noteWriting.fileWriteInFlight == false && $0.notes.ratings[id]?.value == 1 }
        XCTAssertEqual(try Data(contentsOf: jpeg), frozen)
        XCTAssertEqual(RatingFileWrite.relectureApplication(jpeg), .stars(1))
        XCTAssertNotEqual(box.model.notes.fileWrites[id]?.kind, .failed, "aucun échec")
        XCTAssertNotEqual(box.model.notes.fileWrites[id]?.kind, .verified)
        XCTAssertNil(box.model.decisionState.decisionError, "aucun message")
        XCTAssertEqual(box.model.noteCompactPresentation.status?.id, .note)
        XCTAssertEqual(box.model.notes.ratingSync[id]?.relation, .synced)
    }

    /// Slice 072 (US2.1) : un autre changement que la note, fait ailleurs pendant l'attente, est gardé ;
    /// la note est écrite à partir des octets actuels.
    func testAnOtherChangeElsewhereWhileTheWriteIsHeldIsKept() async throws {
        let box = try NotesBox(access: BothGrantsAccess())
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>2</xmp:Rating>"), shade: 0.45).write(to: jpeg)
        try await box.open()
        let id = try XCTUnwrap(box.model.photos.first).id
        box.model.applySelection(SelectionState(order: [id], anchor: id))
        box.model.performNotesWriteMenu()
        try XCTUnwrap(box.model.catalog).recordReadRatings([id: NoteDisplayFlowTests.read(.stars(2))])
        await box.wait { $0.displayedRatingKey(id) == 2 }
        let gate = WriteHold()
        DirectFileWriteProbe.shared.setHook { await gate.enter() }
        defer {
            DirectFileWriteProbe.shared.setHook(nil)
            gate.release()
        }
        box.model.rate(PhotoRating(4))
        let entered = await gate.waitUntilEntered()
        XCTAssertTrue(entered)
        let retouched = try KeywordFixtures.jpeg(
            xmp: XMPFields(dcSubject: ["retouche-ailleurs"], extra: "<xmp:Rating>2</xmp:Rating>"), shade: 0.45
        )
        try retouched.write(to: jpeg)
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(30)], ofItemAtPath: jpeg.path
        )
        gate.release()
        await box.wait { $0.noteWriting.fileWriteInFlight == false && $0.notes.fileWrites[id]?.kind == .verified }
        XCTAssertEqual(RatingFileWrite.relectureApplication(jpeg), .stars(4))
        let bytes = try Data(contentsOf: jpeg)
        XCTAssertNotNil(bytes.range(of: Data("retouche-ailleurs".utf8)), "la retouche faite ailleurs est gardée")
        XCTAssertEqual(box.model.notes.ratings[id]?.value, 4)
    }

    /// Slice 072 (US2.3) : un fichier changé ailleurs avant le clic, sans relecture par Culling,
    /// est écrit : le clic est le dernier changement.
    func testAClickAfterAnUnseenChangeElsewhereIsWritten() async throws {
        let box = try NotesBox(access: BothGrantsAccess())
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>2</xmp:Rating>"), shade: 0.45).write(to: jpeg)
        try await box.open()
        let id = try XCTUnwrap(box.model.photos.first).id
        box.model.applySelection(SelectionState(order: [id], anchor: id))
        box.model.performNotesWriteMenu()
        try XCTUnwrap(box.model.catalog).recordReadRatings([id: NoteDisplayFlowTests.read(.stars(2))])
        await box.wait { $0.displayedRatingKey(id) == 2 }
        try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>5</xmp:Rating>"), shade: 0.45).write(to: jpeg)
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(-30)], ofItemAtPath: jpeg.path
        )
        box.model.rate(PhotoRating(3))
        await box.wait { $0.noteWriting.fileWriteInFlight == false && $0.notes.fileWrites[id]?.kind == .verified }
        XCTAssertEqual(RatingFileWrite.relectureApplication(jpeg), .stars(3))
        XCTAssertEqual(box.model.notes.ratings[id]?.value, 3)
    }

    /// Slice 071 (SC-001) : après le clic, la ligne dit la nouvelle note et ne change plus,
    /// pendant l'écriture retenue comme après sa vérification.
    func testTheStatusLineDoesNotMoveDuringTheWrite() async throws {
        let box = try NotesBox(access: BothGrantsAccess())
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>2</xmp:Rating>"), shade: 0.45).write(to: jpeg)
        try await box.open()
        let id = try XCTUnwrap(box.model.photos.first).id
        box.model.applySelection(SelectionState(order: [id], anchor: id))
        box.model.performNotesWriteMenu()
        try XCTUnwrap(box.model.catalog).recordReadRatings([id: NoteDisplayFlowTests.read(.stars(2))])
        await box.wait { $0.displayedRatingKey(id) == 2 }
        var sampling = false
        var seen: [String] = []
        let sampler = box.model.objectWillChange.sink { [weak model = box.model] _ in
            DispatchQueue.main.async {
                guard sampling, let status = model?.noteCompactPresentation.status else { return }
                seen.append("\(status.id.rawValue) \(status.shortLabel)")
            }
        }
        defer { sampler.cancel() }
        let gate = WriteHold()
        DirectFileWriteProbe.shared.setHook { await gate.enter() }
        defer {
            DirectFileWriteProbe.shared.setHook(nil)
            gate.release()
        }
        let expected = "\(NoteCompactStatusID.note.rawValue) \(DecisionRatingCopy.state(4))"
        box.model.rate(PhotoRating(4))
        // La note choisie arrive par l'observation du catalogue : avant elle, la ligne montre encore l'ancienne note.
        // L'échantillonnage commence une fois la nouvelle note affichée ; c'est elle qui ne doit plus bouger.
        await box.wait { model in
            model.noteCompactPresentation.status.map { "\($0.id.rawValue) \($0.shortLabel)" } == expected
        }
        sampling = true
        let entered = await gate.waitUntilEntered()
        XCTAssertTrue(entered)
        let held = box.model.noteCompactPresentation.status
        XCTAssertEqual(held.map { "\($0.id.rawValue) \($0.shortLabel)" }, expected, "écriture retenue")
        gate.release()
        await box.wait { $0.notes.fileWrites[id]?.kind == .verified }
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(RatingFileWrite.relectureApplication(jpeg), .stars(4))
        XCTAssertFalse(seen.isEmpty)
        XCTAssertEqual(Set(seen), [expected], "\(seen)")
        XCTAssertEqual(box.model.noteCompactPresentation.status?.needsAttention, false)
    }

    func testDisablingDecisionsStopsTheQueuedWrite() async throws {
        let box = try NotesBox(access: BothGrantsAccess())
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        let original = try KeywordFixtures.jpeg(shade: 0.55)
        try original.write(to: jpeg)
        try await box.open()
        let id = try XCTUnwrap(box.model.photos.first).id
        box.model.applySelection(SelectionState(order: [id], anchor: id))
        box.model.performDecisionsWriteMenu()
        XCTAssertEqual(box.model.selectedLibrary?.decisionsWriteEnabled, true)
        box.model.decide(.keep)
        box.model.performDecisionsWriteMenu()
        XCTAssertEqual(box.model.selectedLibrary?.decisionsWriteEnabled, false)
        await box.wait { $0.decisionState.decisions[id] == .keep }
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
        try await Task.sleep(nanoseconds: 80_000_000)
        XCTAssertEqual(try Data(contentsOf: jpeg), original, "une décision désactivée ne reprend pas")
        box.model.performNotesWriteMenu()
        box.model.rate(PhotoRating(3))
        await box.wait {
            RatingFileWrite.relectureApplication(jpeg) == .stars(3) && $0.noteWriting.fileWriteInFlight == false
        }
        XCTAssertNil(try Data(contentsOf: jpeg).range(of: Data("digiKam:PickLabel".utf8)))
        box.model.performDecisionsWriteMenu()
        await box.wait { self.containsPick($0, url: jpeg, label: "3") }
        XCTAssertEqual(RatingFileWrite.relectureApplication(jpeg), .stars(3))
    }

    private func containsPick(_ model: AppModel, url: URL, label: String) -> Bool {
        guard model.noteWriting.fileWriteInFlight == false,
              let data = try? Data(contentsOf: url) else { return false }
        return data.range(of: Data("<digiKam:PickLabel>\(label)</digiKam:PickLabel>".utf8)) != nil
    }
}

private struct BothGrantsAccess: FolderAccessing {
    func makeGrant(for url: URL) throws -> BookmarkGrant {
        let path = PathNormalization.canonicalPath(of: url)
        return BookmarkGrant(
            bookmark: Data("lecture:".utf8) + Data(path.utf8), volumeUUID: nil,
            canonicalPath: path, name: url.lastPathComponent
        )
    }

    func makeInitialWriteGrant(for url: URL) throws -> BookmarkGrant {
        try OpenFolderAccess().makeWriteGrant(for: url)
    }

    func makeWriteGrant(for url: URL) throws -> BookmarkGrant {
        try makeInitialWriteGrant(for: url)
    }

    func open(_ library: Bibliotheque) -> FolderAccessOutcome {
        .granted(FolderSession(url: URL(fileURLWithPath: library.lastPath), needsStop: false), refreshedBookmark: nil)
    }

    func openWrite(_ library: Bibliotheque) -> FolderAccessOutcome {
        OpenFolderAccess().openWrite(library)
    }
}

private final class PromptCount: @unchecked Sendable {
    var count = 0
}

private final class WriteHold: @unchecked Sendable {
    private let lock = NSLock()
    private var releaseContinuation: CheckedContinuation<Void, Never>?
    private var entered = false
    private var released = false

    func enter() async {
        lock.lock()
        if released {
            lock.unlock()
            return
        }
        entered = true
        lock.unlock()
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            lock.lock()
            if released {
                lock.unlock()
                cont.resume()
                return
            }
            releaseContinuation = cont
            lock.unlock()
        }
    }

    func waitUntilEntered(timeout: TimeInterval = 5) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            lock.lock()
            let ready = entered
            lock.unlock()
            if ready { return true }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return false
    }

    func release() {
        lock.lock()
        released = true
        let cont = releaseContinuation
        releaseContinuation = nil
        lock.unlock()
        cont?.resume()
    }
}

private final class FolderAsks: @unchecked Sendable {
    var count = 0
    func choose() -> URL? {
        count += 1
        return nil
    }
}

@MainActor
private final class NotesBox {
    let model: AppModel
    let library: TemporaryLibrary
    let backups: TemporaryLibrary
    let support: URL
    let preferencesName: String
    var prompts: Int { promptCount.count }
    private let promptCount = PromptCount()

    /// `prompts` compte le message préalable de la slice 091, seule fenêtre en dehors du sélecteur.
    init(access: FolderAccessing, chooseWrite: @escaping @MainActor () -> URL? = { nil }) throws {
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-notes-act-\(UUID().uuidString)")
        preferencesName = "culling-notes-act-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-notes-act-lib")
        backups = try TemporaryLibrary(prefix: "culling-notes-act-bak")
        let counter = promptCount
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: access, preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: chooseWrite,
            confirmWriteAuthorization: { _ in
                counter.count += 1
                return true
            },
            fileWriteBackups: backups.root
        )
    }

    func url(_ name: String) -> URL { library.url(name) }

    func open() async throws {
        await model.start()?.value
        await model.add(folder: library.root)
        await waitPhotos(model)
    }

    func waitPhotos(_ model: AppModel) async {
        let deadline = Date().addingTimeInterval(8)
        while model.photos.isEmpty || model.libraryRun.activeRun != nil, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertFalse(model.photos.isEmpty)
    }

    func wait(_ model: AppModel? = nil, _ condition: @MainActor (AppModel) -> Bool) async {
        let target = model ?? self.model
        let deadline = Date().addingTimeInterval(8)
        while !condition(target), Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(condition(target))
    }

    func close() {
        model.shutDown()
        library.remove()
        backups.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }
}
