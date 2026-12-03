import CoreGraphics
import Foundation
import ImageIO

/// Réimplémentation locale des indicateurs de netteté et d'exposition.
/// Ce n'est pas une exécution du moteur Facet. Aucune ligne de ce dépôt n'est reprise.
/// Définitions : `specs/013-technical-reading/research.md`, voie retenue.
public enum TechnicalReading {
    public static let formulaID = "culling-swift/laplacian-interior-4/mean-shadow29-highlight225"
    /// Pixels déjà en mémoire, puis réduction de surface si le grand côté dépasse 1 600.
    public static let parameterID = "srgb8-white-matte-exif-long-edge-1600-area"
    /// Fichier dont ImageIO a déjà réduit le grand côté. Le gris, le laplacien et les seuils restent ceux de `parameterID`.
    public static let reducedParameterID = "srgb8-white-matte-exif-long-edge-1600-imageio"
    /// HEIC ou HEIF fixe admis. Même formule. Ce n'est pas un JPEG sRGB, et les nombres ne se comparent pas aux deux identifiants ci-dessus.
    public static let heifParameterID = "srgb8-white-matte-exif-long-edge-1600-imageio-heif"
    public static let longEdge = 1600
    public static let shadowMaximum = 29
    public static let highlightMinimum = 225
    /// Plafond du décodage complet, conservé pour les pixels déjà en mémoire. La lecture d'un fichier ne l'utilise pas :
    /// elle réduit pendant le décodage et s'arrête au plafond de la vue agrandie.
    public static let pixelLimit = 8_000_000
    public static let reducedDecodeCeiling = ViewerImageLoader.defaultPixelLimit
    public static let statement = "Variance du laplacien et proportions de tons. Ce n'est pas une décision."

    public struct Indicators: Equatable, Sendable {
        public var formulaID: String
        public var parameterID: String
        public var laplacianVariance: Double?
        public var meanLuminance: Double
        public var shadowProportion: Double
        public var highlightProportion: Double
        public var storedWidth: Int
        public var storedHeight: Int
        public var sourceWidth: Int
        public var sourceHeight: Int
        public var analyzedWidth: Int
        public var analyzedHeight: Int
        public var orientationTag: Int
        public var orientationApplied: Bool
        public var resized: Bool
    }

    public enum Failure: Error, Equatable {
        case missing
        case unreadable
        case unsupported
        case tooLarge
        /// Ancien code, conservé pour les lignes déjà enregistrées. La lecture ne le produit plus.
        case deepColor
        /// Le bitmap obtenu n'est pas l'image d'analyse sRGB 8 bits. `announcedBits` est la profondeur du fichier.
        case analysisBitmap(announcedBits: Int?, gainMapNoted: Bool)
        /// Le bitmap obtenu est encore Rec. 2100, PQ ou HLG. Aucun nombre.
        case hdrRange(gainMapNoted: Bool)
        /// Conteneur HEIC ou HEIF qui n'a pas exactement une image.
        case multipleImages
        /// La version du système n'est pas dans la liste essayée.
        case systemBranch
        /// Type, profondeur, orientation ou carte de gain illisibles. L'absence n'est pas supposée.
        case undetermined
    }

    /// Pixels sRGB 8 bits, opaques, déjà orientés, trois octets R, G, B par pixel, ligne par ligne depuis le haut.
    public static func measure(rgb: [UInt8], width: Int, height: Int) -> Indicators {
        let scaled = downsample(rgb, width: width, height: height, longEdge: longEdge)
        let gray = grayPlane(scaled.rgb, count: scaled.width * scaled.height)
        let exposure = exposureMeasures(gray)
        return Indicators(
            formulaID: formulaID,
            parameterID: parameterID,
            laplacianVariance: laplacianVariance(gray, width: scaled.width, height: scaled.height),
            meanLuminance: exposure.mean,
            shadowProportion: exposure.shadow,
            highlightProportion: exposure.highlight,
            storedWidth: width,
            storedHeight: height,
            sourceWidth: width,
            sourceHeight: height,
            analyzedWidth: scaled.width,
            analyzedHeight: scaled.height,
            orientationTag: 1,
            orientationApplied: false,
            resized: scaled.resized
        )
    }

    /// JPEG, PNG, ou HEIC/HEIF fixe admis. L'en-tête est lu sans pixels. Le type est celui décodé par ImageIO.
    /// Au-delà du plafond de la vue agrandie, rien n'est décodé. Sinon ImageIO fournit une image déjà orientée,
    /// au plus 1 600 px de grand côté, sans agrandissement. Le gris, le laplacien et les proportions sont
    /// ensuite ceux de `measure(rgb:)`. JPEG et PNG gardent leurs identifiants. Un HEIC déjà admis reçoit
    /// `heifParameterID`. Un candidat dont le bitmap et la version du système conviennent reçoit l'identifiant r2.
    public static func measure(file url: URL) throws -> Indicators {
        guard FileManager.default.fileExists(atPath: url.path) else { throw Failure.missing }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) > 0
        else { throw Failure.unreadable }
        let facts = TechnicalImageInspection.read(source)
        switch TechnicalAdmission.decide(facts) {
        case .jpegPNG:
            return try measureEstablished(url: url, heif: false)
        case .heifStill:
            return try measureEstablished(url: url, heif: true)
        case .analysisCandidate:
            return try measureAnalysisCandidate(url: url, source: source, facts: facts)
        case .multipleImages:
            throw Failure.multipleImages
        case .deepColor:
            throw Failure.analysisBitmap(announcedBits: announcedBits(facts.depth), gainMapNoted: facts.gainMap == .present)
        case .unsupported:
            throw Failure.unsupported
        case .undetermined:
            throw Failure.undetermined
        case .unreadable:
            throw Failure.unreadable
        }
    }

    private static func measureEstablished(url: URL, heif: Bool) throws -> Indicators {
        let header = try fileHeader(of: url)
        if header.weightedPixels > reducedDecodeCeiling { throw Failure.tooLarge }
        let thumbnail: LoadedImage
        do { thumbnail = try ImageDecoder.thumbnail(of: url, maxPixel: longEdge) } catch ImageDecodingError.missing {
            throw Failure.missing
        } catch {
            throw Failure.unreadable
        }
        if heif {
            if let refusal = TechnicalAdmission.refusalAfterDecode(thumbnail.cgImage) {
                throw refusal == .deepColor
                    ? Failure.analysisBitmap(announcedBits: header.bitDepth, gainMapNoted: false)
                    : Failure.undetermined
            }
            if !TechnicalAdmission.thumbnailFollowsOrientation(
                storedWidth: header.pixelWidth, storedHeight: header.pixelHeight, tag: header.orientation,
                thumbnailWidth: thumbnail.width, thumbnailHeight: thumbnail.height
            ) {
                throw Failure.undetermined
            }
        }
        return try finish(thumbnail.cgImage, header: header, parameterID: heif ? heifParameterID : nil)
    }

    /// Chaîne r2. L'index primaire est demandé. L'orientation vient d'ImageIO, une fois.
    /// Le dessin sRGB 8 bits et les formules ne changent pas.
    private static func measureAnalysisCandidate(url: URL, source: CGImageSource, facts: TechnicalAdmission.Facts) throws -> Indicators {
        guard AnalysisRenderPolicy.allowsCurrent else { throw Failure.systemBranch }
        let header = try fileHeader(of: url)
        if header.weightedPixels > reducedDecodeCeiling { throw Failure.tooLarge }
        let index = CGImageSourceGetPrimaryImageIndex(source)
        guard let image = CGImageSourceCreateThumbnailAtIndex(
            source, index, AnalysisRenderPolicy.thumbnailOptions() as CFDictionary
        ) else { throw Failure.unreadable }
        let observation = AnalysisRenderPolicy.bitmapGate(image)
        let noted = facts.gainMap == .present
        if observation.stillHDR {
            throw Failure.hdrRange(gainMapNoted: noted)
        }
        guard observation.accepts else {
            throw Failure.analysisBitmap(announcedBits: announcedBits(facts.depth), gainMapNoted: noted)
        }
        let tag = header.orientation
        if !TechnicalAdmission.thumbnailFollowsOrientation(
            storedWidth: header.pixelWidth, storedHeight: header.pixelHeight, tag: tag,
            thumbnailWidth: image.width, thumbnailHeight: image.height
        ) {
            throw Failure.undetermined
        }
        return try finish(image, header: header, parameterID: AnalysisRenderPolicy.parameterID)
    }

    private static func fileHeader(of url: URL) throws -> ImageHeader {
        do { return try ImageDecoder.header(of: url) } catch ImageDecodingError.missing {
            throw Failure.missing
        } catch {
            throw Failure.unreadable
        }
    }

    private static func announcedBits(_ depth: TechnicalAdmission.Depth) -> Int? {
        if case let .bits(bits) = depth { return bits }
        return nil
    }

    /// `parameterID` nil choisit l'identifiant JPEG/PNG selon la réduction, sans changer la formule.
    private static func finish(_ image: CGImage, header: ImageHeader, parameterID explicit: String?) throws -> Indicators {
        guard let bitmap = rgbBitmap(from: image) else { throw Failure.unreadable }
        var result = measure(rgb: bitmap.rgb, width: bitmap.width, height: bitmap.height)
        let scaled = result.analyzedWidth != header.orientedWidth || result.analyzedHeight != header.orientedHeight
        if let explicit {
            result.parameterID = explicit
        } else {
            result.parameterID = scaled ? reducedParameterID : parameterID
        }
        result.storedWidth = header.pixelWidth
        result.storedHeight = header.pixelHeight
        result.sourceWidth = header.orientedWidth
        result.sourceHeight = header.orientedHeight
        result.orientationTag = header.orientation
        result.orientationApplied = (2...8).contains(header.orientation)
        result.resized = scaled
        return result
    }

    static func orientedRGB(of url: URL) throws -> (rgb: [UInt8], width: Int, height: Int, tag: Int) {
        guard FileManager.default.fileExists(atPath: url.path) else { throw Failure.missing }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) > 0
        else { throw Failure.unreadable }
        let tag = (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
            .flatMap { $0[kCGImagePropertyOrientation] as? Int } ?? 1
        let turned = try orientedRGB(of: source, tag: tag)
        return (turned.rgb, turned.width, turned.height, (1...8).contains(tag) ? tag : 1)
    }

    private static func orientedRGB(of source: CGImageSource, tag: Int) throws -> (rgb: [UInt8], width: Int, height: Int, applied: Bool) {
        guard let image = CGImageSourceCreateImageAtIndex(
            source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        ) else { throw Failure.unreadable }
        guard let stored = rgbBitmap(from: image) else { throw Failure.unreadable }
        return orient(stored.rgb, width: stored.width, height: stored.height, tag: tag)
    }

    public static func exceedsPixelLimit(width: Int, height: Int, tag: Int = 1) -> Bool {
        let size = orientedDimensions(width: width, height: height, tag: tag)
        let (product, overflow) = size.width.multipliedReportingOverflow(by: size.height)
        return overflow || product > pixelLimit
    }

    /// Réduction de surface. `longEdge` est un paramètre d'essai : le produit utilise 1 600.
    static func downsample(_ rgb: [UInt8], width: Int, height: Int, longEdge: Int) -> (rgb: [UInt8], width: Int, height: Int, resized: Bool) {
        let fitted = fittedSize(width: width, height: height, longEdge: longEdge)
        guard fitted.width != width || fitted.height != height else {
            return (rgb, width, height, false)
        }
        var output = [UInt8](repeating: 0, count: fitted.width * fitted.height * 3)
        let sourceWidth = Double(width)
        let sourceHeight = Double(height)
        let destWidth = Double(fitted.width)
        let destHeight = Double(fitted.height)
        for y in 0..<fitted.height {
            let y0 = Double(y) * sourceHeight / destHeight
            let y1 = Double(y + 1) * sourceHeight / destHeight
            let rowStart = max(0, Int(y0.rounded(.down)))
            let rowEnd = min(height - 1, max(rowStart, Int(y1.rounded(.up)) - 1))
            for x in 0..<fitted.width {
                let x0 = Double(x) * sourceWidth / destWidth
                let x1 = Double(x + 1) * sourceWidth / destWidth
                let columnStart = max(0, Int(x0.rounded(.down)))
                let columnEnd = min(width - 1, max(columnStart, Int(x1.rounded(.up)) - 1))
                var red = 0.0, green = 0.0, blue = 0.0, cover = 0.0
                for row in rowStart...rowEnd {
                    let vertical = overlap(Double(row), Double(row + 1), y0, y1)
                    if vertical == 0 { continue }
                    for column in columnStart...columnEnd {
                        let weight = vertical * overlap(Double(column), Double(column + 1), x0, x1)
                        if weight == 0 { continue }
                        cover += weight
                        let index = (row * width + column) * 3
                        red += Double(rgb[index]) * weight
                        green += Double(rgb[index + 1]) * weight
                        blue += Double(rgb[index + 2]) * weight
                    }
                }
                let index = (y * fitted.width + x) * 3
                output[index] = byte(cover > 0 ? red / cover : 0)
                output[index + 1] = byte(cover > 0 ? green / cover : 0)
                output[index + 2] = byte(cover > 0 ? blue / cover : 0)
            }
        }
        return (output, fitted.width, fitted.height, true)
    }

    static func fittedSize(width: Int, height: Int, longEdge: Int) -> (width: Int, height: Int) {
        let long = max(width, height)
        guard long > longEdge, width > 0, height > 0, longEdge > 0 else { return (width, height) }
        if width >= height {
            return (longEdge, max(1, Int((Double(height) * Double(longEdge) / Double(width)).rounded())))
        }
        return (max(1, Int((Double(width) * Double(longEdge) / Double(height)).rounded())), longEdge)
    }

    static func orient(_ rgb: [UInt8], width: Int, height: Int, tag: Int) -> (rgb: [UInt8], width: Int, height: Int, applied: Bool) {
        guard (2...8).contains(tag) else { return (rgb, width, height, false) }
        let swaps = tag >= 5
        let destWidth = swaps ? height : width
        let destHeight = swaps ? width : height
        var output = [UInt8](repeating: 0, count: destWidth * destHeight * 3)
        for y in 0..<height {
            for x in 0..<width {
                let (dx, dy) = destination(x: x, y: y, width: width, height: height, tag: tag)
                let source = (y * width + x) * 3
                let dest = (dy * destWidth + dx) * 3
                output[dest] = rgb[source]
                output[dest + 1] = rgb[source + 1]
                output[dest + 2] = rgb[source + 2]
            }
        }
        return (output, destWidth, destHeight, true)
    }

    private static func destination(x: Int, y: Int, width: Int, height: Int, tag: Int) -> (Int, Int) {
        switch tag {
        case 2: return (width - 1 - x, y)
        case 3: return (width - 1 - x, height - 1 - y)
        case 4: return (x, height - 1 - y)
        case 5: return (y, x)
        case 6: return (height - 1 - y, x)
        case 7: return (height - 1 - y, width - 1 - x)
        case 8: return (y, width - 1 - x)
        default: return (x, y)
        }
    }

    private static func orientedDimensions(width: Int, height: Int, tag: Int) -> (width: Int, height: Int) {
        tag >= 5 && tag <= 8 ? (height, width) : (width, height)
    }

    static func gray(red: UInt8, green: UInt8, blue: UInt8) -> UInt8 {
        UInt8((77 * Int(red) + 150 * Int(green) + 29 * Int(blue) + 128) >> 8)
    }

    private static func grayPlane(_ rgb: [UInt8], count: Int) -> [UInt8] {
        var plane = [UInt8](repeating: 0, count: count)
        for pixel in 0..<count {
            let index = pixel * 3
            plane[pixel] = gray(red: rgb[index], green: rgb[index + 1], blue: rgb[index + 2])
        }
        return plane
    }

    private static func laplacianVariance(_ gray: [UInt8], width: Int, height: Int) -> Double? {
        guard width >= 3, height >= 3 else { return nil }
        var sum: Int64 = 0
        var sumOfSquares: Int64 = 0
        let n = Int64(width - 2) * Int64(height - 2)
        for y in 1..<(height - 1) {
            for x in 1..<(width - 1) {
                let center = Int(gray[y * width + x])
                let response = Int(gray[(y - 1) * width + x]) + Int(gray[(y + 1) * width + x])
                    + Int(gray[y * width + x - 1]) + Int(gray[y * width + x + 1]) - 4 * center
                let value = Int64(response)
                sum += value
                sumOfSquares += value * value
            }
        }
        let count = Double(n)
        let mean = Double(sum) / count
        return Double(sumOfSquares) / count - mean * mean
    }

    private static func exposureMeasures(_ gray: [UInt8]) -> (mean: Double, shadow: Double, highlight: Double) {
        var sum: Int64 = 0
        var shadow = 0
        var highlight = 0
        for value in gray {
            sum += Int64(value)
            if value <= UInt8(shadowMaximum) { shadow += 1 }
            if value >= UInt8(highlightMinimum) { highlight += 1 }
        }
        let count = Double(gray.count)
        return (Double(sum) / (count * 255), Double(shadow) / count, Double(highlight) / count)
    }

    static func rgbBitmap(from image: CGImage) -> (rgb: [UInt8], width: Int, height: Int)? {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0,
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var rgba = [UInt8](repeating: 255, count: width * height * 4)
        let drew = rgba.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .none
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drew else { return nil }
        var rgb = [UInt8](repeating: 0, count: width * height * 3)
        for pixel in 0..<(width * height) {
            let source = pixel * 4
            let alpha = Int(rgba[source + 3])
            let dest = pixel * 3
            // Bitmap prémultiplié : composer sur blanc = couleur + 255 − alpha.
            // Un fond déjà opaque (alpha 255) reste inchangé.
            rgb[dest] = UInt8(min(255, Int(rgba[source]) + 255 - alpha))
            rgb[dest + 1] = UInt8(min(255, Int(rgba[source + 1]) + 255 - alpha))
            rgb[dest + 2] = UInt8(min(255, Int(rgba[source + 2]) + 255 - alpha))
        }
        return (rgb, width, height)
    }

    private static func overlap(_ start: Double, _ end: Double, _ windowStart: Double, _ windowEnd: Double) -> Double {
        max(0, min(end, windowEnd) - max(start, windowStart))
    }

    private static func byte(_ value: Double) -> UInt8 {
        let rounded = Int(value.rounded())
        return UInt8(min(255, max(0, rounded)))
    }
}
