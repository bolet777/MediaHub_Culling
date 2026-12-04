import CoreGraphics
import Foundation
import ImageIO

/// HEIC décodables fabriqués par l'encodeur du système, pour la tranche 023 : image de 160 × 120, avec ou sans
/// XMP, avec ou sans carte de gain HDR. Aucun fichier réel, aucun catalogue personnel.
public enum HEICWriteFixtures {
    public enum Unavailable: Error { case encoder }

    public static func heic(shade: Double = 0.4, xmp: Bool = false, gainMap: Bool = true) throws -> Data {
        let width = 160, height = 120
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw Unavailable.encoder }
        for y in 0..<height {
            let t = CGFloat(y) / CGFloat(height)
            context.setFillColor(red: t, green: CGFloat(shade), blue: 1 - t, alpha: 1)
            context.fill(CGRect(x: 0, y: y, width: width, height: 1))
        }
        guard let image = context.makeImage() else { throw Unavailable.encoder }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.heic" as CFString, 1, nil) else { throw Unavailable.encoder }
        if xmp {
            let packet = "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\"><rdf:Description rdf:about=\"\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><dc:title>Spécimen</dc:title></rdf:Description></rdf:RDF></x:xmpmeta>"
            guard let metadata = CGImageMetadataCreateFromXMPData(Data(packet.utf8) as CFData) else { throw Unavailable.encoder }
            CGImageDestinationAddImageAndMetadata(destination, image, metadata, [kCGImagePropertyOrientation: 1] as CFDictionary)
        } else {
            CGImageDestinationAddImage(destination, image, nil)
        }
        if gainMap {
            let gainWidth = 80, gainHeight = 60
            let pixels = Data((0..<(gainWidth * gainHeight)).map { UInt8(truncatingIfNeeded: $0 / gainWidth * 3) })
            let gainMetadata = CGImageMetadataCreateMutable()
            guard CGImageMetadataRegisterNamespaceForPrefix(gainMetadata, "http://ns.apple.com/HDRGainMap/1.0/" as CFString, "HDRGainMap" as CFString, nil),
                  let tag = CGImageMetadataTagCreate("http://ns.apple.com/HDRGainMap/1.0/" as CFString, "HDRGainMap" as CFString, "HDRGainMapVersion" as CFString, .string, "65536" as CFTypeRef),
                  CGImageMetadataSetTagWithPath(gainMetadata, nil, "HDRGainMap:HDRGainMapVersion" as CFString, tag) else { throw Unavailable.encoder }
            let info: [CFString: Any] = [
                kCGImageAuxiliaryDataInfoData: pixels as CFData,
                kCGImageAuxiliaryDataInfoDataDescription: ["Width": gainWidth, "Height": gainHeight, "BytesPerRow": gainWidth, "PixelFormat": 0x4C303038] as [String: Any],
                kCGImageAuxiliaryDataInfoMetadata: gainMetadata,
            ]
            CGImageDestinationAddAuxiliaryDataInfo(destination, kCGImageAuxiliaryDataTypeHDRGainMap, info as CFDictionary)
        }
        guard CGImageDestinationFinalize(destination) else { throw Unavailable.encoder }
        return data as Data
    }

    /// Octets décodés de la carte de gain par ImageIO : vides s'il n'y en a pas, `nil` si le fichier ne se lit pas.
    public static func gainMapBytes(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        guard let info = CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kCGImageAuxiliaryDataTypeHDRGainMap) as? [CFString: Any],
              let bytes = info[kCGImageAuxiliaryDataInfoData] as? Data else { return Data() }
        return bytes
    }

    /// Pixels de l'image principale, 8 bits RGBA.
    public static func pixels(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.data.map { Data(bytes: $0, count: image.width * image.height * 4) }
    }
}
