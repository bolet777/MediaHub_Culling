import CoreGraphics
import Foundation
import ImageIO

/// Admission d'une image à la lecture technique, sans pixels et sans fichier.
/// JPEG et PNG ne sont pas reclassés : leur profondeur et leur carte de gain ne changent pas la slice 013.
/// HEIC et HEIF fixes déjà en 8 bits, sans carte rapportée, gardent leur admission.
/// Une carte présente, ou une profondeur annoncée au-dessus de 8 bits, devient un candidat :
/// le bitmap obtenu décide, pas la ressemblance avec un fichier déjà vu.
/// Plusieurs images ne sont pas une séquence. Une information illisible ne devient pas 8 bits.
/// Une clé de profondeur absente n'est pas lue comme 8 bits.
public enum TechnicalAdmission {
    public enum Decision: Equatable, Sendable {
        case jpegPNG
        case heifStill
        /// En-tête connu, une seule image, carte présente ou profondeur au-dessus de 8 bits.
        /// Ce n'est pas encore une lecture : le bitmap et la version du système décident.
        case analysisCandidate
        case deepColor
        /// Conteneur HEIC ou HEIF qui n'a pas exactement une image. Pas une séquence nommée.
        case multipleImages
        case unsupported
        case undetermined
        case unreadable
    }

    /// `propertyAbsent` : `kCGImagePropertyDepth` n'est pas dans l'en-tête ImageIO.
    /// Pour un HEIC ou un HEIF, la décision est `undetermined`. Aucune analyse du conteneur ne la remplace.
    /// Une valeur illisible n'entre pas dans cet état. JPEG et PNG ne sont pas reclassés par cette clé.
    public enum Depth: Equatable, Sendable {
        case propertyAbsent
        case bits(Int)
        case unreadable
    }

    /// `notReported` : source complète, aucune carte de gain connue, aucune auxiliaire inconnue.
    /// ImageIO peut répondre `nil` aussi bien pour une absence que pour une erreur : cet état n'est posé
    /// que si la source est complète et que la liste d'auxiliaires a pu être lue. Il ne prouve pas qu'un
    /// fichier d'appareil est dépourvu de HDR.
    public enum GainMap: Equatable, Sendable {
        case notReported
        case present
        case undetermined
    }

    /// `propertyAbsent` : défaut EXIF documenté, étiquette 1. Une valeur hors 1…8 est illisible.
    public enum Orientation: Equatable, Sendable {
        case propertyAbsent
        case tag(Int)
        case unreadable
    }

    public enum Readiness: Equatable, Sendable {
        case complete
        case notComplete
    }

    public struct Facts: Equatable, Sendable {
        public var imageCount: Int?
        public var typeIdentifier: String?
        public var depth: Depth
        public var gainMap: GainMap
        public var orientation: Orientation
        public var hasPixelSize: Bool
        public var readiness: Readiness

        public init(
            imageCount: Int?, typeIdentifier: String?, depth: Depth, gainMap: GainMap,
            orientation: Orientation, hasPixelSize: Bool, readiness: Readiness
        ) {
            self.imageCount = imageCount
            self.typeIdentifier = typeIdentifier
            self.depth = depth
            self.gainMap = gainMap
            self.orientation = orientation
            self.hasPixelSize = hasPixelSize
            self.readiness = readiness
        }
    }

    public static func decide(_ facts: Facts) -> Decision {
        guard let count = facts.imageCount, count > 0 else { return .unreadable }
        switch facts.typeIdentifier {
        case "public.jpeg", "public.png":
            return .jpegPNG
        case "public.heic", "public.heif":
            if facts.readiness != .complete { return .unreadable }
            if count != 1 { return .multipleImages }
            return heifStill(facts)
        case nil:
            return facts.readiness == .complete ? .undetermined : .unreadable
        default:
            return .unsupported
        }
    }

    /// Contrôle du bitmap déjà décodé, avant le dessin sRGB. Réservé au HEIC/HEIF admis par l'en-tête.
    /// `nil` : 8 bits, pas de composantes flottantes, le dessin sRGB existant peut suivre.
    public static func refusalAfterDecode(_ image: CGImage) -> Decision? {
        let info = CGBitmapInfo(rawValue: image.bitmapInfo.rawValue)
        if info.contains(.floatComponents) { return .deepColor }
        if image.bitsPerComponent > 8 { return .deepColor }
        if image.bitsPerComponent != 8 { return .undetermined }
        return nil
    }

    /// La vignette a-t-elle le sens de l'image redressée ? Tags 5 à 8 seulement, image non carrée.
    /// Un miroir (2 à 4) ne se voit pas aux dimensions : l'en-tête reste la source, comme pour JPEG.
    public static func thumbnailFollowsOrientation(storedWidth: Int, storedHeight: Int, tag: Int, thumbnailWidth: Int, thumbnailHeight: Int) -> Bool {
        guard (5...8).contains(tag), storedWidth != storedHeight, storedWidth > 0, storedHeight > 0,
              thumbnailWidth > 0, thumbnailHeight > 0 else { return true }
        let orientedLandscape = tag >= 5 ? storedHeight >= storedWidth : storedWidth >= storedHeight
        let thumbnailLandscape = thumbnailWidth >= thumbnailHeight
        return orientedLandscape == thumbnailLandscape
    }

    private static func heifStill(_ facts: Facts) -> Decision {
        if !facts.hasPixelSize { return .unreadable }
        if case .undetermined = facts.gainMap { return .undetermined }
        let depthBits: Int
        switch facts.depth {
        case let .bits(bits) where bits == 8 || bits > 8:
            depthBits = bits
        case .propertyAbsent, .bits, .unreadable:
            return .undetermined
        }
        switch facts.orientation {
        case .propertyAbsent, .tag:
            break
        case .unreadable:
            return .undetermined
        }
        if case .present = facts.gainMap { return .analysisCandidate }
        if depthBits > 8 { return .analysisCandidate }
        if case .notReported = facts.gainMap { return .heifStill }
        return .undetermined
    }
}

/// Lecture de l'en-tête ImageIO. Le type vient de `CGImageSourceGetType`, jamais de l'extension.
public enum TechnicalImageInspection {
    public static func read(_ source: CGImageSource) -> TechnicalAdmission.Facts {
        let type = CGImageSourceGetType(source) as String?
        let count = CGImageSourceGetCount(source)
        let readiness: TechnicalAdmission.Readiness = CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete
            ? .complete : .notComplete
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, [kCGImageSourceShouldCache: false] as CFDictionary)
            as? [CFString: Any]
        let heif = type == "public.heic" || type == "public.heif"
        return TechnicalAdmission.Facts(
            imageCount: count,
            typeIdentifier: type,
            depth: depth(in: properties),
            gainMap: heif ? gainMap(source, properties: properties, readiness: readiness) : .notReported,
            orientation: orientation(in: properties),
            hasPixelSize: pixelSize(in: properties),
            readiness: readiness
        )
    }

    private static func depth(in properties: [CFString: Any]?) -> TechnicalAdmission.Depth {
        guard let properties else { return .unreadable }
        guard let raw = properties[kCGImagePropertyDepth] else { return .propertyAbsent }
        guard let bits = exactInteger(raw), bits > 0 else { return .unreadable }
        return .bits(bits)
    }

    private static func orientation(in properties: [CFString: Any]?) -> TechnicalAdmission.Orientation {
        guard let properties else { return .unreadable }
        guard let raw = properties[kCGImagePropertyOrientation] else { return .propertyAbsent }
        guard let tag = exactInteger(raw), (1...8).contains(tag) else { return .unreadable }
        return .tag(tag)
    }

    private static func pixelSize(in properties: [CFString: Any]?) -> Bool {
        guard let properties,
              let widthRaw = properties[kCGImagePropertyPixelWidth],
              let heightRaw = properties[kCGImagePropertyPixelHeight],
              let width = exactInteger(widthRaw), let height = exactInteger(heightRaw),
              width > 0, height > 0 else { return false }
        return true
    }

    /// Entier exact. Un `Int` et un `NSNumber` entier sont lus ; une fraction ou un texte ne deviennent pas 8.
    private static func exactInteger(_ raw: Any) -> Int? {
        if let value = raw as? Int { return value }
        if let number = raw as? NSNumber {
            let value = number.intValue
            if number.doubleValue == Double(value) { return value }
        }
        return nil
    }

    private static func gainMap(
        _ source: CGImageSource, properties: [CFString: Any]?, readiness: TechnicalAdmission.Readiness
    ) -> TechnicalAdmission.GainMap {
        if readiness != .complete { return .undetermined }
        guard let properties else { return .undetermined }
        let listed = auxiliaryNames(in: properties)
        if case .unreadable = listed { return .undetermined }
        let names = listed.names
        if names.contains(where: isGainMapType) { return .present }
        for type in gainMapTypeIdentifiers where CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, type) != nil {
            return .present
        }
        if names.contains(where: { !isGainMapType($0) && !isKnownNonGainAuxiliary($0) }) {
            return .undetermined
        }
        return .notReported
    }

    private enum AuxiliaryList {
        case absent
        case names([String])
        case unreadable

        var names: [String] {
            if case let .names(values) = self { return values }
            return []
        }
    }

    private static func auxiliaryNames(in properties: [CFString: Any]) -> AuxiliaryList {
        var names: [String] = []
        if let raw = properties[kCGImagePropertyAuxiliaryDataType] {
            guard let direct = raw as? String else { return .unreadable }
            names.append(direct)
        }
        guard let raw = properties[kCGImagePropertyAuxiliaryData] else {
            return names.isEmpty ? .absent : .names(names)
        }
        let listed: [String]
        if let items = raw as? [[CFString: Any]] {
            listed = items.compactMap { $0[kCGImagePropertyAuxiliaryDataType] as? String }
        } else if let items = raw as? [NSDictionary] {
            listed = items.compactMap { $0[kCGImagePropertyAuxiliaryDataType] as? String }
        } else {
            return .unreadable
        }
        return .names(names + listed)
    }

    private static var gainMapTypeIdentifiers: [CFString] {
        var types = [kCGImageAuxiliaryDataTypeHDRGainMap]
        if #available(macOS 15, *) {
            types.append(kCGImageAuxiliaryDataTypeISOGainMap)
        }
        return types
    }

    private static func isGainMapType(_ name: String) -> Bool {
        gainMapTypeIdentifiers.contains { ($0 as String) == name }
    }

    private static func isKnownNonGainAuxiliary(_ name: String) -> Bool {
        let known: [CFString] = [
            kCGImageAuxiliaryDataTypeDepth,
            kCGImageAuxiliaryDataTypeDisparity,
            kCGImageAuxiliaryDataTypePortraitEffectsMatte,
            kCGImageAuxiliaryDataTypeSemanticSegmentationSkinMatte,
            kCGImageAuxiliaryDataTypeSemanticSegmentationHairMatte,
            kCGImageAuxiliaryDataTypeSemanticSegmentationTeethMatte,
            kCGImageAuxiliaryDataTypeSemanticSegmentationGlassesMatte,
            kCGImageAuxiliaryDataTypeSemanticSegmentationSkyMatte,
        ]
        return known.contains { ($0 as String) == name }
    }
}
