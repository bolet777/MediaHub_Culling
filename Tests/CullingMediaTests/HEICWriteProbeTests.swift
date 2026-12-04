import CullingCore
import CullingMedia
import CullingTestSupport
import CryptoKit
import CoreGraphics
import Foundation
import ImageIO
import XCTest

/// Trois voies bornées, prototype isolé : il n'écrit pas dans l'application.
/// Ignoré tant que `CULLING_HEIC_WRITE_PROBE` n'est pas `1`.
/// Chaque exécution crée son propre dossier temporaire et n'en supprime pas un déjà présent.
/// Pas de conversion SDR, pas de réencodage demandé, pas de sidecar.
final class HEICWriteProbeTests: XCTestCase {
    private var probeRoot = URL(fileURLWithPath: "/dev/null", isDirectory: true)
    private let exiftool = URL(fileURLWithPath: "/opt/homebrew/bin/exiftool")

    func testSyntheticClassesAndTheStudiedWritePath() throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["CULLING_HEIC_WRITE_PROBE"] == "1",
            "Ignorée sans CULLING_HEIC_WRITE_PROBE=1. Reproduction : CULLING_HEIC_WRITE_PROBE=1 swift test --filter HEICWriteProbeTests"
        )
        XCTAssertEqual(try Self.toolVersion(exiftool), "13.36")
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let constitution = try Data(contentsOf: root.appendingPathComponent(".specify/memory/constitution.md"))
        let entitlements = try Data(contentsOf: root.appendingPathComponent("Config/MediaHubCulling.entitlements"))
        probeRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-023-heic-probe-\(UUID().uuidString)", isDirectory: true)
        if FileManager.default.fileExists(atPath: probeRoot.path) {
            XCTFail("Le dossier d'essai existe déjà : \(probeRoot.path)")
            return
        }
        try FileManager.default.createDirectory(at: probeRoot, withIntermediateDirectories: false)

        var report: [String] = []
        report.append("Compte rendu T001–T007, HEIC synthétiques")
        report.append("Date d'exécution : 2026-12-04")
        report.append("Reproduction : CULLING_HEIC_WRITE_PROBE=1 swift test --filter HEICWriteProbeTests")
        report.append("Dossier créé pour cet essai : \(probeRoot.path)")
        report.append("Trois voies, d'après CGImageDestination.h et CGImageMetadata.h : balise-nulle (TagCreate avec kCFNull, puis fusion), retrait-remplacement (RemoveTagWithPath, puis remplacement du paquet), xmp-en-place (seul le paquet XMP, longueur gardée).")
        report.append("SetValueWithPath refuse kCFNull : le type doit être celui de la propriété XMP. Ni qualité de compression, ni kCGImageSourceDecodeToSDR.")
        report.append("ExifTool : \(exiftool.path) version \(try Self.toolVersion(exiftool)). Ni installé ni mis à jour.")
        report.append("Constitution SHA256 \(Self.hex(SHA256.hash(data: constitution)))")
        report.append("Entitlements SHA256 \(Self.hex(SHA256.hash(data: entitlements)))")
        report.append("Ces deux fichiers ne sont pas écrits par cet essai.")

        let simpleURL = probeRoot.appendingPathComponent("simple.heic")
        let simple = try fabricate(name: "simple", kind: .simple, to: simpleURL)
        let refusal = appRefusal(of: simpleURL)
        report.append("T001 application : RatingFileWrite.ecrire sur simple.heic rend \(refusal). Le HEIC reste refusé.")
        XCTAssertEqual(refusal, "failed:formatRefused")

        var specimens: [(String, Specimen)] = [("HEIC simple", simple)]
        specimens.append(("HDR ou carte de gain", try fabricate(name: "gain", kind: .gain, to: probeRoot.appendingPathComponent("gain.heic"))))
        specimens.append(("Au-delà de 8 bits", try fabricate(name: "profondeur", kind: .depth, to: probeRoot.appendingPathComponent("profondeur.heic"))))
        specimens.append(("Plusieurs images", try fabricate(name: "multi", kind: .multi, to: probeRoot.appendingPathComponent("multi.heic"))))
        specimens.append(("HEIF d'encodeur", try fabricate(name: "heif", kind: .heif, to: probeRoot.appendingPathComponent("essai.heif"))))

        for (title, specimen) in specimens {
            report.append("")
            report.append("## \(title)")
            guard specimen.produced, let url = specimen.url, let before = specimen.before,
                  let original = try? Data(contentsOf: url) else {
                report.append("Produite : non.")
                report.append("Verdict : refusée.")
                report.append("Limite : \(specimen.note)")
                continue
            }
            report.append("Produite : oui. \(specimen.note)")
            report.append("Avant : \(before.line)")
            for voie in Voie.allCases {
                let copy = probeRoot.appendingPathComponent("\(voie.rawValue)-\(url.deletingPathExtension().lastPathComponent).heic")
                try original.write(to: copy)
                report.append("### \(voie.rawValue)")
                report.append(contentsOf: judge(copy, before: inventory(copy) ?? before, voie: voie).lines)
            }
        }
        report.append("")
        report.append("Arrêt après T007. Aucune copie réelle. Aucune intégration.")
        let text = report.joined(separator: "\n") + "\n"
        try Data(text.utf8).write(to: probeRoot.appendingPathComponent("compte-rendu.txt"))
        print(text)
        let sidecars = try FileManager.default.contentsOfDirectory(at: probeRoot, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension.lowercased() == "xmp" }
        XCTAssertEqual(sidecars, [])
    }

    // MARK: - Fabrication

    private enum Kind { case simple, gain, depth, multi, heif }

    private struct Specimen {
        var produced: Bool
        var note: String
        var url: URL?
        var before: Inventory?
    }

    private func fabricate(name: String, kind: Kind, to url: URL) throws -> Specimen {
        switch kind {
        case .simple:
            guard let data = try baseImage(type: "public.heic", bits: 8, depth: nil, frames: 1, space: CGColorSpace.sRGB, auxiliary: false, orientation: 6) else {
                return Specimen(produced: false, note: "Encodeur public.heic absent ou finalisation refusée.", url: nil, before: nil)
            }
            try data.write(to: url)
            return Specimen(produced: true, note: "Une image sRGB, orientation 6, paquet XMP de fabrication.", url: url, before: inventory(url))
        case .gain:
            if let data = try baseImage(type: "public.heic", bits: 8, depth: nil, frames: 1, space: CGColorSpace.sRGB, auxiliary: true, orientation: 1) {
                try data.write(to: url)
                let facts = HEICIndicatorFixtures.inspect(url)
                if facts?.gainMap == .present {
                    return Specimen(produced: true, note: "AddAuxiliaryDataInfo HDRGainMap a été accepté. gainMap=present.", url: url, before: inventory(url))
                }
                try? FileManager.default.removeItem(at: url)
            }
            let hdr = try hdrAttempt(to: url)
            return hdr
        case .depth:
            for (bits, depth) in [(16, 16), (8, 10), (16, 10)] {
                try? FileManager.default.removeItem(at: url)
                guard let data = try baseImage(type: "public.heic", bits: bits, depth: depth, frames: 1, space: CGColorSpace.sRGB, auxiliary: false, orientation: 1) else { continue }
                try data.write(to: url)
                let announced = announcedDepth(url)
                let samples = inventory(url)?.sampleDepths ?? []
                if announced > 8 || samples.contains(where: { $0 > 8 }) {
                    return Specimen(produced: true, note: "Tentative bits=\(bits) propriété=\(depth). Annonce ImageIO \(announced). hvcC \(samples).", url: url, before: inventory(url))
                }
            }
            try? FileManager.default.removeItem(at: url)
            return Specimen(produced: false, note: "Trois tentatives bornées (16/16, 8/10, 16/10). Aucune n'annonce plus de 8 bits, ni dans la propriété ni dans hvcC.", url: nil, before: nil)
        case .multi:
            guard let data = try baseImage(type: "public.heic", bits: 8, depth: nil, frames: 2, space: CGColorSpace.sRGB, auxiliary: false, orientation: 1) else {
                return Specimen(produced: false, note: "Deux images : l'encodeur a refusé.", url: nil, before: nil)
            }
            try data.write(to: url)
            let count = imageCount(url)
            guard count > 1 else {
                return Specimen(produced: false, note: "L'encodeur a écrit un fichier, mais ImageIO n'y voit qu'une image (\(count)). Ce n'est pas la classe plusieurs images.", url: nil, before: nil)
            }
            return Specimen(produced: true, note: "Deux images distinctes, aplats 0,15 et 0,85. ImageIO en voit \(count).", url: url, before: inventory(url))
        case .heif:
            guard CGImageDestinationCreateWithData(NSMutableData(), "public.heif" as CFString, 1, nil) != nil else {
                return Specimen(produced: false, note: "CGImageDestination ne crée pas public.heif. Rien n'est téléchargé.", url: nil, before: nil)
            }
            guard let data = try baseImage(type: "public.heif", bits: 8, depth: nil, frames: 1, space: CGColorSpace.sRGB, auxiliary: false, orientation: 1) else {
                return Specimen(produced: false, note: "public.heif est annoncé par la destination, mais la finalisation échoue.", url: nil, before: nil)
            }
            try data.write(to: url)
            let type = HEICIndicatorFixtures.inspect(url)?.typeIdentifier ?? "absent"
            guard type == "public.heif" else {
                try? FileManager.default.removeItem(at: url)
                return Specimen(produced: false, note: "Le décodeur annonce \(type), pas public.heif. Un HEIC ne remplace pas cette classe.", url: nil, before: nil)
            }
            return Specimen(produced: true, note: "Le décodeur annonce public.heif.", url: url, before: inventory(url))
        }
    }

    private func hdrAttempt(to url: URL) throws -> Specimen {
        let attempts: [(String, CFString, Int, Bool)] = [
            ("pq-16", CGColorSpace.itur_2100_PQ, 16, false),
            ("hlg-16", CGColorSpace.itur_2100_HLG, 16, false),
            ("pq-float", CGColorSpace.itur_2100_PQ, 16, true),
        ]
        var notes: [String] = ["Carte de gain non relevée après AddAuxiliaryDataInfo."]
        for attempt in attempts {
            try? FileManager.default.removeItem(at: url)
            guard let data = try baseImage(type: "public.heic", bits: attempt.2, depth: nil, frames: 1, space: attempt.1, auxiliary: false, orientation: 1, float: attempt.3) else {
                notes.append("\(attempt.0) : bitmap ou encodeur refusé.")
                continue
            }
            try data.write(to: url)
            let facts = HEICIndicatorFixtures.inspect(url)
            notes.append("\(attempt.0) : depth=\(String(describing: facts?.depth)) gain=\(String(describing: facts?.gainMap))")
            if facts?.gainMap == .present {
                return Specimen(produced: true, note: notes.joined(separator: " "), url: url, before: inventory(url))
            }
        }
        try? FileManager.default.removeItem(at: url)
        return Specimen(produced: false, note: notes.joined(separator: " ") + " Aucune carte de gain. La classe n'est pas produite. Les tentatives s'arrêtent là.", url: nil, before: nil)
    }

    private func baseImage(
        type: String, bits: Int, depth: Int?, frames: Int, space: CFString, auxiliary: Bool, orientation: Int, float: Bool = false
    ) throws -> Data? {
        guard let metadata = CGImageMetadataCreateFromXMPData(xmpPacket() as CFData) else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, type as CFString, frames, nil) else { return nil }
        var options: [CFString: Any] = [kCGImagePropertyOrientation: orientation]
        if let depth { options[kCGImagePropertyDepth] = depth }
        let shades = frames == 2 ? [0.15, 0.85] : [0.25]
        for index in 0..<frames {
            guard let image = bitmap(bits: bits, spaceName: space, float: float, shade: shades[min(index, shades.count - 1)]) else { return nil }
            CGImageDestinationAddImageAndMetadata(destination, image, metadata, options as CFDictionary)
        }
        if auxiliary {
            let info: [CFString: Any] = [
                kCGImageAuxiliaryDataInfoData: Data(repeating: 7, count: 64) as CFData,
                kCGImageAuxiliaryDataInfoDataDescription: [
                    kCGImagePropertyWidth: 2, kCGImagePropertyHeight: 2, kCGImagePropertyBytesPerRow: 8,
                ] as CFDictionary,
            ]
            CGImageDestinationAddAuxiliaryDataInfo(destination, kCGImageAuxiliaryDataTypeHDRGainMap, info as CFDictionary)
        }
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    private func bitmap(bits: Int, spaceName: CFString, float: Bool, shade: Double = 0.25) -> CGImage? {
        guard let space = CGColorSpace(name: spaceName) else { return nil }
        var info = CGImageAlphaInfo.noneSkipLast.rawValue
        if float {
            info |= CGBitmapInfo.floatComponents.rawValue | CGBitmapInfo.byteOrder16Little.rawValue
        } else if bits > 8 {
            info |= CGBitmapInfo.byteOrder16Little.rawValue
        }
        guard let context = CGContext(
            data: nil, width: 32, height: 24, bitsPerComponent: bits, bytesPerRow: 0, space: space, bitmapInfo: info
        ) else { return nil }
        let level = CGFloat(shade)
        context.setFillColor(red: level, green: level * 0.4, blue: 1 - level, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 32, height: 24))
        return context.makeImage()
    }

    private func xmpPacket() -> Data {
        var packet = PeopleXMP.packet([
            PeopleXMP.keywords(["essai-mot"]),
            PeopleXMP.personInImage(["Thomas"]),
            PeopleXMP.mwg([PeopleRegion(name: "Camille")]),
        ])
        let description = Data("<dc:description><rdf:Alt><rdf:li xml:lang=\"x-default\">legende-fixe</rdf:li></rdf:Alt></dc:description>".utf8)
        if let close = packet.range(of: Data("</rdf:Description>".utf8)) {
            packet.insert(contentsOf: description, at: close.lowerBound)
        }
        if let open = packet.range(of: Data("<rdf:Description".utf8)) {
            packet.insert(contentsOf: Data(" xmlns:xmp=\"http://ns.adobe.com/xap/1.0/\"".utf8), at: open.upperBound)
        }
        if let end = packet.range(of: Data("<?xpacket end".utf8)) {
            packet.insert(contentsOf: Data(repeating: 0x20, count: 512), at: end.lowerBound)
        }
        return packet
    }

    private enum Voie: String, CaseIterable {
        case baliseNulle = "balise-nulle"
        case retraitRemplacement = "retrait-remplacement"
        case xmpEnPlace = "xmp-en-place"
    }

    private enum XMPEnPlace {
        static func apply(_ data: Data, rating: Int?) -> (data: Data?, refusal: String?) {
            let open = Data("<?xpacket begin".utf8)
            guard let start = data.range(of: open) else { return (nil, "aucun xpacket") }
            guard let end = data.range(of: Data("<?xpacket end=\"w\"?>".utf8), in: start.upperBound..<data.endIndex) else {
                return (nil, "fin de xpacket absente")
            }
            if data.range(of: open, in: end.upperBound..<data.endIndex) != nil { return (nil, "plusieurs paquets") }
            var packet = Data(data[start.lowerBound..<end.upperBound])
            guard edit(&packet, rating: rating), packet.count == end.upperBound - start.lowerBound else {
                return (nil, "marge de remplissage insuffisante ou balise ambiguë")
            }
            var out = data
            out.replaceSubrange(start.lowerBound..<end.upperBound, with: packet)
            return (out, nil)
        }

        private static func edit(_ packet: inout Data, rating: Int?) -> Bool {
            if packet.range(of: Data("xmp:Rating=\"".utf8)) != nil { return false }
            let openTag = Data("<xmp:Rating>".utf8)
            let closeTag = Data("</xmp:Rating>".utf8)
            guard let open = packet.range(of: openTag) else {
                guard let rating else { return true }
                let snippet = Data("<xmp:Rating>\(rating)</xmp:Rating>".utf8)
                guard consumePadding(&packet, count: snippet.count) else { return false }
                guard let description = packet.range(of: Data("</rdf:Description>".utf8)) else { return false }
                packet.insert(contentsOf: snippet, at: description.lowerBound)
                return true
            }
            guard packet.range(of: openTag, in: open.upperBound..<packet.endIndex) == nil,
                  let close = packet.range(of: closeTag, in: open.upperBound..<packet.endIndex) else { return false }
            if let rating {
                let text = Data("\(rating)".utf8)
                guard packet[open.upperBound..<close.lowerBound].count == text.count else { return false }
                packet.replaceSubrange(open.upperBound..<close.lowerBound, with: text)
                return true
            }
            let length = close.upperBound - open.lowerBound
            packet.removeSubrange(open.lowerBound..<close.upperBound)
            guard let end = packet.range(of: Data("<?xpacket end".utf8)) else { return false }
            packet.insert(contentsOf: Data(repeating: 0x20, count: length), at: end.lowerBound)
            return true
        }

        private static func consumePadding(_ packet: inout Data, count: Int) -> Bool {
            guard let end = packet.range(of: Data("<?xpacket end".utf8)) else { return false }
            var start = end.lowerBound
            while start > packet.startIndex && packet[start - 1] == 0x20 { start -= 1 }
            guard end.lowerBound - start >= count else { return false }
            packet.removeSubrange(start..<(start + count))
            return true
        }
    }

    // MARK: - Voie étudiée

    private struct Step {
        var name: String
        var wrote: Bool
        var detail: String
        var inventory: Inventory?
        var app: String
        var exif: String
        var pixelsMatch: Bool?
        var imageBytesMatch: Bool?
        var fileBytes: Int
    }

    private func judge(_ url: URL, before: Inventory, voie: Voie) -> (lines: [String], accepted: Bool) {
        var lines: [String] = []
        if !before.readable {
            lines.append("Inventaire incomplet avant écriture : \(before.gap). La voie est tentée, puis la classe est refusée.")
        }
        var current = before
        var accepted = true
        var reasons: [String] = []
        for (name, rating) in [("attribution-4", 4), ("remplacement-2", 2), ("effacement", nil as Int?)] {
            let step = writeRating(url, rating: rating, previous: current, voie: voie)
            lines.append("\(name) : \(step.detail)")
            lines.append("  lecteur application \(step.app) ; ExifTool \(step.exif)")
            lines.append("  payloads \(step.imageBytesMatch == true ? "identiques" : "différents ou non comparés") ; pixels décodés \(step.pixelsMatch == true ? "identiques, insuffisant" : "non retenus") ; taille \(step.fileBytes)")
            if let inventory = step.inventory { lines.append("  après : \(inventory.line)") }
            let expect = rating.map { "stars:\($0)" } ?? "absent"
            if step.app != expect || step.exif != expect || step.app != step.exif {
                accepted = false
                reasons.append("\(name) : lectures \(step.app) / \(step.exif), attendu \(expect)")
            }
            if step.app == "zero" || step.app == "rejected" || step.exif == "zero" || step.exif == "rejected" {
                accepted = false
                reasons.append("\(name) : valeur 0 ou rejet")
            }
            if step.imageBytesMatch != true {
                accepted = false
                reasons.append("\(name) : payloads compressés non identiques")
            }
            if let inventory = step.inventory {
                let gaps = preservationGaps(before: before, after: inventory, step: name)
                reasons.append(contentsOf: gaps)
                if !gaps.isEmpty { accepted = false }
            } else {
                accepted = false
                reasons.append("\(name) : inventaire absent")
            }
            if step.wrote, let inventory = step.inventory { current = inventory }
            if !step.wrote { break }
        }
        if !before.readable {
            accepted = false
            reasons.append("inventaire incomplet : \(before.gap)")
        }
        if !before.markers.contains("fichier=essai-mot,legende-fixe,Thomas,Camille")
            || !before.markers.contains("exiftool=essai-mot,legende-fixe,Thomas,Camille") {
            accepted = false
            reasons.append("marqueur non relevé avant écriture : \(before.markers)")
        }
        let sidecars = (try? FileManager.default.contentsOfDirectory(at: url.deletingLastPathComponent(), includingPropertiesForKeys: nil))?
            .filter { $0.pathExtension.lowercased() == "xmp" } ?? []
        if !sidecars.isEmpty {
            accepted = false
            reasons.append("sidecar créé")
        }
        lines.append(accepted ? "Verdict : acceptée par le contrat pour cette voie." : "Verdict : refusée pour cette voie.")
        if !reasons.isEmpty { lines.append("Limites : " + reasons.joined(separator: " | ")) }
        return (lines, accepted)
    }

    private func preservationGaps(before: Inventory, after: Inventory, step: String) -> [String] {
        var gaps: [String] = []
        if before.sampleDepths != after.sampleDepths || before.announcedDepth != after.announcedDepth {
            gaps.append("\(step) profondeur \(before.announcedDepth)/\(before.sampleDepths) → \(after.announcedDepth)/\(after.sampleDepths)")
        }
        if before.orientation != after.orientation || before.irot != after.irot {
            gaps.append("\(step) orientation")
        }
        if before.color != after.color {
            gaps.append("\(step) couleur")
        }
        if before.brands != after.brands {
            gaps.append("\(step) marques \(before.brands) → \(after.brands)")
        }
        if before.markers != after.markers {
            gaps.append("\(step) marqueurs XMP \(before.markers) → \(after.markers)")
        }
        if before.links != after.links {
            gaps.append("\(step) liens \(before.links) → \(after.links)")
        }
        if before.keywords != after.keywords {
            gaps.append("\(step) mots-clés lus \(before.keywords) → \(after.keywords)")
        }
        if before.people != after.people {
            gaps.append("\(step) personnes")
        }
        if before.otherMetadata != after.otherMetadata {
            gaps.append("\(step) métadonnées hors note. \(Self.metadataDiff(before.otherMetadata, after.otherMetadata))")
        }
        if !after.createdRatingFields.isEmpty {
            gaps.append("\(step) champs créés \(after.createdRatingFields)")
        }
        if !before.readable || !after.readable { gaps.append("\(step) inventaire incomplet") }
        return gaps
    }

    private func writeRating(_ url: URL, rating: Int?, previous: Inventory, voie: Voie) -> Step {
        precondition(url.path.contains("/culling-023-heic-probe-"))
        if voie == .xmpEnPlace {
            return writeXMPInPlace(url, rating: rating, previous: previous)
        }
        let destination = probeRoot.appendingPathComponent("ecriture-\(UUID().uuidString).heic")
        defer { try? FileManager.default.removeItem(at: destination) }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let type = CGImageSourceGetType(source),
              let dest = CGImageDestinationCreateWithURL(destination as CFURL, type, CGImageSourceGetCount(source), nil)
        else {
            return untouched(url, previous: previous, detail: "source illisible")
        }
        guard let metadata = ratingMetadata(source, rating: rating, voie: voie) else {
            return untouched(url, previous: previous, detail: "préparation métadonnée refusée pour \(voie.rawValue), note \(rating.map(String.init) ?? "absence")")
        }
        var options: [CFString: Any] = [kCGImageDestinationMetadata: metadata]
        if voie == .baliseNulle { options[kCGImageDestinationMergeMetadata] = true }
        var error: Unmanaged<CFError>?
        guard CGImageDestinationCopyImageSource(dest, source, options as CFDictionary, &error) else {
            let text = error.map { String(describing: $0.takeRetainedValue()) } ?? "sans erreur"
            return untouched(url, previous: previous, detail: "CopyImageSource refusé. \(text)")
        }
        guard let written = try? Data(contentsOf: destination) else {
            return untouched(url, previous: previous, detail: "fichier de sortie absent")
        }
        do { try written.write(to: url, options: .atomic) } catch {
            return untouched(url, previous: previous, detail: "écriture refusée \(error)")
        }
        return measured(url, previous: previous, detail: "\(voie.rawValue) a écrit \(written.count) octets.", fileBytes: written.count)
    }

    private func writeXMPInPlace(_ url: URL, rating: Int?, previous: Inventory) -> Step {
        guard let data = try? Data(contentsOf: url) else {
            return untouched(url, previous: previous, detail: "lecture impossible")
        }
        let edited = XMPEnPlace.apply(data, rating: rating)
        if let refusal = edited.refusal {
            return untouched(url, previous: previous, detail: "xmp-en-place refusé : \(refusal)")
        }
        guard let bytes = edited.data else {
            return untouched(url, previous: previous, detail: "xmp-en-place refusé : résultat vide")
        }
        do { try bytes.write(to: url, options: .atomic) } catch {
            return untouched(url, previous: previous, detail: "écriture refusée \(error)")
        }
        return measured(url, previous: previous, detail: "xmp-en-place, paquet de même longueur, fichier \(bytes.count) octets.", fileBytes: bytes.count)
    }

    private func untouched(_ url: URL, previous: Inventory, detail: String) -> Step {
        let still = inventory(url)
        let bytes = (try? Data(contentsOf: url))?.count ?? 0
        return Step(
            name: "", wrote: false, detail: detail + ". Fichier laissé tel quel.",
            inventory: still,
            app: RatingFileWrite.relectureApplication(url).code,
            exif: exifToken(url).code,
            pixelsMatch: still?.pixels == previous.pixels,
            imageBytesMatch: still?.imagePayloads == previous.imagePayloads && still?.imagePayloads.isEmpty == false,
            fileBytes: bytes
        )
    }

    private func measured(_ url: URL, previous: Inventory, detail: String, fileBytes: Int) -> Step {
        let after = inventory(url)
        return Step(
            name: "", wrote: true, detail: detail, inventory: after,
            app: RatingFileWrite.relectureApplication(url).code,
            exif: exifToken(url).code,
            pixelsMatch: pixelDigest(url) == previous.pixels,
            imageBytesMatch: after?.imagePayloads == previous.imagePayloads && after?.imagePayloads.isEmpty == false,
            fileBytes: fileBytes
        )
    }

    private func ratingMetadata(_ source: CGImageSource, rating: Int?, voie: Voie) -> CGMutableImageMetadata? {
        let metadata: CGMutableImageMetadata
        if let existing = CGImageSourceCopyMetadataAtIndex(source, 0, nil),
           let copy = CGImageMetadataCreateMutableCopy(existing) {
            metadata = copy
        } else {
            metadata = CGImageMetadataCreateMutable()
        }
        var error: Unmanaged<CFError>?
        CGImageMetadataRegisterNamespaceForPrefix(
            metadata, "http://ns.adobe.com/xap/1.0/" as CFString, "xmp" as CFString, &error
        )
        if let rating {
            guard CGImageMetadataSetValueWithPath(metadata, nil, "xmp:Rating" as CFString, "\(rating)" as CFString) else { return nil }
            return metadata
        }
        switch voie {
        case .baliseNulle:
            guard let tag = CGImageMetadataTagCreate(
                "http://ns.adobe.com/xap/1.0/" as CFString, "xmp" as CFString, "Rating" as CFString,
                .string, kCFNull
            ) else { return nil }
            guard CGImageMetadataSetTagWithPath(metadata, nil, "xmp:Rating" as CFString, tag) else { return nil }
        case .retraitRemplacement:
            guard CGImageMetadataRemoveTagWithPath(metadata, nil, "xmp:Rating" as CFString) else { return nil }
        case .xmpEnPlace:
            return nil
        }
        return metadata
    }

    // MARK: - Inventaire

    private struct Inventory {
        var readable: Bool
        var gap: String
        var line: String
        var imagePayloads: [String]
        var announcedDepth: String
        var sampleDepths: [Int]
        var orientation: String
        var irot: String
        var color: String
        var brands: String
        var links: String
        var markers: String
        var keywords: String
        var people: String
        var otherMetadata: String
        var createdRatingFields: String
        var pixels: String
    }

    private func inventory(_ url: URL) -> Inventory? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let container = ContainerInventory.parse(data)
        let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        let facts = source.map(TechnicalImageInspection.read)
        let depth = facts.map { String(describing: $0.depth) } ?? "absent"
        let orientation = facts.map { String(describing: $0.orientation) } ?? "absent"
        let gain = facts.map { String(describing: $0.gainMap) } ?? "absent"
        let count = source.map { CGImageSourceGetCount($0) } ?? -1
        let read = MetadataReader().readImageWithPeople(at: url, fileExtension: url.pathExtension)
        let keywords = read.keywords.keywords.map { "\($0.field.rawValue):\($0.value)" }.sorted().joined(separator: ",")
        let peopleNames = read.people?.people.map { "\($0.schema.rawValue):\($0.value)" }.sorted().joined(separator: ",") ?? ""
        let people = (peopleNames.isEmpty ? "aucune" : peopleNames) + (read.people?.mwgNamesUnsupported == true ? " app-mwg=non-exposé" : "")
        let exifOther = exifOtherMetadata(url)
        let color = [container.color, profileName(source)].filter { !$0.isEmpty }.joined(separator: " ")
        let brands = ContainerInventory.brands(data)
        let markers = markerText(data, exif: exifJSON(url))
        let readable = container.readable && !container.imagePayloads.isEmpty
        let line = "fichier \(data.count) octets ; marques \(brands) ; payloads \(container.imagePayloads.joined(separator: " | ")) ; images \(count) gain \(gain) ; \(container.relations) ; profondeur \(depth) hvcC \(container.sampleDepths) ; orientation \(orientation) irot \(container.irot) ; couleur \(color) ; marqueurs \(markers) ; personnes \(people)"
        return Inventory(
            readable: readable, gap: container.gap, line: line, imagePayloads: container.imagePayloads,
            announcedDepth: depth, sampleDepths: container.sampleDepths, orientation: orientation,
            irot: container.irot, color: color, brands: brands, links: "images=\(count) gain=\(gain) " + container.relations, markers: markers,
            keywords: keywords, people: people,
            otherMetadata: exifOther.digest, createdRatingFields: exifOther.created, pixels: pixelDigest(url)
        )
    }

    private func markerText(_ data: Data, exif: [String: Any]?) -> String {
        let wanted = ["essai-mot", "legende-fixe", "Thomas", "Camille"]
        let file = wanted.filter { data.range(of: Data($0.utf8)) != nil }
        let blob: String
        if let exif, let encoded = try? JSONSerialization.data(withJSONObject: exif), let text = String(data: encoded, encoding: .utf8) {
            blob = text
        } else {
            blob = ""
        }
        let tool = wanted.filter { blob.contains($0) }
        return "fichier=\(file.joined(separator: ",")) exiftool=\(tool.joined(separator: ","))"
    }

    private func announcedDepth(_ url: URL) -> Int {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return 0 }
        if case let .bits(value) = TechnicalImageInspection.read(source).depth { return value }
        return 0
    }

    private func imageCount(_ url: URL) -> Int {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return 0 }
        return CGImageSourceGetCount(source)
    }

    private func profileName(_ source: CGImageSource?) -> String {
        guard let source, let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else { return "" }
        let name = properties[kCGImagePropertyProfileName].map { "\($0)" } ?? ""
        let model = properties[kCGImagePropertyColorModel].map { "\($0)" } ?? ""
        return "profil=\(name) modèle=\(model)"
    }

    private func pixelDigest(_ url: URL) -> String {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCache: false] as CFDictionary),
              let data = image.dataProvider?.data as Data? else { return "absent" }
        return "\(image.bitsPerComponent) \(image.colorSpace?.name.map { $0 as String } ?? "") \(Self.hex(SHA256.hash(data: data)))"
    }

    private func appRefusal(of url: URL) -> String {
        guard let empreinte = RatingFileWrite.observer(url), let valeur = ValeurEcrite(etoiles: 4) else { return "observer-nil" }
        let bilan = RatingFileWrite.ecrire(
            au: url, valeur: valeur, sauvegardeDans: probeRoot, empreinte: empreinte,
            relecture: RatingFileWrite.relectureApplication
        )
        return "\(bilan.etat.kind.rawValue):\(bilan.etat.failureReason?.rawValue ?? "nil")"
    }

    private func exifToken(_ url: URL) -> ExternalRatingToken {
        guard url.path.contains("/culling-023-heic-probe-") else { return .unreadable }
        let object = exifJSON(url)
        guard let object else { return .unreadable }
        var xmp: String?
        var microsoft: String?
        var acdsee: String?
        var intrus = false
        for (key, value) in object {
            let low = key.lowercased()
            guard let name = low.split(separator: ":").last.map(String.init), name == "rating" || name == "ratingpercent" else { continue }
            let group = low.split(separator: ":").dropLast().joined(separator: ":")
            let text = value as? String ?? (value as? NSNumber)?.stringValue ?? ""
            if name == "ratingpercent" {
                if group.contains("microsoft") { microsoft = text } else { intrus = true }
                continue
            }
            if group.contains("xmp-xmp") || group.contains("xmp-xap") { xmp = text }
            else if group.contains("microsoft") { microsoft = text }
            else if group.contains("acdsee") { acdsee = text }
            else { intrus = true }
        }
        if intrus { return .contradictory }
        return ExternalRatingRules.token(xmp: xmp, microsoft: microsoft, acdsee: acdsee)
    }

    private func exifOtherMetadata(_ url: URL) -> (digest: String, created: String) {
        guard let object = exifJSON(url) else { return ("illisible", "") }
        var kept: [String] = []
        var created: [String] = []
        for key in object.keys.sorted() {
            let low = key.lowercased()
            let name = low.split(separator: ":").last.map(String.init) ?? low
            if name == "rating" || name == "ratingpercent" || low.contains("acdsee") {
                if !(low.contains("xmp-xmp") || low.contains("xmp-xap")) { created.append(key) }
            }
            if low.hasPrefix("file:") || low.hasPrefix("system:") || low.hasPrefix("exiftool:") { continue }
            if name == "rating" || name == "ratingpercent" { continue }
            kept.append("\(key)=\(object[key].map { "\($0)" } ?? "")")
        }
        return (kept.joined(separator: "\n"), created.joined(separator: ","))
    }

    private func exifJSON(_ url: URL) -> [String: Any]? {
        precondition(url.path.contains("/culling-023-heic-probe-"))
        let process = Process()
        process.executableURL = exiftool
        process.arguments = ["-j", "-G1", "-n", "-charset", "utf8", url.path]
        let output = Pipe()
        let error = Pipe()
        process.standardOutput = output
        process.standardError = error
        do { try process.run() } catch { return nil }
        let deadline = Date().addingTimeInterval(20)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if process.isRunning {
            process.terminate()
            return nil
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        guard process.terminationStatus == 0,
              let json = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        return json.first
    }

    private static func metadataDiff(_ before: String, _ after: String) -> String {
        let old = Set(before.split(separator: "\n", omittingEmptySubsequences: false).map(String.init))
        let new = Set(after.split(separator: "\n", omittingEmptySubsequences: false).map(String.init))
        let added = new.subtracting(old).sorted()
        let removed = old.subtracting(new).sorted()
        func clip(_ lines: [String]) -> String {
            let head = lines.prefix(8).joined(separator: " ; ")
            return lines.count > 8 ? head + " ; … +\(lines.count - 8)" : head
        }
        return "ajoutés [\(clip(added))] retirés [\(clip(removed))]"
    }

    private static func toolVersion(_ url: URL) throws -> String {
        let process = Process()
        process.executableURL = url
        process.arguments = ["-ver"]
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        let deadline = Date().addingTimeInterval(10)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning { process.terminate() }
        return String(data: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private static func hex(_ digest: SHA256.Digest) -> String { digest.map { String(format: "%02x", $0) }.joined() }
}

/// Lecture des items ISOBMFF utiles au contrat. Un échec laisse l'inventaire illisible.
private enum ContainerInventory {
    struct Result {
        var readable: Bool
        var gap: String
        var imagePayloads: [String]
        var sampleDepths: [Int]
        var irot: String
        var color: String
        var relations: String
    }

    static func parse(_ data: Data) -> Result {
        let top = boxes(in: data, range: 0..<data.count)
        guard let meta = top.first(where: { $0.type == "meta" }) else {
            return Result(readable: false, gap: "pas de boîte meta. boîtes \(top.map(\.type))", imagePayloads: [], sampleDepths: [], irot: "", color: "", relations: "")
        }
        let metaChildren = boxes(in: data, range: dropping(meta.payload, 4))
        guard let iloc = metaChildren.first(where: { $0.type == "iloc" }),
              let iinf = metaChildren.first(where: { $0.type == "iinf" }) else {
            return Result(readable: false, gap: "iloc ou iinf absent. meta \(metaChildren.map(\.type))", imagePayloads: [], sampleDepths: [], irot: "", color: "", relations: "")
        }
        guard let locations = itemLocations(data, box: iloc), let infos = itemInfos(data, box: iinf) else {
            return Result(readable: false, gap: "iloc ou iinf illisible", imagePayloads: [], sampleDepths: [], irot: "", color: "", relations: "")
        }
        let primary = metaChildren.first(where: { $0.type == "pitm" }).flatMap { primaryID(data, box: $0) }
        let references = metaChildren.first(where: { $0.type == "iref" }).map { itemReferences(data, box: $0) } ?? [:]
        let properties = propertySummary(data: data, metaChildren: metaChildren)
        var payloads: [String] = []
        var hashes: [Int: String] = [:]
        var unnamed = false
        let metadataTypes: Set<String> = ["Exif", "mime", "xml "]
        let secondaryIDs = infos.filter { ["hvc1", "hev1", "av01"].contains($0.type) && $0.id != primary }.map(\.id)
        let secondary = secondaryIDs.count == 1 ? secondaryIDs[0] : nil
        for info in infos.sorted(by: { $0.id < $1.id }) {
            guard let location = locations[info.id] else {
                return Result(readable: false, gap: "item \(info.id) sans iloc", imagePayloads: [], sampleDepths: [], irot: "", color: "", relations: "")
            }
            let bytes = extents(data, location: location)
            guard let bytes else {
                return Result(readable: false, gap: "étendues de l'item \(info.id) hors fichier ou vides", imagePayloads: [], sampleDepths: [], irot: "", color: "", relations: "")
            }
            let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
            hashes[info.id] = digest
            let role = roleOf(info: info, primary: primary, secondary: secondary, references: references, metadata: metadataTypes)
            if role == "rôle non nommé" { unnamed = true }
            if metadataTypes.contains(info.type) { continue }
            payloads.append("\(info.type) \(role) \(bytes.count) \(digest)")
        }
        if payloads.isEmpty {
            return Result(readable: false, gap: "aucune donnée d'image dans les items", imagePayloads: [], sampleDepths: [], irot: "", color: "", relations: "")
        }
        payloads.sort()
        let relation = linkText(references, hashes: hashes, secondaries: secondaryIDs.count)
        let readable = !unnamed && primary != nil
        return Result(
            readable: readable,
            gap: readable ? "" : "rôle ou image principale non nommé",
            imagePayloads: payloads, sampleDepths: properties.depths, irot: properties.irot,
            color: properties.color, relations: relation
        )
    }

    static func brands(_ data: Data) -> String {
        guard let ftyp = boxes(in: data, range: 0..<data.count).first(where: { $0.type == "ftyp" }) else { return "ftyp absent" }
        let payload = ftyp.payload
        guard payload.count >= 8 else { return "ftyp court" }
        let major = fourcc(data, payload.lowerBound)
        var compatible: [String] = []
        var cursor = payload.lowerBound + 8
        while cursor + 4 <= payload.upperBound {
            compatible.append(fourcc(data, cursor))
            cursor += 4
        }
        return "majeure=\(major) compatibles=\(compatible.joined(separator: ","))"
    }

    private static func linkText(_ references: [String: [(Int, Int)]], hashes: [Int: String], secondaries: Int) -> String {
        func targets(_ type: String) -> String {
            let values = references[type, default: []].map { hashes[$0.1] ?? "cible-inconnue" }.sorted()
            return values.isEmpty ? "aucune" : values.joined(separator: ",")
        }
        return "cdsc=\(targets("cdsc")) auxl=\(targets("auxl")) secondaires=\(secondaries)"
    }

    private struct ItemInfo { var id: Int; var type: String }
    private struct Location { var method: Int; var base: Int; var extents: [(offset: Int, length: Int)] }

    private static func roleOf(info: ItemInfo, primary: Int?, secondary: Int?, references: [String: [(Int, Int)]], metadata: Set<String>) -> String {
        if metadata.contains(info.type) { return "métadonnée" }
        if info.id == primary { return info.type == "grid" ? "grille principale" : "image principale" }
        if info.id == secondary { return "image secondaire" }
        if references["dimg", default: []].contains(where: { $0.1 == info.id }) { return "tuile" }
        if references["auxl", default: []].contains(where: { $0.1 == info.id }) { return "auxiliaire" }
        if references["thmb", default: []].contains(where: { $0.1 == info.id }) { return "vignette" }
        return "rôle non nommé"
    }

    private static func extents(_ data: Data, location: Location) -> Data? {
        var out = Data()
        for extent in location.extents {
            let start: Int
            if location.method == 0 { start = location.base + extent.offset }
            else if location.method == 1 {
                guard let idat = boxes(in: data, range: 0..<data.count).first(where: { $0.type == "idat" }) else { return nil }
                start = idat.payload.lowerBound + location.base + extent.offset
            } else { return nil }
            let end = start + extent.length
            guard extent.length > 0, start >= 0, end <= data.count else { return nil }
            out.append(data[start..<end])
        }
        return out.isEmpty ? nil : out
    }

    private struct Box { var type: String; var payload: Range<Int> }

    private static func dropping(_ range: Range<Int>, _ count: Int) -> Range<Int> {
        let start = min(range.upperBound, range.lowerBound + count)
        return start..<range.upperBound
    }

    private static func boxes(in data: Data, range: Range<Int>) -> [Box] {
        var out: [Box] = []
        var cursor = range.lowerBound
        while cursor + 8 <= range.upperBound {
            let size32 = int(data, cursor, 4)
            let type = fourcc(data, cursor + 4)
            var header = 8
            var size = size32
            if size32 == 1 {
                guard cursor + 16 <= range.upperBound else { break }
                size = int(data, cursor + 8, 8)
                header = 16
            } else if size32 == 0 {
                size = range.upperBound - cursor
            }
            guard size >= header, cursor + size <= range.upperBound else { break }
            out.append(Box(type: type, payload: (cursor + header)..<(cursor + size)))
            cursor += size
        }
        return out
    }

    private static func itemLocations(_ data: Data, box: Box) -> [Int: Location]? {
        let bytes = data[box.payload]
        guard bytes.count >= 6 else { return nil }
        let version = Int(bytes[bytes.startIndex])
        let sizes = Int(bytes[bytes.startIndex + 4])
        let offsetSize = sizes >> 4
        let lengthSize = sizes & 0x0F
        let baseSize = Int(bytes[bytes.startIndex + 5]) >> 4
        let indexSize = version == 0 ? 0 : Int(bytes[bytes.startIndex + 5]) & 0x0F
        var cursor = bytes.startIndex + 6
        let countWidth = version < 2 ? 2 : 4
        guard let count = take(&cursor, bytes, countWidth) else { return nil }
        var out: [Int: Location] = [:]
        for _ in 0..<count {
            let idWidth = version < 2 ? 2 : 4
            guard let id = take(&cursor, bytes, idWidth) else { return nil }
            var method = 0
            if version == 1 || version == 2 {
                guard let word = take(&cursor, bytes, 2) else { return nil }
                method = word & 0x0F
            }
            guard take(&cursor, bytes, 2) != nil, let base = take(&cursor, bytes, baseSize), let extents = take(&cursor, bytes, 2) else { return nil }
            var parts: [(Int, Int)] = []
            for _ in 0..<extents {
                if indexSize > 0, take(&cursor, bytes, indexSize) == nil { return nil }
                guard let offset = take(&cursor, bytes, offsetSize), let length = take(&cursor, bytes, lengthSize) else { return nil }
                parts.append((offset, length))
            }
            out[id] = Location(method: method, base: base, extents: parts)
        }
        return out
    }

    private static func itemInfos(_ data: Data, box: Box) -> [ItemInfo]? {
        let payload = box.payload
        guard payload.count >= 6 else { return nil }
        let version = Int(data[payload.lowerBound])
        var cursor = payload.lowerBound + 4
        let count = version == 0 ? int(data, cursor, 2) : int(data, cursor, 4)
        cursor += version == 0 ? 2 : 4
        let children = boxes(in: data, range: cursor..<payload.upperBound)
        guard children.count == count else { return nil }
        return children.map { child in
            let version = child.payload.count >= 1 ? Int(data[child.payload.lowerBound]) : 0
            if version >= 2, child.payload.count >= 8 {
                let id = int(data, child.payload.lowerBound + 4, 2)
                let type = fourcc(data, child.payload.lowerBound + 8)
                return ItemInfo(id: id, type: type)
            }
            return ItemInfo(id: -1, type: child.type)
        }
    }

    private static func primaryID(_ data: Data, box: Box) -> Int? {
        guard box.payload.count >= 6 else { return nil }
        let version = Int(data[box.payload.lowerBound])
        let width = version == 0 ? 2 : 4
        guard box.payload.count >= 4 + width else { return nil }
        return int(data, box.payload.lowerBound + 4, width)
    }

    private static func itemReferences(_ data: Data, box: Box) -> [String: [(Int, Int)]] {
        let version = box.payload.count >= 1 ? Int(data[box.payload.lowerBound]) : 0
        let children = boxes(in: data, range: dropping(box.payload, 4))
        let idWidth = version == 0 ? 2 : 4
        var out: [String: [(Int, Int)]] = [:]
        for child in children {
            var cursor = child.payload.lowerBound
            guard let from = take(&cursor, data, idWidth), let count = take(&cursor, data, 2) else { continue }
            for _ in 0..<count {
                guard let to = take(&cursor, data, idWidth) else { break }
                out[child.type, default: []].append((from, to))
            }
        }
        return out
    }

    private struct Properties { var depths: [Int]; var irot: String; var color: String }

    private static func propertySummary(data: Data, metaChildren: [Box]) -> Properties {
        guard let iprp = metaChildren.first(where: { $0.type == "iprp" }) else {
            return Properties(depths: [], irot: "iprp absent", color: "iprp absent")
        }
        let children = boxes(in: data, range: iprp.payload)
        guard let ipco = children.first(where: { $0.type == "ipco" }) else {
            return Properties(depths: [], irot: "ipco absent", color: "ipco absent")
        }
        let props = boxes(in: data, range: ipco.payload)
        var depths: [Int] = []
        var rotations: [String] = []
        var colors: [String] = []
        for prop in props {
            if prop.type == "hvcC", let depth = hevcDepth(data, range: prop.payload) { depths.append(depth) }
            if prop.type == "irot", prop.payload.count >= 1 {
                rotations.append(String(Int(data[prop.payload.lowerBound]) & 0x03))
            }
            if prop.type == "colr" { colors.append(colorText(data, range: prop.payload)) }
        }
        return Properties(
            depths: depths, irot: rotations.isEmpty ? "absent" : rotations.joined(separator: ","),
            color: colors.isEmpty ? "colr absent" : colors.joined(separator: ",")
        )
    }

    private static func hevcDepth(_ data: Data, range: Range<Int>) -> Int? {
        guard range.count > 17, data[range.lowerBound] == 1 else { return nil }
        return Int(data[range.lowerBound + 17] & 0x07) + 8
    }

    private static func colorText(_ data: Data, range: Range<Int>) -> String {
        guard range.count >= 4 else { return "colr court" }
        let kind = fourcc(data, range.lowerBound)
        if kind == "nclx", range.count >= 11 {
            let primaries = int(data, range.lowerBound + 4, 2)
            let transfer = int(data, range.lowerBound + 6, 2)
            let matrix = int(data, range.lowerBound + 8, 2)
            return "nclx \(primaries)/\(transfer)/\(matrix)"
        }
        let hash = SHA256.hash(data: data[range])
        return "\(kind) \(hash.map { String(format: "%02x", $0) }.joined().prefix(12))"
    }

    private static func take(_ cursor: inout Data.Index, _ data: Data, _ width: Int) -> Int? {
        guard width >= 0, cursor + width <= data.endIndex else { return nil }
        if width == 0 { return 0 }
        let value = int(data, cursor, width)
        cursor += width
        return value
    }

    private static func int(_ data: Data, _ start: Int, _ width: Int) -> Int {
        var value = 0
        for offset in 0..<width { value = (value << 8) | Int(data[start + offset]) }
        return value
    }

    private static func fourcc(_ data: Data, _ start: Int) -> String {
        let bytes = [data[start], data[start + 1], data[start + 2], data[start + 3]]
        if bytes.allSatisfy({ $0 >= 32 && $0 < 127 }) { return String(bytes: bytes, encoding: .utf8) ?? "?" }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }
}
