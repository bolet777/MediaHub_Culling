import AppKit
import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

@MainActor
final class NoteCompactLayoutTests: XCTestCase {
  override func setUp() {
    _ = NSApplication.shared
  }

  func testCompactRatingOmitsFractionInAnnouncedText() async throws {
    let host = try SelectionTestHost()
    await host.open()
    defer { host.close() }
    let (window, view) = try await mount(host.model)
    defer { window.orderOut(nil) }
    try host.select(["2024/03/a.jpg"])
    host.model.rate(PhotoRating(2))
    view.layoutSubtreeIfNeeded()
    XCTAssertFalse(announced(in: view).contains("/ 5"))
  }

  func testNoteOptionsControlIsAtLeast28Points() async throws {
    let host = try SelectionTestHost()
    await host.open()
    defer { host.close() }
    let (window, view) = try await mount(host.model)
    defer { window.orderOut(nil) }
    try host.select(["2024/03/a.jpg"])
    view.layoutSubtreeIfNeeded()
    let menu = try XCTUnwrap(
      find(LayoutMarker.MarkerView.self, in: view).first { $0.accessibilityIdentifier() == DecisionCommandID.noteOptionsMenu }
    )
    let area = menu.convert(menu.bounds, to: nil)
    XCTAssertGreaterThanOrEqual(max(area.width, area.height), 28, "zone cliquable du menu Options")
  }

  private func mount(_ model: AppModel) async throws -> (NSWindow, NSHostingView<AnyView>) {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640),
      styleMask: [.titled, .resizable], backing: .buffered, defer: false
    )
    let view = NSHostingView(rootView: AnyView(
      LibraryWindow(model: model).frame(minWidth: 1020, minHeight: 640).preferredColorScheme(.dark)
    ))
    window.contentView = view
    window.makeKeyAndOrderFront(nil)
    try await Task.sleep(nanoseconds: 250_000_000)
    view.layoutSubtreeIfNeeded()
    return (window, view)
  }

  private func announced(in root: NSView) -> String {
    var parts: [String] = []
    func visit(_ view: NSView) {
      if let label = view.accessibilityLabel(), !label.isEmpty { parts.append(label) }
      if let value = view.accessibilityValue() as? String, !value.isEmpty { parts.append(value) }
      view.subviews.forEach(visit)
    }
    visit(root)
    return parts.joined(separator: " ")
  }

  private func find<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
    var found: [T] = []
    if let match = view as? T { found.append(match) }
    for sub in view.subviews { found += find(type, in: sub) }
    return found
  }
}