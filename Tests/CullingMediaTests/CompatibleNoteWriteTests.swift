import XCTest
import ImageIO
@testable import CullingMedia
@testable import CullingTestSupport

final class CompatibleNoteWriteTests: XCTestCase {
    func testClassifyDoesNotInventACause() {
        let missing = EcritureDiagnostic.classify(NSError(domain: NSPOSIXErrorDomain, code: Int(POSIXError.ENOENT.rawValue)))
        XCTAssertEqual(missing.reason, .missing)
        let locked = EcritureDiagnostic.classify(NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError))
        XCTAssertEqual(locked.reason, .locked)
        let readOnly = EcritureDiagnostic.classify(NSError(domain: NSPOSIXErrorDomain, code: Int(POSIXError.EROFS.rawValue)))
        XCTAssertEqual(readOnly.reason, .readOnly)
        let unknown = EcritureDiagnostic.classify(NSError(domain: "CullingTest", code: 7, userInfo: [
            NSLocalizedDescriptionKey: "motif non classé",
        ]))
        XCTAssertEqual(unknown.reason, .unreadable)
        XCTAssertTrue(unknown.detail.contains("motif non classé"))
    }

    func testPNGKeepsPixelsKeywordsAndRereadsTheNote() throws {
        let original = try KeywordFixtures.image(type: "public.png", xmp: XMPFields(dcSubject: ["Architecture"]))
        let box = try NoteBox()
        defer { box.remove() }
        let url = try box.place(original, name: "note.png")
        let pixels = try XCTUnwrap(raster(original))
        let bilan = try box.write(url, stars: 4)
        XCTAssertEqual(bilan.etat.kind, .verified, "\(bilan.etat) \(bilan.constats)")
        let after = try Data(contentsOf: url)
        XCTAssertEqual(raster(after), pixels)
        XCTAssertEqual(MetadataReader().readImage(at: url, fileExtension: "png").rating, .stars(4))
        XCTAssertTrue(MetadataReader().readImage(at: url, fileExtension: "png").keywords.contains(where: { $0.value == "Architecture" }))
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.deletingPathExtension().appendingPathExtension("xmp").path))
        try assertIndependentRating(url, equals: 4)
        let cleared = try box.write(url, stars: nil)
        XCTAssertEqual(cleared.etat.kind, .verified, "\(cleared.constats)")
        XCTAssertEqual(MetadataReader().readImage(at: url, fileExtension: "png").rating, .absent)
        XCTAssertEqual(raster(try Data(contentsOf: url)), pixels)
    }

    func testTIFFKeepsOrientationAndRereadsTheNote() throws {
        let original = try KeywordFixtures.image(type: "public.tiff", xmp: XMPFields(dcSubject: ["Atelier"]))
        let box = try NoteBox()
        defer { box.remove() }
        let url = try box.place(original, name: "note.tif")
        let orientation = imageOrientation(original)
        let bilan = try box.write(url, stars: 2)
        XCTAssertEqual(bilan.etat.kind, .verified, "\(bilan.etat) \(bilan.constats)")
        let after = try Data(contentsOf: url)
        XCTAssertEqual(imageOrientation(after), orientation)
        XCTAssertEqual(raster(after), raster(original))
        XCTAssertEqual(MetadataReader().readImage(at: url, fileExtension: "tif").rating, .stars(2))
        XCTAssertTrue(MetadataReader().readImage(at: url, fileExtension: "tif").keywords.contains(where: { $0.value == "Atelier" }))
        try assertIndependentRating(url, equals: 2)
    }

    func testClosedFormatsStayByteForByte() throws {
        let tiff = try KeywordFixtures.plainImage(type: "public.tiff")
        let box = try NoteBox()
        defer { box.remove() }
        for name in ["photo.dng", "photo.cr2", "photo.nef", "photo.gif", "photo.webp"] {
            let url = try box.place(tiff, name: name)
            let bilan = try box.write(url, stars: 5)
            XCTAssertEqual(bilan.etat.failureReason, .formatRefused, name)
            XCTAssertEqual(try Data(contentsOf: url), tiff, name)
        }
    }

    func testAMissingFileIsNotDescribedAsAPermissionProblem() throws {
        let box = try NoteBox()
        defer { box.remove() }
        let url = box.root.appendingPathComponent("absent.jpg")
        let bilan = RatingFileWrite.ecrire(
            au: url, valeur: try XCTUnwrap(ValeurEcrite(etoiles: 3)),
            sauvegardeDans: box.backups,
            empreinte: EmpreinteFichier(octets: 1, modifiee: 0, somme: Data(), note: .absent),
            relecture: { _ in .absent }
        )
        XCTAssertEqual(bilan.etat.failureReason, .missing)
        XCTAssertNil(bilan.sauvegarde)
    }

    func testALockedFileIsNotAnAuthorizationRequest() throws {
        let original = try KeywordFixtures.jpeg(shade: 0.4)
        let box = try NoteBox()
        defer { box.remove() }
        let url = try box.place(original, name: "verrou.jpg")
        XCTAssertEqual(chmod(url.path, 0o444), 0)
        defer { _ = chmod(url.path, 0o644) }
        let bilan = try box.write(url, stars: 4)
        XCTAssertEqual(bilan.etat.failureReason, .locked, bilan.diagnostic ?? "")
        XCTAssertEqual(try Data(contentsOf: url), original)
    }

    func testAnExtendedXMPPacketIsCopiedAndTheRatingIsWritten() throws {
        let base = try KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Pont"], extra: "<xmp:Rating>1</xmp:Rating>"))
        var extended = Data("http://ns.adobe.com/xmp/extension/\0".utf8)
        extended.append(Data(repeating: 0x61, count: 32))
        extended.append(contentsOf: [0, 0, 0, 4, 0, 0, 0, 0])
        extended.append(Data("suite-xmp".utf8))
        var segment = Data([0xFF, 0xE1])
        let length = UInt16(extended.count + 2)
        segment.append(UInt8(length >> 8))
        segment.append(UInt8(length & 0xFF))
        segment.append(extended)
        var jpeg = Data(base.prefix(2))
        jpeg.append(segment)
        jpeg.append(base.dropFirst(2))
        let box = try NoteBox()
        defer { box.remove() }
        let url = try box.place(jpeg, name: "etendu.jpg")
        let bilan = try box.write(url, stars: 5)
        XCTAssertEqual(bilan.etat.failureReason, .structure, "\(bilan.etat) \(bilan.constats)")
        XCTAssertEqual(try Data(contentsOf: url), jpeg)
    }

    func testAnMPFIndexIsRefusedWithoutAWrite() throws {
        let base = try KeywordFixtures.jpeg(shade: 0.2)
        var marker = Data([0xFF, 0xE2, 0x00, 0x08])
        marker.append(Data("MPF\0".utf8))
        marker.append(contentsOf: [0, 0])
        var jpeg = Data(base.prefix(2))
        jpeg.append(marker)
        jpeg.append(base.dropFirst(2))
        let box = try NoteBox()
        defer { box.remove() }
        let url = try box.place(jpeg, name: "mpf.jpg")
        let bilan = try box.write(url, stars: 3)
        XCTAssertEqual(bilan.etat.failureReason, .structure)
        XCTAssertEqual(try Data(contentsOf: url), jpeg)
    }

    func testAProgressiveJPEGFromCjpegKeepsScansPixelsAndTheNote() throws {
        let progressive = try cjpegProgressive()
        XCTAssertTrue(hasSOF2(progressive), "cjpeg doit produire un JPEG progressif (SOF2)")
        let scans = sosCount(progressive)
        XCTAssertGreaterThan(scans, 1)
        let box = try NoteBox()
        defer { box.remove() }
        let url = try box.place(progressive, name: "cjpeg.jpg")
        let bilan = try box.write(url, stars: 4)
        XCTAssertEqual(bilan.etat.kind, .verified, "\(bilan.etat) \(bilan.constats)")
        let after = try Data(contentsOf: url)
        XCTAssertTrue(hasSOF2(after))
        XCTAssertEqual(sosCount(after), scans)
        XCTAssertEqual(raster(after), raster(progressive))
        XCTAssertEqual(MetadataReader().readImage(at: url, fileExtension: "jpg").rating, .stars(4))
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.appendingPathExtension("xmp").path))
        try assertIndependentRating(url, equals: 4)
        if let keep = ProcessInfo.processInfo.environment["CULLING_KEEP_PROGRESSIVE"], !keep.isEmpty {
            try after.write(to: URL(fileURLWithPath: keep))
        }
    }

    func testAReadOnlyDiskImageStaysUntouched() throws {
        let image = try KeywordFixtures.jpeg(shade: 0.25)
        let host = try ReadOnlyDisk(placing: image, name: "note.jpg")
        defer { host.remove() }
        let url = host.mount.appendingPathComponent("note.jpg")
        let box = try NoteBox()
        defer { box.remove() }
        let bilan = try box.write(url, stars: 3)
        XCTAssertEqual(bilan.etat.failureReason, .readOnly, bilan.diagnostic ?? "")
        XCTAssertEqual(try Data(contentsOf: url), image)
        let names = try FileManager.default.contentsOfDirectory(atPath: host.mount.path)
        XCTAssertFalse(names.contains { $0.hasSuffix(".xmp") })
    }

    func testAProgressiveJPEGKeepsItsScansAndRereadsTheNote() throws {
        let progressive = try progressiveJPEG()
        let scans = sosCount(progressive)
        try XCTSkipUnless(scans > 1, "l'encodeur n'a pas produit plusieurs balayages")
        let box = try NoteBox()
        defer { box.remove() }
        let url = try box.place(progressive, name: "progressif.jpg")
        let bilan = try box.write(url, stars: 3)
        XCTAssertEqual(bilan.etat.kind, .verified, "\(bilan.etat) \(bilan.constats)")
        let after = try Data(contentsOf: url)
        XCTAssertEqual(sosCount(after), scans)
        XCTAssertEqual(raster(after), raster(progressive))
        XCTAssertEqual(MetadataReader().readImage(at: url, fileExtension: "jpg").rating, .stars(3))
        try assertIndependentRating(url, equals: 3)
    }
}

private struct NoteBox {
    let root: URL
    let backups: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("culling-note-\(UUID().uuidString)", isDirectory: true)
        backups = FileManager.default.temporaryDirectory.appendingPathComponent("culling-bak-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: backups, withIntermediateDirectories: true)
    }

    func place(_ data: Data, name: String) throws -> URL {
        let url = root.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    func write(_ url: URL, stars: Int?) throws -> BilanEcriture {
        RatingFileWrite.ecrire(
            au: url, valeur: try XCTUnwrap(ValeurEcrite(etoiles: stars)),
            sauvegardeDans: backups,
            empreinte: try XCTUnwrap(RatingFileWrite.observer(url)),
            relecture: { RatingFileWrite.relectureApplication($0) }
        )
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
        try? FileManager.default.removeItem(at: backups)
    }
}

private func raster(_ data: Data) -> Data? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
    var pixels = Data(count: image.width * image.height * 4)
    let ok = pixels.withUnsafeMutableBytes { raw -> Bool in
        guard let context = CGContext(
            data: raw.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return true
    }
    return ok ? pixels : nil
}

private func imageOrientation(_ data: Data) -> Int {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
    else { return 0 }
    return properties[kCGImagePropertyOrientation] as? Int ?? 1
}

private func cjpegProgressive() throws -> Data {
    let cjpeg = "/opt/homebrew/bin/cjpeg"
    guard FileManager.default.isExecutableFile(atPath: cjpeg) else {
        throw XCTSkip("cjpeg absent")
    }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("culling-cjpeg-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let ppm = root.appendingPathComponent("source.ppm")
    let jpeg = root.appendingPathComponent("progressif.jpg")
    var raster = Data("P6\n64 48\n255\n".utf8)
    for y in 0 ..< 48 {
        for x in 0 ..< 64 {
            raster.append(UInt8(40 + (x + y) % 80))
            raster.append(90)
            raster.append(140)
        }
    }
    try raster.write(to: ppm)
    let encode = Process()
    encode.executableURL = URL(fileURLWithPath: cjpeg)
    encode.arguments = ["-progressive", "-quality", "75", "-outfile", jpeg.path, ppm.path]
    try encode.run()
    encode.waitUntilExit()
    guard encode.terminationStatus == 0 else { throw XCTSkip("cjpeg a refusé le fichier") }
    return try Data(contentsOf: jpeg)
}

private func hasSOF2(_ data: Data) -> Bool {
    var index = 0
    while index + 1 < data.count {
        if data[index] == 0xFF {
            let marker = data[index + 1]
            if marker == 0x00 || marker == 0xFF {
                index += 1
                continue
            }
            if marker == 0xC2 { return true }
            index += 2
        } else {
            index += 1
        }
    }
    return false
}

private struct ReadOnlyDisk {
    let mount: URL
    private let image: URL

    init(placing data: Data, name: String) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("culling-ro-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        image = root.appendingPathComponent("volume.dmg")
        mount = root.appendingPathComponent("mnt")
        try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: true)
        guard run("/usr/bin/hdiutil", ["create", "-size", "8m", "-fs", "APFS", "-volname", "CullingRO", "-ov", image.path]) else {
            throw XCTSkip("image disque indisponible")
        }
        guard run("/usr/bin/hdiutil", ["attach", "-nobrowse", "-mountpoint", mount.path, image.path]) else {
            throw XCTSkip("montage indisponible")
        }
        try data.write(to: mount.appendingPathComponent(name))
        guard run("/usr/bin/hdiutil", ["detach", mount.path]) else {
            throw XCTSkip("démontage indisponible")
        }
        guard run("/usr/bin/hdiutil", ["attach", "-readonly", "-nobrowse", "-mountpoint", mount.path, image.path]) else {
            throw XCTSkip("montage en lecture seule indisponible")
        }
    }

    func remove() {
        _ = run("/usr/bin/hdiutil", ["detach", mount.path])
        try? FileManager.default.removeItem(at: image.deletingLastPathComponent())
    }

    private func run(_ launch: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launch)
        process.arguments = arguments
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do { try process.run() } catch { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }
}

private func progressiveJPEG() throws -> Data {
    let base = try KeywordFixtures.jpeg(shade: 0.35)
    guard let source = CGImageSourceCreateWithData(base as CFData, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        throw TemporaryLibraryError.encoderUnavailable("public.jpeg")
    }
    let data = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else {
        throw TemporaryLibraryError.encoderUnavailable("public.jpeg")
    }
    CGImageDestinationAddImage(destination, image, [
        kCGImageDestinationLossyCompressionQuality: 0.7,
        kCGImagePropertyJFIFIsProgressive: true,
    ] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else {
        throw TemporaryLibraryError.encoderUnavailable("public.jpeg")
    }
    return data as Data
}

private func sosCount(_ data: Data) -> Int {
    var count = 0
    var index = 0
    while index + 1 < data.count {
        if data[index] == 0xFF {
            let marker = data[index + 1]
            if marker == 0x00 || marker == 0xFF {
                index += 1
                continue
            }
            if marker == 0xDA { count += 1 }
            index += 2
        } else {
            index += 1
        }
    }
    return count
}

private func assertIndependentRating(_ url: URL, equals stars: Int, file: StaticString = #filePath, line: UInt = #line) throws {
    let tool = URL(fileURLWithPath: "/opt/homebrew/bin/exiftool")
    guard FileManager.default.isExecutableFile(atPath: tool.path) else { return }
    let process = Process()
    process.executableURL = tool
    process.arguments = ["-j", "-Rating", url.path]
    let pipe = Pipe()
    process.standardOutput = pipe
    try process.run()
    process.waitUntilExit()
    let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    XCTAssertTrue(output.contains("\"Rating\": \(stars)") || output.contains("\"Rating\":\(stars)"), output, file: file, line: line)
}
