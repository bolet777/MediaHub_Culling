import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class NoteCompactMenuTests: XCTestCase {
  override func setUp() {
    _ = NSApplication.shared
  }

  func testMenuFlagsMirrorModel() async throws {
    let support = FileManager.default.temporaryDirectory
      .appendingPathComponent("culling-note-menu-\(UUID().uuidString)")
    let preferencesName = "culling-note-menu-\(UUID().uuidString)"
    let library = try TemporaryLibrary(prefix: "culling-note-menu-lib")
    defer {
      library.remove()
      try? FileManager.default.removeItem(at: support)
      UserDefaults().removePersistentDomain(forName: preferencesName)
    }
    try KeywordFixtures.jpeg(shade: 0.5).write(to: library.url("note.jpg"))

    let model = AppModel(
      catalogDirectory: support.appendingPathComponent("catalog"),
      cacheDirectory: support.appendingPathComponent("cache"),
      folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
      chooseFolder: { nil },
      chooseWriteFolder: { nil },
        confirmWriteAuthorization: { _ in true }
    )
    defer { model.shutDown() }
    await model.start()?.value
    await model.add(folder: library.root)
    let deadline = Date().addingTimeInterval(8)
    while Date() < deadline {
      if model.photos.count == 1 && model.libraryRun.activeRun == nil { break }
      await Task.yield()
      try await Task.sleep(nanoseconds: 50_000_000)
    }
    XCTAssertEqual(model.photos.count, 1)
    let id = try XCTUnwrap(model.photos.first).id
    model.applySelection(SelectionState(order: [id], anchor: id))
    model.rate(PhotoRating(3))
    let ratedDeadline = Date().addingTimeInterval(5)
    while Date() < ratedDeadline {
      if model.notes.ratings[id] == PhotoRating(3) { break }
      await Task.yield()
      try await Task.sleep(nanoseconds: 50_000_000)
    }
    XCTAssertEqual(model.notes.ratings[id], PhotoRating(3))

    XCTAssertTrue(model.needsWriteGrant, "slice 091 : sans accord, l'avis de note")
    // Slice 071 : activation et dossier passent par le menu Fichier, pas par le menu de note.
    let ids: [NoteMenuActionID] = model.noteCompactPresentation.actions.map { $0.id }
    XCTAssertEqual(ids, [NoteMenuActionID.clearNote])
    let status = model.noteCompactPresentation.status
    XCTAssertEqual(status?.id, NoteCompactStatusID.note)
    XCTAssertEqual(status?.iconName, "lock", "la note reste dans Culling : cadenas, raison dans le détail")
  }
}