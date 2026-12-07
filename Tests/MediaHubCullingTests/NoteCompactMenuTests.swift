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
      chooseWriteFolder: { nil }
    )
    defer { model.shutDown() }
    await model.start()?.value
    await model.add(folder: library.root)
    let deadline = Date().addingTimeInterval(8)
    while Date() < deadline {
      if model.photos.count == 1 && model.activeRun == nil { break }
      await Task.yield()
      try await Task.sleep(nanoseconds: 50_000_000)
    }
    XCTAssertEqual(model.photos.count, 1)
    let id = try XCTUnwrap(model.photos.first).id
    model.applySelection(SelectionState(order: [id], anchor: id))
    model.rate(PhotoRating(3))
    let ratedDeadline = Date().addingTimeInterval(5)
    while Date() < ratedDeadline {
      if model.ratings[id] == PhotoRating(3) { break }
      await Task.yield()
      try await Task.sleep(nanoseconds: 50_000_000)
    }
    XCTAssertEqual(model.ratings[id], PhotoRating(3))

    XCTAssertEqual(model.needsWriteGrant || model.showsNotesActivation, true)
    let actions = model.noteCompactPresentation.actions
  XCTAssertTrue(actions.contains { $0.id == .grantFolder || $0.id == .activateWrite })
  XCTAssertFalse(actions.contains { $0.id == .cancelWrite && $0.enabled })
  }
}