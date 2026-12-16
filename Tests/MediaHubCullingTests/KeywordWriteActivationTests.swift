import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Accords d'écriture des mots-clés, sur un catalogue et des JPEG temporaires. Aucune fenêtre réelle.
@MainActor
final class KeywordWriteActivationTests: XCTestCase {
    func testDeclineKeepsTheAssociationAndDoesNotAskAgain() async throws {
        let prompts = PromptCount()
        let box = try KeywordBox(access: BothKeywordGrants(), keywords: { _ in
            prompts.count += 1
            return false
        })
        defer { box.close() }
        let jpeg = box.url("a.jpg")
        let original = try KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Architecture"]), shade: 0.2)
        try original.write(to: jpeg)
        try await box.open()
        try box.model.catalog?.setNotesWriteEnabled(true, forLibrary: try XCTUnwrap(box.model.selectedLibrary).id)
        try box.model.catalog?.setDecisionsWriteEnabled(true, forLibrary: try XCTUnwrap(box.model.selectedLibrary).id)
        let id = try XCTUnwrap(box.model.photos.first).id
        box.model.applySelection(SelectionState(order: [id], anchor: id))
        box.model.toggleKeywordPicker()
        box.model.addKnownKeyword(pathKey: "reportage", displayPath: "Reportage", components: ["Reportage"])
        await box.wait { self.relation($0, id: id, key: "reportage") == "local" }
        XCTAssertEqual(prompts.count, 1)
        XCTAssertEqual(box.model.selectedLibrary?.keywordsWriteEnabled, false)
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
        box.model.addKnownKeyword(pathKey: "portrait", displayPath: "Portrait", components: ["Portrait"])
        await box.wait { self.relation($0, id: id, key: "portrait") == "local" }
        XCTAssertEqual(prompts.count, 1, "Pas maintenant ne redemande pas")
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
        let library = try XCTUnwrap(box.model.catalog?.library(id: try XCTUnwrap(box.model.selectedLibrary).id))
        XCTAssertEqual(library.notesWriteEnabled, true)
        XCTAssertEqual(library.decisionsWriteEnabled, true)
        XCTAssertEqual(library.keywordsWriteEnabled, false)
    }

    func testActivationWritesThePendingAddAndLeavesTheOtherAgreements() async throws {
        let box = try KeywordBox(access: BothKeywordGrants(), keywords: { _ in true })
        defer { box.close() }
        let jpeg = box.url("a.jpg")
        let original = try KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Architecture"]), shade: 0.3)
        try original.write(to: jpeg)
        try await box.open()
        let id = try XCTUnwrap(box.model.photos.first).id
        box.model.applySelection(SelectionState(order: [id], anchor: id))
        box.model.toggleKeywordPicker()
        box.model.addKnownKeyword(pathKey: "attente", displayPath: "Attente", components: ["Attente"], askWrite: false)
        XCTAssertEqual(relation(box.model, id: id, key: "attente"), "local")
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
        XCTAssertNil(box.model.selectedLibrary?.keywordsWriteEnabled)
        box.model.addKnownKeyword(pathKey: "reportage", displayPath: "Reportage", components: ["Reportage"])
        await box.wait {
            self.relation($0, id: id, key: "attente") == "verified"
                && self.relation($0, id: id, key: "reportage") == "verified"
        }
        let written = try Data(contentsOf: jpeg)
        XCTAssertNotEqual(written, original)
        let packet = String(data: written, encoding: .isoLatin1) ?? ""
        XCTAssertTrue(packet.contains("Attente"))
        XCTAssertTrue(packet.contains("Reportage"))
        XCTAssertTrue(packet.contains("Architecture"))
        let library = try XCTUnwrap(box.model.selectedLibrary)
        XCTAssertEqual(library.keywordsWriteEnabled, true)
        XCTAssertNil(library.notesWriteEnabled)
        XCTAssertNil(library.decisionsWriteEnabled)
        XCTAssertEqual(try box.model.catalog?.keywordAssociations(forPhoto: id).map(\.pathKey).sorted(), ["attente", "reportage"])
    }

    func testEnabledStarsAndDecisionsDoNotWriteAKeywordBeforeItsOwnAgreement() async throws {
        let box = try KeywordBox(
            access: BothKeywordGrants(),
            notes: { _ in true },
            decisions: { _ in true },
            keywords: { _ in false }
        )
        defer { box.close() }
        let jpeg = box.url("a.jpg")
        let original = try KeywordFixtures.jpeg(shade: 0.4)
        try original.write(to: jpeg)
        try await box.open()
        let id = try XCTUnwrap(box.model.photos.first).id
        box.model.applySelection(SelectionState(order: [id], anchor: id))
        box.model.performNotesWriteMenu()
        box.model.performDecisionsWriteMenu()
        box.model.rate(PhotoRating(4))
        await box.wait { ($0.selectedLibrary?.notesWriteEnabled == true) && self.contains($0, url: jpeg, snippet: "<xmp:Rating>4</xmp:Rating>") }
        let rated = try Data(contentsOf: jpeg)
        box.model.toggleKeywordPicker()
        box.model.addKnownKeyword(pathKey: "reportage", displayPath: "Reportage", components: ["Reportage"])
        await box.wait { self.relation($0, id: id, key: "reportage") == "local" }
        XCTAssertEqual(box.model.selectedLibrary?.keywordsWriteEnabled, false)
        XCTAssertEqual(box.model.selectedLibrary?.notesWriteEnabled, true)
        XCTAssertEqual(try Data(contentsOf: jpeg), rated)
        XCTAssertFalse((String(data: rated, encoding: .isoLatin1) ?? "").contains("Reportage"))
    }

    func testDisablingBlocksAReplacementThatHasNotStarted() async throws {
        let box = try KeywordBox(access: BothKeywordGrants(), keywords: { _ in true })
        defer { box.close() }
        let jpeg = box.url("a.jpg")
        try KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Architecture"]), shade: 0.45).write(to: jpeg)
        try await box.open()
        let libraryID = try XCTUnwrap(box.model.selectedLibrary).id
        let id = try XCTUnwrap(box.model.photos.first).id
        box.model.applySelection(SelectionState(order: [id], anchor: id))
        box.model.toggleKeywordPicker()
        box.model.addKnownKeyword(pathKey: "reportage", displayPath: "Reportage", components: ["Reportage"])
        await box.wait { self.relation($0, id: id, key: "reportage") == "verified" }
        try box.model.catalog?.setKeywordsWriteEnabled(false, forLibrary: libraryID)
        await box.wait { $0.selectedLibrary?.keywordsWriteEnabled == false }
        let afterFirst = try Data(contentsOf: jpeg)
        box.model.addKnownKeyword(pathKey: "portrait", displayPath: "Portrait", components: ["Portrait"])
        await box.wait { self.relation($0, id: id, key: "portrait") == "local" }
        XCTAssertEqual(try Data(contentsOf: jpeg), afterFirst)
        XCTAssertFalse((String(data: afterFirst, encoding: .isoLatin1) ?? "").contains("Portrait"))
    }

    func testRestartKeepsTheChoiceAndTheFailedAssociation() async throws {
        let box = try KeywordBox(access: BothKeywordGrants(), keywords: { _ in true })
        defer { box.close() }
        let jpeg = box.url("a.jpg")
        let original = try KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Architecture"]), shade: 0.5)
        try original.write(to: jpeg)
        try await box.open()
        let libraryID = try XCTUnwrap(box.model.selectedLibrary).id
        let id = try XCTUnwrap(box.model.photos.first).id
        box.model.applySelection(SelectionState(order: [id], anchor: id))
        box.model.toggleKeywordPicker()
        _ = try box.model.catalog?.writeKeywordRead(read([
            RawKeyword(field: .dcSubject, ord: 0, value: "Fantome")
        ]), forPhoto: id)
        box.model.addKnownKeyword(pathKey: "reportage", displayPath: "Reportage", components: ["Reportage"])
        await box.wait { self.relation($0, id: id, key: "reportage") == "failed" }
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
        XCTAssertEqual(box.model.selectedLibrary?.keywordsWriteEnabled, true)
        let catalog = box.support.appendingPathComponent("catalog")
        let cache = box.support.appendingPathComponent("cache")
        let preferences = box.preferencesName
        box.model.shutDown()
        let again = AppModel(
            catalogDirectory: catalog, cacheDirectory: cache,
            folders: BothKeywordGrants(), preferences: UserDefaults(suiteName: preferences)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: { nil }, chooseKeywordsActivation: { _ in true },
            fileWriteBackups: box.backups.root
        )
        defer { again.shutDown() }
        await again.start()?.value
        await box.waitPhotos(again)
        XCTAssertEqual(again.selectedLibrary?.keywordsWriteEnabled, true)
        XCTAssertNil(again.selectedLibrary?.notesWriteEnabled)
        XCTAssertNil(again.selectedLibrary?.decisionsWriteEnabled)
        let againID = try XCTUnwrap(again.photos.first).id
        XCTAssertEqual(relation(again, id: againID, key: "reportage"), "failed")
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
    }

    func testCancellingTheFolderIsNotAnAgreement() async throws {
        let folders = FolderAsks()
        let box = try KeywordBox(access: OpenFolderAccess(), keywords: { _ in true }, chooseWrite: { folders.choose() })
        defer { box.close() }
        let jpeg = box.url("a.jpg")
        let original = try KeywordFixtures.jpeg(shade: 0.6)
        try original.write(to: jpeg)
        try await box.open()
        XCTAssertNil(box.model.selectedLibrary?.writeBookmark)
        let id = try XCTUnwrap(box.model.photos.first).id
        box.model.applySelection(SelectionState(order: [id], anchor: id))
        box.model.toggleKeywordPicker()
        box.model.addKnownKeyword(pathKey: "reportage", displayPath: "Reportage", components: ["Reportage"])
        await box.wait { self.relation($0, id: id, key: "reportage") == "local" }
        XCTAssertEqual(folders.count, 1)
        XCTAssertNil(box.model.selectedLibrary?.keywordsWriteEnabled)
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
        box.model.addKnownKeyword(pathKey: "portrait", displayPath: "Portrait", components: ["Portrait"])
        await box.wait { self.relation($0, id: id, key: "portrait") == "local" }
        XCTAssertEqual(folders.count, 1, "annuler le dossier ne rouvre pas le panneau et ne vaut pas un accord")
        XCTAssertNil(box.model.selectedLibrary?.keywordsWriteEnabled)
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
    }

    /// Caractérisation (077) : trois ajouts sans attendre, dont un répété. Chaque mot-clé est écrit une fois,
    /// l'autre photo n'est pas touchée, le bilan reste celui d'une écriture.
    func testQuickAddsWriteEachKeywordOnceAndLeaveTheOtherPhoto() async throws {
        let box = try KeywordBox(access: BothKeywordGrants(), keywords: { _ in true })
        defer { box.close() }
        let jpeg = box.url("a.jpg")
        let other = box.url("b.jpg")
        try KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Architecture"]), shade: 0.35).write(to: jpeg)
        let otherOriginal = try KeywordFixtures.jpeg(shade: 0.65)
        try otherOriginal.write(to: other)
        try await box.open()
        let id = try XCTUnwrap(box.model.photos.first { $0.relativePath == "a.jpg" }).id
        box.model.applySelection(SelectionState(order: [id], anchor: id))
        box.model.toggleKeywordPicker()
        box.model.addKnownKeyword(pathKey: "reportage", displayPath: "Reportage", components: ["Reportage"])
        box.model.addKnownKeyword(pathKey: "portrait", displayPath: "Portrait", components: ["Portrait"])
        box.model.addKnownKeyword(pathKey: "reportage", displayPath: "Reportage", components: ["Reportage"])
        await box.wait {
            self.relation($0, id: id, key: "reportage") == "verified"
                && self.relation($0, id: id, key: "portrait") == "verified"
        }
        try await Task.sleep(nanoseconds: 300_000_000)
        let packet = String(data: try Data(contentsOf: jpeg), encoding: .isoLatin1) ?? ""
        XCTAssertTrue(packet.contains("Architecture"))
        XCTAssertGreaterThan(occurrences("Portrait", in: packet), 0)
        XCTAssertEqual(occurrences("Reportage", in: packet), occurrences("Portrait", in: packet), "un seul Reportage")
        XCTAssertEqual(try Data(contentsOf: other), otherOriginal)
        XCTAssertEqual(box.model.keywordNotice, "1 écrits, 0 en attente, 0 en échec.")
        XCTAssertEqual(box.model.selectedLibrary?.keywordsWriteEnabled, true)
    }

    /// 078 : une photo dont le mot-clé est en cours d'écriture n'est ni réécrite ni comptée par une seconde
    /// passe lancée pendant ce temps ; seule l'autre photo de la seconde passe est écrite et comptée.
    func testAPhotoAlreadyBeingWrittenIsNotWrittenAgainByASecondPass() async throws {
        let box = try KeywordBox(access: BothKeywordGrants(), keywords: { _ in
            XCTFail("l'accord des mots-clés est déjà donné")
            return false
        })
        defer { box.close() }
        try KeywordFixtures.jpeg(shade: 0.25).write(to: box.url("a.jpg"))
        try KeywordFixtures.jpeg(shade: 0.55).write(to: box.url("b.jpg"))
        try await box.open()
        let libraryID = try XCTUnwrap(box.model.selectedLibrary).id
        try box.model.catalog?.setKeywordsWriteEnabled(true, forLibrary: libraryID)
        await box.wait { $0.selectedLibrary?.keywordsWriteEnabled == true }
        let a = try XCTUnwrap(box.model.photos.first { $0.relativePath == "a.jpg" }).id
        let b = try XCTUnwrap(box.model.photos.first { $0.relativePath == "b.jpg" }).id
        box.model.applySelection(SelectionState(order: [a], anchor: a))
        box.model.toggleKeywordPicker()
        box.model.addKnownKeyword(pathKey: "reportage", displayPath: "Reportage", components: ["Reportage"])
        box.model.closeKeywordPicker()
        box.model.applySelection(SelectionState(order: [a, b], anchor: b))
        box.model.toggleKeywordPicker()
        box.model.addKnownKeyword(pathKey: "reportage", displayPath: "Reportage", components: ["Reportage"])
        await box.wait {
            self.relation($0, id: a, key: "reportage") == "verified"
                && self.relation($0, id: b, key: "reportage") == "verified"
        }
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(box.model.keywordNotice, "1 écrits, 0 en attente, 0 en échec.", "la photo a n'est comptée qu'une fois")
        for name in ["a.jpg", "b.jpg"] {
            let packet = String(data: try Data(contentsOf: box.url(name)), encoding: .isoLatin1) ?? ""
            XCTAssertTrue(packet.contains("Reportage"), name)
        }
    }

    private func occurrences(_ word: String, in text: String) -> Int {
        text.components(separatedBy: word).count - 1
    }

    private func relation(_ model: AppModel, id: Int64, key: String) -> String? {
        try? model.catalog?.keywordAssociations(forPhoto: id).first { $0.pathKey == key }?.relation
    }

    private func contains(_ model: AppModel, url: URL, snippet: String) -> Bool {
        guard model.fileWriteInFlight == false, let data = try? Data(contentsOf: url) else { return false }
        return data.range(of: Data(snippet.utf8)) != nil
    }

    private func read(_ keywords: [RawKeyword]) -> PhotoKeywordRead {
        PhotoKeywordRead(
            imageSize: 10, imageMTime: 1, imageStatus: .read, keywords: keywords, people: PeopleExtraction()
        )
    }
}

private final class PromptCount: @unchecked Sendable {
    var count = 0
}

private final class FolderAsks: @unchecked Sendable {
    var count = 0
    func choose() -> URL? {
        count += 1
        return nil
    }
}

private struct BothKeywordGrants: FolderAccessing {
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

    func makeWriteGrant(for url: URL) throws -> BookmarkGrant { try makeInitialWriteGrant(for: url) }

    func open(_ library: Bibliotheque) -> FolderAccessOutcome {
        .granted(FolderSession(url: URL(fileURLWithPath: library.lastPath), needsStop: false), refreshedBookmark: nil)
    }

    func openWrite(_ library: Bibliotheque) -> FolderAccessOutcome {
        OpenFolderAccess().openWrite(library)
    }
}

@MainActor
private final class KeywordBox {
    let model: AppModel
    let library: TemporaryLibrary
    let backups: TemporaryLibrary
    let support: URL
    let preferencesName: String

    init(
        access: FolderAccessing,
        notes: @escaping @MainActor (String) -> Bool = { _ in false },
        decisions: @escaping @MainActor (String) -> Bool = { _ in false },
        keywords: @escaping @MainActor (String) -> Bool,
        chooseWrite: @escaping @MainActor () -> URL? = { nil }
    ) throws {
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-keyword-act-\(UUID().uuidString)")
        preferencesName = "culling-keyword-act-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-keyword-act-lib")
        backups = try TemporaryLibrary(prefix: "culling-keyword-act-bak")
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: access, preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: chooseWrite,
            chooseNotesActivation: notes,
            chooseDecisionsActivation: decisions,
            chooseKeywordsActivation: keywords,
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
        while model.photos.isEmpty || model.activeRun != nil, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertFalse(model.photos.isEmpty)
    }

    func wait(_ condition: @MainActor (AppModel) -> Bool) async {
        let deadline = Date().addingTimeInterval(8)
        while !condition(model), Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(condition(model))
    }

    func close() {
        model.shutDown()
        library.remove()
        backups.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }
}
