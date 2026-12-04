import CullingCore
import CullingMedia
import CullingTestSupport
import CryptoKit
import CoreGraphics
import Foundation
import ImageIO
import XCTest

/// Une seule voie, prototype isolé : il n'écrit pas dans l'application.
/// `item-xmp` : reconnaître l'item XMP unique du conteneur (boîtes `iinf`, `iloc`) et n'éditer que ses octets,
/// longueur conservée par la marge d'espaces qui suit la fin du paquet. Fichier refusé si l'item n'est pas
/// unique, si sa forme n'est pas comprise ou si la marge ne suffit pas. Pas de réécriture de `iloc`,
/// pas de `CGImageDestinationCopyImageSource`, pas de réencodage, pas de conversion SDR, pas de sidecar.
/// Les voies `balise-nulle`, `retrait-remplacement` et `xmp-en-place` du premier passage sont dans l'historique git
/// (5f670ac) et dans `specs/023-heic-file-rating/verification.md`.
/// Ignoré tant que `CULLING_HEIC_WRITE_PROBE` n'est pas `1`.
/// Chaque exécution crée son propre dossier temporaire et n'en supprime pas un déjà présent.
final class HEICWriteProbeTests: XCTestCase {
    private var probeRoot = URL(fileURLWithPath: "/dev/null", isDirectory: true)
    private let exiftool = URL(fileURLWithPath: "/opt/homebrew/bin/exiftool")
    /// Note déjà portée par les spécimens fabriqués. Les fichiers sans note ont été refusés au passage précédent.
    private let startRating = 3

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
        report.append("Compte rendu, HEIC synthétiques portant déjà la note \(startRating)")
        report.append("Date d'exécution : 2026-12-04")
        report.append("Reproduction : CULLING_HEIC_WRITE_PROBE=1 swift test --filter HEICWriteProbeTests")
        report.append("Dossier créé pour cet essai : \(probeRoot.path)")
        report.append("Une seule voie : item-xmp. Reconnaître l'item XMP unique (infe mime application/rdf+xml, iloc méthode 0, une étendue), n'éditer que ses octets, longueur conservée par la marge d'espaces après </x:xmpmeta>. Refus si l'item n'est pas unique, si sa forme n'est pas comprise ou si la marge ne suffit pas. Pas de réécriture iloc, pas de CopyImageSource, pas de réencodage, pas de conversion SDR, pas de sidecar.")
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
        specimens.append(("Au-delà de 8 bits", try fabricate(name: "profondeur", kind: .depth, to: probeRoot.appendingPathComponent("profondeur.heic"))))
        specimens.append(("Plusieurs images", try fabricate(name: "multi", kind: .multi, to: probeRoot.appendingPathComponent("multi.heic"))))
        report.append("")
        report.append("## HDR ou carte de gain, HEIF d'encodeur")
        report.append("Non rejouées. Ces deux classes n'ont pas été produites au passage précédent. Elles restent non validées.")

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

    private enum Kind { case simple, depth, multi }

    private struct Specimen {
        var produced: Bool
        var note: String
        var url: URL?
        var before: Inventory?
    }

    private func fabricate(name: String, kind: Kind, to url: URL) throws -> Specimen {
        switch kind {
        case .simple:
            guard let data = try baseImage(type: "public.heic", bits: 8, depth: nil, frames: 1, space: CGColorSpace.sRGB, auxiliary: false, orientation: 6, rating: startRating) else {
                return Specimen(produced: false, note: "Encodeur public.heic absent ou finalisation refusée.", url: nil, before: nil)
            }
            try data.write(to: url)
            return Specimen(produced: true, note: "Une image sRGB, orientation 6, note de départ \(startRating).", url: url, before: inventory(url))
        case .depth:
            for (bits, depth) in [(16, 16), (8, 10), (16, 10)] {
                try? FileManager.default.removeItem(at: url)
                guard let data = try baseImage(type: "public.heic", bits: bits, depth: depth, frames: 1, space: CGColorSpace.sRGB, auxiliary: false, orientation: 1, rating: startRating) else { continue }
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
            guard let data = try baseImage(type: "public.heic", bits: 8, depth: nil, frames: 2, space: CGColorSpace.sRGB, auxiliary: false, orientation: 1, rating: startRating) else {
                return Specimen(produced: false, note: "Deux images : l'encodeur a refusé.", url: nil, before: nil)
            }
            try data.write(to: url)
            let count = imageCount(url)
            guard count > 1 else {
                return Specimen(produced: false, note: "L'encodeur a écrit un fichier, mais ImageIO n'y voit qu'une image (\(count)). Ce n'est pas la classe plusieurs images.", url: nil, before: nil)
            }
            return Specimen(produced: true, note: "Deux images distinctes, aplats 0,15 et 0,85, note de départ \(startRating) dans chaque XMP. ImageIO en voit \(count).", url: url, before: inventory(url))
        }
    }

    private func baseImage(
        type: String, bits: Int, depth: Int?, frames: Int, space: CFString, auxiliary: Bool, orientation: Int, rating: Int?, float: Bool = false
    ) throws -> Data? {
        guard let metadata = CGImageMetadataCreateFromXMPData(xmpPacket(rating: rating) as CFData) else { return nil }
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

    private func xmpPacket(rating: Int?) -> Data {
        var packet = PeopleXMP.packet([
            PeopleXMP.keywords(["essai-mot"]),
            PeopleXMP.personInImage(["Thomas"]),
            PeopleXMP.mwg([PeopleRegion(name: "Camille")]),
        ])
        let description = Data("<dc:description><rdf:Alt><rdf:li xml:lang=\"x-default\">legende-fixe</rdf:li></rdf:Alt></dc:description>".utf8)
        if let close = packet.range(of: Data("</rdf:Description>".utf8)) {
            packet.insert(contentsOf: description, at: close.lowerBound)
            if let rating {
                packet.insert(contentsOf: Data("<xmp:Rating>\(rating)</xmp:Rating>".utf8), at: close.lowerBound)
            }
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
        case itemXMP = "item-xmp"
    }

    /// Édition de l'item XMP unique. Le seul octet modifié hors de la note est la marge d'espaces
    /// qui suit `</x:xmpmeta>` : elle se réduit quand la note est posée, elle grandit quand elle est effacée.
    private enum ItemXMPEdit {
        static let namespaceDeclaration = " xmlns:xmp=\"http://ns.adobe.com/xap/1.0/\""

        static func apply(_ data: Data, rating: Int?) -> (data: Data?, range: Range<Int>?, refusal: String?) {
            let located = ContainerInventory.xmpItem(data)
            guard let range = located.range else { return (nil, nil, located.refusal ?? "item XMP non localisé") }
            func refuse(_ reason: String) -> (data: Data?, range: Range<Int>?, refusal: String?) { (nil, range, reason) }
            if let rating, !(1...5).contains(rating) { return refuse("note hors de 1 à 5") }

            var item = Data(data[range])
            let endTag = Data("</x:xmpmeta>".utf8)
            guard item.starts(with: Data("<x:xmpmeta".utf8)) else { return refuse("l'item ne commence pas par <x:xmpmeta") }
            guard count(endTag, in: item) == 1, let close = item.range(of: endTag) else { return refuse("fin de paquet absente ou multiple") }
            guard item[close.upperBound...].allSatisfy({ [0x20, 0x0A, 0x0D, 0x09].contains($0) }) else {
                return refuse("octets autres que des espaces après </x:xmpmeta>")
            }
            var margin = 0
            while close.upperBound + margin < item.count, item[close.upperBound + margin] == 0x20 { margin += 1 }

            let descriptionOpen = Data("<rdf:Description".utf8)
            let descriptionClose = Data("</rdf:Description>".utf8)
            guard count(descriptionOpen, in: item) == 1, count(descriptionClose, in: item) == 1,
                  let open = item.range(of: descriptionOpen), let closeDescription = item.range(of: descriptionClose),
                  open.lowerBound < closeDescription.lowerBound, closeDescription.upperBound <= close.lowerBound else {
                return refuse("un seul rdf:Description attendu")
            }
            let declared = count(Data("xmlns:xmp=".utf8), in: item)
            if declared > 1 || (declared == 1 && count(Data(namespaceDeclaration.utf8), in: item) != 1) {
                return refuse("préfixe xmp déclaré de façon non comprise")
            }

            let openTag = Data("<xmp:Rating>".utf8)
            let closeTag = Data("</xmp:Rating>".utf8)
            var current: Range<Int>?
            if count(Data("Rating".utf8), in: item) != 0 {
                guard count(Data("Rating".utf8), in: item) == 2, count(openTag, in: item) == 1, count(closeTag, in: item) == 1,
                      let o = item.range(of: openTag), let c = item.range(of: closeTag),
                      o.upperBound + 1 == c.lowerBound, (0x30...0x35).contains(item[o.upperBound]),
                      c.upperBound <= closeDescription.lowerBound else {
                    return refuse("note présente sous une forme non comprise")
                }
                current = o.lowerBound..<c.upperBound
            }

            switch (current, rating) {
            case (nil, nil):
                break
            case let (element?, rating?):
                item[element.lowerBound + openTag.count] = UInt8(0x30 + rating)
            case let (element?, nil):
                item.removeSubrange(element)
                item.insert(contentsOf: Data(repeating: 0x20, count: element.count), at: close.upperBound - element.count)
            case let (nil, rating?):
                let snippet = Data("<xmp:Rating>\(rating)</xmp:Rating>".utf8)
                let declaration = declared == 0 ? Data(namespaceDeclaration.utf8) : Data()
                let needed = snippet.count + declaration.count
                guard margin >= needed else {
                    return refuse("marge insuffisante : \(margin) octet(s) d'espaces après </x:xmpmeta>, \(needed) requis. Pas de réécriture de iloc")
                }
                item.removeSubrange(close.upperBound..<(close.upperBound + needed))
                item.insert(contentsOf: snippet, at: closeDescription.lowerBound)
                if !declaration.isEmpty { item.insert(contentsOf: declaration, at: open.upperBound) }
            }
            guard item.count == range.count else { return refuse("longueur de l'item modifiée") }
            var out = data
            out.replaceSubrange(range, with: item)
            return (out, range, nil)
        }

        private static func count(_ needle: Data, in haystack: Data) -> Int {
            var found = 0
            var from = haystack.startIndex
            while let hit = haystack.range(of: needle, in: from..<haystack.endIndex) {
                found += 1
                from = hit.upperBound
            }
            return found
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
        var specialReasons: [String] = []
        var specialRan = false
        let startToken = "stars:\(startRating)"
        let startApp = RatingFileWrite.relectureApplication(url).code
        let startExif = exifToken(url).code
        lines.append("départ : lecteur application \(startApp) ; ExifTool \(startExif), attendu \(startToken)")
        if startApp != startToken || startExif != startToken {
            accepted = false
            reasons.append("départ : lectures \(startApp) / \(startExif), attendu \(startToken)")
        }
        let steps: [(String, Int?)] = [("remplacement-2", 2), ("effacement", nil), ("cas-particulier-repose-4-dans-la-marge-de-l'effacement", 4)]
        for (index, (name, rating)) in steps.enumerated() {
            let special = index == 2
            if special, !accepted { break }
            if special { specialRan = true }
            let step = writeRating(url, rating: rating, previous: current, voie: voie)
            lines.append("\(name) : \(step.detail)")
            lines.append("  lecteur application \(step.app) ; ExifTool \(step.exif)")
            lines.append("  payloads \(step.imageBytesMatch == true ? "identiques" : "différents ou non comparés") ; pixels décodés \(step.pixelsMatch == true ? "identiques, insuffisant" : "non retenus") ; taille \(step.fileBytes)")
            if let inventory = step.inventory { lines.append("  après : \(inventory.line)") }
            let expect = rating.map { "stars:\($0)" } ?? "absent"
            func fail(_ text: String) {
                if special { specialReasons.append(text) } else { accepted = false; reasons.append(text) }
            }
            if step.app != expect || step.exif != expect || step.app != step.exif {
                fail("\(name) : lectures \(step.app) / \(step.exif), attendu \(expect)")
            }
            if step.app == "zero" || step.app == "rejected" || step.exif == "zero" || step.exif == "rejected" {
                fail("\(name) : valeur 0 ou rejet")
            }
            if step.imageBytesMatch != true {
                fail("\(name) : payloads compressés non identiques")
            }
            if let inventory = step.inventory {
                for gap in preservationGaps(before: before, after: inventory, step: name) { fail(gap) }
            } else {
                fail("\(name) : inventaire absent")
            }
            if !step.wrote { fail("\(name) : écriture refusée par la voie") }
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
        lines.append(accepted
            ? "Verdict spécimen avec note de départ : remplacement et effacement conformes aux deux lecteurs et aux contrôles de préservation. Ce n'est pas l'acceptation d'une classe : la pose sans marge n'est pas obtenue."
            : "Verdict spécimen avec note de départ : non conforme.")
        if !reasons.isEmpty { lines.append("Limites : " + reasons.joined(separator: " | ")) }
        if !specialRan {
            lines.append("Cas particulier : non exécuté, le remplacement ou l'effacement n'a pas abouti.")
        } else if specialReasons.isEmpty {
            lines.append("Cas particulier : pose 4 conforme dans la marge libérée par l'effacement (octets rendus en espaces après </x:xmpmeta>). Ne se généralise pas aux fichiers sans marge.")
        } else {
            lines.append("Cas particulier : non conforme. " + specialReasons.joined(separator: " | "))
        }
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
        if before.xmpCore != after.xmpCore {
            gaps.append("\(step) XMP hors note \(before.xmpCore) → \(after.xmpCore)")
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
        guard let data = try? Data(contentsOf: url) else {
            return untouched(url, previous: previous, detail: "lecture impossible")
        }
        let edited = ItemXMPEdit.apply(data, rating: rating)
        if let refusal = edited.refusal {
            return untouched(url, previous: previous, detail: "\(voie.rawValue) refusé : \(refusal)")
        }
        guard let bytes = edited.data, let range = edited.range else {
            return untouched(url, previous: previous, detail: "\(voie.rawValue) refusé : résultat vide")
        }
        let head = 0..<range.lowerBound
        let tail = range.upperBound..<data.count
        guard bytes.count == data.count, Data(bytes[head]) == Data(data[head]), Data(bytes[tail]) == Data(data[tail]) else {
            return untouched(url, previous: previous, detail: "\(voie.rawValue) refusé : octets hors de l'item XMP ou longueur modifiés")
        }
        do { try bytes.write(to: url, options: .atomic) } catch {
            return untouched(url, previous: previous, detail: "écriture refusée \(error)")
        }
        return measured(
            url, previous: previous,
            detail: "\(voie.rawValue) : item XMP aux octets \(range.lowerBound)..<\(range.upperBound) (\(range.count) octets), longueur du fichier conservée (\(bytes.count)), \(data.count - range.count) octets hors item identiques.",
            fileBytes: bytes.count
        )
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
        var xmpCore: String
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
        let line = "fichier \(data.count) octets ; marques \(brands) ; payloads \(container.imagePayloads.joined(separator: " | ")) ; images \(count) gain \(gain) ; \(container.relations) ; profondeur \(depth) hvcC \(container.sampleDepths) ; orientation \(orientation) irot \(container.irot) ; couleur \(color) ; marqueurs \(markers) ; xmp-hors-note \(xmpCore(data)) ; personnes \(people)"
        return Inventory(
            readable: readable, gap: container.gap, line: line, imagePayloads: container.imagePayloads,
            announcedDepth: depth, sampleDepths: container.sampleDepths, orientation: orientation,
            irot: container.irot, color: color, brands: brands, links: "images=\(count) gain=\(gain) " + container.relations, markers: markers,
            keywords: keywords, people: people,
            otherMetadata: exifOther.digest, createdRatingFields: exifOther.created, pixels: pixelDigest(url),
            xmpCore: xmpCore(data)
        )
    }

    /// Empreinte du paquet XMP sans la note, sans la déclaration `xmlns:xmp` et sans la mise en forme.
    private func xmpCore(_ data: Data) -> String {
        guard let range = ContainerInventory.xmpItem(data).range, var text = String(data: data[range], encoding: .utf8) else {
            return "item-xmp-non-localisé"
        }
        text = text.replacingOccurrences(of: "<xmp:Rating>[0-5]</xmp:Rating>", with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: " xmlns:xmp=\"http://ns.adobe.com/xap/1.0/\"", with: "")
        text = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return "\(text.utf8.count) octets \(Self.hex(SHA256.hash(data: Data(text.utf8))))"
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

    fileprivate struct Box { var type: String; var payload: Range<Int> }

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

extension ContainerInventory {
    /// L'item XMP unique, ou la raison pour laquelle il n'y en a pas. Lecture seule.
    static func xmpItem(_ data: Data) -> (range: Range<Int>?, refusal: String?) {
        let top = boxes(in: data, range: 0..<data.count)
        guard top.filter({ $0.type == "meta" }).count == 1, let meta = top.first(where: { $0.type == "meta" }) else {
            return (nil, "boîte meta absente ou multiple")
        }
        let children = boxes(in: data, range: dropping(meta.payload, 4))
        guard let iinf = children.first(where: { $0.type == "iinf" }), let iloc = children.first(where: { $0.type == "iloc" }),
              let entries = itemEntries(data, box: iinf), let locations = itemLocations(data, box: iloc) else {
            return (nil, "iinf ou iloc illisible")
        }
        if entries.contains(where: { $0.type == "xml " }) { return (nil, "item xml présent, forme non comprise") }
        let mimes = entries.filter { $0.type == "mime" }
        let xmp = mimes.filter { $0.contentType == "application/rdf+xml" }
        if mimes.count != xmp.count { return (nil, "item mime d'un autre type que application/rdf+xml") }
        guard xmp.count == 1, let item = xmp.first else {
            return (nil, xmp.isEmpty ? "aucun item XMP" : "\(xmp.count) items XMP : l'item n'est pas unique")
        }
        guard let location = locations[item.id], location.method == 0, location.extents.count == 1, let extent = location.extents.first else {
            return (nil, "emplacement de l'item \(item.id) non compris (méthode 0 et une seule étendue attendues)")
        }
        let start = location.base + extent.offset
        let end = start + extent.length
        guard extent.length > 0, start >= 0, end <= data.count else { return (nil, "étendue de l'item \(item.id) hors fichier") }
        for (id, other) in locations where id != item.id && other.method == 0 {
            for part in other.extents {
                let from = other.base + part.offset
                if from < end && start < from + part.length { return (nil, "l'item \(item.id) chevauche l'item \(id)") }
            }
        }
        return (start..<end, nil)
    }

    fileprivate struct ItemEntry { var id: Int; var type: String; var contentType: String? }

    fileprivate static func itemEntries(_ data: Data, box: Box) -> [ItemEntry]? {
        let payload = box.payload
        guard payload.count >= 6 else { return nil }
        let version = Int(data[payload.lowerBound])
        guard version == 0 || version == 1 else { return nil }
        let width = version == 0 ? 2 : 4
        var cursor = payload.lowerBound + 4
        let count = int(data, cursor, width)
        cursor += width
        let children = boxes(in: data, range: cursor..<payload.upperBound)
        guard children.count == count else { return nil }
        var out: [ItemEntry] = []
        for child in children {
            guard child.type == "infe", child.payload.count >= 13 else { return nil }
            let infeVersion = Int(data[child.payload.lowerBound])
            guard infeVersion == 2 || infeVersion == 3 else { return nil }
            let idWidth = infeVersion == 2 ? 2 : 4
            var at = child.payload.lowerBound + 4
            let id = int(data, at, idWidth)
            at += idWidth + 2
            guard at + 4 < child.payload.upperBound else { return nil }
            let type = fourcc(data, at)
            at += 4
            guard let nameEnd = (at..<child.payload.upperBound).first(where: { data[$0] == 0 }) else { return nil }
            at = nameEnd + 1
            var contentType: String?
            if type == "mime" {
                guard at < child.payload.upperBound,
                      let typeEnd = (at..<child.payload.upperBound).first(where: { data[$0] == 0 }),
                      let text = String(data: data[at..<typeEnd], encoding: .utf8) else { return nil }
                contentType = text
            }
            out.append(ItemEntry(id: id, type: type, contentType: contentType))
        }
        return out
    }
}

// MARK: - Voie pour paquets xpacket (copies réelles temporaires seulement)

/// Édition en place d'un item XMP enveloppé dans un `xpacket`, longueur conservée par la marge de blanc.
/// Les trois champs de note sont reconnus par l'URI en portée : xmp, Microsoft (pourcentage), ACDSee.
/// Refus si le paquet n'est pas compris. N'écrit jamais dans un fichier : travaille sur des octets.
private enum XPacketEdit {
    struct Refusal: Error { var reason: String }
    enum Role: String, CaseIterable { case xmp, microsoft, acdsee }

    static let xapURI = "http://ns.adobe.com/xap/1.0"
    static let microsoftURI = "http://ns.microsoft.com/photo/1.0"
    static let acdseeURI = "http://ns.acdsee.com/iptc/1.0"
    static let rdfURI = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"

    final class Node {
        var qname: String
        var prefix: String?
        var local: String
        var uri: String
        var attrs: [(name: String, value: String)] = []
        var scope: [String: String] = [:]
        var children: [Node] = []
        var text: [UInt8] = []
        var openStart = 0, openEnd = 0, closeStart = 0, closeEnd = 0
        var selfClosing = false
        weak var parent: Node?
        init(qname: String, prefix: String?, local: String, uri: String) {
            self.qname = qname; self.prefix = prefix; self.local = local; self.uri = uri
        }
    }

    private static func isSpace(_ byte: UInt8) -> Bool { byte == 0x20 || byte == 0x0A || byte == 0x0D || byte == 0x09 }
    private static func starts(_ bytes: [UInt8], _ at: Int, _ text: String) -> Bool {
        let needle = Array(text.utf8)
        return at + needle.count <= bytes.count && Array(bytes[at..<(at + needle.count)]) == needle
    }
    private static func string(_ bytes: ArraySlice<UInt8>) -> String { String(decoding: bytes, as: UTF8.self) }
    private static func strip(_ uri: String) -> String { uri.hasSuffix("/") ? String(uri.dropLast()) : uri }

    /// Lecteur XML minimal : éléments, attributs, portée des espaces de noms. Ni commentaire, ni CDATA, ni DOCTYPE.
    static func parse(_ b: [UInt8], from: Int, to: Int) throws -> Node {
        let root = Node(qname: "", prefix: nil, local: "", uri: "")
        var stack = [root]
        var i = from
        while i < to {
            if b[i] != 0x3C { stack[stack.count - 1].text.append(b[i]); i += 1; continue }
            guard i + 1 < to else { throw Refusal(reason: "balise tronquée") }
            if starts(b, i, "<!") { throw Refusal(reason: "commentaire, CDATA ou DOCTYPE dans le paquet : forme non comprise") }
            if starts(b, i, "<?") { throw Refusal(reason: "instruction de traitement dans le paquet : forme non comprise") }
            if b[i + 1] == 0x2F {
                guard let close = b[i..<to].firstIndex(of: 0x3E) else { throw Refusal(reason: "balise fermante tronquée") }
                let name = string(b[(i + 2)..<close]).trimmingCharacters(in: .whitespaces)
                guard stack.count > 1, stack[stack.count - 1].qname == name else { throw Refusal(reason: "balises mal imbriquées") }
                let node = stack.removeLast()
                node.closeStart = i; node.closeEnd = close + 1
                i = close + 1
                continue
            }
            var j = i + 1
            while j < to, !isSpace(b[j]), b[j] != 0x3E, b[j] != 0x2F { j += 1 }
            let qname = string(b[(i + 1)..<j])
            guard !qname.isEmpty else { throw Refusal(reason: "nom d'élément vide") }
            var attrs: [(name: String, value: String)] = []
            var selfClosing = false
            while true {
                while j < to, isSpace(b[j]) { j += 1 }
                guard j < to else { throw Refusal(reason: "balise ouvrante tronquée") }
                if b[j] == 0x3E { j += 1; break }
                if b[j] == 0x2F, j + 1 < to, b[j + 1] == 0x3E { selfClosing = true; j += 2; break }
                var k = j
                while k < to, b[k] != 0x3D, !isSpace(b[k]) { k += 1 }
                let name = string(b[j..<k])
                while k < to, isSpace(b[k]) { k += 1 }
                guard k < to, b[k] == 0x3D else { throw Refusal(reason: "attribut sans valeur") }
                k += 1
                while k < to, isSpace(b[k]) { k += 1 }
                guard k < to, b[k] == 0x22 || b[k] == 0x27 else { throw Refusal(reason: "attribut sans guillemet") }
                let quote = b[k]
                guard let end = b[(k + 1)..<to].firstIndex(of: quote) else { throw Refusal(reason: "valeur d'attribut tronquée") }
                attrs.append((name, string(b[(k + 1)..<end])))
                j = end + 1
            }
            let parts = qname.split(separator: ":", maxSplits: 1).map(String.init)
            let prefix = parts.count == 2 ? parts[0] : nil
            let local = parts.count == 2 ? parts[1] : parts[0]
            var scope = stack[stack.count - 1].scope
            for attr in attrs {
                if attr.name == "xmlns" { scope[""] = attr.value }
                else if attr.name.hasPrefix("xmlns:") { scope[String(attr.name.dropFirst(6))] = attr.value }
            }
            let uri = scope[prefix ?? ""] ?? ""
            if prefix != nil, scope[prefix!] == nil { throw Refusal(reason: "préfixe \(prefix!) non déclaré") }
            let node = Node(qname: qname, prefix: prefix, local: local, uri: uri)
            node.attrs = attrs; node.scope = scope; node.selfClosing = selfClosing
            node.openStart = i; node.openEnd = j
            node.parent = stack[stack.count - 1]
            stack[stack.count - 1].children.append(node)
            if selfClosing { node.closeStart = j; node.closeEnd = j } else { stack.append(node) }
            i = j
        }
        guard stack.count == 1 else { throw Refusal(reason: "élément non fermé") }
        return root
    }

    private static func walk(_ node: Node, _ visit: (Node) -> Void) {
        visit(node)
        for child in node.children { walk(child, visit) }
    }

    static func role(of node: Node) -> Role? {
        let local = node.local.lowercased()
        guard local == "rating" else { return nil }
        switch strip(node.uri) {
        case xapURI: return .xmp
        case microsoftURI: return .microsoft
        case acdseeURI: return .acdsee
        default: return nil
        }
    }

    /// Champs de note. Toute forme non prise en charge refuse : attribut, `RatingPercent`, URI inconnue,
    /// doublon, contenu non numérique.
    static func fields(_ root: Node) throws -> [Role: Node] {
        var found: [Role: Node] = [:]
        var failure: Refusal?
        walk(root) { node in
            guard failure == nil else { return }
            for attr in node.attrs {
                let local = attr.name.split(separator: ":").last.map(String.init)?.lowercased() ?? ""
                if local == "rating" || local == "ratingpercent" { failure = Refusal(reason: "note sous forme d'attribut : forme non comprise") }
            }
            let local = node.local.lowercased()
            guard local == "rating" || local == "ratingpercent" else { return }
            guard local == "rating", let role = role(of: node) else {
                failure = Refusal(reason: "champ \(node.local) d'un espace de noms non reconnu ou RatingPercent : refus"); return
            }
            guard node.children.isEmpty, !node.selfClosing, Int(string(node.text[...]).trimmingCharacters(in: .whitespacesAndNewlines)) != nil else {
                failure = Refusal(reason: "champ \(role.rawValue) non numérique ou structuré"); return
            }
            if found[role] != nil { failure = Refusal(reason: "champ \(role.rawValue) en double"); return }
            found[role] = node
        }
        if let failure { throw failure }
        return found
    }

    static func value(_ node: Node) -> String { string(node.text[...]).trimmingCharacters(in: .whitespacesAndNewlines) }

    static func token(_ fields: [Role: Node]) -> ExternalRatingToken {
        ExternalRatingRules.token(
            xmp: fields[.xmp].map(value), microsoft: fields[.microsoft].map(value), acdsee: fields[.acdsee].map(value)
        )
    }

    static func percent(_ stars: Int) -> Int { [1: 1, 2: 25, 3: 50, 4: 75, 5: 99][stars] ?? 0 }

    private static let endTag = Array("<?xpacket end=\"w\"?>".utf8)
    private static let endTagApostrophes = Array("<?xpacket end='w'?>".utf8)

    /// Bornes du contenu XML : après la déclaration `xpacket begin`, avant `xpacket end="w"`.
    static func frame(_ item: [UInt8]) throws -> (inner: Range<Int>, endTagStart: Int) {
        let tail = tailLength(item)
        guard starts(item, 0, "<?xpacket begin=") else { throw Refusal(reason: "le paquet ne commence pas par xpacket begin") }
        guard let beginEnd = (0..<(item.count - 1)).first(where: { item[$0] == 0x3F && item[$0 + 1] == 0x3E }) else {
            throw Refusal(reason: "xpacket begin non terminé")
        }
        guard item.count > endTag.count + tail, [endTag, endTagApostrophes].contains(Array(item[(item.count - tail - endTag.count)..<(item.count - tail)])) else {
            throw Refusal(reason: "le paquet ne finit pas par xpacket end=\"w\"")
        }
        let marks = (0..<(item.count - 8)).filter { starts(item, $0, "<?xpacket") }
        guard marks.count == 2 else { throw Refusal(reason: "plusieurs paquets xpacket") }
        return ((beginEnd + 2)..<(item.count - tail - endTag.count), item.count - tail - endTag.count)
    }

    /// Un seul octet nul peut suivre la balise de fin (forme vue sur un des fichiers réels).
    static func tailLength(_ item: [UInt8]) -> Int { item.last == 0 ? 1 : 0 }

    /// Racine du XMP : un seul `x:xmpmeta` contenant un seul `rdf:RDF`. Du blanc seulement ailleurs.
    static func rdfRoot(_ item: [UInt8]) throws -> (rdf: Node, meta: Node, fields: [Role: Node]) {
        let framing = try frame(item)
        let root = try parse(item, from: framing.inner.lowerBound, to: framing.inner.upperBound)
        guard root.text.allSatisfy(isSpace) else { throw Refusal(reason: "texte hors de x:xmpmeta") }
        guard root.children.count == 1, let meta = root.children.first, meta.local == "xmpmeta", meta.uri == "adobe:ns:meta/" else {
            throw Refusal(reason: "un seul x:xmpmeta attendu")
        }
        guard meta.text.allSatisfy(isSpace), meta.children.count == 1, let rdf = meta.children.first,
              rdf.local == "RDF", rdf.uri == rdfURI else { throw Refusal(reason: "un seul rdf:RDF attendu") }
        guard rdf.text.allSatisfy(isSpace) else { throw Refusal(reason: "texte hors des descriptions") }
        for description in rdf.children where !(description.local == "Description" && description.uri == rdfURI) {
            throw Refusal(reason: "élément \(description.qname) hors rdf:Description")
        }
        let about = Set(rdf.children.map(aboutValue))
        guard about.count <= 1 else { throw Refusal(reason: "rdf:about divergents entre descriptions") }
        return (rdf, meta, try fields(rdf))
    }

    private static func aboutValue(_ description: Node) -> String {
        description.attrs.first(where: { $0.name.hasSuffix(":about") })?.value ?? ""
    }

    /// Propriétés hors note : empreinte sémantique, indépendante de la mise en forme et du découpage en descriptions.
    static func semantic(_ item: [UInt8]) throws -> String {
        let parsed = try rdfRoot(item)
        var triples: [String] = []
        func canonical(_ node: Node) -> String {
            let attrs = node.attrs.filter { !$0.name.hasPrefix("xmlns") }.map { attr -> String in
                let parts = attr.name.split(separator: ":", maxSplits: 1).map(String.init)
                let uri = parts.count == 2 ? (node.scope[parts[0]] ?? "?") : ""
                return "\(uri)|\(parts.last ?? "")=\(attr.value)"
            }.sorted()
            let text = string(node.text[...]).split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\r" || $0 == "\t" }).joined(separator: " ")
            return "{\(node.uri)}\(node.local)[\(attrs.joined(separator: ","))](\(node.children.map(canonical).joined(separator: ";"))|\(text))"
        }
        for description in parsed.rdf.children {
            let about = aboutValue(description)
            for attr in description.attrs where !attr.name.hasPrefix("xmlns") && !attr.name.hasSuffix(":about") {
                let parts = attr.name.split(separator: ":", maxSplits: 1).map(String.init)
                if let local = parts.last, local.lowercased() == "rating" { continue }
                triples.append("\(about)|attr|\(parts.count == 2 ? (description.scope[parts[0]] ?? "?") : "")|\(parts.last ?? "")=\(attr.value)")
            }
            for child in description.children where role(of: child) == nil {
                triples.append("\(about)|\(canonical(child))")
            }
        }
        triples.sort()
        let digest = SHA256.hash(data: Data(triples.joined(separator: "\n").utf8)).map { String(format: "%02x", $0) }.joined()
        return "\(triples.count) propriétés \(digest.prefix(16))"
    }

    struct Outcome { var data: [UInt8]?; var refusal: String?; var before = ""; var after = "" }

    static func edit(_ item: [UInt8], rating: Int?) -> Outcome {
        do {
            if let rating, !(1...5).contains(rating) { throw Refusal(reason: "note hors de 1 à 5") }
            let parsed = try rdfRoot(item)
            let before = token(parsed.fields)
            switch before {
            case .absent, .stars: break
            default: throw Refusal(reason: "état initial des champs de note : \(before.code)")
            }
            let blanks: Set<UInt8> = [0x20, 0x0A, 0x0D, 0x09]
            var edits: [(range: Range<Int>, text: [UInt8])] = []
            if let rating {
                let wanted: [Role: Int] = [.xmp: rating, .microsoft: percent(rating), .acdsee: rating]
                for (role, node) in parsed.fields {
                    edits.append((node.openEnd..<node.closeStart, Array("\(wanted[role]!)".utf8)))
                }
                if parsed.fields[.xmp] == nil {
                    let carrier = parsed.rdf.children.first { description in
                        !description.selfClosing && description.scope.contains(where: { strip($0.value) == xapURI && !$0.key.isEmpty })
                    }
                    if let carrier, let prefix = carrier.scope.first(where: { strip($0.value) == xapURI && !$0.key.isEmpty })?.key {
                        var at = carrier.closeStart
                        while at > carrier.openEnd, blanks.contains(item[at - 1]) { at -= 1 }
                        edits.append((at..<at, Array("\n  <\(prefix):Rating>\(rating)</\(prefix):Rating>".utf8)))
                    } else {
                        let rdfPrefix = parsed.rdf.prefix.map { "\($0):" } ?? ""
                        var at = parsed.rdf.closeStart
                        while at > parsed.rdf.openEnd, blanks.contains(item[at - 1]) { at -= 1 }
                        let block = "\n <\(rdfPrefix)Description \(rdfPrefix)about='' xmlns:xmp='http://ns.adobe.com/xap/1.0/'>\n  <xmp:Rating>\(rating)</xmp:Rating>\n </\(rdfPrefix)Description>"
                        edits.append((at..<at, Array(block.utf8)))
                    }
                }
            } else {
                for (_, node) in parsed.fields {
                    var start = node.openStart
                    while start > 0, blanks.contains(item[start - 1]) { start -= 1 }
                    edits.append((start..<node.closeEnd, []))
                }
            }
            var out = item
            for edit in edits.sorted(by: { $0.range.lowerBound > $1.range.lowerBound }) {
                out.replaceSubrange(edit.range, with: edit.text)
            }
            let delta = out.count - item.count
            if delta != 0 {
                // La marge se trouve avant la balise de fin ; un saut de ligne unique peut les séparer.
                var endAt = out.count - tailLength(out) - endTag.count
                if endAt > 0, out[endAt - 1] == 0x0A {
                    endAt -= 1
                    if endAt > 0, out[endAt - 1] == 0x0D { endAt -= 1 }
                }
                var run = 0
                while endAt - run - 1 >= 0, out[endAt - run - 1] == 0x20 { run += 1 }
                if delta > 0 {
                    guard run >= delta else { throw Refusal(reason: "marge insuffisante : \(run) espace(s) avant xpacket end, \(delta) requis. Pas de réécriture de iloc") }
                    out.removeSubrange((endAt - delta)..<endAt)
                } else {
                    out.insert(contentsOf: [UInt8](repeating: 0x20, count: -delta), at: endAt)
                }
            }
            guard out.count == item.count else { throw Refusal(reason: "longueur du paquet modifiée") }
            // Autocontrôle : forme, XML bien formé, champs attendus, propriétés hors note identiques.
            let check = try rdfRoot(out)
            let framing = try frame(out)
            let inner = Data(out[framing.inner])
            let xml = XMLParser(data: inner)
            xml.shouldProcessNamespaces = true
            guard xml.parse() else { throw Refusal(reason: "résultat non bien formé : \(xml.parserError?.localizedDescription ?? "?")") }
            let expected: ExternalRatingToken = rating.map { .stars($0) } ?? .absent
            guard token(check.fields) == expected else { throw Refusal(reason: "autocontrôle : champs \(token(check.fields).code), attendu \(expected.code)") }
            guard try semantic(out) == semantic(item) else { throw Refusal(reason: "autocontrôle : propriétés hors note modifiées") }
            return Outcome(data: out, refusal: nil, before: before.code, after: token(check.fields).code)
        } catch let refusal as Refusal {
            return Outcome(data: nil, refusal: refusal.reason)
        } catch {
            return Outcome(data: nil, refusal: "\(error)")
        }
    }
}

extension ContainerInventory {
    struct XMPLink { var id: Int; var range: Range<Int>; var targets: [Int] }
    struct XMPMap {
        var links: [XMPLink] = []
        var primary: Int?
        var types: [Int: String] = [:]
        var roles: [Int: String] = [:]
        var refusal: String?
    }

    /// Rattachement des items XMP aux images par les références `cdsc`. Lecture seule.
    static func xmpMap(_ data: Data) -> XMPMap {
        var map = XMPMap()
        let top = boxes(in: data, range: 0..<data.count)
        guard top.filter({ $0.type == "meta" }).count == 1, let meta = top.first(where: { $0.type == "meta" }) else {
            map.refusal = "boîte meta absente ou multiple"; return map
        }
        let children = boxes(in: data, range: dropping(meta.payload, 4))
        guard let iinf = children.first(where: { $0.type == "iinf" }), let iloc = children.first(where: { $0.type == "iloc" }),
              let pitm = children.first(where: { $0.type == "pitm" }), let iref = children.first(where: { $0.type == "iref" }),
              let entries = itemEntries(data, box: iinf), let locations = itemLocations(data, box: iloc),
              let primary = primaryID(data, box: pitm) else {
            map.refusal = "iinf, iloc, pitm ou iref illisible"; return map
        }
        map.primary = primary
        for entry in entries { map.types[entry.id] = entry.type }
        let references = itemReferences(data, box: iref)
        if entries.contains(where: { $0.type == "xml " }) { map.refusal = "item xml présent"; return map }
        let mimes = entries.filter { $0.type == "mime" }
        if mimes.contains(where: { $0.contentType != "application/rdf+xml" }) { map.refusal = "item mime d'un autre type"; return map }
        guard !mimes.isEmpty else { map.refusal = "aucun item XMP"; return map }
        let images: Set<String> = ["hvc1", "hev1", "av01", "grid", "iovl"]
        for entry in mimes {
            guard let location = locations[entry.id], location.method == 0, location.extents.count == 1, let extent = location.extents.first,
                  extent.length > 0, location.base + extent.offset + extent.length <= data.count else {
                map.refusal = "emplacement de l'item XMP \(entry.id) non compris"; return map
            }
            let start = location.base + extent.offset
            let targets = references["cdsc", default: []].filter { $0.0 == entry.id }.map { $0.1 }
            map.links.append(XMPLink(id: entry.id, range: start..<(start + extent.length), targets: targets))
        }
        for link in map.links {
            guard link.targets.count == 1, let target = link.targets.first else {
                map.refusal = "l'item XMP \(link.id) vise \(link.targets.count) item(s) : rattachement ambigu"; return map
            }
            guard let type = map.types[target], images.contains(type) else {
                map.refusal = "l'item XMP \(link.id) ne vise pas une image"; return map
            }
            if target == primary { map.roles[target] = "image principale" }
            else if references["thmb", default: []].contains(where: { $0.0 == target }) { map.roles[target] = "vignette" }
            else if references["auxl", default: []].contains(where: { $0.0 == target }) { map.roles[target] = "auxiliaire" }
            else if references["dimg", default: []].contains(where: { $0.1 == target }) { map.roles[target] = "tuile" }
            else { map.roles[target] = "image visible sans rôle nommé" }
        }
        if Set(map.links.flatMap(\.targets)).count != map.links.count {
            map.refusal = "deux items XMP visent la même image : rattachement ambigu"; return map
        }
        if map.links.filter({ $0.targets == [primary] }).count != 1 {
            map.refusal = "aucun item XMP, ou plusieurs, ne vise l'image principale : rattachement ambigu"; return map
        }
        return map
    }

    /// Type, longueur et empreinte de chaque item, XMP compris.
    static func itemDigests(_ data: Data) -> [(id: Int, type: String, length: Int, sha: String)]? {
        let top = boxes(in: data, range: 0..<data.count)
        guard let meta = top.first(where: { $0.type == "meta" }) else { return nil }
        let children = boxes(in: data, range: dropping(meta.payload, 4))
        guard let iinf = children.first(where: { $0.type == "iinf" }), let iloc = children.first(where: { $0.type == "iloc" }),
              let entries = itemEntries(data, box: iinf), let locations = itemLocations(data, box: iloc) else { return nil }
        var out: [(Int, String, Int, String)] = []
        let idat = children.first(where: { $0.type == "idat" })
        for entry in entries.sorted(by: { $0.id < $1.id }) {
            var bytes = Data()
            var resolved = false
            if let location = locations[entry.id], location.method == 0 || (location.method == 1 && idat != nil), !location.extents.isEmpty {
                resolved = true
                for extent in location.extents {
                    let start = (location.method == 0 ? 0 : idat!.payload.lowerBound) + location.base + extent.offset
                    let end = start + extent.length
                    guard start >= 0, extent.length >= 0, end <= data.count else { resolved = false; break }
                    bytes.append(data[start..<end])
                }
            }
            out.append((entry.id, entry.type, resolved ? bytes.count : -1,
                        resolved ? SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined() : "non-résolu"))
        }
        if let idat { out.append((-1, "idat", idat.payload.count, SHA256.hash(data: data[idat.payload]).map { String(format: "%02x", $0) }.joined())) }
        return out
    }
}

// MARK: - Copies réelles temporaires, A et B

/// Opt-in : `CULLING_HEIC_REAL_COPIES=<dossier>`. Le dossier est une copie temporaire `culling-023-real-copies-*`
/// qui contient `A.heic`, `B.heic` et leurs témoins intacts `*.orig-copie`. Le test n'écrit que dans `A.heic` et `B.heic`.
/// Il ne connaît aucun chemin d'original. Le rapport ne contient que des comptes, des empreintes et des états de note.
final class HEICRealCopyProbeTests: XCTestCase {
    private let exiftool = URL(fileURLWithPath: "/opt/homebrew/bin/exiftool")
    private var dir = URL(fileURLWithPath: "/dev/null", isDirectory: true)
    private var report: [String] = []
    private typealias Role = XPacketEdit.Role

    func testXPacketRouteOnTemporaryCopies() throws {
        guard let raw = ProcessInfo.processInfo.environment["CULLING_HEIC_REAL_COPIES"], !raw.isEmpty else {
            throw XCTSkip("Ignorée sans CULLING_HEIC_REAL_COPIES=<dossier de copies temporaires>")
        }
        dir = URL(fileURLWithPath: raw, isDirectory: true).standardizedFileURL
        guard dir.lastPathComponent.hasPrefix("culling-023-real-copies-"), !dir.path.hasPrefix("/Volumes/") else {
            XCTFail("Dossier refusé : il doit être une copie temporaire culling-023-real-copies-*")
            return
        }
        XCTAssertEqual(try Self.toolVersion(exiftool), "13.36")
        report.append("Copies réelles temporaires A et B. Voie xpacket. Aucun chemin d'original, aucun nom de fichier, aucun contenu personnel.")
        report.append("ExifTool 13.36, lecture seulement. Écritures : A.heic et B.heic uniquement.")
        try runA()
        try runB()
        let text = report.joined(separator: "\n") + "\n"
        try Data(text.utf8).write(to: dir.appendingPathComponent("compte-rendu-reel.txt"))
        print(text)
        for name in ["A", "B"] {
            XCTAssertEqual(try Data(contentsOf: dir.appendingPathComponent("\(name).orig-copie")).count > 0, true)
        }
        let sidecars = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil).filter { $0.pathExtension.lowercased() == "xmp" }
        XCTAssertEqual(sidecars, [])
    }

    // MARK: A

    private func runA() throws {
        report.append("")
        report.append("## A : un seul item XMP, xpacket, trois champs de note")
        let url = dir.appendingPathComponent("A.heic")
        let pristine = try Data(contentsOf: dir.appendingPathComponent("A.orig-copie"))
        var data = try Data(contentsOf: url)
        XCTAssertEqual(data, pristine, "A.heic doit être identique à son témoin avant l'essai")
        let map = ContainerInventory.xmpMap(data)
        report.append(describe(map))
        guard map.refusal == nil, let link = map.links.first(where: { $0.targets == [map.primary ?? -1] }) else {
            report.append("Verdict A : écriture refusée avant tout octet écrit : \(map.refusal ?? "item XMP principal introuvable")")
            return
        }
        let range = link.range
        let item = Array(data[range])
        let base = snapshot(url, data: data)
        report.append("départ : \(base.line)")
        report.append(contentsOf: try memoryVariants(item))

        var present = Set(base.main.keys)
        var okAll = true
        let steps: [(String, Int?)] = [
            ("remplacement-1", 1), ("remplacement-5", 5), ("effacement", nil),
            ("attribution-4 (Microsoft et ACDSee ne sont pas recréés)", 4), ("remplacement-2", 2), ("effacement-final", nil),
        ]
        for (label, rating) in steps {
            let outcome = XPacketEdit.edit(Array(data[range]), rating: rating)
            guard let edited = outcome.data else {
                report.append("\(label) : refusé \(outcome.refusal ?? "?"). Fichier laissé tel quel.")
                okAll = false
                break
            }
            var next = data
            next.replaceSubrange(range, with: edited)
            try next.write(to: url, options: .atomic)
            data = next
            if rating != nil { present.insert(.xmp) } else { present = [] }
            let verdict = verify(label: label, wanted: rating, present: present, pristine: base, pristineData: pristine,
                                 url: url, data: data, edited: [range], untouchedXMP: [])
            report.append(contentsOf: verdict.lines)
            if !verdict.ok { okAll = false }
        }
        let differing = zip(pristine, data).enumerated().filter { $0.element.0 != $0.element.1 }.map(\.offset)
        report.append("fin : octets différents du témoin \(differing.count), tous dans l'item XMP : \(differing.allSatisfy { range.contains($0) })")
        report.append(okAll
            ? "Verdict A : attribution, remplacement et effacement conformes sur cette copie, deux lecteurs, octets hors item identiques. Une copie, un fichier : pas une acceptation de classe."
            : "Verdict A : non conforme ou refusé, voir les lignes ci-dessus.")
    }

    /// Variantes fabriquées en mémoire à partir du XMP de A. Rien n'est écrit.
    private func memoryVariants(_ item: [UInt8]) throws -> [String] {
        let text = String(decoding: item, as: UTF8.self)
        var lines: [String] = ["variantes en mémoire (espaces de noms et formes), aucune écriture :"]
        let startFields = try XPacketEdit.fields(XPacketEdit.rdfRoot(item).rdf)
        let stars = startFields[.xmp].flatMap { Int(XPacketEdit.value($0)) } ?? 3
        let original = "<xmp:Rating>\(stars)</xmp:Rating>"
        func run(_ name: String, expectSuccess: Bool, _ transform: (String) -> String) {
            let variant = Array(transform(text).utf8)
            var current = variant
            var failure: String?
            for rating in [5, nil, 4, nil] as [Int?] {
                let outcome = XPacketEdit.edit(current, rating: rating)
                guard let out = outcome.data else { failure = "\(rating.map(String.init) ?? "effacement") : \(outcome.refusal ?? "?")"; break }
                current = out
            }
            let got = failure == nil
            lines.append("  \(name) : attendu \(expectSuccess ? "succès" : "refus"), obtenu \(got ? "succès (5, effacement, 4, effacement)" : "refus (\(failure!))") \(got == expectSuccess ? "= conforme" : "= NON conforme")")
        }
        run("préfixe xap renommé", expectSuccess: true) {
            $0.replacingOccurrences(of: "<xmp:", with: "<zzz:").replacingOccurrences(of: "</xmp:", with: "</zzz:")
                .replacingOccurrences(of: "xmlns:xmp=", with: "xmlns:zzz=")
        }
        run("URI Microsoft avec barre finale", expectSuccess: true) {
            $0.replacingOccurrences(of: "http://ns.microsoft.com/photo/1.0'", with: "http://ns.microsoft.com/photo/1.0/'")
        }
        run("xap en espace de noms par défaut", expectSuccess: true) {
            $0.replacingOccurrences(of: "xmlns:xmp='http://ns.adobe.com/xap/1.0/'", with: "xmlns='http://ns.adobe.com/xap/1.0/'")
                .replacingOccurrences(of: "<xmp:", with: "<").replacingOccurrences(of: "</xmp:", with: "</")
        }
        run("champs divergents", expectSuccess: false) { $0.replacingOccurrences(of: original, with: "<xmp:Rating>\(stars % 5 + 1)</xmp:Rating>") }
        run("note en attribut", expectSuccess: false) {
            $0.replacingOccurrences(of: original, with: "")
                .replacingOccurrences(of: "xmlns:xmp='http://ns.adobe.com/xap/1.0/'>", with: "xmlns:xmp='http://ns.adobe.com/xap/1.0/' xmp:Rating='\(stars)'>")
        }
        run("espace ACDSee inconnu", expectSuccess: false) {
            $0.replacingOccurrences(of: "http://ns.acdsee.com/iptc/1.0/", with: "http://example.invalid/acdsee/")
        }
        run("champ xmp en double", expectSuccess: false) { $0.replacingOccurrences(of: original, with: original + original) }
        run("RatingPercent à la place du champ Microsoft", expectSuccess: false) {
            $0.replacingOccurrences(of: "<MicrosoftPhoto:Rating>", with: "<MicrosoftPhoto:RatingPercent>")
                .replacingOccurrences(of: "</MicrosoftPhoto:Rating>", with: "</MicrosoftPhoto:RatingPercent>")
        }
        return lines
    }

    // MARK: B

    private func runB() throws {
        report.append("")
        report.append("## B : deux images, deux items XMP")
        let url = dir.appendingPathComponent("B.heic")
        let pristine = try Data(contentsOf: dir.appendingPathComponent("B.orig-copie"))
        var data = try Data(contentsOf: url)
        XCTAssertEqual(data, pristine, "B.heic doit être identique à son témoin avant l'essai")
        let map = ContainerInventory.xmpMap(data)
        report.append(describe(map))
        if let refusal = map.refusal {
            report.append("Verdict B : rattachement ambigu, toute écriture refusée : \(refusal). Fichier non écrit.")
            return
        }
        guard let link = map.links.first(where: { $0.targets == [map.primary ?? -1] }) else {
            report.append("Verdict B : aucun item XMP rattaché à l'image principale, écriture refusée."); return
        }
        let others = map.links.filter { $0.id != link.id }
        report.append("rattachement établi sans ambiguïté de graphe : seul l'item XMP de l'image principale est édité. Les autres items XMP (\(others.count)) ne sont pas touchés. Question ouverte : l'autre image visible n'a pas de rôle nommé, la note n'y est pas écrite.")
        let range = link.range
        let base = snapshot(url, data: data)
        report.append("départ : \(base.line)")
        var okAll = true
        var present = Set(base.main.keys)
        for (label, rating) in [("attribution-4", 4), ("remplacement-2", 2), ("effacement", nil)] as [(String, Int?)] {
            let outcome = XPacketEdit.edit(Array(data[range]), rating: rating)
            guard let edited = outcome.data else {
                report.append("\(label) : refusé \(outcome.refusal ?? "?"). Fichier laissé tel quel.")
                okAll = false
                break
            }
            var next = data
            next.replaceSubrange(range, with: edited)
            try next.write(to: url, options: .atomic)
            data = next
            if rating != nil { present.insert(.xmp) } else { present = [] }
            let verdict = verify(label: label, wanted: rating, present: present, pristine: base, pristineData: pristine,
                                 url: url, data: data, edited: [range], untouchedXMP: others.map(\.range))
            report.append(contentsOf: verdict.lines)
            if !verdict.ok { okAll = false }
        }
        report.append(okAll
            ? "Verdict B : conforme sur cette copie pour l'item XMP de l'image principale, avec la question ouverte ci-dessus. Le contrat « plusieurs images » exige aussi un rôle nommé pour chaque image : non satisfait pour l'image sans rôle."
            : "Verdict B : non conforme ou refusé, voir les lignes ci-dessus.")
    }

    private func describe(_ map: ContainerInventory.XMPMap) -> String {
        let links = map.links.map { link in
            "item XMP \(link.id) (\(link.range.count) octets) → " + link.targets.map { "image \($0) \(map.types[$0] ?? "?"), \(map.roles[$0] ?? "rôle non établi")" }.joined(separator: " ; ")
        }
        return "rattachement (cdsc) : image principale \(map.primary.map(String.init) ?? "?") ; " + links.joined(separator: " | ")
            + (map.refusal.map { " ; AMBIGU : \($0)" } ?? " ; sans ambiguïté de graphe")
    }

    // MARK: Relevé et contrôles

    private struct Snapshot {
        var size: Int
        var app: String
        var exif: String
        var main: [Role: String]
        var docs: [String: [Role: String]]
        var other: String
        var keywords: String
        var people: String
        var payloads: [String]
        var semantic: [String]
        var line: String
    }

    private func snapshot(_ url: URL, data: Data) -> Snapshot {
        let all = exifAll(url)
        let split = all.map(Self.ratingFields) ?? (main: [:], docs: [:], other: "illisible", intrus: [])
        let token = ExternalRatingRules.token(xmp: split.main[.xmp], microsoft: split.main[.microsoft], acdsee: split.main[.acdsee]).code
        let read = MetadataReader().readImageWithPeople(at: url, fileExtension: "heic")
        let keywords = read.keywords.keywords.map { "\($0.field.rawValue):\($0.value)" }.sorted().joined(separator: "\n")
        let people = (read.people?.people.map { "\($0.schema.rawValue):\($0.value)" }.sorted().joined(separator: "\n") ?? "") + "|\(read.people?.mwgNamesUnsupported == true)"
        let digests = ContainerInventory.itemDigests(data)
        let map = ContainerInventory.xmpMap(data)
        let xmpIDs = Set(map.links.map(\.id))
        let payloads = (digests ?? []).filter { !xmpIDs.contains($0.id) }.map { "\($0.id) \($0.type) \($0.length) \($0.sha)" }
        let semantic = map.links.map { (try? XPacketEdit.semantic(Array(data[$0.range]))) ?? "illisible" }
        let app = RatingFileWrite.relectureApplication(url).code
        let fields = split.main.keys.map(\.rawValue).sorted().joined(separator: "+")
        let global = Self.hex(SHA256.hash(data: Data(payloads.joined(separator: "\n").utf8)))
        let line = "fichier \(data.count) octets ; \(ContainerInventory.brands(data)) ; items hors XMP \(payloads.count) dont non résolus \(payloads.filter { $0.hasSuffix("non-résolu") }.count), empreinte globale \(global) ; lecteur application \(app), ExifTool \(token) ; champs présents [\(fields.isEmpty ? "aucun" : fields)] valeurs \(split.main.sorted { $0.key.rawValue < $1.key.rawValue }.map { "\($0.key.rawValue)=\($0.value)" }.joined(separator: ",")) ; autres images (Doc) : \(split.docs.map { "\($0.key):[\($0.value.keys.map(\.rawValue).sorted().joined(separator: "+"))]" }.sorted().joined(separator: " ")) ; métadonnées hors note \(split.other) ; mots-clés lus \(keywords.split(separator: "\n").count) (empreinte \(Self.hex(SHA256.hash(data: Data(keywords.utf8))).prefix(12))) ; personnes (empreinte \(Self.hex(SHA256.hash(data: Data(people.utf8))).prefix(12))) ; XMP hors note \(semantic.joined(separator: " / ")) ; champs hors série \(split.intrus.isEmpty ? "aucun" : split.intrus.joined(separator: ","))"
        return Snapshot(size: data.count, app: app, exif: token, main: split.main.reduce(into: [:]) { $0[$1.key] = $1.value },
                        docs: split.docs, other: split.other, keywords: keywords, people: people, payloads: payloads, semantic: semantic, line: line)
    }

    private func verify(
        label: String, wanted: Int?, present: Set<Role>, pristine: Snapshot, pristineData: Data,
        url: URL, data: Data, edited: [Range<Int>], untouchedXMP: [Range<Int>]
    ) -> (lines: [String], ok: Bool) {
        let now = snapshot(url, data: data)
        var lines = ["\(label) : \(now.line)"]
        var ok = true
        func check(_ name: String, _ condition: Bool, _ detail: String = "") {
            lines.append("  \(name) : \(condition ? "oui" : "NON \(detail)")")
            if !condition { ok = false }
        }
        let expected = wanted.map { "stars:\($0)" } ?? "absent"
        check("longueur conservée", data.count == pristine.size)
        let range = edited[0]
        check("tous les octets hors de l'item XMP édité identiques au témoin (\(data.count - range.count) octets)",
              data[0..<range.lowerBound] == pristineData[0..<range.lowerBound] && data[range.upperBound...] == pristineData[range.upperBound...])
        for other in untouchedXMP { check("autre item XMP (\(other.count) octets) inchangé", data[other] == pristineData[other]) }
        check("données compressées et autres items : mêmes octets, mêmes empreintes", now.payloads == pristine.payloads)
        check("lecteur application \(now.app), ExifTool \(now.exif), attendu \(expected)", now.app == expected && now.exif == expected && now.app != "zero" && now.app != "rejected")
        check("champs présents attendus \(present.map(\.rawValue).sorted())", Set(now.main.keys) == present, "obtenu \(now.main.keys.map(\.rawValue).sorted())")
        if let wanted {
            let values = [Role.xmp: "\(wanted)", .microsoft: "\(XPacketEdit.percent(wanted))", .acdsee: "\(wanted)"]
            check("valeurs concordantes (xmp \(wanted), Microsoft \(XPacketEdit.percent(wanted)), ACDSee \(wanted)) pour les champs présents",
                  present.allSatisfy { now.main[$0] == values[$0] }, "obtenu \(now.main.sorted { $0.key.rawValue < $1.key.rawValue }.map { "\($0.key.rawValue)=\($0.value)" })")
        }
        check("autres images (Doc) : champs de note inchangés", now.docs == pristine.docs)
        check("métadonnées ExifTool hors note identiques", now.other == pristine.other)
        check("mots-clés et personnes (lecteur application) identiques", now.keywords == pristine.keywords && now.people == pristine.people)
        check("XMP hors note, sémantique identique", now.semantic == pristine.semantic, "\(now.semantic) / \(pristine.semantic)")
        return (lines, ok)
    }

    // MARK: ExifTool

    private func exifAll(_ url: URL) -> [String: Any]? {
        precondition(url.path.contains("/culling-023-real-copies-"))
        let process = Process()
        process.executableURL = exiftool
        process.arguments = ["-j", "-G3:1", "-a", "-ee", "-n", "-charset", "utf8", url.path]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = Pipe()
        do { try process.run() } catch { return nil }
        let deadline = Date().addingTimeInterval(30)
        var collected = Data()
        while process.isRunning && Date() < deadline {
            collected.append(output.fileHandleForReading.availableData)
            Thread.sleep(forTimeInterval: 0.02)
        }
        if process.isRunning { process.terminate(); return nil }
        collected.append(output.fileHandleForReading.readDataToEndOfFile())
        guard let json = try? JSONSerialization.jsonObject(with: collected) as? [[String: Any]] else { return nil }
        return json.first
    }

    private static func ratingFields(_ object: [String: Any]) -> (main: [Role: String], docs: [String: [Role: String]], other: String, intrus: [String]) {
        var main: [Role: String] = [:]
        var docs: [String: [Role: String]] = [:]
        var kept: [String] = []
        var intrus: [String] = []
        for key in object.keys.sorted() where key != "SourceFile" {
            let parts = key.components(separatedBy: ":")
            let isDoc = parts[0].hasPrefix("Doc") && parts.count >= 3
            let doc = isDoc ? parts[0] : "Main"
            let group = isDoc ? parts[1] : parts[0]
            let tag = parts.dropFirst(isDoc ? 2 : 1).joined(separator: ":").replacingOccurrences(of: #" \(\d+\)$"#, with: "", options: .regularExpression)
            let text = object[key].map { value -> String in (value as? NSNumber)?.stringValue ?? "\(value)" } ?? ""
            var role: Role?
            if tag == "Rating", group == "XMP-xmp" { role = .xmp }
            else if tag == "Rating", group == "XMP-acdsee" { role = .acdsee }
            else if tag == "RatingPercent", group == "XMP-microsoft" { role = .microsoft }
            else if tag.lowercased().contains("rating"), tag != "ISOSpeedRatings" { intrus.append("\(doc):\(group):\(tag)=\(text)") }
            if let role {
                if isDoc { docs[doc, default: [:]][role] = text } else { main[role] = text }
                continue
            }
            if ["File", "System", "ExifTool"].contains(group) { continue }
            kept.append("\(key)=\(text)")
        }
        let digest = hex(SHA256.hash(data: Data(kept.joined(separator: "\n").utf8)))
        return (main, docs, "\(kept.count) champs \(digest.prefix(16))", intrus)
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
        return String(data: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private static func hex(_ digest: SHA256.Digest) -> String { digest.map { String(format: "%02x", $0) }.joined() }
}

// MARK: - Note Exif (IFD0) et XMP synchronisées, spécimens synthétiques seulement

extension ContainerInventory {
    /// Item Exif unique, rattaché par `cdsc` à la seule image principale. Absent n'est pas un refus.
    static func exifItem(_ data: Data) -> (range: Range<Int>?, id: Int?, refusal: String?) {
        let top = boxes(in: data, range: 0..<data.count)
        guard let meta = top.first(where: { $0.type == "meta" }) else { return (nil, nil, "boîte meta absente") }
        let children = boxes(in: data, range: dropping(meta.payload, 4))
        guard let iinf = children.first(where: { $0.type == "iinf" }), let iloc = children.first(where: { $0.type == "iloc" }),
              let pitm = children.first(where: { $0.type == "pitm" }), let iref = children.first(where: { $0.type == "iref" }),
              let entries = itemEntries(data, box: iinf), let locations = itemLocations(data, box: iloc),
              let primary = primaryID(data, box: pitm) else { return (nil, nil, "iinf, iloc, pitm ou iref illisible") }
        let exifs = entries.filter { $0.type == "Exif" }
        if exifs.isEmpty { return (nil, nil, nil) }
        guard exifs.count == 1, let item = exifs.first else { return (nil, nil, "\(exifs.count) items Exif : rattachement non établi") }
        guard let location = locations[item.id], location.method == 0, location.extents.count == 1, let extent = location.extents.first,
              extent.length > 0, location.base + extent.offset + extent.length <= data.count else {
            return (nil, nil, "emplacement de l'item Exif non compris")
        }
        let targets = itemReferences(data, box: iref)["cdsc", default: []].filter { $0.0 == item.id }.map { $0.1 }
        guard targets == [primary] else { return (nil, nil, "l'item Exif ne vise pas la seule image principale") }
        let start = location.base + extent.offset
        return (start..<(start + extent.length), item.id, nil)
    }

    /// Remplace des items d'un conteneur dont `mdat` est le dernier cadre et couvre exactement les items (iloc méthode 0,
    /// une étendue par item, base 0). Sert à FABRIQUER les spécimens. Ce n'est pas la voie d'écriture : elle, ne déplace rien.
    static func replacingItems(_ data: Data, _ replacements: [Int: [UInt8]]) -> Data? {
        let data = Data(data)
        let top = boxes(in: data, range: 0..<data.count)
        guard top.filter({ $0.type == "mdat" }).count == 1, let mdat = top.last, mdat.type == "mdat",
              let meta = top.first(where: { $0.type == "meta" }) else { return nil }
        let children = boxes(in: data, range: dropping(meta.payload, 4))
        guard let iloc = children.first(where: { $0.type == "iloc" }) else { return nil }
        let p = iloc.payload.lowerBound
        let version = Int(data[p])
        guard version <= 2 else { return nil }
        let offsetSize = Int(data[p + 4]) >> 4, lengthSize = Int(data[p + 4]) & 0x0F
        guard Int(data[p + 5]) >> 4 == 0, version == 0 || Int(data[p + 5]) & 0x0F == 0 else { return nil }
        var cursor = p + 6
        let countWidth = version < 2 ? 2 : 4
        let count = int(data, cursor, countWidth)
        cursor += countWidth
        struct Slot { var id: Int; var offsetAt: Int; var lengthAt: Int; var offset: Int; var length: Int }
        var slots: [Slot] = []
        for _ in 0..<count {
            let id = int(data, cursor, version < 2 ? 2 : 4)
            cursor += version < 2 ? 2 : 4
            if version >= 1 {
                guard int(data, cursor, 2) & 0x0F == 0 else { return nil }
                cursor += 2
            }
            cursor += 2
            guard int(data, cursor, 2) == 1 else { return nil }
            cursor += 2
            let offsetAt = cursor
            let offset = int(data, cursor, offsetSize)
            cursor += offsetSize
            let lengthAt = cursor
            let length = int(data, cursor, lengthSize)
            cursor += lengthSize
            slots.append(Slot(id: id, offsetAt: offsetAt, lengthAt: lengthAt, offset: offset, length: length))
        }
        let ordered = slots.sorted { $0.offset < $1.offset }
        var expected = mdat.payload.lowerBound
        for slot in ordered {
            guard slot.offset == expected else { return nil }
            expected += slot.length
        }
        guard expected == mdat.payload.upperBound else { return nil }
        var payload = Data()
        var out = Data(data[0..<mdat.payload.lowerBound])
        func put(_ at: Int, _ width: Int, _ value: Int) {
            for i in 0..<width { out[at + i] = UInt8((value >> (8 * (width - 1 - i))) & 0xFF) }
        }
        for slot in ordered {
            let bytes = replacements[slot.id].map { Data($0) } ?? Data(data[slot.offset..<(slot.offset + slot.length)])
            let newOffset = mdat.payload.lowerBound + payload.count
            guard newOffset < 1 << (8 * offsetSize), bytes.count < 1 << (8 * lengthSize) else { return nil }
            put(slot.offsetAt, offsetSize, newOffset)
            put(slot.lengthAt, lengthSize, bytes.count)
            payload.append(bytes)
        }
        let header: Int
        if fourcc(data, mdat.payload.lowerBound - 4) == "mdat" { header = 8 }
        else if mdat.payload.lowerBound >= 12, fourcc(data, mdat.payload.lowerBound - 12) == "mdat" { header = 16 }
        else { return nil }
        if header == 8 { put(mdat.payload.lowerBound - 8, 4, 8 + payload.count) }
        else { put(mdat.payload.lowerBound - 8, 8, 16 + payload.count) }
        return out + payload
    }
}

/// Édition en place des champs `Rating` (0x4746) et `RatingPercent` (0x4749) de l'IFD0 de l'item Exif.
/// Remplacement : seuls les deux octets de valeur changent. Effacement : les entrées sont retirées de la table,
/// les suivantes remontent, la place libérée est mise à zéro. Les valeurs hors table, adressées en absolu, ne bougent pas.
/// Les champs ne sont jamais créés. Refus sur toute forme non comprise.
private enum ExifRatingEdit {
    struct Refusal: Error { var reason: String }
    struct Entry { var tag: Int; var type: Int; var count: Int; var at: Int }
    struct Parsed {
        var big: Bool
        var ifd0: Int
        var entries: [Entry]
        var ratingIndex: Int?
        var percentIndex: Int?
        var tableEnd: Int
    }
    struct Outcome { var data: [UInt8]?; var refusal: String? }

    static let ratingTag = 0x4746
    static let percentTag = 0x4749
    static let starsByPercent = [1: 1, 25: 2, 50: 3, 75: 4, 99: 5]

    private static func u16(_ b: [UInt8], _ at: Int, _ big: Bool) -> Int { big ? Int(b[at]) << 8 | Int(b[at + 1]) : Int(b[at + 1]) << 8 | Int(b[at]) }
    private static func u32(_ b: [UInt8], _ at: Int, _ big: Bool) -> Int {
        big ? (u16(b, at, true) << 16 | u16(b, at + 2, true)) : (u16(b, at + 2, false) << 16 | u16(b, at, false))
    }
    private static func put16(_ b: inout [UInt8], _ at: Int, _ value: Int, _ big: Bool) {
        if big { b[at] = UInt8(value >> 8); b[at + 1] = UInt8(value & 0xFF) } else { b[at] = UInt8(value & 0xFF); b[at + 1] = UInt8(value >> 8) }
    }

    static func parse(_ item: [UInt8]) throws -> Parsed {
        guard item.count >= 18 else { throw Refusal(reason: "item Exif trop court") }
        guard Array(item[0..<4]) == [0, 0, 0, 6], Array(item[4..<10]) == Array("Exif".utf8) + [0, 0] else {
            throw Refusal(reason: "en-tête de l'item Exif non compris (décalage 6 et « Exif » attendus)")
        }
        let tiff = 10
        let big: Bool
        switch (item[10], item[11]) {
        case (0x4D, 0x4D): big = true
        case (0x49, 0x49): big = false
        default: throw Refusal(reason: "ordre des octets TIFF non reconnu")
        }
        guard u16(item, 12, big) == 42 else { throw Refusal(reason: "marque TIFF 42 absente") }
        var queue: [(offset: Int, first: Bool)] = [(u32(item, 14, big), true)]
        var visited = Set<Int>()
        var result: Parsed?
        while !queue.isEmpty {
            let current = queue.removeFirst()
            guard visited.insert(current.offset).inserted, visited.count <= 8 else { throw Refusal(reason: "boucle ou trop d'IFD") }
            let at = tiff + current.offset
            guard current.offset >= 8, at + 2 <= item.count else { throw Refusal(reason: "IFD hors de l'item") }
            let count = u16(item, at, big)
            let end = at + 2 + 12 * count + 4
            guard count > 0, end <= item.count else { throw Refusal(reason: "table d'IFD tronquée") }
            var entries: [Entry] = []
            for i in 0..<count {
                let e = at + 2 + 12 * i
                entries.append(Entry(tag: u16(item, e, big), type: u16(item, e + 2, big), count: u32(item, e + 4, big), at: e))
            }
            var rating: Int?, percent: Int?
            for (index, entry) in entries.enumerated() {
                if entry.tag == ratingTag || entry.tag == percentTag {
                    guard current.first else { throw Refusal(reason: "champ de note Exif hors de l'IFD0 (sous-IFD ou IFD suivant)") }
                    guard entry.type == 3, entry.count == 1 else { throw Refusal(reason: "champ de note Exif de type ou de nombre non compris") }
                    if entry.tag == ratingTag { guard rating == nil else { throw Refusal(reason: "champ Rating Exif en double") }; rating = index }
                    else { guard percent == nil else { throw Refusal(reason: "champ RatingPercent Exif en double") }; percent = index }
                }
                if [0x8769, 0x8825, 0xA005].contains(entry.tag) {
                    guard entry.type == 4, entry.count == 1 else { throw Refusal(reason: "pointeur de sous-IFD non compris") }
                    queue.append((u32(item, entry.at + 8, big), false))
                }
                if entry.tag == 0x014A { throw Refusal(reason: "SubIFDs (0x014A) : forme non comprise") }
            }
            let next = u32(item, end - 4, big)
            if next != 0 { queue.append((next, false)) }
            if current.first { result = Parsed(big: big, ifd0: at, entries: entries, ratingIndex: rating, percentIndex: percent, tableEnd: end) }
        }
        guard let result else { throw Refusal(reason: "IFD0 introuvable") }
        return result
    }

    /// Étoiles portées par les champs Exif présents. Nil : aucun champ. Refus : valeur hors série ou champs contradictoires.
    static func stars(_ item: [UInt8], _ p: Parsed) throws -> Int? {
        var found: [Int] = []
        if let i = p.ratingIndex {
            let v = u16(item, p.entries[i].at + 8, p.big)
            guard (1...5).contains(v) else { throw Refusal(reason: "Rating Exif = \(v) : valeur non comprise") }
            found.append(v)
        }
        if let i = p.percentIndex {
            let v = u16(item, p.entries[i].at + 8, p.big)
            guard let s = starsByPercent[v] else { throw Refusal(reason: "RatingPercent Exif = \(v) : valeur non comprise") }
            found.append(s)
        }
        guard Set(found).count <= 1 else { throw Refusal(reason: "champs Exif Rating et RatingPercent contradictoires entre eux") }
        return found.first
    }

    static func edit(_ item: [UInt8], rating: Int?) -> Outcome {
        do {
            if let rating, !(1...5).contains(rating) { throw Refusal(reason: "note hors de 1 à 5") }
            let before = try parse(item)
            _ = try stars(item, before)
            guard before.ratingIndex != nil || before.percentIndex != nil else { return Outcome(data: item, refusal: nil) }
            var out = item
            let removed = Set([before.ratingIndex, before.percentIndex].compactMap { $0 })
            if let rating {
                if let i = before.ratingIndex { put16(&out, before.entries[i].at + 8, rating, before.big) }
                if let i = before.percentIndex { put16(&out, before.entries[i].at + 8, XPacketEdit.percent(rating), before.big) }
            } else {
                let kept = before.entries.indices.filter { !removed.contains($0) }
                guard !kept.isEmpty else { throw Refusal(reason: "l'IFD0 ne contiendrait plus aucune entrée") }
                put16(&out, before.ifd0, kept.count, before.big)
                var cursor = before.ifd0 + 2
                for i in kept {
                    out.replaceSubrange(cursor..<(cursor + 12), with: item[before.entries[i].at..<(before.entries[i].at + 12)])
                    cursor += 12
                }
                out.replaceSubrange(cursor..<(cursor + 4), with: item[(before.tableEnd - 4)..<before.tableEnd])
                cursor += 4
                for z in cursor..<before.tableEnd { out[z] = 0 }
            }
            // Autocontrôle : forme, longueur, étoiles attendues, autres entrées identiques, octets hors table identiques.
            guard out.count == item.count else { throw Refusal(reason: "longueur de l'item Exif modifiée") }
            let after = try parse(out)
            guard try stars(out, after) == rating else { throw Refusal(reason: "autocontrôle : étoiles Exif inattendues") }
            func others(_ bytes: [UInt8], _ parsed: Parsed) -> [[UInt8]] {
                parsed.entries.filter { $0.tag != ratingTag && $0.tag != percentTag }.map { Array(bytes[$0.at..<($0.at + 12)]) }
            }
            guard others(out, after) == others(item, before) else { throw Refusal(reason: "autocontrôle : autres entrées de l'IFD0 modifiées") }
            for i in 0..<item.count where !(before.ifd0..<before.tableEnd).contains(i) {
                guard out[i] == item[i] else { throw Refusal(reason: "autocontrôle : octet hors de la table IFD0 modifié") }
            }
            return Outcome(data: out, refusal: nil)
        } catch let refusal as Refusal {
            return Outcome(data: nil, refusal: refusal.reason)
        } catch {
            return Outcome(data: nil, refusal: "\(error)")
        }
    }
}

/// Écriture conjointe : XMP (xpacket) et Exif (IFD0). Tout ou rien : les deux sorties sont calculées en mémoire,
/// le fichier n'est modifié que si elles réussissent toutes les deux. Aucun item ne change de longueur.
private enum NoteSync {
    enum Policy { case synchronise, refuseExifRating }
    struct Result {
        var data: Data?
        var refusal: String?
        var exifTouched = false
    }

    static func apply(_ data: Data, rating: Int?, policy: Policy) -> Result {
        func refuse(_ reason: String) -> Result { Result(data: nil, refusal: reason) }
        let map = ContainerInventory.xmpMap(data)
        if let reason = map.refusal { return refuse("XMP : \(reason)") }
        guard let link = map.links.first(where: { $0.targets == [map.primary ?? -1] }) else { return refuse("XMP : aucun item vers l'image principale") }
        let exif = ContainerInventory.exifItem(data)
        if let reason = exif.refusal { return refuse("Exif : \(reason)") }
        var exifOut: (range: Range<Int>, bytes: [UInt8])?
        if let range = exif.range {
            let item = Array(data[range])
            do {
                let parsed = try ExifRatingEdit.parse(item)
                if parsed.ratingIndex != nil || parsed.percentIndex != nil {
                    if policy == .refuseExifRating {
                        return refuse("champs Exif Rating ou RatingPercent présents : refus explicite, aucun octet écrit")
                    }
                    let exifStars = try ExifRatingEdit.stars(item, parsed)
                    let xmpToken = try XPacketEdit.token(XPacketEdit.rdfRoot(Array(data[link.range])).fields)
                    guard case .stars(let xmpStars) = xmpToken, xmpStars == exifStars else {
                        return refuse("Exif \(exifStars.map(String.init) ?? "?") et XMP \(xmpToken.code) : contradiction au départ, aucun octet écrit")
                    }
                    let outcome = ExifRatingEdit.edit(item, rating: rating)
                    guard let bytes = outcome.data else { return refuse("Exif : \(outcome.refusal ?? "?")") }
                    exifOut = (range, bytes)
                }
            } catch let failure as ExifRatingEdit.Refusal {
                return refuse("Exif : \(failure.reason)")
            } catch {
                return refuse("Exif : \(error)")
            }
        }
        let xmp = XPacketEdit.edit(Array(data[link.range]), rating: rating)
        guard let xmpBytes = xmp.data else { return refuse("XMP : \(xmp.refusal ?? "?")") }
        var out = data
        out.replaceSubrange(link.range, with: xmpBytes)
        if let exifOut { out.replaceSubrange(exifOut.range, with: exifOut.bytes) }
        return Result(data: out, refusal: nil, exifTouched: exifOut != nil)
    }
}

/// Fabrique l'item Exif de spécimen : IFD0 (Make, Model, Orientation, Software, Rating, RatingPercent, Copyright,
/// pointeur Exif) puis un sous-IFD Exif (date, dimensions). Valeurs hors table adressées en absolu.
private enum ExifBuilder {
    struct Options {
        var big = true
        var rating: UInt16?
        var percent: UInt16?
        var ratingType: UInt16 = 3
        var ratingInSubIFD = false
    }
    private struct E { var tag: UInt16; var type: UInt16; var count: UInt32; var value: [UInt8] }

    static func build(_ o: Options) -> [UInt8] {
        func w16(_ v: UInt16) -> [UInt8] { o.big ? [UInt8(v >> 8), UInt8(v & 0xFF)] : [UInt8(v & 0xFF), UInt8(v >> 8)] }
        func w32(_ v: UInt32) -> [UInt8] { (o.big ? [24, 16, 8, 0] : [0, 8, 16, 24]).map { UInt8((v >> UInt32($0)) & 0xFF) } }
        func str(_ tag: UInt16, _ text: String) -> E { let b = Array(text.utf8) + [0]; return E(tag: tag, type: 2, count: UInt32(b.count), value: b) }
        func note(_ tag: UInt16, _ v: UInt16) -> E {
            o.ratingType == 3 ? E(tag: tag, type: 3, count: 1, value: w16(v)) : E(tag: tag, type: 4, count: 1, value: w32(UInt32(v)))
        }
        var notes: [E] = []
        if let r = o.rating { notes.append(note(0x4746, r)) }
        if let p = o.percent { notes.append(note(0x4749, p)) }
        var ifd0: [E] = [
            str(0x010F, "SyntheticCam"), str(0x0110, "Probe-1"), E(tag: 0x0112, type: 3, count: 1, value: w16(6)),
            str(0x0131, "probe-023"), str(0x8298, "none"), E(tag: 0x8769, type: 4, count: 1, value: w32(0)),
        ]
        var sub: [E] = [
            str(0x9003, "2026:12:04 09:00:00"), E(tag: 0xA002, type: 4, count: 1, value: w32(32)), E(tag: 0xA003, type: 4, count: 1, value: w32(24)),
        ]
        if o.ratingInSubIFD { sub += notes } else { ifd0 += notes }
        func serialize(_ entries: [E], at base: Int) -> [UInt8] {
            let sorted = entries.sorted { $0.tag < $1.tag }
            let tableSize = 2 + 12 * sorted.count + 4
            var table = w16(UInt16(sorted.count))
            var data: [UInt8] = []
            for e in sorted {
                table += w16(e.tag) + w16(e.type) + w32(e.count)
                if e.value.count <= 4 { table += e.value + [UInt8](repeating: 0, count: 4 - e.value.count) }
                else {
                    table += w32(UInt32(base + tableSize + data.count))
                    data += e.value
                    if data.count % 2 == 1 { data.append(0) }
                }
            }
            return table + w32(0) + data
        }
        let probe = serialize(ifd0, at: 8)
        let exifOffset = 8 + probe.count
        ifd0 = ifd0.map { $0.tag == 0x8769 ? E(tag: 0x8769, type: 4, count: 1, value: w32(UInt32(exifOffset))) : $0 }
        let tiff = (o.big ? [0x4D, 0x4D] : [0x49, 0x49]) + w16(42) + w32(8) + serialize(ifd0, at: 8) + serialize(sub, at: exifOffset)
        return [0, 0, 0, 6] + Array("Exif".utf8) + [0, 0] + tiff.map { UInt8($0) }
    }
}

/// Opt-in : `CULLING_HEIC_EXIF_SYNC=1`. Spécimens SYNTHÉTIQUES seulement, dans un dossier temporaire neuf supprimé à la fin.
/// Aucun chemin réel, aucun original, aucune copie réelle. Étudie la mise à jour et l'effacement concordants de
/// Rating/RatingPercent (Exif IFD0) avec les trois champs XMP, et la politique de refus des fichiers qui portent ces champs.
final class HEICExifSyncProbeTests: XCTestCase {
    private let exiftool = URL(fileURLWithPath: "/opt/homebrew/bin/exiftool")
    private var root = URL(fileURLWithPath: "/dev/null", isDirectory: true)
    private var report: [String] = []
    private var okCount = 0
    private var noCount = 0
    private var pilUnavailable = false
    private var requireKeywords = true
    private typealias Role = XPacketEdit.Role
    private enum ExifField: String, CaseIterable { case rating, percent }
    private enum Layout { case both, ratingOnly, none }

    private struct Reading {
        var app = ""
        var tool = ""
        var xmp: [Role: String] = [:]
        var exif: [ExifField: String] = [:]
        var other = ""
        var warnings: [String] = []
        var keywordsApp = "", peopleApp = "", keywordsTool = "", peopleTool = ""
        var appRatingTags: [String] = []
        var appValues: [String: String] = [:]
        var kept: [String: String] = [:]
    }

    private struct Spec {
        var xmpRange: Range<Int>
        var exifRange: Range<Int>
        var xmpID: Int
        var exifID: Int
    }

    func testSyntheticExifXMPSynchronisation() throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["CULLING_HEIC_EXIF_SYNC"] == "1",
            "Ignorée sans CULLING_HEIC_EXIF_SYNC=1. Reproduction : CULLING_HEIC_EXIF_SYNC=1 swift test --filter HEICExifSyncProbeTests"
        )
        XCTAssertEqual(try Self.toolVersion(exiftool), "13.36")
        root = FileManager.default.temporaryDirectory.appendingPathComponent("culling-023-exif-sync-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }

        report.append("Synchronisation des notes Exif (IFD0 Rating 0x4746, RatingPercent 0x4749) et XMP (xmp, Microsoft, ACDSee). Spécimens synthétiques.")
        report.append("Mots-clés (2), personne dans l'image (1) et région MWG (1) non vides dans tous les spécimens. ExifTool 13.36, lecture seule.")
        let ops: [(String, Int?)] = [
            ("remplacement-1", 1), ("remplacement-5", 5), ("remplacement-2", 2), ("effacement", nil),
            ("attribution-4", 4), ("remplacement-3", 3), ("effacement-final", nil),
        ]
        report.append("")
        report.append("## 1. Synchronisation : Exif Rating + RatingPercent, octets en gros-boutiste")
        try runSequence("both-be", big: true, layout: .both, policy: .synchronise, ops: ops)
        report.append("")
        report.append("## 2. Synchronisation : mêmes champs, petit-boutiste")
        try runSequence("both-le", big: false, layout: .both, policy: .synchronise, ops: ops)
        report.append("")
        report.append("## 3. Synchronisation : Exif Rating seul, sans RatingPercent")
        try runSequence("rating-only", big: true, layout: .ratingOnly, policy: .synchronise, ops: ops)
        report.append("")
        report.append("## 4. Fichier sans champ Exif de note : l'Exif n'est ni lu pour écrire ni créé")
        try runSequence("exif-none", big: true, layout: .none, policy: .synchronise, ops: ops)
        report.append("")
        report.append("## 5. Formes refusées, calculées en mémoire, aucune écriture")
        try runVariants()
        report.append("")
        report.append("## 6. Politique de refus explicite des fichiers portant ces champs Exif")
        try runPolicy(ops: ops)
        report.append("")
        report.append("")
        report.append("## 7. Contrôle négatif : l'ancienne voie, XMP seul, sur un spécimen portant l'Exif")
        try runNegativeControl()
        report.append("")
        report.append("Second analyseur Exif (Pillow) indisponible à au moins une étape : \(pilUnavailable).")
        report.append("Total : \(okCount) contrôles « oui », \(noCount) « NON ».")
        let text = report.joined(separator: "\n") + "\n"
        print(text)
        XCTAssertEqual(noCount, 0, "contrôles en échec : voir le compte rendu")
        let sidecars = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil).filter { $0.pathExtension.lowercased() == "xmp" }
        XCTAssertEqual(sidecars, [])
    }

    // MARK: Copie réelle temporaire de A

    /// Opt-in : `CULLING_HEIC_REAL_A=<dossier>`. Le dossier est une copie temporaire `culling-023-real-a-*` qui contient
    /// `A.heic` et son témoin intact `A.orig-copie`. Seul `A.heic` est écrit. Aucun chemin d'original n'est connu du test.
    /// Le rapport ne contient que des comptes, des empreintes, des identifiants de balises et des valeurs de note.
    func testRealCopyOfA() throws {
        guard let raw = ProcessInfo.processInfo.environment["CULLING_HEIC_REAL_A"], !raw.isEmpty else {
            throw XCTSkip("Ignorée sans CULLING_HEIC_REAL_A=<dossier de la copie temporaire de A>")
        }
        let dir = URL(fileURLWithPath: raw, isDirectory: true).standardizedFileURL
        guard dir.lastPathComponent.hasPrefix("culling-023-real-a-"), !dir.path.hasPrefix("/Volumes/") else {
            XCTFail("Dossier refusé : copie temporaire culling-023-real-a-* attendue")
            return
        }
        XCTAssertEqual(try Self.toolVersion(exiftool), "13.36")
        root = FileManager.default.temporaryDirectory.appendingPathComponent("culling-023-exif-sync-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        requireKeywords = false

        let url = dir.appendingPathComponent("A.heic")
        let pristine = try Data(contentsOf: dir.appendingPathComponent("A.orig-copie"))
        var current = try Data(contentsOf: url)
        XCTAssertEqual(current, pristine, "A.heic doit être identique à son témoin avant l'essai")
        let initial = current
        report.append("Copie temporaire réelle de A. Synchronisation Exif et XMP par la voie du prototype. Aucun chemin d'original. Seul A.heic est écrit.")
        report.append("Fichier : \(current.count) octets. \(ContainerInventory.brands(current)). ExifTool 13.36 lecture seule, Pillow pour les octets de l'item Exif.")

        let map = ContainerInventory.xmpMap(current)
        let exif = ContainerInventory.exifItem(current)
        if let reason = map.refusal { report.append("Rattachement XMP refusé : \(reason). Aucune écriture."); finishReal(); return }
        if let reason = exif.refusal { report.append("Rattachement Exif refusé : \(reason). Aucune écriture."); finishReal(); return }
        guard let link = map.links.first(where: { $0.targets == [map.primary ?? -1] }), let exifRange = exif.range, let exifID = exif.id else {
            report.append("Item XMP ou Exif de l'image principale introuvable. Aucune écriture."); finishReal(); return
        }
        let spec = Spec(xmpRange: link.range, exifRange: exifRange, xmpID: link.id, exifID: exifID)
        let types = (ContainerInventory.itemDigests(current) ?? []).reduce(into: [String: Int]()) { $0[$1.type, default: 0] += 1 }
        report.append("rattachement : image principale \(map.primary ?? -1) ; item XMP \(link.id) (\(link.range.count) octets) et item Exif \(exifID) (\(exifRange.count) octets) tous deux rattachés à l'image principale par cdsc ; items par type \(types.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
        report.append(describeExif(Array(current[exifRange])))
        report.append("résumé du conteneur au départ : \(ContainerInventory.containerSummary(current).split(separator: "\n").count) boîtes ; \(ContainerInventory.linkSummary(current).split(separator: ";").count) rattachements lus")
        guard let base = read(url) else { noCount += 1; report.append("lecture de départ impossible"); finishReal(); return }
        report.append("départ : application \(base.app), ExifTool \(base.tool) ; XMP \(Self.render(base.xmp)) ; Exif IFD0 \(Self.render(base.exif)) ; champs vus par le lecteur de l'application \(base.appValues.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" })")
        report.append("autres champs ExifTool hors note : \(base.kept.count) ; avertissements : \(base.warnings.isEmpty ? "aucun" : base.warnings.joined(separator: " ; ")) ; mots-clés lus par l'application : \(base.keywordsApp.isEmpty ? "aucun" : String(base.keywordsApp.split(separator: "|").count)) ; personnes : \(base.peopleApp.isEmpty ? "aucune" : "présentes") ; ExifTool Subject/PersonInImage/RegionName : \(base.keywordsTool.isEmpty && base.peopleTool.isEmpty ? "aucun" : "présents")")
        let startOK = base.app == "stars:3" && base.tool == "stars:3" && base.exif == [.rating: "3", .percent: "50"]
            && base.xmp == [.xmp: "3", .microsoft: "50", .acdsee: "3"]
        if startOK { okCount += 1 } else { noCount += 1; report.append("  NON départ inattendu") }

        var xmpPresent: Set<Role> = Set(base.xmp.keys)
        var exifPresent: Set<ExifField> = Set(base.exif.keys)
        let ops: [(String, Int?)] = [("remplacement-5", 5), ("remplacement-2", 2), ("effacement", nil), ("attribution-4", 4), ("remplacement-3", 3), ("effacement-final", nil)]
        for (label, rating) in ops {
            let result = NoteSync.apply(current, rating: rating, policy: .synchronise)
            guard let next = result.data else {
                report.append("\(label) : REFUSÉ \(result.refusal ?? "?"). Fichier laissé tel quel.")
                noCount += 1
                break
            }
            try next.write(to: url, options: .atomic)
            if rating != nil { xmpPresent.insert(.xmp) } else { xmpPresent = []; exifPresent = [] }
            verify(label, wanted: rating, xmpPresent: xmpPresent, exifPresent: exifPresent, previous: current, now: next,
                   initial: initial, spec: spec, url: url, base: base)
            current = next
        }
        let diff = (0..<current.count).filter { current[$0] != initial[$0] }
        report.append("fin : \(diff.count) octets différents du témoin, tous dans les items XMP et Exif : \(diff.allSatisfy { spec.xmpRange.contains($0) || spec.exifRange.contains($0) }) ; dans l'item Exif : \(diff.filter { spec.exifRange.contains($0) }.count) ; dans l'item XMP : \(diff.filter { spec.xmpRange.contains($0) }.count)")
        finishReal()
    }

    private func finishReal() {
        report.append("")
        report.append("Second analyseur Exif (Pillow) indisponible ou en échec à au moins une étape : \(pilUnavailable).")
        report.append("Total : \(okCount) contrôles « oui », \(noCount) « NON ».")
        let text = report.joined(separator: "\n") + "\n"
        print(text)
        XCTAssertEqual(noCount, 0, "contrôles en échec : voir le compte rendu")
    }

    private func describeExif(_ item: [UInt8]) -> String {
        do {
            let p = try ExifRatingEdit.parse(item)
            let tags = p.entries.map { String(format: "%04X", $0.tag) }.joined(separator: " ")
            func note(_ index: Int?) -> String {
                guard let index else { return "absent" }
                let e = p.entries[index]
                return "type \(e.type) nombre \(e.count) valeur inline"
            }
            let after = p.entries.indices.filter { p.entries[$0].tag > ExifRatingEdit.percentTag }.count
            return "item Exif \(item.count) octets, \(p.big ? "gros" : "petit")-boutiste, IFD0 \(p.entries.count) entrées [\(tags)] ; Rating \(note(p.ratingIndex)) ; RatingPercent \(note(p.percentIndex)) ; \(after) entrée(s) après les champs de note dans la table ; table sur \(p.tableEnd - p.ifd0) octets"
        } catch let failure as ExifRatingEdit.Refusal {
            return "item Exif \(item.count) octets : forme non comprise par le prototype : \(failure.reason)"
        } catch {
            return "item Exif : \(error)"
        }
    }

    // MARK: Fabrication

    private func baseHEIC() -> Data? {
        guard let metadata = CGImageMetadataCreateFromXMPData(PeopleXMP.packet([PeopleXMP.keywords(["base"])]) as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: 32, height: 24, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.setFillColor(red: 0.25, green: 0.1, blue: 0.75, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 32, height: 24))
        guard let image = context.makeImage() else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.heic" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImageAndMetadata(destination, image, metadata, [kCGImagePropertyOrientation: 6] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    private func synthXMP(stars: Int?) -> [UInt8] {
        var text = String(decoding: PeopleXMP.packet([
            PeopleXMP.keywords(["mot-un", "mot-deux"]),
            PeopleXMP.personInImage(["Thomas"]),
            PeopleXMP.mwg([PeopleRegion(name: "Camille")]),
        ]), as: UTF8.self)
        text = text.replacingOccurrences(of: "<rdf:Description rdf:about=\"\"", with: "<rdf:Description rdf:about=\"\" xmlns:xmp=\"http://ns.adobe.com/xap/1.0/\"")
        var inside = "<dc:description><rdf:Alt><rdf:li xml:lang=\"x-default\">legende-fixe</rdf:li></rdf:Alt></dc:description>"
        if let stars { inside += "<xmp:Rating>\(stars)</xmp:Rating>" }
        if let close = text.range(of: "</rdf:Description>", options: .backwards) { text.insert(contentsOf: inside, at: close.lowerBound) }
        if let stars, let close = text.range(of: "</rdf:RDF>") {
            let extra = "<rdf:Description rdf:about=\"\" xmlns:MicrosoftPhoto=\"http://ns.microsoft.com/photo/1.0/\"><MicrosoftPhoto:Rating>\(XPacketEdit.percent(stars))</MicrosoftPhoto:Rating></rdf:Description>"
                + "<rdf:Description rdf:about=\"\" xmlns:acdsee=\"http://ns.acdsee.com/iptc/1.0/\"><acdsee:rating>\(stars)</acdsee:rating></rdf:Description>"
            text.insert(contentsOf: extra, at: close.lowerBound)
        }
        text = text.replacingOccurrences(of: "</x:xmpmeta>\n<?xpacket end", with: "</x:xmpmeta>" + String(repeating: " ", count: 300) + "\n<?xpacket end")
        return Array(text.utf8)
    }

    private func buildData(
        big: Bool, layout: Layout, xmpStars: Int? = 3,
        tweak: (inout ExifBuilder.Options) -> Void = { _ in }, exifPost: ([UInt8]) -> [UInt8] = { $0 }
    ) -> (data: Data, spec: Spec)? {
        guard let base = baseHEIC(), let xmpID = ContainerInventory.xmpMap(base).links.first?.id,
              let exifID = ContainerInventory.exifItem(base).id else { return nil }
        var options = ExifBuilder.Options()
        options.big = big
        switch layout {
        case .both: options.rating = 3; options.percent = 50
        case .ratingOnly: options.rating = 3
        case .none: break
        }
        tweak(&options)
        guard let data = ContainerInventory.replacingItems(base, [xmpID: synthXMP(stars: xmpStars), exifID: exifPost(ExifBuilder.build(options))]),
              let xmp = ContainerInventory.xmpMap(data).links.first, let exif = ContainerInventory.exifItem(data).range else { return nil }
        return (data, Spec(xmpRange: xmp.range, exifRange: exif, xmpID: xmpID, exifID: exifID))
    }

    // MARK: Séquences

    private func runSequence(_ name: String, big: Bool, layout: Layout, policy: NoteSync.Policy, ops: [(String, Int?)]) throws {
        guard let built = buildData(big: big, layout: layout) else { noCount += 1; report.append("spécimen non fabriqué"); return }
        let url = root.appendingPathComponent("\(name).heic")
        try built.data.write(to: url)
        guard let base = read(url) else { noCount += 1; report.append("lecture de départ impossible"); return }
        let initial = built.data
        var exifPresent: Set<ExifField> = switch layout { case .both: [.rating, .percent]; case .ratingOnly: [.rating]; case .none: [] }
        var xmpPresent: Set<Role> = [.xmp, .microsoft, .acdsee]
        report.append("départ : lecteur application \(base.app), ExifTool \(base.tool), XMP \(Self.render(base.xmp)), Exif IFD0 \(Self.render(base.exif)), \(built.data.count) octets")
        report.append("mots-clés lus par l'application : \(base.keywordsApp.split(separator: "|").count), par ExifTool : \(base.keywordsTool.isEmpty ? 0 : 1) champ ; personnes lues par l'application : \(base.peopleApp.isEmpty ? "aucune" : base.peopleApp) ; ExifTool : \(base.peopleTool)")
        report.append("tags de note vus par le lecteur de l'application (ImageIO) : \(base.appRatingTags.isEmpty ? "aucun" : base.appRatingTags.joined(separator: ", "))")
        if name == "both-be" {
            report.append("avertissements ExifTool au départ : \(base.warnings.isEmpty ? "aucun" : base.warnings.joined(separator: " ; "))")
        }
        var failures = 0
        func start(_ ok: Bool, _ what: String) { if ok { okCount += 1 } else { noCount += 1; failures += 1; report.append("  NON départ : \(what)") } }
        start(base.app == "stars:3" && base.tool == "stars:3", "lectures \(base.app) / \(base.tool)")
        start(!base.keywordsApp.isEmpty && !base.keywordsTool.isEmpty && !base.peopleTool.isEmpty, "mots-clés ou personnes vides au départ")
        start(base.exif[.rating] == (layout == .none ? nil : "3") && base.exif[.percent] == (layout == .both ? "50" : nil), "Exif IFD0 de départ \(Self.render(base.exif))")

        var current = built.data
        for (label, rating) in ops {
            let result = NoteSync.apply(current, rating: rating, policy: policy)
            guard let next = result.data else {
                report.append("\(label) : REFUSÉ \(result.refusal ?? "?"). Fichier laissé tel quel.")
                noCount += 1
                return
            }
            try next.write(to: url, options: .atomic)
            if rating != nil { xmpPresent.insert(.xmp) } else { xmpPresent = []; exifPresent = [] }
            let line = verify(label, wanted: rating, xmpPresent: xmpPresent, exifPresent: exifPresent, previous: current, now: next,
                              initial: initial, spec: built.spec, url: url, base: base)
            current = next
            _ = line
        }
        report.append("fin : octets différents de l'état initial \((0..<current.count).filter { current[$0] != initial[$0] }.count), tous dans les items XMP et Exif : \((0..<current.count).filter { current[$0] != initial[$0] }.allSatisfy { built.spec.xmpRange.contains($0) || built.spec.exifRange.contains($0) })")
    }

    @discardableResult
    private func verify(
        _ label: String, wanted: Int?, xmpPresent: Set<Role>, exifPresent: Set<ExifField>, previous: Data, now: Data,
        initial: Data, spec: Spec, url: URL, base: Reading
    ) -> Reading? {
        var fails: [String] = []
        var passed = 0
        func check(_ name: String, _ ok: Bool, _ detail: String = "") {
            if ok { passed += 1; okCount += 1 } else { fails.append("  NON \(name) \(detail)"); noCount += 1 }
        }
        guard let r = read(url) else { noCount += 1; report.append("\(label) : lecture ExifTool impossible"); return nil }
        let expected = wanted.map { "stars:\($0)" } ?? "absent"
        check("longueur conservée", now.count == previous.count)
        check("octets hors des items XMP et Exif identiques à l'état précédent",
              (0..<now.count).allSatisfy { spec.xmpRange.contains($0) || spec.exifRange.contains($0) || now[$0] == previous[$0] })
        let previousExif = Array(previous[spec.exifRange]), nowExif = Array(now[spec.exifRange])
        var allowed = Set<Int>()
        if let p = try? ExifRatingEdit.parse(previousExif), p.ratingIndex != nil || p.percentIndex != nil {
            if wanted == nil { allowed = Set(p.ifd0..<p.tableEnd) }
            else { for i in [p.ratingIndex, p.percentIndex].compactMap({ $0 }) { allowed.insert(p.entries[i].at + 8); allowed.insert(p.entries[i].at + 9) } }
        }
        let diff = (0..<previousExif.count).filter { previousExif[$0] != nowExif[$0] }
        check("item Exif : \(diff.count) octet(s) modifié(s), tous dans la zone permise de \(allowed.count)", diff.allSatisfy { allowed.contains($0) })
        if let p = try? ExifRatingEdit.parse(previousExif), let n = try? ExifRatingEdit.parse(nowExif) {
            func others(_ bytes: [UInt8], _ parsed: ExifRatingEdit.Parsed) -> [[UInt8]] {
                parsed.entries.filter { $0.tag != ExifRatingEdit.ratingTag && $0.tag != ExifRatingEdit.percentTag }.map { Array(bytes[$0.at..<($0.at + 12)]) }
            }
            check("item Exif : les autres entrées de l'IFD0 sont identiques", others(previousExif, p) == others(nowExif, n))
        } else {
            check("item Exif relisible avant et après", false)
        }
        if let pil = pilRead(nowExif), let pilBase = pilRead(Array(initial[spec.exifRange])) {
            let pct = wanted.map { XPacketEdit.percent($0) }
            let expectedRating: String? = exifPresent.contains(.rating) ? wanted.map(String.init) : nil
            let expectedPercent: String? = exifPresent.contains(.percent) ? pct.map(String.init) : nil
            check("second analyseur Exif (Pillow, sur les octets de l'item) : Rating \(expectedRating ?? "absent"), RatingPercent \(expectedPercent ?? "absent")",
                  pil.rating == expectedRating && pil.percent == expectedPercent, "obtenu \(pil.rating ?? "absent") / \(pil.percent ?? "absent")")
            check("second analyseur Exif : autres balises (IFD0 et sous-IFD Exif) identiques à l'état initial", pil.other == pilBase.other, "\(pil.other) / \(pilBase.other)")
        } else {
            pilUnavailable = true
        }
        let semanticNow = try? XPacketEdit.semantic(Array(now[spec.xmpRange]))
        check("XMP hors note : sémantique identique à l'état initial (mots-clés, personnes, régions, description)",
              semanticNow != nil && semanticNow == (try? XPacketEdit.semantic(Array(initial[spec.xmpRange]))))
        func payloads(_ data: Data) -> [String] {
            (ContainerInventory.itemDigests(data) ?? []).filter { $0.id != spec.xmpID && $0.id != spec.exifID }.map { "\($0.id) \($0.type) \($0.length) \($0.sha)" }
        }
        check("données compressées et autres items : mêmes empreintes que l'état initial (\(payloads(now).count) items)",
              !payloads(now).isEmpty && payloads(now) == payloads(initial) && !payloads(now).contains(where: { $0.hasSuffix("non-résolu") }))
        check("lecteur application \(r.app) et ExifTool \(r.tool), attendu \(expected)", r.app == expected && r.tool == expected)
        check("champs XMP présents \(xmpPresent.map(\.rawValue).sorted())", Set(r.xmp.keys) == xmpPresent, "obtenu \(Self.render(r.xmp))")
        check("champs Exif IFD0 présents \(exifPresent.map(\.rawValue).sorted())", Set(r.exif.keys) == exifPresent, "obtenu \(Self.render(r.exif))")
        if let wanted {
            let pct = XPacketEdit.percent(wanted)
            check("valeurs XMP concordantes (xmp \(wanted), Microsoft \(pct), ACDSee \(wanted))",
                  xmpPresent.allSatisfy { r.xmp[$0] == [Role.xmp: "\(wanted)", .microsoft: "\(pct)", .acdsee: "\(wanted)"][$0] }, "obtenu \(Self.render(r.xmp))")
            check("valeurs Exif concordantes avec le XMP (Rating \(wanted), RatingPercent \(pct))",
                  exifPresent.allSatisfy { r.exif[$0] == [ExifField.rating: "\(wanted)", .percent: "\(pct)"][$0] }, "obtenu \(Self.render(r.exif))")
        }
        let appExpected: [String: String] = Dictionary(uniqueKeysWithValues: xmpPresent.map { role -> (String, String) in
            switch role {
            case .xmp: return ("xmp:Rating", "\(wanted ?? 0)")
            case .microsoft: return ("MicrosoftPhoto:Rating", "\(XPacketEdit.percent(wanted ?? 0))")
            case .acdsee: return ("acdsee:rating", "\(wanted ?? 0)")
            }
        })
        check("lecteur application, champ par champ : \(appExpected.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" })",
              r.appValues == appExpected, "obtenu \(r.appValues.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" })")
        check("liens et boîtes du conteneur identiques à l'état initial (résumé de boîtes, rattachements XMP et Exif)",
              ContainerInventory.containerSummary(now) == ContainerInventory.containerSummary(initial)
                && ContainerInventory.linkSummary(now) == ContainerInventory.linkSummary(initial))
        let differing = Set(r.kept.keys).union(base.kept.keys).filter { r.kept[$0] != base.kept[$0] }.sorted()
        check("ExifTool : autres métadonnées identiques à l'état initial (\(r.kept.count) champs hors note)", r.other == base.other,
              "clés différentes : \(differing)")
        check("ExifTool : mêmes avertissements qu'au départ", r.warnings == base.warnings, "obtenu \(r.warnings)")
        check("mots-clés et personnes (lecteur application) identiques, non vides", r.keywordsApp == base.keywordsApp && r.peopleApp == base.peopleApp && (!requireKeywords || !r.keywordsApp.isEmpty))
        check("mots-clés, personnes et régions (ExifTool) identiques\(requireKeywords ? ", non vides" : "")", r.keywordsTool == base.keywordsTool && r.peopleTool == base.peopleTool && (!requireKeywords || (!r.keywordsTool.isEmpty && !r.peopleTool.isEmpty)))
        report.append("\(label) : application \(r.app), ExifTool \(r.tool) ; XMP \(Self.render(r.xmp)) ; Exif IFD0 \(Self.render(r.exif)) ; \(passed) contrôles oui")
        report.append(contentsOf: fails)
        return r
    }


    /// Second analyseur de l'item Exif : Pillow, implémentation distincte de la mienne. Il lit les octets de l'item,
    /// pas le conteneur HEIC. Nil si python3 ou Pillow manquent.
    private func pilRead(_ item: [UInt8]) -> (rating: String?, percent: String?, other: String)? {
        let file = root.appendingPathComponent("pil-\(UUID().uuidString).bin")
        defer { try? FileManager.default.removeItem(at: file) }
        guard (try? Data(item).write(to: file)) != nil else { return nil }
        let script = """
        import sys, json, hashlib
        from PIL import Image
        e = Image.Exif()
        e.load(open(sys.argv[1], 'rb').read()[4:])
        base = {k: repr(v) for k, v in e.items() if k not in (0x4746, 0x4749, 0x8769)}
        sub = {k: repr(v) for k, v in e.get_ifd(0x8769).items()}
        other = hashlib.sha256(json.dumps([sorted(base.items()), sorted(sub.items())]).encode()).hexdigest()[:16]
        print(json.dumps({'rating': e.get(0x4746), 'percent': e.get(0x4749), 'other': other, 'n': len(base) + len(sub)}))
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["python3", "-c", script, file.path]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = Pipe()
        do { try process.run() } catch { return nil }
        let deadline = Date().addingTimeInterval(20)
        var collected = Data()
        while process.isRunning && Date() < deadline {
            collected.append(output.fileHandleForReading.availableData)
            Thread.sleep(forTimeInterval: 0.01)
        }
        if process.isRunning { process.terminate(); return nil }
        collected.append(output.fileHandleForReading.readDataToEndOfFile())
        guard process.terminationStatus == 0,
              let object = try? JSONSerialization.jsonObject(with: collected) as? [String: Any] else { return nil }
        func value(_ key: String) -> String? { (object[key] as? NSNumber).map { "\($0)" } }
        return (value("rating"), value("percent"), "\(object["n"] ?? "?") balises \(object["other"] ?? "?")")
    }


    /// Le harnais doit voir ce que la voie XMP seule laisse : l'Exif contredit le XMP. Ses échecs sont attendus
    /// et ne comptent pas dans le total.
    private func runNegativeControl() throws {
        guard let built = buildData(big: true, layout: .both) else { noCount += 1; return }
        let url = root.appendingPathComponent("controle-negatif.heic")
        try built.data.write(to: url)
        guard let base = read(url) else { noCount += 1; return }
        let xmp = XPacketEdit.edit(Array(built.data[built.spec.xmpRange]), rating: 2)
        guard let bytes = xmp.data else { noCount += 1; report.append("XMP seul : refusé \(xmp.refusal ?? "?")"); return }
        var edited = built.data
        edited.replaceSubrange(built.spec.xmpRange, with: bytes)
        try edited.write(to: url, options: .atomic)
        let okBefore = okCount, noBefore = noCount, linesBefore = report.count
        verify("XMP seul, remplacement-2", wanted: 2, xmpPresent: [.xmp, .microsoft, .acdsee], exifPresent: [.rating, .percent],
               previous: built.data, now: edited, initial: built.data, spec: built.spec, url: url, base: base)
        let expectedFailures = noCount - noBefore
        okCount = okBefore
        noCount = noBefore
        let detected = expectedFailures >= 2
        if detected { okCount += 1 } else { noCount += 1 }
        report.append("contrôle négatif : \(expectedFailures) contrôle(s) en échec attendus, non comptés ; le harnais \(detected ? "détecte" : "NE détecte PAS") la contradiction Exif / XMP (lignes ci-dessus : \(report.count - linesBefore - 1) ligne(s)).")
    }

    // MARK: Formes refusées

    private func runVariants() throws {
        let variants: [(String, (data: Data, spec: Spec)?)] = [
            ("Exif 4 / 75 contre XMP 3", buildData(big: true, layout: .both, tweak: { $0.rating = 4; $0.percent = 75 })),
            ("Exif Rating 3 et RatingPercent 99 contradictoires", buildData(big: true, layout: .both, tweak: { $0.percent = 99 })),
            ("Exif Rating = 0", buildData(big: true, layout: .ratingOnly, tweak: { $0.rating = 0 })),
            ("Exif Rating de type LONG", buildData(big: true, layout: .both, tweak: { $0.ratingType = 4 })),
            ("Exif Rating dans le sous-IFD Exif", buildData(big: true, layout: .both, tweak: { $0.ratingInSubIFD = true })),
            ("Exif 3 / 50 sans note XMP", buildData(big: true, layout: .both, xmpStars: nil)),
            ("item Exif tronqué à 30 octets", buildData(big: true, layout: .both, exifPost: { Array($0.prefix(30)) })),
            ("en-tête de l'item Exif altéré", buildData(big: true, layout: .both, exifPost: { var b = $0; b[3] = 9; return b })),
        ]
        for (title, built) in variants {
            guard let built else { noCount += 1; report.append("\(title) : spécimen non fabriqué"); continue }
            var reasons: [String] = []
            var wrote = false
            for rating in [2, nil] as [Int?] {
                let result = NoteSync.apply(built.data, rating: rating, policy: .synchronise)
                if result.data != nil { wrote = true } else { reasons.append(result.refusal ?? "?") }
            }
            if wrote || reasons.count != 2 { noCount += 1 } else { okCount += 1 }
            report.append("\(title) : \(wrote ? "NON, une écriture a été calculée" : "refusé pour 2 et pour l'effacement") — \(reasons.first ?? "")")
        }
    }

    // MARK: Politique de refus

    private func runPolicy(ops: [(String, Int?)]) throws {
        for (name, layout) in [("politique-both", Layout.both), ("politique-rating-only", .ratingOnly)] {
            guard let built = buildData(big: true, layout: layout) else { noCount += 1; continue }
            let url = root.appendingPathComponent("\(name).heic")
            try built.data.write(to: url)
            var reasons: [String] = []
            for rating in [2, nil] as [Int?] {
                let result = NoteSync.apply(built.data, rating: rating, policy: .refuseExifRating)
                if let data = result.data { try data.write(to: url, options: .atomic) } else { reasons.append(result.refusal ?? "?") }
            }
            let untouched = try Data(contentsOf: url) == built.data
            if untouched, reasons.count == 2 { okCount += 1 } else { noCount += 1 }
            report.append("\(name) : remplacement 2 et effacement refusés, fichier identique à l'original : \(untouched) — \(reasons.first ?? "")")
        }
        if let built = buildData(big: true, layout: .both, exifPost: { Array($0.prefix(30)) }) {
            let result = NoteSync.apply(built.data, rating: 2, policy: .refuseExifRating)
            if result.data == nil { okCount += 1 } else { noCount += 1 }
            report.append("item Exif illisible sous la politique de refus : \(result.data == nil ? "refusé" : "NON, écrit") — \(result.refusal ?? "")")
        }
        report.append("fichier sans champ Exif de note sous la politique de refus : séquence complète")
        try runSequence("politique-none", big: true, layout: .none, policy: .refuseExifRating, ops: [("remplacement-2", 2), ("effacement", nil), ("attribution-4", 4), ("effacement-final", nil)])
    }

    // MARK: Lecture

    private func read(_ url: URL) -> Reading? {
        guard let object = exifAll(url) else { return nil }
        var r = Reading()
        var kept: [String] = []
        var subject: [String] = [], persons: [String] = []
        for key in object.keys.sorted() where key != "SourceFile" {
            let (group, tag) = Self.split(key)
            let text = Self.text(object[key])
            if group == "XMP-xmp", tag == "Rating" { r.xmp[.xmp] = text; continue }
            if group == "XMP-microsoft", tag == "RatingPercent" { r.xmp[.microsoft] = text; continue }
            if group == "XMP-acdsee", tag == "Rating" { r.xmp[.acdsee] = text; continue }
            if group == "IFD0", tag == "Rating" { r.exif[.rating] = text; continue }
            if group == "IFD0", tag == "RatingPercent" { r.exif[.percent] = text; continue }
            if tag == "Warning" || tag == "Error" { r.warnings.append("\(group):\(tag)=\(text)"); continue }
            if ["File", "System", "ExifTool"].contains(group) { continue }
            if tag == "Subject" { subject.append(text) }
            if tag == "PersonInImage" || tag == "RegionName" { persons.append("\(tag)=\(text)") }
            kept.append("\(group):\(tag)=\(text)")
            r.kept["\(group):\(tag)"] = text
        }
        r.tool = ExternalRatingRules.token(xmp: r.xmp[.xmp], microsoft: r.xmp[.microsoft], acdsee: r.xmp[.acdsee]).code
        r.other = "\(kept.count) champs \(Self.hex(SHA256.hash(data: Data(kept.joined(separator: "\n").utf8))).prefix(16))"
        r.keywordsTool = subject.joined(separator: "|")
        r.peopleTool = persons.joined(separator: "|")
        r.app = RatingFileWrite.relectureApplication(url).code
        let result = MetadataReader().readImageWithPeople(at: url, fileExtension: "heic")
        r.keywordsApp = result.keywords.keywords.map { "\($0.field.rawValue):\($0.value)" }.sorted().joined(separator: "|")
        r.peopleApp = (result.people?.people.map { "\($0.schema.rawValue):\($0.value)" }.sorted().joined(separator: "|") ?? "")
            + (result.people?.mwgNamesUnsupported == true ? "|mwg-non-pris-en-charge" : "")
        if let source = CGImageSourceCreateWithURL(url as CFURL, nil), let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil) {
            var names: [String] = []
            var values: [String: String] = [:]
            CGImageMetadataEnumerateTagsUsingBlock(metadata, nil, nil) { path, tag in
                if (path as String).lowercased().contains("rating"), !(path as String).contains("ISOSpeedRatings") {
                    names.append(path as String)
                    values[path as String] = (CGImageMetadataTagCopyValue(tag) as? String) ?? "\(String(describing: CGImageMetadataTagCopyValue(tag)))"
                }
                return true
            }
            r.appRatingTags = names.sorted()
            r.appValues = values
        }
        return r
    }

    private static func split(_ key: String) -> (group: String, tag: String) {
        var parts = key.components(separatedBy: ":")
        if parts.count > 2, parts[0] == "Main" || parts[0].hasPrefix("Doc") { parts.removeFirst() }
        let tag = parts.dropFirst().joined(separator: ":").replacingOccurrences(of: #" \(\d+\)$"#, with: "", options: .regularExpression)
        return (parts[0], tag)
    }

    private static func text(_ value: Any?) -> String {
        guard let value else { return "" }
        if let list = value as? [Any] { return list.map { text($0) }.joined(separator: ",") }
        return (value as? NSNumber)?.stringValue ?? "\(value)"
    }

    private static func render<K: RawRepresentable & Hashable>(_ values: [K: String]) -> String where K.RawValue == String {
        values.isEmpty ? "[aucun]" : "[" + values.sorted { $0.key.rawValue < $1.key.rawValue }.map { "\($0.key.rawValue)=\($0.value)" }.joined(separator: ",") + "]"
    }

    private func exifAll(_ url: URL) -> [String: Any]? {
        precondition(url.path.contains("/culling-023-exif-sync-") || url.path.contains("/culling-023-real-a-"))
        let process = Process()
        process.executableURL = exiftool
        process.arguments = ["-j", "-G3:1", "-a", "-ee", "-n", "-charset", "utf8", url.path]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = Pipe()
        do { try process.run() } catch { return nil }
        let deadline = Date().addingTimeInterval(30)
        var collected = Data()
        while process.isRunning && Date() < deadline {
            collected.append(output.fileHandleForReading.availableData)
            Thread.sleep(forTimeInterval: 0.02)
        }
        if process.isRunning { process.terminate(); return nil }
        collected.append(output.fileHandleForReading.readDataToEndOfFile())
        return (try? JSONSerialization.jsonObject(with: collected) as? [[String: Any]])?.first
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
        return String(data: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private static func hex(_ digest: SHA256.Digest) -> String { digest.map { String(format: "%02x", $0) }.joined() }
}

extension ContainerInventory {
    /// Boîtes de premier niveau et enfants de `meta` : taille et empreinte. `mdat` : taille seulement
    /// (les items XMP et Exif y vivent, ils ont leur propre contrôle).
    static func containerSummary(_ data: Data) -> String {
        func sha(_ bytes: Data) -> String { SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined().prefix(16).description }
        var lines: [String] = []
        for box in boxes(in: data, range: 0..<data.count) {
            if box.type == "mdat" { lines.append("mdat \(box.payload.count)"); continue }
            lines.append("\(box.type) \(box.payload.count) \(sha(Data(data[box.payload])))")
            if box.type == "meta" {
                for child in boxes(in: data, range: dropping(box.payload, 4)) {
                    lines.append("  meta/\(child.type) \(child.payload.count) \(sha(Data(data[child.payload])))")
                }
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Rattachements lus : image principale, items XMP (id, étendue, cibles) et item Exif (id, étendue).
    static func linkSummary(_ data: Data) -> String {
        let map = xmpMap(data)
        let exif = exifItem(data)
        let links = map.links.map { "xmp \($0.id) \($0.range) -> \($0.targets)" }.joined(separator: " ; ")
        return "principale \(map.primary.map(String.init) ?? "?") ; \(links) ; exif \(exif.id.map(String.init) ?? "?") \(exif.range.map { "\($0)" } ?? "?")"
    }
}

// MARK: - Relevé d'admission D2, copies temporaires, lecture seule

extension ContainerInventory {
    /// Relevé anonyme de la structure : types de boîtes, d'items, de références, de propriétés, profondeurs. Lecture seule.
    static func survey(_ data: Data) -> [String: Any] {
        var r: [String: Any] = [:]
        let top = boxes(in: data, range: 0..<data.count)
        r["top"] = top.map(\.type)
        r["brands"] = brands(data)
        guard let meta = top.first(where: { $0.type == "meta" }) else { r["container"] = "meta absente"; return r }
        let children = boxes(in: data, range: dropping(meta.payload, 4))
        r["meta"] = children.map(\.type)
        r["idat"] = children.contains { $0.type == "idat" }
        func counts(_ values: [String]) -> [String: Int] { Dictionary(values.map { ($0, 1) }, uniquingKeysWith: +) }
        if let iinf = children.first(where: { $0.type == "iinf" }), let entries = itemEntries(data, box: iinf) {
            r["items"] = counts(entries.map(\.type))
            r["mime"] = counts(entries.compactMap(\.contentType))
        } else { r["items"] = "iinf illisible" }
        if let iloc = children.first(where: { $0.type == "iloc" }), iloc.payload.count > 0 {
            r["ilocVersion"] = Int(data[iloc.payload.lowerBound])
            if let locations = itemLocations(data, box: iloc) {
                r["methods"] = counts(locations.values.map { String($0.method) })
                r["multiExtent"] = locations.values.filter { $0.extents.count > 1 }.count
            } else { r["methods"] = "iloc illisible" }
        }
        if let pitm = children.first(where: { $0.type == "pitm" }), let primary = primaryID(data, box: pitm),
           let iinf = children.first(where: { $0.type == "iinf" }), let entries = itemEntries(data, box: iinf) {
            r["primaryType"] = entries.first(where: { $0.id == primary })?.type ?? "?"
        }
        if let iinf = children.first(where: { $0.type == "iinf" }), let iloc = children.first(where: { $0.type == "iloc" }),
           let entries = itemEntries(data, box: iinf), let locations = itemLocations(data, box: iloc) {
            let refs = children.first(where: { $0.type == "iref" }).map { itemReferences(data, box: $0) } ?? [:]
            let cdsc = refs["cdsc", default: []]
            let thumbs = Set(refs["thmb", default: []].map { $0.0 })
            var images: [String: Int] = [:]
            for e in entries where ["hvc1", "grid"].contains(e.type) {
                let role = thumbs.contains(e.id) ? "thmb" : refs["dimg", default: []].contains(where: { $0.1 == e.id }) ? "tuile" : "image"
                images[e.type + "/" + role, default: 0] += 1
            }
            r["images"] = images
            func detail(_ e: ItemEntry) -> [String: Any]? {
                guard let loc = locations[e.id], loc.method == 0, loc.extents.count == 1, let x = loc.extents.first,
                      loc.base + x.offset + x.length <= data.count else { return nil }
                let item = Array(data[(loc.base + x.offset)..<(loc.base + x.offset + x.length)])
                var d: [String: Any] = ["bytes": item.count, "targets": cdsc.filter { $0.0 == e.id }.count]
                if e.type == "mime" {
                    d["xpacket"] = (try? XPacketEdit.frame(item)) != nil
                    let low = String(decoding: item, as: UTF8.self).lowercased()
                    d["ratingText"] = low.contains(":rating>") || low.contains(":rating=") || low.contains(":rating ") || low.contains(":ratingpercent")
                    d["xmpPrefix"] = String(decoding: item, as: UTF8.self).contains("xmlns:xmp=")
                }
                return d
            }
            r["xmpItems"] = entries.filter { $0.type == "mime" }.compactMap(detail)
            r["exifItems"] = entries.filter { $0.type == "Exif" }.compactMap(detail)
        }
        if let iref = children.first(where: { $0.type == "iref" }) {
            r["iref"] = itemReferences(data, box: iref).mapValues { $0.count }
        } else { r["iref"] = [String: Int]() }
        if let iprp = children.first(where: { $0.type == "iprp" }),
           let ipco = boxes(in: data, range: iprp.payload).first(where: { $0.type == "ipco" }) {
            let props = boxes(in: data, range: ipco.payload)
            r["ipco"] = counts(props.map(\.type))
            r["depths"] = Array(Set(props.filter { $0.type == "hvcC" }.compactMap { hevcDepth(data, range: $0.payload) })).sorted()
            r["colr"] = Array(Set(props.filter { $0.type == "colr" }.map { colorText(data, range: $0.payload) })).sorted()
            r["iprpOther"] = boxes(in: data, range: iprp.payload).map(\.type).filter { $0 != "ipco" }
        }
        return r
    }
}

/// Opt-in : `CULLING_HEIC_SURVEY=<dossier de copies>` (dossier `culling-023-survey-*` exigé, hors `/Volumes/`).
/// Relevé anonyme : aucun nom, aucun chemin. Les copies ne sont pas écrites : leur SHA-256 est comparé avant et après.
/// Sortie : un objet JSON par ligne dans `CULLING_HEIC_SURVEY_LOG` (sous /tmp).
final class HEICAdmissionSurveyTests: XCTestCase {
    func testSurveyOfTemporaryCopies() throws {
        guard let raw = ProcessInfo.processInfo.environment["CULLING_HEIC_SURVEY"], !raw.isEmpty,
              let logPath = ProcessInfo.processInfo.environment["CULLING_HEIC_SURVEY_LOG"], logPath.hasPrefix("/tmp/") else {
            throw XCTSkip("Ignorée sans CULLING_HEIC_SURVEY=<dossier de copies> et CULLING_HEIC_SURVEY_LOG=/tmp/…")
        }
        let dir = URL(fileURLWithPath: raw, isDirectory: true).standardizedFileURL
        guard dir.lastPathComponent.hasPrefix("culling-023-survey-"), !dir.path.hasPrefix("/Volumes/") else {
            XCTFail("Dossier refusé : copie temporaire culling-023-survey-* attendue"); return
        }
        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".heic") && !$0.hasPrefix(".") }.sorted()
        var lines: [String] = []
        for name in names {
            let url = dir.appendingPathComponent(name)
            let data = try Data(contentsOf: url)
            let before = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            var r = ContainerInventory.survey(data)
            r["n"] = Int(name.dropFirst().prefix(3)) ?? -1
            r["size"] = data.count

            var xmp: [String: Any] = [:]
            var exifStars: Int?
            var exifHasNote = false
            var xmpToken = ExternalRatingToken.unreadable
            let map = ContainerInventory.xmpMap(data)
            if let reason = map.refusal { xmp["refusal"] = reason }
            if let link = map.links.first(where: { $0.targets == [map.primary ?? -1] }) {
                let item = Array(data[link.range])
                xmp["size"] = item.count
                xmp["tail"] = XPacketEdit.tailLength(item)
                let text = String(decoding: item, as: UTF8.self)
                xmp["hasKeywords"] = text.contains("dc:subject") || text.contains("<digiKam:TagsList") || text.contains("lr:hierarchicalSubject")
                xmp["hasPeople"] = text.contains("PersonInImage") || text.contains("mwg-rs:Regions") || text.contains("MP:RegionInfo")
                do {
                    let frame = try XPacketEdit.frame(item)
                    var margin = 0
                    var i = frame.endTagStart - 1
                    while i >= 0, [0x20, 0x0A, 0x0D, 0x09].contains(item[i]) { margin += 1; i -= 1 }
                    xmp["margin"] = margin
                    let parsed = try XPacketEdit.rdfRoot(item)
                    xmp["roles"] = parsed.fields.keys.map(\.rawValue).sorted()
                    xmp["descriptions"] = parsed.rdf.children.count
                    xmpToken = XPacketEdit.token(parsed.fields)
                    xmp["token"] = xmpToken.code
                } catch let failure as XPacketEdit.Refusal {
                    xmp["parseRefusal"] = failure.reason
                } catch { xmp["parseRefusal"] = "\(error)" }
            }
            r["xmp"] = xmp

            var exif: [String: Any] = [:]
            let located = ContainerInventory.exifItem(data)
            if let reason = located.refusal { exif["refusal"] = reason }
            else if let range = located.range {
                let item = Array(data[range])
                exif["size"] = item.count
                do {
                    let parsed = try ExifRatingEdit.parse(item)
                    exif["big"] = parsed.big
                    exif["ifd0Entries"] = parsed.entries.count
                    exif["hasRating"] = parsed.ratingIndex != nil
                    exif["hasPercent"] = parsed.percentIndex != nil
                    exifHasNote = parsed.ratingIndex != nil || parsed.percentIndex != nil
                    do { exifStars = try ExifRatingEdit.stars(item, parsed); exif["stars"] = exifStars as Any? ?? "absent" }
                    catch let failure as ExifRatingEdit.Refusal { exif["starsRefusal"] = failure.reason }
                } catch let failure as ExifRatingEdit.Refusal { exif["parseRefusal"] = failure.reason }
                catch { exif["parseRefusal"] = "\(error)" }
            } else { exif["absent"] = true }
            r["exif"] = exif

            for (label, rating) in [("sync4", Optional(4)), ("syncErase", nil)] as [(String, Int?)] {
                let outcome = NoteSync.apply(data, rating: rating, policy: .synchronise)
                r[label] = outcome.refusal ?? (outcome.exifTouched ? "ok+exif" : "ok")
                if let out = outcome.data {
                    // la longueur et les octets hors des deux items sont conservés par la voie du prototype
                    r[label + "Length"] = out.count == data.count
                }
            }

            let display = MetadataReader().readImage(at: url, fileExtension: "heic").rating
            r["display"] = display?.code ?? "nil"
            if exifHasNote {
                switch (display, exifStars) {
                case (.stars(let shown)?, let exif?) where shown == exif: r["exifConflict"] = "concordant"
                default: r["exifConflict"] = "masqué"
                }
            } else { r["exifConflict"] = "sans note Exif" }

            let after = SHA256.hash(data: try Data(contentsOf: url)).map { String(format: "%02x", $0) }.joined()
            r["copyUnchanged"] = before == after
            let json = try JSONSerialization.data(withJSONObject: r, options: [.sortedKeys])
            lines.append(String(decoding: json, as: UTF8.self))
        }
        try (lines.joined(separator: "\n") + "\n").write(toFile: logPath, atomically: true, encoding: .utf8)
        XCTAssertEqual(lines.count, names.count)
    }
}
