import CullingCore
import CoreGraphics
import Foundation
import ImageIO
@testable import CullingMedia
import XCTest

/// Validation sur copies temporaires de HEIC réels, opt-in : `CULLING_HEIC_REAL=<dossier de copies>`
/// et `CULLING_HEIC_REAL_LOG=/tmp/…`. Le dossier ne contient que des copies. Le test écrit sur elles, jamais ailleurs.
/// Le journal ne contient ni nom ni chemin de fichier personnel : les copies sont numérotées.
final class HEICRealCopyValidationTests: XCTestCase {
    private var log: [String] = []
    private func note(_ line: String) { log.append(line) }

    private func exifTags(_ url: URL) throws -> [String: Any] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/exiftool")
        process.arguments = ["-j", "-G3:1", "-a", "-ee", "-n", url.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        try process.run()
        let out = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return ((try JSONSerialization.jsonObject(with: out) as? [[String: Any]])?.first) ?? [:]
    }

    private func noteTags(_ tags: [String: Any]) -> [String: String] {
        var out: [String: String] = [:]
        for (key, value) in tags where key.lowercased().hasSuffix("rating") || key.lowercased().hasSuffix("ratingpercent") { out[key] = "\(value)" }
        return out
    }

    private func stableTags(_ tags: [String: Any]) -> [String: String] {
        var out: [String: String] = [:]
        for (key, value) in tags {
            let lower = key.lowercased()
            if lower.hasSuffix("rating") || lower.hasSuffix("ratingpercent") { continue }
            if ["sourcefile", "filesize", "filemodifydate", "fileaccessdate", "fileinodechangedate", "filepermissions", "filename", "directory", "mediadatasize", "mediadataoffset", "warning"].contains(where: { lower.hasSuffix($0) }) { continue }
            out[key] = "\(value)"
        }
        return out
    }

    private func decoded(_ data: Data, aux: Bool) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        if aux {
            guard let info = CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kCGImageAuxiliaryDataTypeHDRGainMap) as? [CFString: Any],
                  let bytes = info[kCGImageAuxiliaryDataInfoData] as? Data else { return Data() }
            return bytes
        }
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.data.map { Data(bytes: $0, count: image.width * image.height * 4) }
    }

    /// Décrit le rattachement des items XMP et Exif, sans nom ni chemin.
    private func inventory(_ container: HEICContainer) -> String {
        func role(_ id: Int) -> String {
            if id == container.primary { return "principale" }
            if container.altr.contains(where: { $0.contains(container.primary) && $0.contains(id) }) { return "altr" }
            return container.item(id)?.type ?? "?"
        }
        var parts: [String] = ["marques \(container.major)+\(container.compatible.joined(separator: "/"))", "iloc v\(container.ilocVersion)", "propriétés \(Set(container.propertyTypes).sorted().joined(separator: ","))"]
        let counts = Dictionary(grouping: container.items, by: \.type).mapValues(\.count).sorted { $0.key < $1.key }
        parts.append("items " + counts.map { "\($0.key)×\($0.value)" }.joined(separator: " "))
        for item in container.items where item.type == "mime" || item.type == "Exif" {
            let targets = container.references.filter { $0.type == "cdsc" && $0.from == item.id }.flatMap(\.to).map(role)
            parts.append("\(item.type == "mime" ? "XMP" : "Exif")→[\(targets.sorted().joined(separator: ","))]")
        }
        parts.append("altr \(container.altr.map(\.count))")
        return parts.joined(separator: " ; ")
    }

    func testRealCopies() throws {
        guard let dir = ProcessInfo.processInfo.environment["CULLING_HEIC_REAL"], dir.hasPrefix("/tmp/culling-023-real-") else {
            throw XCTSkip("Ignoré sans CULLING_HEIC_REAL=/tmp/culling-023-real-… (copies temporaires)")
        }
        let folder = URL(fileURLWithPath: dir, isDirectory: true)
        let logPath = ProcessInfo.processInfo.environment["CULLING_HEIC_REAL_LOG"] ?? "/tmp/culling-023-real.log"
        defer { try? log.joined(separator: "\n").appending("\n").write(toFile: logPath, atomically: true, encoding: .utf8) }
        let copies = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("copie-") && $0.pathExtension == "heic" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        XCTAssertFalse(copies.isEmpty)
        for (index, url) in copies.enumerated() {
            let label = "copie \(index + 1)"
            var data = try Data(contentsOf: url)
            let original = data
            note("== \(label) : \(data.count) octets")
            let container: HEICContainer
            do { container = try HEICContainer.parse(data) } catch let refusal as HEICNoteRefusal {
                note("\(label) : refusée à l'admission du conteneur — \(refusal.code) : \(refusal.detail)")
                continue
            }
            note("\(label) : \(inventory(container))")
            do {
                for item in container.items where item.type == "Exif" {
                    guard let payload = container.payload(of: item.id) else { throw HEICNoteRefusal(.exifForm, "item Exif illisible") }
                    _ = try HEICExifNote.slots(Array(payload))
                }
                let target = try HEICNoteWriter.xmpTarget(container)
                note("\(label) : admise, XMP de l'image principale \(target == nil ? "absent" : "présent"), note convenue \(try HEICNoteWriter.readAgreed(data))")
            } catch let refusal as HEICNoteRefusal {
                note("\(label) : refusée — \(refusal.code) : \(refusal.detail)")
                XCTAssertThrowsError(try HEICNoteWriter.apply(data, stars: 3))
                continue
            }
            let pixels = decoded(data, aux: false), gain = decoded(data, aux: true)
            XCTAssertNotNil(pixels, "\(label) : décodage")
            let baseline = stableTags(try exifTags(url))
            note("\(label) : carte de gain décodée \(gain.map { $0.isEmpty ? "absente" : "\($0.count) octets" } ?? "illisible"), \(baseline.count) balises ExifTool hors note")
            var paths: [String] = []
            for stars in [3, 5, nil, 2, nil] as [Int?] {
                let output = try HEICNoteWriter.apply(data, stars: stars)
                let failures = HEICNoteWriter.verify(before: data, output: output, stars: stars)
                XCTAssertEqual(failures, [], "\(label) \(String(describing: stars))")
                paths.append("\(output.path)")
                data = Data(output.data)
                try data.write(to: url)
                XCTAssertEqual(decoded(data, aux: false), pixels, "\(label) : pixels")
                XCTAssertEqual(decoded(data, aux: true), gain, "\(label) : carte de gain")
                let app = MetadataReader().readImage(at: url, fileExtension: "heic").rating
                XCTAssertEqual(app, stars.map { .stars($0) } ?? .absent, "\(label) : lecteur de l'application")
                let tags = try exifTags(url)
                let notes = noteTags(tags)
                if let stars { XCTAssertEqual(notes["XMP-xmp:Rating"], "\(stars)", "\(label) : ExifTool") } else { XCTAssertTrue(notes.isEmpty, "\(label) : \(notes)") }
                XCTAssertEqual(stableTags(tags), baseline, "\(label) : balises hors note")
                XCTAssertNil(tags["ExifTool:Warning"], "\(label) : \(tags["ExifTool:Warning"] ?? "")")
            }
            note("\(label) : 5 étapes validées, chemins \(paths.joined(separator: ",")), taille finale \(data.count) (initiale \(original.count))")
        }
    }

    /// Même chose par la voie de production : `RatingFileWrite.ecrire` (empreinte, sauvegarde hors dossier, remplacement,
    /// relectures, constats), puis restauration depuis la sauvegarde. Octets d'origine retrouvés à l'identique.
    func testRealCopiesThroughTheProductionPath() throws {
        guard let dir = ProcessInfo.processInfo.environment["CULLING_HEIC_REAL"], dir.hasPrefix("/tmp/culling-023-real-") else {
            throw XCTSkip("Ignoré sans CULLING_HEIC_REAL=/tmp/culling-023-real-… (copies temporaires)")
        }
        let folder = URL(fileURLWithPath: dir, isDirectory: true)
        let backups = URL(fileURLWithPath: "/tmp/culling-023-backups-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: backups) }
        let logPath = (ProcessInfo.processInfo.environment["CULLING_HEIC_REAL_LOG"] ?? "/tmp/culling-023-real.log") + ".production"
        defer { try? log.joined(separator: "\n").appending("\n").write(toFile: logPath, atomically: true, encoding: .utf8) }
        let copies = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("copie-") && $0.pathExtension == "heic" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        XCTAssertFalse(copies.isEmpty)
        for (index, url) in copies.enumerated() {
            let label = "copie \(index + 1)"
            let original = try Data(contentsOf: url)
            let pixels = decoded(original, aux: false), gain = decoded(original, aux: true)
            // Une écriture, puis restauration : les octets d'origine reviennent à l'identique.
            let unique = RatingFileWrite.ecrire(
                au: url, valeur: try XCTUnwrap(ValeurEcrite(etoiles: 3)), sauvegardeDans: backups,
                empreinte: try XCTUnwrap(RatingFileWrite.observer(url)), relecture: RatingFileWrite.relectureApplication
            )
            XCTAssertEqual(unique.etat.kind, .verified, "\(label) \(String(describing: unique.etat.failureReason))")
            XCTAssertNotEqual(try Data(contentsOf: url), original, label)
            let retour = RatingFileWrite.restaurer(au: url, sauvegarde: try XCTUnwrap(unique.sauvegarde), octetsAttendus: try Data(contentsOf: url))
            XCTAssertEqual(retour.kind, .local, label)
            XCTAssertEqual(try Data(contentsOf: url), original, "\(label) : octets d'origine retrouvés à l'identique")
            var etapes: [String] = []
            var derniere: BilanEcriture?
            for stars in [3, 5, nil, 4] as [Int?] {
                let bilan = RatingFileWrite.ecrire(
                    au: url, valeur: try XCTUnwrap(ValeurEcrite(etoiles: stars)), sauvegardeDans: backups,
                    empreinte: try XCTUnwrap(RatingFileWrite.observer(url)), relecture: RatingFileWrite.relectureApplication
                )
                XCTAssertEqual(bilan.etat.kind, .verified, "\(label) \(String(describing: stars)) \(String(describing: bilan.etat.failureReason))")
                XCTAssertEqual(bilan.preuve, PreuveFormat(format: .heic, acceptee: true), label)
                let apres = try Data(contentsOf: url)
                XCTAssertEqual(decoded(apres, aux: false), pixels, label)
                XCTAssertEqual(decoded(apres, aux: true), gain, label)
                XCTAssertEqual(MetadataReader().readImage(at: url, fileExtension: "heic").rating, stars.map { .stars($0) } ?? .absent, label)
                etapes.append(stars.map(String.init) ?? "effacée")
                derniere = bilan
            }
            let sauvegarde = try XCTUnwrap(derniere?.sauvegarde)
            let ecrits = try Data(contentsOf: url)
            let rendu = RatingFileWrite.restaurer(au: url, sauvegarde: sauvegarde, octetsAttendus: ecrits)
            XCTAssertEqual(rendu.kind, .local, label)
            XCTAssertEqual(MetadataReader().readImage(at: url, fileExtension: "heic").rating, .absent, "\(label) : état d'avant la dernière écriture")
            note("\(label) : production, étapes \(etapes.joined(separator: " → ")) vérifiées (pixels, carte de gain, lecteur), restauration d'une écriture unique : octets d'origine identiques ; restauration de la dernière : état d'avant")
        }
    }
}
