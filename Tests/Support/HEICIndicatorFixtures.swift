import CullingMedia
import CoreGraphics
import Foundation
import ImageIO

/// Compte rendu des fixtures HEIC. Un fichier accepté par le décodeur n'est pas une variante vérifiée.
public enum HEICFixtureLedger {
    public enum Kind: String, Equatable, Sendable {
        case syntheticHEIC
        case encoderHEIF
        case adaptedContainer
        case deviceNotUsed
    }

    public struct Line: Equatable, Sendable {
        public var kind: Kind
        public var produced: Bool
        public var decoderType: String?
        public var decoderAcceptedStill: Bool
        public var verifiedEncoderHEIF: Bool
        public var verifiedDevicePhoto: Bool
        public var note: String
    }

    public static func line(
        kind: Kind, produced: Bool, decoderType: String?, decoderAcceptedStill: Bool
    ) -> Line {
        let verifiedHEIF = kind == .encoderHEIF && produced && decoderType == "public.heif"
        let note: String
        switch kind {
        case .syntheticHEIC:
            note = produced
                ? "HEIC synthétique temporaire. Ce n'est pas une photo d'iPhone ni d'appareil."
                : "HEIC synthétique non produit : l'encodeur manque. Rien n'est téléchargé."
        case .encoderHEIF:
            note = verifiedHEIF
                ? "HEIF produit par l'encodeur du système. Ce n'est pas un fichier d'appareil."
                : "HEIF d'encodeur non produit, ou le décodeur n'annonce pas public.heif. Un conteneur adapté ne le remplace pas."
        case .adaptedContainer:
            note = produced
                ? "Conteneur adapté : marque ftyp passée à mif1. Même si le décodeur l'accepte, ce n'est pas un HEIF vérifié ni une photo d'appareil."
                : "Pas de conteneur adapté dans ce dossier. Un HEIC dont on a seulement changé la marque ne prouve pas un HEIF."
        case .deviceNotUsed:
            note = "Aucun fichier d'iPhone ou d'appareil n'est ouvert par ces essais."
        }
        return Line(
            kind: kind, produced: produced, decoderType: decoderType,
            decoderAcceptedStill: produced && decoderAcceptedStill,
            verifiedEncoderHEIF: verifiedHEIF, verifiedDevicePhoto: false, note: note
        )
    }
}

public enum HEICFixtureError: Error, Equatable {
    case encoderMissing
}

/// Images synthétiques temporaires. Jamais une photothèque, jamais un téléchargement.
public enum HEICIndicatorFixtures {
    public struct Written: Equatable {
        public var typeIdentifier: String?
        public var imageCount: Int
        public var depth: TechnicalAdmission.Depth
        public var gainMap: TechnicalAdmission.GainMap
        public var orientation: TechnicalAdmission.Orientation
        public var decision: TechnicalAdmission.Decision
    }

    public static func encoderAvailable(_ type: String = "public.heic") -> Bool {
        let data = NSMutableData()
        return CGImageDestinationCreateWithData(data, type as CFString, 1, nil) != nil
    }

    @discardableResult
    public static func write(
        to url: URL, type: String, width: Int = 32, height: Int = 24, shade: Double = 0.5,
        orientation: Int? = nil, bits: Int = 8, depthProperty: Int? = nil,
        attachGainMap: Bool = false, frames: Int = 1
    ) -> Written? {
        let count = max(1, frames)
        guard let image = makeImage(width: width, height: height, shade: shade, bits: bits),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, type as CFString, count, nil)
        else { return nil }
        var properties: [CFString: Any] = [:]
        if let orientation { properties[kCGImagePropertyOrientation] = orientation }
        if let depthProperty { properties[kCGImagePropertyDepth] = depthProperty }
        for _ in 0..<count {
            CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        }
        if attachGainMap {
            let info: [CFString: Any] = [
                kCGImageAuxiliaryDataInfoData: Data(repeating: 0, count: 64) as CFData,
                kCGImageAuxiliaryDataInfoDataDescription: [
                    kCGImagePropertyWidth: 2,
                    kCGImagePropertyHeight: 2,
                    kCGImagePropertyBytesPerRow: 8,
                ] as CFDictionary,
            ]
            CGImageDestinationAddAuxiliaryDataInfo(
                destination, kCGImageAuxiliaryDataTypeHDRGainMap, info as CFDictionary
            )
        }
        guard CGImageDestinationFinalize(destination) else { return nil }
        return inspect(url)
    }

    /// Copie dont la marque principale `ftyp` devient `mif1`. Contre-exemple, pas une preuve.
    public static func writeAdaptedContainer(from source: URL, to url: URL) -> Written? {
        guard var data = try? Data(contentsOf: source),
              let ftyp = data.range(of: Data("ftyp".utf8)),
              data.count >= ftyp.upperBound + 4 else { return nil }
        data.replaceSubrange(ftyp.upperBound..<(ftyp.upperBound + 4), with: Data("mif1".utf8))
        guard (try? data.write(to: url)) != nil else { return nil }
        return inspect(url)
    }

    public static func inspect(_ url: URL) -> Written? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return nil }
        let facts = TechnicalImageInspection.read(source)
        return Written(
            typeIdentifier: facts.typeIdentifier, imageCount: facts.imageCount ?? 0,
            depth: facts.depth, gainMap: facts.gainMap, orientation: facts.orientation,
            decision: TechnicalAdmission.decide(facts)
        )
    }

    public struct Demo: Equatable {
        public var limitFileName: String
        public var limitNote: String
        public var lines: [HEICFixtureLedger.Line]
    }

    /// Dossier de démonstration : HEIC synthétique, JPEG, et soit une limite fabriquée, soit un fichier tronqué.
    public static func prepareDemo(_ library: TemporaryLibrary) throws -> Demo {
        guard encoderAvailable() else { throw HEICFixtureError.encoderMissing }
        let ordinary = library.url("ordinaire.heic")
        guard write(to: ordinary, type: "public.heic", shade: 0.45) != nil else { throw HEICFixtureError.encoderMissing }
        guard write(to: library.url("plat.jpg"), type: "public.jpeg", shade: 0.45) != nil else {
            throw HEICFixtureError.encoderMissing
        }
        let limit = try writeLimit(in: library, ordinary: ordinary)
        let inspected = inspect(ordinary)
        var lines = [
            HEICFixtureLedger.line(
                kind: .syntheticHEIC, produced: true, decoderType: inspected?.typeIdentifier,
                decoderAcceptedStill: inspected?.decision == .heifStill
            ),
            HEICFixtureLedger.line(kind: .encoderHEIF, produced: false, decoderType: nil, decoderAcceptedStill: false),
            HEICFixtureLedger.line(kind: .adaptedContainer, produced: false, decoderType: nil, decoderAcceptedStill: false),
            HEICFixtureLedger.line(kind: .deviceNotUsed, produced: false, decoderType: nil, decoderAcceptedStill: false),
        ]
        let heifURL = library.url("essai-heif.heif")
        if encoderAvailable("public.heif"),
           let heif = write(to: heifURL, type: "public.heif", shade: 0.3),
           heif.typeIdentifier == "public.heif" {
            lines[1] = HEICFixtureLedger.line(
                kind: .encoderHEIF, produced: true, decoderType: heif.typeIdentifier,
                decoderAcceptedStill: heif.decision == .heifStill
            )
        } else {
            try? FileManager.default.removeItem(at: heifURL)
        }
        let text = ([
            "Contrôle 3 : \(limit.name).",
            limit.note,
            "Aucun de ces fichiers n'est une photo d'iPhone ou d'appareil.",
        ] + lines.map(\.note)).joined(separator: "\n") + "\n"
        try Data(text.utf8).write(to: library.url("compte-rendu.txt"))
        try KeywordFixtures.writeDemoMarker(in: library)
        return Demo(limitFileName: limit.name, limitNote: limit.note, lines: lines)
    }

    private static func writeLimit(in library: TemporaryLibrary, ordinary: URL) throws -> (name: String, note: String) {
        let candidate = library.url("limite.heic")
        let attempts: [() -> Written?] = [
            { write(to: candidate, type: "public.heic", bits: 16, depthProperty: 16) },
            { write(to: candidate, type: "public.heic", depthProperty: 10) },
            { write(to: candidate, type: "public.heic", attachGainMap: true) },
        ]
        for attempt in attempts {
            try? FileManager.default.removeItem(at: candidate)
            if let written = attempt(), written.decision == .analysisCandidate {
                return ("limite.heic", limitNote(written))
            }
        }
        try? FileManager.default.removeItem(at: candidate)
        var data = try Data(contentsOf: ordinary)
        if data.count > 48 { data = data.prefix(48) }
        try data.write(to: library.url("tronque.heic"))
        return (
            "tronque.heic",
            "Fichier HEIC coupé. Ni une profondeur supérieure à 8 bits ni une carte de gain n'ont pu être fabriquées."
        )
    }

    private static func limitNote(_ written: Written) -> String {
        switch written.gainMap {
        case .present:
            return "limite.heic : carte de gain détectée sur un HEIC synthétique. Ce n'est pas un HDR d'iPhone."
        case .notReported, .undetermined:
            return "limite.heic : l'en-tête annonce \(depthPhrase(written.depth)). Ce n'est pas un fichier d'appareil. Aucune carte de gain réelle n'a été écrite."
        }
    }

    private static func depthPhrase(_ depth: TechnicalAdmission.Depth) -> String {
        switch depth {
        case .propertyAbsent: return "une profondeur non déterminée"
        case let .bits(bits): return "\(bits) bits"
        case .unreadable: return "une profondeur illisible"
        }
    }

    private static func makeImage(width: Int, height: Int, shade: Double, bits: Int) -> CGImage? {
        let info: UInt32 = bits > 8
            ? CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue
            : CGImageAlphaInfo.noneSkipLast.rawValue
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: bits, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info
        ) else { return nil }
        let level = CGFloat(min(1, max(0, shade)))
        context.setFillColor(red: level, green: level, blue: level, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }
}
