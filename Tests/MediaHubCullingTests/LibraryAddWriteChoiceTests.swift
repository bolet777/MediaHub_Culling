import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 091, US1 : la case du sélecteur d'ajout règle les trois écritures, et seulement cochée.
@MainActor
final class LibraryAddWriteChoiceTests: XCTestCase {
    func testCheckedBoxEnablesTheThreeTypesAndTheFirstStarWritesWithoutAnyWindow() async throws {
        let box = try AuthorizationBox(access: AuthorizationTwoBookmarks())
        defer { box.close() }
        let jpeg = box.url("a.jpg")
        try KeywordFixtures.jpeg(shade: 0.3).write(to: jpeg)
        try await box.open(enablesWrites: true)
        let stored = try XCTUnwrap(box.stored())
        XCTAssertEqual(stored.notesWriteEnabled, true)
        XCTAssertEqual(stored.decisionsWriteEnabled, true)
        XCTAssertEqual(stored.keywordsWriteEnabled, true)
        _ = try box.select("a.jpg")
        box.model.rate(PhotoRating(4))
        await box.wait { RatingFileWrite.relectureApplication(jpeg) == .stars(4) && $0.noteWriting.fileWriteInFlight == false }
        XCTAssertEqual(box.windows.total, 0)
        XCTAssertNil(box.model.writeAccess.notice)
    }

    func testCheckedBoxWithoutAWriteBookmarkEnablesNothing() async throws {
        let box = try AuthorizationBox(access: OpenFolderAccess())
        defer { box.close() }
        try KeywordFixtures.jpeg(shade: 0.4).write(to: box.url("a.jpg"))
        try await box.open(enablesWrites: true)
        let stored = try XCTUnwrap(box.stored())
        XCTAssertNil(stored.writeBookmark)
        XCTAssertNil(stored.notesWriteEnabled)
        XCTAssertNil(stored.decisionsWriteEnabled)
        XCTAssertNil(stored.keywordsWriteEnabled)
    }

    func testUncheckedBoxOnAKnownLibraryDisablesNothing() async throws {
        let box = try AuthorizationBox(access: AuthorizationTwoBookmarks())
        defer { box.close() }
        try KeywordFixtures.jpeg(shade: 0.5).write(to: box.url("a.jpg"))
        try await box.open(enablesWrites: true)
        await box.model.add(folder: box.library.root, enablesWrites: false)
        await box.waitPhotos()
        let stored = try XCTUnwrap(box.stored())
        XCTAssertEqual(stored.notesWriteEnabled, true)
        XCTAssertEqual(stored.decisionsWriteEnabled, true)
        XCTAssertEqual(stored.keywordsWriteEnabled, true)
    }

    func testTheAddPanelChoiceReachesTheCatalog() async throws {
        let box = try AuthorizationBox(access: AuthorizationTwoBookmarks())
        defer { box.close() }
        try KeywordFixtures.jpeg(shade: 0.6).write(to: box.url("a.jpg"))
        let support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-091-panel-\(UUID().uuidString)")
        let preferences = "culling-091-panel-\(UUID().uuidString)"
        defer {
            try? FileManager.default.removeItem(at: support)
            UserDefaults().removePersistentDomain(forName: preferences)
        }
        let model = AuthorizationBox.makeModel(
            access: AuthorizationTwoBookmarks(), support: support, preferencesName: preferences,
            backups: box.backups.root, windows: box.windows,
            choice: FolderChoice(url: box.library.root, enablesWrites: true)
        )
        defer { model.shutDown() }
        await model.start()?.value
        model.addFolder()
        let deadline = Date().addingTimeInterval(8)
        while model.selectedLibrary == nil, Date() < deadline {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        let id = try XCTUnwrap(model.selectedLibrary?.id)
        let stored = try XCTUnwrap(model.catalog?.library(id: id))
        XCTAssertEqual(stored.notesWriteEnabled, true)
        XCTAssertEqual(stored.decisionsWriteEnabled, true)
        XCTAssertEqual(stored.keywordsWriteEnabled, true)
    }

    func testTheCatalogEnablesOnlyTheRequestedTypes() async throws {
        let box = try AuthorizationBox(access: AuthorizationTwoBookmarks())
        defer { box.close() }
        try KeywordFixtures.jpeg(shade: 0.7).write(to: box.url("a.jpg"))
        try await box.open()
        let catalog = try XCTUnwrap(box.model.catalog)
        let id = try XCTUnwrap(box.stored()).id
        try catalog.enableWrites([.notes, .keywords], forLibrary: id)
        let stored = try XCTUnwrap(catalog.library(id: id))
        XCTAssertEqual(stored.notesWriteEnabled, true)
        XCTAssertNil(stored.decisionsWriteEnabled)
        XCTAssertEqual(stored.keywordsWriteEnabled, true)
    }

    func testTheAddPanelCheckboxStartsUnchecked() {
        let accessory = FolderPicker.makeAddAccessory()
        XCTAssertEqual(accessory.checkbox.state, .off)
        XCTAssertEqual(accessory.checkbox.title, WriteAuthorizationText.addCheckbox)
        XCTAssertEqual(accessory.explanation.stringValue, WriteAuthorizationText.addExplanation)
    }
}
