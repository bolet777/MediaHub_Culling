import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Slice 085 : images synthétiques géolocalisées. Constats CT-1 : ImageIO écrit des valeurs sans signe (un négatif
/// devient `0`), ajoute `N`/`E` à une position sans référence et ramène la longitude à 180 ; une fixture du sud ou
/// de l'ouest s'écrit donc en valeur absolue avec `S` ou `W`.
public enum GPSFixtures {
    public static func gps(_ latitude: Double, _ latitudeRef: String, _ longitude: Double, _ longitudeRef: String)
        -> [CFString: Any] {
        [
            kCGImagePropertyGPSLatitude: latitude, kCGImagePropertyGPSLatitudeRef: latitudeRef,
            kCGImagePropertyGPSLongitude: longitude, kCGImagePropertyGPSLongitudeRef: longitudeRef,
        ]
    }

    /// Image 64 × 48 écrite par ImageIO avec ces propriétés (GPS, EXIF…).
    public static func image(_ type: UTType, properties: [CFString: Any]) throws -> Data {
        let image = try TemporaryLibrary.makeImage(width: 64, height: 48, shade: 0.5)
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else {
            throw NSError(domain: "GPSFixtures", code: 1)
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw NSError(domain: "GPSFixtures", code: 2) }
        return data as Data
    }

    /// Ajoute un segment APP1 XMP (`exif:GPSLatitude`, `exif:GPSLongitude`) après les segments APPn d'un JPEG, sans
    /// passer par ImageIO, qui recopierait le GPS EXIF dans le XMP.
    public static func insertingXMPPosition(into jpeg: Data, latitude: String, longitude: String) -> Data {
        var bytes = [UInt8](jpeg)
        let packet = """
            <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">\
            <rdf:Description rdf:about="" xmlns:exif="http://ns.adobe.com/exif/1.0/" \
            exif:GPSLatitude="\(latitude)" exif:GPSLongitude="\(longitude)"/></rdf:RDF></x:xmpmeta>
            """
        let payload = Array("http://ns.adobe.com/xap/1.0/\0".utf8) + Array(packet.utf8)
        let length = payload.count + 2
        let segment: [UInt8] = [0xFF, 0xE1, UInt8(length >> 8), UInt8(length & 0xFF)] + payload
        var index = 2
        while index + 3 < bytes.count, bytes[index] == 0xFF, (0xE0 ... 0xEF).contains(bytes[index + 1]) {
            index += 2 + Int(bytes[index + 2]) << 8 + Int(bytes[index + 3])
        }
        bytes.insert(contentsOf: segment, at: index)
        return Data(bytes)
    }
}
