import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

@MainActor
final class NoteCompactSnapshotTests: XCTestCase {
  func testWriteNoteCompactSnapshots() async throws {
    guard let output = ProcessInfo.processInfo.environment["CULLING_NOTE_COMPACT_SNAPSHOT"] else {
      throw XCTSkip("CULLING_NOTE_COMPACT_SNAPSHOT absent")
    }
    _ = NSApplication.shared
    let outputURL = URL(fileURLWithPath: output, isDirectory: true)
    try FileManager.default.createDirectory(at: outputURL, withIntermediateDirectories: true)

    let support = FileManager.default.temporaryDirectory
      .appendingPathComponent("culling-note-snap-\(UUID().uuidString)")
    let preferencesName = "culling-note-snap-\(UUID().uuidString)"
    let library = try TemporaryLibrary(prefix: "culling-note-snap-lib")
    defer {
      library.remove()
      try? FileManager.default.removeItem(at: support)
      UserDefaults().removePersistentDomain(forName: preferencesName)
    }
    try KeywordFixtures.write(try KeywordFixtures.jpeg(shade: 0.4), to: "photo.jpg", in: library)
    try library.addImage("local.png", shade: 0.5)

    let model = AppModel(
      catalogDirectory: support.appendingPathComponent("catalog"),
      cacheDirectory: support.appendingPathComponent("cache"),
      folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
      chooseFolder: { nil }
    )
    defer { model.shutDown() }
    await model.start()?.value
    await model.add(folder: library.root)
    let deadline = Date().addingTimeInterval(10)
    while Date() < deadline, model.photos.count < 2 || model.activeRun != nil {
      await Task.yield()
      try await Task.sleep(nanoseconds: 50_000_000)
    }

    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640),
      styleMask: [.titled, .resizable], backing: .buffered, defer: false
    )
    let view = NSHostingView(rootView: AnyView(
      LibraryWindow(model: model).frame(minWidth: 1020, minHeight: 640).preferredColorScheme(.dark)
    ))
    window.contentView = view
    window.makeKeyAndOrderFront(nil)
    defer { window.orderOut(nil) }

    func capture(_ name: String) throws {
      view.layoutSubtreeIfNeeded()
      guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
        XCTFail("capture \(name)")
        return
      }
      view.cacheDisplay(in: view.bounds, to: rep)
      let image = NSImage(size: view.bounds.size)
      image.addRepresentation(rep)
      guard let tiff = image.tiffRepresentation,
            let bitmap = NSBitmapImageRep(data: tiff),
            let png = bitmap.representation(using: .png, properties: [:]) else { return }
      try png.write(to: outputURL.appendingPathComponent("\(name).png"))
    }

    let jpegID = model.photos.first { $0.relativePath.hasSuffix("photo.jpg") }!.id
    model.applySelection(SelectionState(order: [jpegID], anchor: jpegID))
    model.rate(PhotoRating(1))
    try capture("culling-seule")

    model.rate(PhotoRating(2))
  try writeFileRating(.stars(5), for: jpegID, in: model)
  let deadlineSync = Date().addingTimeInterval(5)
  while Date() < deadlineSync {
    if model.displayedRatingKey(jpegID) != 2 || model.fileRatings[jpegID]?.imageToken == .stars(5) { break }
    await Task.yield()
    try await Task.sleep(nanoseconds: 50_000_000)
  }
  try capture("notes-differentes")

    let pngID = model.photos.first { $0.relativePath.hasSuffix("local.png") }!.id
    model.applySelection(SelectionState(order: [pngID], anchor: pngID))
    model.rate(PhotoRating(1))
    try capture("format-non-pris-en-charge")

    model.applySelection(SelectionState(order: [jpegID, pngID], anchor: jpegID))
    try capture("selection-multiple")
  }

  private func writeFileRating(_ token: ExternalRatingToken, for photoID: Int64, in model: AppModel) throws {
    let read = PhotoKeywordRead(
      imageSize: 10, imageMTime: 1, imageStatus: .read, sidecars: [], keywords: [],
      fileRating: FileRatingRead(
        imageToken: token, imageFailed: false, sidecarToken: nil, sidecarFailed: false
      )
    )
    XCTAssertEqual(try model.catalog?.writeKeywordRead(read, forPhoto: photoID), .written)
  }
}