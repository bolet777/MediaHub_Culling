import CullingCore
import CullingTestSupport
import XCTest
@testable import CullingMedia

final class KeywordFileWriteTests: XCTestCase {
    func testJPEGAddsSubjectWithoutReplacingOrCreatingSidecar() throws {
        let folder = try TemporaryLibrary(prefix: "culling-keyword-write")
        defer { folder.remove() }
        let url = try KeywordFixtures.write(
            KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Architecture"], extra: "<xmp:Rating>3</xmp:Rating><digiKam:PickLabel>2</digiKam:PickLabel>"), shade: 0.2),
            to: "a.jpg", in: folder
        )
        let sidecar = url.deletingPathExtension().appendingPathExtension("xmp")
        try Data("sidecar".utf8).write(to: sidecar)
        let before = try Data(contentsOf: url)
        let backup = folder.root.appendingPathComponent("backup", isDirectory: true)
        let outcome = KeywordFileWrite.ecrire(
            au: url,
            additions: [KeywordXMP.Addition(components: ["Reportage"])],
            dejaPresents: ["Architecture"],
            dossier: backup
        )
        XCTAssertTrue(outcome.verified, outcome.failureKind?.rawValue ?? "")
        let after = try Data(contentsOf: url)
        XCTAssertNotEqual(before, after)
        XCTAssertEqual(try Data(contentsOf: sidecar), Data("sidecar".utf8))
        let read = MetadataReader().readImage(at: url, fileExtension: "jpg")
        let values = read.keywords.map(\.value)
        XCTAssertTrue(values.contains("Architecture"))
        XCTAssertTrue(values.contains { KeywordNormalization.comparisonForm($0) == "reportage" })
        XCTAssertFalse(read.keywords.contains { $0.field == .iptcKeywords })
        let packet = String(data: after, encoding: .isoLatin1) ?? ""
        XCTAssertTrue(packet.contains("<xmp:Rating>3</xmp:Rating>"))
        XCTAssertTrue(packet.contains("<digiKam:PickLabel>2</digiKam:PickLabel>"))
    }

    func testRefusedFormatAndHierarchyStayUnchanged() throws {
        let folder = try TemporaryLibrary(prefix: "culling-keyword-refuse")
        defer { folder.remove() }
        let backup = folder.root.appendingPathComponent("backup", isDirectory: true)
        for name in ["a.gif", "a.dng", "a.webp", "a.cr2"] {
            let url = folder.url(name)
            let bytes = Data(name.utf8)
            try bytes.write(to: url)
            let refused = KeywordFileWrite.ecrire(
                au: url, additions: [KeywordXMP.Addition(components: ["A"])], dejaPresents: [], dossier: backup
            )
            XCTAssertFalse(refused.verified, name)
            XCTAssertEqual(refused.failureKind, .formatRefused, name)
            XCTAssertEqual(try Data(contentsOf: url), bytes, name)
        }

        let jpeg = try KeywordFixtures.write(
            KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Seul"]), shade: 0.4),
            to: "b.jpg", in: folder
        )
        let before = try Data(contentsOf: jpeg)
        let hierarchy = KeywordFileWrite.ecrire(
            au: jpeg,
            additions: [KeywordXMP.Addition(components: ["Lieux", "Pont"])],
            dejaPresents: ["Seul"],
            dossier: backup
        )
        XCTAssertFalse(hierarchy.verified)
        XCTAssertEqual(try Data(contentsOf: jpeg), before)
        XCTAssertEqual(hierarchy.failureKind, .hierarchyNotWritten)
    }

    func testDuplicateAndSlashAreNotRewritten() throws {
        let folder = try TemporaryLibrary(prefix: "culling-keyword-dup")
        defer { folder.remove() }
        let url = try KeywordFixtures.write(
            KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Café"]), shade: 0.3),
            to: "c.jpg", in: folder
        )
        let before = try Data(contentsOf: url)
        let backup = folder.root.appendingPathComponent("backup", isDirectory: true)
        let same = KeywordFileWrite.ecrire(
            au: url, additions: [KeywordXMP.Addition(components: ["café"])], dejaPresents: ["Café"], dossier: backup
        )
        XCTAssertTrue(same.verified)
        XCTAssertEqual(try Data(contentsOf: url), before)
        let slash = KeywordFileWrite.ecrire(
            au: url, additions: [KeywordXMP.Addition(components: ["Lieux/Pont"])], dejaPresents: ["Café"], dossier: backup
        )
        XCTAssertTrue(slash.verified)
        let values = MetadataReader().readImage(at: url, fileExtension: "jpg").keywords.map(\.value)
        XCTAssertTrue(values.contains { $0.contains("/") })
        XCTAssertTrue(values.contains("Café"))
    }

    func testPNGHEICAndTIFFRoundTripTheSubject() throws {
        let folder = try TemporaryLibrary(prefix: "culling-keyword-other")
        defer { folder.remove() }
        let backup = folder.root.appendingPathComponent("backup", isDirectory: true)
        for (name, type) in [("a.png", "public.png"), ("a.heic", "public.heic"), ("a.tif", "public.tiff")] {
            let data = try KeywordFixtures.image(type: type, xmp: XMPFields(dcSubject: ["Architecture"]), shade: 0.5)
            let url = try KeywordFixtures.write(data, to: name, in: folder)
            let before = try Data(contentsOf: url)
            let outcome = KeywordFileWrite.ecrire(
                au: url, additions: [KeywordXMP.Addition(components: ["Reportage"])],
                dejaPresents: ["Architecture"], dossier: backup
            )
            XCTAssertTrue(outcome.verified, "\(name) : \(outcome.failureKind?.rawValue ?? "sans raison")")
            let values = MetadataReader().readImage(at: url, fileExtension: url.pathExtension).keywords.map(\.value)
            XCTAssertTrue(values.contains("Architecture"), name)
            XCTAssertTrue(values.contains { KeywordNormalization.comparisonForm($0) == "reportage" }, name)
            XCTAssertFalse(FileManager.default.fileExists(atPath: url.deletingPathExtension().appendingPathExtension("xmp").path), name)
            let after = try Data(contentsOf: url)
            if name.hasSuffix("png") {
                let kept = try XCTUnwrap(PNGNoteWriter.preserved(before, after), name)
                XCTAssertTrue(kept.compress, name)
                XCTAssertTrue(kept.auxiliary, name)
            }
            if name.hasSuffix("tif") {
                XCTAssertTrue(TIFFNoteWriter.preserved(before, after), name)
            }
            if name.hasSuffix("heic") {
                XCTAssertEqual(HEICWriteFixtures.pixels(after), try XCTUnwrap(HEICWriteFixtures.pixels(before)), name)
                XCTAssertEqual(HEICWriteFixtures.gainMapBytes(after), HEICWriteFixtures.gainMapBytes(before), name)
            }
        }
    }

    func testGainMapHEICKeepsPixelsAndAuxiliaryMap() throws {
        let folder = try TemporaryLibrary(prefix: "culling-keyword-gain")
        defer { folder.remove() }
        let data = try HEICWriteFixtures.heic(xmp: true, gainMap: true)
        let url = try KeywordFixtures.write(data, to: "gain.heic", in: folder)
        let before = try Data(contentsOf: url)
        let pixels = try XCTUnwrap(HEICWriteFixtures.pixels(before))
        let gain = try XCTUnwrap(HEICWriteFixtures.gainMapBytes(before))
        XCTAssertFalse(gain.isEmpty)
        let backup = folder.root.appendingPathComponent("backup", isDirectory: true)
        let outcome = KeywordFileWrite.ecrire(
            au: url, additions: [KeywordXMP.Addition(components: ["Reportage"])],
            dejaPresents: [], dossier: backup
        )
        XCTAssertTrue(outcome.verified, outcome.failureKind?.rawValue ?? "")
        let after = try Data(contentsOf: url)
        XCTAssertEqual(HEICWriteFixtures.pixels(after), pixels)
        XCTAssertEqual(HEICWriteFixtures.gainMapBytes(after), gain)
        let values = MetadataReader().readImage(at: url, fileExtension: "heic").keywords.map(\.value)
        XCTAssertTrue(values.contains { KeywordNormalization.comparisonForm($0) == "reportage" })
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.deletingPathExtension().appendingPathExtension("xmp").path))
        let tool = try exiftoolJSON(url)
        XCTAssertTrue(texts(tool["Subject"]).contains("Reportage"))
        XCTAssertFalse(texts(tool["Keywords"]).contains("Reportage"))
    }

    func testExifToolReadsJPEGSubjectAndLeavesIPTCEmpty() throws {
        let tool = URL(fileURLWithPath: "/opt/homebrew/bin/exiftool")
        try XCTSkipUnless(FileManager.default.isExecutableFile(atPath: tool.path), "exiftool absent")
        let folder = try TemporaryLibrary(prefix: "culling-keyword-exif")
        defer { folder.remove() }
        let url = try KeywordFixtures.write(
            KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Architecture"], extra: "<xmp:Rating>3</xmp:Rating>"), shade: 0.2),
            to: "a.jpg", in: folder
        )
        let backup = folder.root.appendingPathComponent("backup", isDirectory: true)
        let outcome = KeywordFileWrite.ecrire(
            au: url, additions: [KeywordXMP.Addition(components: ["Reportage"])],
            dejaPresents: ["Architecture"], dossier: backup
        )
        XCTAssertTrue(outcome.verified, outcome.failureKind?.rawValue ?? "")
        let process = Process()
        process.executableURL = tool
        process.arguments = ["-j", "-charset", "utf8", "-XMP-dc:Subject", "-IPTC:Keywords", "-XMP-xmp:Rating", url.path]
        let sortie = Pipe()
        process.standardOutput = sortie
        process.standardError = Pipe()
        try process.run()
        process.waitUntilExit()
        let data = sortie.fileHandleForReading.readDataToEndOfFile()
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]]).first
        let objet = try XCTUnwrap(json)
        let subjects = objet["Subject"]
        let text = String(describing: subjects)
        XCTAssertTrue(text.contains("Architecture"))
        XCTAssertTrue(text.contains("Reportage"))
        XCTAssertNil(objet["Keywords"])
        XCTAssertEqual(objet["Rating"] as? Int, 3)
    }

    func testExistingHierarchicalFieldsReceiveThePathAndSubjectStaysFlat() throws {
        let folder = try TemporaryLibrary(prefix: "culling-keyword-hierarchy")
        defer { folder.remove() }
        let url = try KeywordFixtures.write(
            KeywordFixtures.jpeg(
                xmp: XMPFields(
                    dcSubject: ["Architecture"],
                    hierarchicalSubject: ["Lieux|Architecture"],
                    digiKamTagsList: ["Lieux/Architecture"],
                    microsoftLastKeyword: ["Lieux/Architecture"],
                    extra: "<xmp:Rating>4</xmp:Rating><digiKam:PickLabel>3</digiKam:PickLabel><xmp:Label>conserve</xmp:Label>"
                ),
                shade: 0.25
            ),
            to: "h.jpg", in: folder
        )
        let sidecar = url.deletingPathExtension().appendingPathExtension("xmp")
        try Data("sidecar-hier".utf8).write(to: sidecar)
        let before = try Data(contentsOf: url)
        let scans = try XCTUnwrap(scansJPEG(before))
        XCTAssertFalse(scans.isEmpty)
        let backup = folder.root.appendingPathComponent("backup", isDirectory: true)
        let outcome = KeywordFileWrite.ecrire(
            au: url,
            additions: [KeywordXMP.Addition(components: ["Lieux", "Pont"])],
            dejaPresents: ["Architecture", "Lieux|Architecture"],
            dossier: backup
        )
        XCTAssertTrue(outcome.verified, outcome.failureKind?.rawValue ?? "")
        let after = try Data(contentsOf: url)
        XCTAssertEqual(scansJPEG(after), scans)
        XCTAssertEqual(try Data(contentsOf: sidecar), Data("sidecar-hier".utf8))
        let packet = String(data: after, encoding: .isoLatin1) ?? ""
        XCTAssertTrue(packet.contains("<xmp:Rating>4</xmp:Rating>"))
        XCTAssertTrue(packet.contains("<digiKam:PickLabel>3</digiKam:PickLabel>"))
        XCTAssertTrue(packet.contains("<xmp:Label>conserve</xmp:Label>"))
        XCTAssertTrue(packet.contains("Lieux|Architecture"))
        XCTAssertTrue(packet.contains("Lieux|Pont"))
        XCTAssertTrue(packet.contains("Lieux/Pont"))
        XCTAssertFalse(packet.contains("<dc:subject><rdf:Bag><rdf:li>Lieux|Pont</rdf:li>"))
        XCTAssertFalse(packet.contains("<dc:subject><rdf:Bag><rdf:li>Lieux/Pont</rdf:li>"))
        let tool = try exiftoolJSON(url)
        XCTAssertTrue(text(tool["Subject"]).contains("Architecture"))
        XCTAssertFalse(text(tool["Subject"]).contains("Lieux|Pont"))
        XCTAssertFalse(text(tool["Subject"]).contains("Lieux/Pont"))
        XCTAssertTrue(text(tool["HierarchicalSubject"]).contains("Lieux|Pont"))
        XCTAssertTrue(text(tool["HierarchicalSubject"]).contains("Lieux|Architecture"))
        XCTAssertTrue(text(tool["TagsList"]).contains("Lieux/Pont"))
        XCTAssertTrue(text(tool["LastKeywordXMP"]).contains("Lieux/Pont"))
        XCTAssertNil(tool["Keywords"])
        XCTAssertEqual(tool["Rating"] as? Int, 4)
        XCTAssertEqual(tool["PickLabel"] as? Int, 3)
    }

    func testPNGTiffAndHEICAlsoAppendAnExistingHierarchicalField() throws {
        let folder = try TemporaryLibrary(prefix: "culling-keyword-hierarchy-other")
        defer { folder.remove() }
        let backup = folder.root.appendingPathComponent("backup", isDirectory: true)
        let fields = XMPFields(
            dcSubject: ["Architecture"],
            hierarchicalSubject: ["Lieux|Architecture"]
        )
        for (name, type) in [("a.png", "public.png"), ("a.tif", "public.tiff"), ("a.heic", "public.heic")] {
            let url = try KeywordFixtures.write(
                KeywordFixtures.image(type: type, xmp: fields, shade: 0.61), to: name, in: folder
            )
            let outcome = KeywordFileWrite.ecrire(
                au: url,
                additions: [KeywordXMP.Addition(components: ["Lieux", "Pont"])],
                dejaPresents: ["Architecture", "Lieux|Architecture"],
                dossier: backup
            )
            XCTAssertTrue(outcome.verified, "\(name) : \(outcome.failureKind?.rawValue ?? "")")
            let tool = try exiftoolJSON(url)
            XCTAssertTrue(texts(tool["HierarchicalSubject"]).contains("Lieux|Pont"), name)
            XCTAssertTrue(texts(tool["HierarchicalSubject"]).contains("Lieux|Architecture"), name)
            XCTAssertFalse(texts(tool["Subject"]).contains("Lieux|Pont"), name)
            XCTAssertFalse(texts(tool["Keywords"]).contains("Lieux|Pont"), name)
            XCTAssertFalse(FileManager.default.fileExists(atPath: url.deletingPathExtension().appendingPathExtension("xmp").path), name)
        }
    }

    func testATypedSeparatorStaysOneSubjectAndDoesNotFillAHierarchy() throws {
        let folder = try TemporaryLibrary(prefix: "culling-keyword-typed")
        defer { folder.remove() }
        let url = try KeywordFixtures.write(
            KeywordFixtures.jpeg(
                xmp: XMPFields(dcSubject: ["Architecture"], hierarchicalSubject: ["Lieux|Architecture"]),
                shade: 0.33
            ),
            to: "t.jpg", in: folder
        )
        let beforePacket = String(data: try Data(contentsOf: url), encoding: .isoLatin1) ?? ""
        let backup = folder.root.appendingPathComponent("backup", isDirectory: true)
        for name in ["Lieux/Pont", "Lieux|Pont", "Lieux › Pont"] {
            let outcome = KeywordFileWrite.ecrire(
                au: url,
                additions: [KeywordXMP.Addition(components: [name])],
                dejaPresents: ["Architecture", "Lieux|Architecture"],
                dossier: backup
            )
            XCTAssertTrue(outcome.verified, outcome.failureKind?.rawValue ?? "")
            let packet = String(data: try Data(contentsOf: url), encoding: .isoLatin1) ?? ""
            let hierarchy = packet.range(of: "<lr:hierarchicalSubject>").flatMap { start in
                packet.range(of: "</lr:hierarchicalSubject>", range: start.upperBound..<packet.endIndex).map {
                    String(packet[start.lowerBound..<$0.upperBound])
                }
            }
            XCTAssertEqual(hierarchy?.contains("Lieux|Architecture"), true, name)
            XCTAssertEqual(hierarchy?.contains(name), false, name)
            XCTAssertNotNil((try Data(contentsOf: url)).range(of: Data("<rdf:li>\(name)</rdf:li>".utf8)), name)
        }
        XCTAssertTrue(beforePacket.contains("Lieux|Architecture"))
        let tool = try exiftoolJSON(url)
        let subject = texts(tool["Subject"])
        XCTAssertTrue(subject.contains("Lieux/Pont"))
        XCTAssertTrue(subject.contains("Lieux|Pont"))
        XCTAssertTrue(subject.contains("Lieux › Pont"), subject.joined(separator: " | "))
        XCTAssertFalse(texts(tool["HierarchicalSubject"]).contains("Lieux|Pont"))
        XCTAssertFalse(texts(tool["Keywords"]).contains { $0.contains("/") || $0.contains("|") || $0.contains("›") })
    }

    func testAFailedRereadRestoresTheOriginalAndAnExternalChangeIsLeftAlone() throws {
        let folder = try TemporaryLibrary(prefix: "culling-keyword-restore")
        defer { folder.remove() }
        let url = try KeywordFixtures.write(
            KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Architecture"]), shade: 0.2),
            to: "r.jpg", in: folder
        )
        let before = try Data(contentsOf: url)
        let backup = folder.root.appendingPathComponent("backup", isDirectory: true)
        let failed = KeywordFileWrite.ecrire(
            au: url,
            additions: [KeywordXMP.Addition(components: ["Reportage"])],
            dejaPresents: ["Architecture", "Fantome"],
            dossier: backup
        )
        XCTAssertFalse(failed.verified)
        XCTAssertEqual(failed.failureKind, .verificationFailed)
        XCTAssertTrue(failed.unchanged)
        XCTAssertEqual(try Data(contentsOf: url), before)

        let external = before + Data([0x00])
        let changed = KeywordFileWrite.ecrire(
            au: url,
            additions: [KeywordXMP.Addition(components: ["Reportage"])],
            dejaPresents: ["Fantome"],
            dossier: backup,
            apresRemplacement: { url in try? external.write(to: url) }
        )
        XCTAssertFalse(changed.verified)
        XCTAssertEqual(changed.failureKind, .externalChange)
        XCTAssertFalse(changed.unchanged)
        XCTAssertEqual(try Data(contentsOf: url), external)
    }

    func testExifToolReadsSubjectOnPNGTiffAndHEICWithoutSidecarOrIPTC() throws {
        let folder = try TemporaryLibrary(prefix: "culling-keyword-exif-others")
        defer { folder.remove() }
        let backup = folder.root.appendingPathComponent("backup", isDirectory: true)
        for (name, type) in [("a.png", "public.png"), ("a.tif", "public.tiff"), ("a.heic", "public.heic")] {
            let data = try KeywordFixtures.image(type: type, xmp: XMPFields(dcSubject: ["Architecture"]), shade: 0.55)
            let url = try KeywordFixtures.write(data, to: name, in: folder)
            let sidecar = url.deletingPathExtension().appendingPathExtension("xmp")
            try Data("deja-la".utf8).write(to: sidecar)
            let iptcAvant = texts((try exiftoolJSON(url))["Keywords"])
            let outcome = KeywordFileWrite.ecrire(
                au: url, additions: [KeywordXMP.Addition(components: ["Reportage"])],
                dejaPresents: ["Architecture"], dossier: backup
            )
            XCTAssertTrue(outcome.verified, "\(name) : \(outcome.failureKind?.rawValue ?? "")")
            XCTAssertEqual(try Data(contentsOf: sidecar), Data("deja-la".utf8), name)
            let tool = try exiftoolJSON(url)
            let subject = texts(tool["Subject"])
            XCTAssertTrue(subject.contains("Architecture"), name)
            XCTAssertTrue(subject.contains("Reportage"), name)
            XCTAssertEqual(texts(tool["Keywords"]), iptcAvant, name)
            XCTAssertFalse(texts(tool["Keywords"]).contains("Reportage"), name)
        }
    }

    func testHEICPrimaryReceivesTheSubjectAndTheAuxiliaryImageStays() throws {
        var spec = HEICGainMapFamilyTests.Spec(main: .packet(rating: 3, margin: 24), pickLabel: 2)
        spec.auxiliaryRating = 5
        spec.gainXMP = true
        let original = HEICGainMapFamilyTests.build(spec)
        let folder = try TemporaryLibrary(prefix: "culling-keyword-heic-aux")
        defer { folder.remove() }
        let url = try KeywordFixtures.write(original, to: "famille.heic", in: folder)
        let before = try HEICContainer.parse(original)
        let auxiliary = try XCTUnwrap(before.items.last { $0.contentType == "application/rdf+xml" && HEICNoteWriter.scope(of: $0.id, in: before) == .auxiliary })
        let auxiliaryBytes = before.payload(of: auxiliary.id).map(Array.init)
        let images = before.items.filter { ["hvc1", "grid", "tmap"].contains($0.type) }.map { ($0.id, before.payload(of: $0.id).map(Array.init)) }
        let prepared = try KeywordFileWrite.prepare(original, fileExtension: "heic", additions: [KeywordXMP.Addition(components: ["Reportage"])])
        let edited = try HEICContainer.parse(prepared)
        XCTAssertEqual(edited.payload(of: auxiliary.id).map(Array.init), auxiliaryBytes)
        for image in images {
            XCTAssertEqual(edited.payload(of: image.0).map(Array.init), image.1)
        }
        let primary = try XCTUnwrap(edited.items.first { HEICNoteWriter.scope(of: $0.id, in: edited) == .primary && $0.contentType == "application/rdf+xml" })
        let primaryText = String(decoding: edited.payload(of: primary.id) ?? ArraySlice(), as: UTF8.self)
        XCTAssertTrue(primaryText.contains("Reportage"))
        XCTAssertTrue(primaryText.contains("<xmp:Rating>3</xmp:Rating>"))
        XCTAssertTrue(primaryText.contains("<digiKam:PickLabel>2</digiKam:PickLabel>"))
        let auxiliaryText = String(decoding: edited.payload(of: auxiliary.id) ?? ArraySlice(), as: UTF8.self)
        XCTAssertFalse(auxiliaryText.contains("Reportage"))
        XCTAssertTrue(auxiliaryText.contains("<xmp:Rating>5</xmp:Rating>"))

        let backup = folder.root.appendingPathComponent("backup", isDirectory: true)
        let outcome = KeywordFileWrite.ecrire(
            au: url, additions: [KeywordXMP.Addition(components: ["Reportage"])],
            dejaPresents: [], dossier: backup
        )
        XCTAssertFalse(outcome.verified)
        XCTAssertEqual(outcome.failureKind, .verificationFailed)
        XCTAssertEqual(try Data(contentsOf: url), original, "la relecture ne confirme pas cette famille : l'original est remis")
    }

    private func exiftoolJSON(_ url: URL) throws -> [String: Any] {
        let tool = URL(fileURLWithPath: "/opt/homebrew/bin/exiftool")
        try XCTSkipUnless(FileManager.default.isExecutableFile(atPath: tool.path), "exiftool absent")
        let process = Process()
        process.executableURL = tool
        process.arguments = ["-j", "-charset", "utf8", url.path]
        let sortie = Pipe()
        process.standardOutput = sortie
        process.standardError = Pipe()
        try process.run()
        process.waitUntilExit()
        let data = sortie.fileHandleForReading.readDataToEndOfFile()
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]]).first
        return try XCTUnwrap(json)
    }

    private func text(_ value: Any?) -> String { texts(value).joined(separator: " | ") }

    private func texts(_ value: Any?) -> [String] {
        if let list = value as? [String] { return list }
        if let one = value as? String { return [one] }
        return []
    }

    /// Octets du scan, après l'en-tête SOS, sans décoder l'image.
    private func scansJPEG(_ data: Data) -> Data? {
        guard data.count >= 2, data[0] == 0xFF, data[1] == 0xD8 else { return nil }
        var scans = Data()
        var index = 2
        while index < data.count {
            guard data[index] == 0xFF else { return nil }
            index += 1
            while index < data.count, data[index] == 0xFF { index += 1 }
            guard index < data.count else { return nil }
            let marker = data[index]
            index += 1
            if marker == 0xD9 { return scans }
            if marker == 0x01 || (0xD0...0xD7).contains(marker) { continue }
            guard index + 1 < data.count else { return nil }
            let length = Int(data[index]) << 8 | Int(data[index + 1])
            guard length >= 2, index + length <= data.count else { return nil }
            index += length
            if marker != 0xDA { continue }
            let start = index
            while index < data.count {
                if data[index] == 0xFF, index + 1 < data.count {
                    let next = data[index + 1]
                    if next == 0x00 || (0xD0...0xD7).contains(next) {
                        index += 2
                        continue
                    }
                    break
                }
                index += 1
            }
            scans.append(data[start..<index])
        }
        return nil
    }
}
