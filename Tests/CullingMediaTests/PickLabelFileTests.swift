import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

final class PickLabelFileTests: XCTestCase {
    func testReadDistinguishesAbsenceZeroAndInvalidAndWriteLeavesTheRating() throws {
        let rated = try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>4</xmp:Rating>"))
        XCTAssertEqual(label(in: rated), .absent)
        let zero = try withPick("0", extra: "<xmp:Rating>4</xmp:Rating>")
        XCTAssertEqual(label(in: zero), .none)
        let invalid = try withPick("9", extra: "<xmp:Rating>4</xmp:Rating>")
        XCTAssertEqual(label(in: invalid), .invalid)
        let library = try TemporaryLibrary(prefix: "culling-pick-write")
        let backups = try TemporaryLibrary(prefix: "culling-pick-bak")
        defer {
            library.remove()
            backups.remove()
        }
        let url = try KeywordFixtures.write(zero, to: "a.jpg", in: library)
        try KeywordFixtures.writeSidecar(XMPFields(extra: "<digiKam:PickLabel>1</digiKam:PickLabel>"), to: "a.jpg.xmp", in: library)
        let sidecarBefore = try Data(contentsOf: library.url("a.jpg.xmp"))
        let folderBefore = try FileManager.default.contentsOfDirectory(at: library.root, includingPropertiesForKeys: nil).map(\.lastPathComponent).sorted()
        var attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let fingerprint = PickLabelFile.Fingerprint(
            size: (attributes[.size] as? NSNumber)?.intValue ?? 0,
            mtime: (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        )
        XCTAssertNil(PickLabelFile.write(at: url, label: .keep, backupDirectory: backups.root, fingerprint: fingerprint))
        let written = try Data(contentsOf: url)
        XCTAssertEqual(label(in: written), .keep)
        XCTAssertEqual(PickJPEG.scan(zero), PickJPEG.scan(written))
        XCTAssertEqual(PickJPEG.withoutStandardXMP(zero), PickJPEG.withoutStandardXMP(written))
        XCTAssertTrue(packet(of: written)?.contains("<xmp:Rating>4</xmp:Rating>") == true)
        XCTAssertFalse(packet(of: written)?.contains("<xmp:Rating>3</xmp:Rating>") == true)
        XCTAssertEqual(try Data(contentsOf: library.url("a.jpg.xmp")), sidecarBefore)
        let folderAfter = try FileManager.default.contentsOfDirectory(at: library.root, includingPropertiesForKeys: nil).map(\.lastPathComponent).sorted()
        XCTAssertEqual(folderAfter, folderBefore)
        attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let again = PickLabelFile.Fingerprint(
            size: (attributes[.size] as? NSNumber)?.intValue ?? 0,
            mtime: (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        )
        XCTAssertNil(PickLabelFile.write(at: url, label: .none, backupDirectory: backups.root, fingerprint: again))
        XCTAssertEqual(label(in: try Data(contentsOf: url)), .none)
        let png = try KeywordFixtures.write(try KeywordFixtures.plainImage(type: "public.png"), to: "b.png", in: library)
        let pngBytes = try Data(contentsOf: png)
        XCTAssertEqual(
            PickLabelFile.write(at: png, label: .keep, backupDirectory: backups.root, fingerprint: PickLabelFile.Fingerprint(size: pngBytes.count, mtime: 0)),
            "formatRefused"
        )
        XCTAssertEqual(try Data(contentsOf: png), pngBytes)
    }

    func testAnExternalChangeIsLeftInPlaceBeforeAndAfterTheReplacement() throws {
        let library = try TemporaryLibrary(prefix: "culling-pick-race")
        let backups = try TemporaryLibrary(prefix: "culling-pick-race-bak")
        defer {
            library.remove()
            backups.remove()
        }
        let rated = try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>4</xmp:Rating>"))
        var padded = rated
        padded.insert(0xFF, at: 2)
        let url = try KeywordFixtures.write(padded, to: "a.jpg", in: library)
        let fingerprint = try XCTUnwrap(PickLabelFile.fingerprint(of: url))
        var stale = fingerprint
        stale.mtime += 10
        XCTAssertEqual(
            PickLabelFile.write(at: url, label: .keep, backupDirectory: backups.root, fingerprint: stale),
            "externalChange"
        )
        XCTAssertEqual(try Data(contentsOf: url), padded)
        let foreign = Data("externe".utf8)
        XCTAssertEqual(
            PickLabelFile.write(
                at: url, label: .keep, backupDirectory: backups.root, fingerprint: fingerprint,
                injection: .replaceBeforeCommit(foreign)
            ),
            "externalChange"
        )
        XCTAssertEqual(try Data(contentsOf: url), foreign)
        try padded.write(to: url, options: .atomic)
        let again = try XCTUnwrap(PickLabelFile.fingerprint(of: url))
        let later = Data("apres".utf8)
        XCTAssertEqual(
            PickLabelFile.write(
                at: url, label: .reject, backupDirectory: backups.root, fingerprint: again,
                injection: .replaceAfterCommit(later)
            ),
            "externalChange"
        )
        XCTAssertEqual(try Data(contentsOf: url), later)
        try padded.write(to: url, options: .atomic)
        let ready = try XCTUnwrap(PickLabelFile.fingerprint(of: url))
        XCTAssertNil(PickLabelFile.write(at: url, label: .keep, backupDirectory: backups.root, fingerprint: ready))
        let written = try Data(contentsOf: url)
        XCTAssertEqual(label(in: written), .keep)
        XCTAssertTrue(written.range(of: Data("<xmp:Rating>4</xmp:Rating>".utf8)) != nil)
        XCTAssertEqual(PickJPEG.scan(padded), PickJPEG.scan(written))
    }

    func testHeaderReadDoesNotLoadTheScanAndASecondPassOpensNothingUnchanged() async throws {
        let library = try TemporaryLibrary(prefix: "culling-pick-sync")
        let store = try TestCatalog()
        defer {
            library.remove()
            store.remove()
        }
        let kept = try withPick("3", extra: "<dc:subject><rdf:Bag><rdf:li>Architecture</rdf:li></rdf:Bag></dc:subject><xmp:Rating>2</xmp:Rating>")
        let plain = try KeywordFixtures.jpeg()
        try KeywordFixtures.write(kept, to: "ok.jpg", in: library)
        try KeywordFixtures.write(plain, to: "vide.jpg", in: library)
        try KeywordFixtures.write(try KeywordFixtures.plainImage(type: "public.png"), to: "image.png", in: library)
        let catalog = store.catalog
        let root = try store.addLibrary(path: library.root.path, name: "Pick")
        let discovered = try FileManager.default.contentsOfDirectory(at: library.root, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey])
            .filter { !$0.hasDirectoryPath }
            .map { url in
                let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                return DiscoveredPhoto(
                    relativePath: url.lastPathComponent, fileExtension: url.pathExtension.lowercased(),
                    byteSize: Int64(values.fileSize ?? 0),
                    modifiedAt: values.contentModificationDate ?? Date(), state: .present
                )
            }
        try catalog.upsertPhotos(discovered, inLibrary: root.id)
        let indexer = PickSyncIndexer(catalog: catalog)
        let first = await indexer.run(libraryID: root.id, root: library.root, force: false, visible: { [] }, progress: { _, _ in })
        print("PICK sync \(first.filesOpened) fichiers ouverts, \(first.headerBytes) octets d'en-tête, \(first.considered) lignes")
        XCTAssertEqual(first.filesOpened, 2)
        XCTAssertLessThan(first.headerBytes, kept.count + plain.count)
        let photos = try catalog.photos(inLibrary: root.id)
        let keptPhoto = try XCTUnwrap(photos.first { $0.relativePath == "ok.jpg" })
        let emptyPhoto = try XCTUnwrap(photos.first { $0.relativePath == "vide.jpg" })
        let png = try XCTUnwrap(photos.first { $0.relativePath == "image.png" })
        XCTAssertEqual(try catalog.decision(forPhoto: keptPhoto.id), .keep)
        XCTAssertNil(try catalog.decision(forPhoto: emptyPhoto.id))
        XCTAssertEqual(try catalog.pickStatus(forPhoto: png.id)?.relation, .unsupported)
        XCTAssertEqual(try catalog.decision(forPhoto: png.id), nil)
        let second = await indexer.run(libraryID: root.id, root: library.root, force: false, visible: { [] }, progress: { _, _ in })
        XCTAssertEqual(second.filesOpened, 0)
        XCTAssertEqual(second.skippedUnchanged, 3)
        let forced = await indexer.run(libraryID: root.id, root: library.root, force: true, visible: { [emptyPhoto.id] }, progress: { _, _ in })
        XCTAssertEqual(forced.filesOpened, 2)
        XCTAssertEqual(try catalog.decision(forPhoto: keptPhoto.id), .keep)
    }

    private func withPick(_ value: String, extra: String) throws -> Data {
        try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<digiKam:PickLabel>\(value)</digiKam:PickLabel>" + extra))
    }

    private func label(in data: Data) -> PickFileLabel {
        guard let packet = packet(of: data) else { return .absent }
        return PickLabelXMP.read(packet)
    }

    private func packet(of data: Data) -> String? {
        guard let split = PickJPEG.scan(data) else { return nil }
        let header = data.prefix(data.count - split.count)
        guard let range = header.range(of: Data("http://ns.adobe.com/xap/1.0/\0".utf8)) else { return nil }
        let start = range.upperBound
        guard let end = header[start...].range(of: Data([0xFF]))?.lowerBound else {
            return String(data: header.suffix(from: start), encoding: .utf8)
        }
        return String(data: header[start..<end], encoding: .utf8)
    }
}
