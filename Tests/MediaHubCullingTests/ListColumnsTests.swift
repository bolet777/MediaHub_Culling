import AppKit
import CullingCore
import CullingMedia
import ImageIO
@testable import MediaHubCulling
import XCTest

/// Slice 102 : colonnes de la liste, textes atténués, alignement et masquage dans une fenêtre étroite.
@MainActor
final class ListColumnsTests: XCTestCase {
    private let all = LibraryListColumns.all

    // MARK: Préférence

    func testHiddenColumnsAreStoredAndUnknownValuesAreIgnored() {
        XCTAssertEqual(LibraryListColumns.visible(hiddenStored: nil), all)
        XCTAssertEqual(LibraryListColumns.visible(hiddenStored: 3), all)
        XCTAssertEqual(
            LibraryListColumns.visible(hiddenStored: ["settings", "inconnue"]),
            all.subtracting([.settings])
        )
        XCTAssertEqual(
            LibraryListColumns.hiddenStoredValue(visible: [.stars, .captureDate]), ["settings", "formatSize"]
        )
    }

    func testThePresentationModelRemembersTheColumnsAndWritesOnlyOnChange() throws {
        let name = "culling-test-columns-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let model = LibraryPresentationModel(preferences: defaults)
        XCTAssertEqual(model.listColumns, all)
        model.setListColumn(.captureDate, visible: true)
        XCTAssertNil(defaults.object(forKey: LibraryListColumns.hiddenDefaultsKey), "rien n'est écrit sans changement")
        model.setListColumn(.settings, visible: false)
        XCTAssertEqual(LibraryPresentationModel(preferences: defaults).listColumns, all.subtracting([.settings]))
    }

    // MARK: Largeur

    func testANarrowRowHidesTheSizeFirstThenTheSettings() {
        let wide = ListRowLayout.fields(visible: all, width: 1200)
        XCTAssertEqual(wide, Set(ListRowField.allCases))
        let full = fullWidth(all)
        XCTAssertEqual(
            ListRowLayout.fields(visible: all, width: full - 1), [.date, .settings, .format, .stars],
            "le poids part en premier"
        )
        let withoutSize = full - ListRowMetrics.size - ListRowMetrics.innerGap
        XCTAssertEqual(ListRowLayout.fields(visible: all, width: withoutSize), [.date, .settings, .format, .stars])
        XCTAssertEqual(
            ListRowLayout.fields(visible: all, width: withoutSize - 1), [.date, .format, .stars],
            "puis les réglages"
        )
        XCTAssertEqual(ListRowLayout.fields(visible: all, width: 200), [.date, .format, .stars])
        XCTAssertEqual(
            ListRowLayout.fields(visible: [.formatSize], width: 1200), [.format, .size],
            "seules les colonnes choisies"
        )
    }

    // MARK: Textes

    func testSettingsAndDateFollowTheFrenchFormats() throws {
        let details = ShootingDetails(focalLength: 50, aperture: 1.8, exposureTime: 0.004, iso: 12_800)
        XCTAssertEqual(ListRowText.settings(details), ["50 mm", "ƒ/1,8", "1/250 s", "ISO 12800"])
        XCTAssertEqual(ListRowText.focalLength(6.86), "6,9 mm")
        XCTAssertEqual(ListRowText.exposure(1.0 / 3), "1/3 s")
        XCTAssertEqual(ListRowText.exposure(0.4), "0,4 s")
        XCTAssertEqual(ListRowText.exposure(2), "2 s")
        XCTAssertEqual(ListRowText.settings(.empty), ["", "", "", ""])
        let date = try XCTUnwrap(ListRowText.captureDate(CaptureMoment(year: 2024, month: 6, day: 12, hour: 14, minute: 32)))
        XCTAssertTrue(date.contains("12/06/2024"), date)
        XCTAssertTrue(date.contains("14:32"), date)
    }

    // MARK: Ligne

    func testColumnsLineUpFromOneRowToTheNextWithMutedMetadata() {
        let first = row(photo(1, name: "court.jpg", size: 900), details: ShootingDetails(focalLength: 24, iso: 100))
        let second = row(
            photo(2, name: "un-nom-de-fichier-vraiment-tres-long-pour-la-ligne.heic", size: 12_400_000),
            details: ShootingDetails(focalLength: 200, aperture: 11, exposureTime: 1.0 / 8000, iso: 12_800)
        )
        let a = first.view as! ListRowView
        let b = second.view as! ListRowView
        let labels: (ListRowView) -> [NSView] = { [$0.dateLabel] + $0.settingLabels + [$0.formatLabel, $0.sizeLabel, $0.band, $0.mark] }
        XCTAssertEqual(labels(a).map(\.frame), labels(b).map(\.frame), "mêmes colonnes au même endroit")
        XCTAssertEqual(a.caption.frame, b.caption.frame)
        XCTAssertTrue(labels(a).dropLast(2).allSatisfy { !$0.isHidden })

        // Ordre : nom, date, réglages, format et poids, étoiles, décision.
        let order = [a.caption, a.dateLabel] + a.settingLabels + [a.formatLabel, a.sizeLabel, a.band, a.mark]
        let xs = order.map(\.frame.minX)
        XCTAssertEqual(xs, xs.sorted())
        XCTAssertLessThanOrEqual(a.caption.frame.maxX, a.dateLabel.frame.minX)

        XCTAssertEqual(b.formatLabel.stringValue, "HEIC")
        XCTAssertEqual(b.settingLabels.map(\.stringValue), ["200 mm", "ƒ/11", "1/8000 s", "ISO 12800"])
        XCTAssertEqual(a.dateLabel.textColor, Theme.nsTextTertiary)
        XCTAssertEqual(a.caption.textColor, Theme.nsTextSecondary, "le nom garde son style")
        let spoken = second.view.accessibilityLabel() ?? ""
        XCTAssertTrue(spoken.contains("ISO 12800"), spoken)
        XCTAssertTrue(spoken.contains("HEIC"), spoken)
    }

    func testHiddenColumnsLeaveTheirPlaceToTheName() {
        let item = row(photo(1, name: "a.jpg", size: 10), details: .empty)
        let view = item.view as! ListRowView
        let before = view.caption.frame.width
        item.setColumns([.stars])
        view.layoutSubtreeIfNeeded()
        XCTAssertTrue(view.dateLabel.isHidden)
        XCTAssertTrue(view.settingLabels.allSatisfy(\.isHidden))
        XCTAssertTrue(view.formatLabel.isHidden && view.sizeLabel.isHidden)
        XCTAssertFalse(view.band.isHidden)
        XCTAssertGreaterThan(view.caption.frame.width, before)
        XCTAssertFalse((item.view.accessibilityLabel() ?? "").contains("JPG"), "une colonne masquée n'est pas annoncée")
    }

    func testANarrowRowKeepsDateFormatStarsAndDecision() {
        let item = row(photo(1, name: "a.jpg", size: 10), details: .empty, width: 420)
        let view = item.view as! ListRowView
        XCTAssertTrue(view.sizeLabel.isHidden)
        XCTAssertTrue(view.settingLabels.allSatisfy(\.isHidden))
        XCTAssertFalse(view.dateLabel.isHidden)
        XCTAssertFalse(view.formatLabel.isHidden)
        XCTAssertFalse(view.band.isHidden)
        XCTAssertFalse(view.mark.isHidden)
        XCTAssertEqual(view.mark.frame.maxX, 420 - ListRowMetrics.pad)
    }

    // MARK: Aides

    private func fullWidth(_ columns: Set<LibraryListColumn>) -> CGFloat {
        let fields = ListRowLayout.fields(visible: columns, width: 5000)
        return 5000 - ListRowLayout.nameWidth(fields: fields, width: 5000) + ListRowMetrics.nameMinimum
    }

    private func photo(_ id: Int64, name: String, size: Int64) -> Photo {
        Photo(
            id: id, libraryId: 7, relativePath: name, fileExtension: (name as NSString).pathExtension,
            byteSize: size, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .present
        )
    }

    /// Ligne configurée avec des détails déjà en mémoire (aucune lecture de fichier).
    private func row(_ photo: Photo, details: ShootingDetails, width: CGFloat = 1100) -> PhotoListItem {
        let loader = ShootingDetailsLoader(reader: { _ in details })
        let root = FileManager.default.temporaryDirectory
        let request = ThumbnailRequest(
            libraryId: 7, relativePath: photo.relativePath, byteSize: photo.byteSize,
            modifiedAt: photo.modifiedAt, fileURL: root.appendingPathComponent(photo.relativePath)
        )
        let loaded = expectation(description: "détails")
        Task { _ = await loader.load(request); loaded.fulfill() }
        wait(for: [loaded], timeout: 2)
        let item = PhotoListItem()
        _ = item.view
        item.configure(photo: photo, libraryID: 7, rootURL: root, thumbnails: nil, decision: .keep, noteKey: 3)
        item.attachDetails(loader, columns: all)
        item.view.frame = NSRect(x: 0, y: 0, width: width, height: PhotoListItem.rowHeight)
        item.view.layoutSubtreeIfNeeded()
        return item
    }
}

/// Slice 102 : les colonnes se choisissent dans le menu Affichage, en mode liste.
@MainActor
final class ListColumnMenuModelTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() async throws {
        host.close()
        host = nil
    }

    func testColumnTogglesAppearInListModeAndChangeTheVisibleColumns() throws {
        host.model.setDisplayMode(.thumbnails)
        XCTAssertTrue(host.model.listColumnToggles.isEmpty, "en vignettes, pas de colonnes")
        host.model.setDisplayMode(.list)
        let toggles = host.model.listColumnToggles
        XCTAssertEqual(toggles.map(\.id), LibraryListColumn.allCases)
        XCTAssertEqual(toggles.map(\.title), ["Date et heure", "Réglages", "Format et poids", "Étoiles"])
        XCTAssertTrue(toggles.allSatisfy(\.isOn))

        host.model.openFilterPanel()
        try XCTUnwrap(toggles.first { $0.id == .settings }).set(false)
        XCTAssertFalse(host.model.isFilterPanelOpen, "comme les autres choix d'Affichage")
        XCTAssertFalse(host.model.presentation.listColumns.contains(.settings))
        XCTAssertEqual(host.model.listColumnToggles.first { $0.id == .settings }?.isOn, false)
        try XCTUnwrap(host.model.listColumnToggles.first { $0.id == .settings }).set(true)
        XCTAssertEqual(host.model.presentation.listColumns, LibraryListColumns.all)
    }
}

/// Slice 102 : la grille en liste lit les détails des lignes affichées seulement, sur de vrais fichiers.
@MainActor
final class ListColumnsGridTests: XCTestCase {
    func testVisibleRowsShowTheirDateAndSettingsAndOffscreenRowsAreNotRead() throws {
        _ = NSApplication.shared
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("culling-list-cols-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let sample = folder.appendingPathComponent("source.jpg")
        try writeJPEG(sample)
        let photos: [Photo] = try (0 ..< 60).map { index in
            let name = String(format: "%04d.jpg", index)
            try FileManager.default.copyItem(at: sample, to: folder.appendingPathComponent(name))
            return Photo(
                id: 500 + Int64(index), libraryId: 7, relativePath: name, fileExtension: "jpg",
                byteSize: 1_000, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .present
            )
        }
        let cache = folder.appendingPathComponent("cache")
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1100, height: 300),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        defer { window.orderOut(nil) }
        let grid = PhotoGridView(frame: NSRect(x: 0, y: 0, width: 1100, height: 300))
        window.contentView = grid
        window.makeKeyAndOrderFront(nil)
        PhotoListItem.startedDetailLoads = 0
        grid.apply(
            photos: photos, libraryID: 7, rootURL: folder, thumbnails: ThumbnailLoader(cacheDirectory: cache),
            selectedID: nil, focusToken: 0, displayMode: .list
        )
        grid.layoutSubtreeIfNeeded()

        let deadline = Date().addingTimeInterval(5)
        var first: PhotoListItem?
        while Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            first = grid.collectionView.item(at: IndexPath(item: 0, section: 0)) as? PhotoListItem
            if first?.details != nil { break }
        }
        let row = try XCTUnwrap(first?.view as? ListRowView)
        XCTAssertEqual(row.settingLabels.map(\.stringValue), ["35 mm", "ƒ/2,8", "1/125 s", "ISO 800"])
        XCTAssertTrue(row.dateLabel.stringValue.contains("01/02/2023"), row.dateLabel.stringValue)
        XCTAssertGreaterThan(PhotoListItem.startedDetailLoads, 0)
        XCTAssertLessThan(grid.listDetails.fileReads, photos.count, "seules les lignes affichées sont lues")

        grid.apply(
            photos: photos, libraryID: 7, rootURL: folder, thumbnails: ThumbnailLoader(cacheDirectory: cache),
            selectedID: nil, focusToken: 0, displayMode: .list, listColumns: [.stars]
        )
        XCTAssertTrue(row.dateLabel.isHidden || row.needsLayout, "la ligne affichée suit les colonnes choisies")
        row.layoutSubtreeIfNeeded()
        XCTAssertTrue(row.dateLabel.isHidden)
    }

    private func writeJPEG(_ url: URL) throws {
        let space = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ), let image = context.makeImage(),
        let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil)
        else { throw NSError(domain: "ListColumnsGridTests", code: 1) }
        let exif: [CFString: Any] = [
            kCGImagePropertyExifDateTimeOriginal: "2023:02:01 09:15:00",
            kCGImagePropertyExifFocalLength: 35.0, kCGImagePropertyExifFNumber: 2.8,
            kCGImagePropertyExifExposureTime: 0.008, kCGImagePropertyExifISOSpeedRatings: [800],
        ]
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyExifDictionary: exif] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw NSError(domain: "ListColumnsGridTests", code: 2) }
    }
}
