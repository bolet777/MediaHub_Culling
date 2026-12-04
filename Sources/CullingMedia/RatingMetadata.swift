import CullingCore
import Foundation
import ImageIO

/// Lecture de `xmp:Rating`. `ISOSpeedRatings` n'est pas une note.
enum RatingMetadata {
    static func token(in metadata: CGImageMetadata) -> ExternalRatingToken {
        var xmp: String?
        var microsoft: String?
        var acdsee: String?
        let tags = (CGImageMetadataCopyTags(metadata) as? [CGImageMetadataTag]) ?? []
        for tag in tags {
            let name = (CGImageMetadataTagCopyName(tag) as String?) ?? ""
            let prefix = CGImageMetadataTagCopyPrefix(tag) as String?
            let namespace = CGImageMetadataTagCopyNamespace(tag) as String?
            let value = string(of: tag)
            if isXMP(prefix: prefix, name: name, namespace: namespace), xmp == nil {
                xmp = value
            } else if isMicrosoft(prefix: prefix, name: name, namespace: namespace), microsoft == nil {
                microsoft = value
            } else if isACDSee(prefix: prefix, name: name, namespace: namespace), acdsee == nil {
                acdsee = value
            }
        }
        return ExternalRatingRules.token(xmp: xmp, microsoft: microsoft, acdsee: acdsee)
    }

    private static func isXMP(prefix: String?, name: String, namespace: String?) -> Bool {
        name == "Rating" && (prefix == "xmp" || namespace == "http://ns.adobe.com/xap/1.0/")
    }

    private static func isMicrosoft(prefix: String?, name: String, namespace: String?) -> Bool {
        name == "Rating" && (prefix == "MicrosoftPhoto" || namespace == espaceMicrosoftPhoto || namespace == espaceMicrosoftPhoto + "/")
    }

    private static func isACDSee(prefix: String?, name: String, namespace: String?) -> Bool {
        name.caseInsensitiveCompare("rating") == .orderedSame
            && (prefix == "acdsee" || namespace == "http://ns.acdsee.com/iptc/1.0/")
    }

    private static func string(of tag: CGImageMetadataTag) -> String? {
        guard let value = CGImageMetadataTagCopyValue(tag) else { return nil }
        if let text = value as? String { return text }
        if let number = value as? NSNumber { return number.stringValue }
        return nil
    }
}
