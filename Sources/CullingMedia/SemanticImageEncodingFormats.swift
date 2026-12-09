import Foundation

/// Formats admis pour l’indexation sémantique image (slice 041).
public enum SemanticImageEncodingFormats {
    public static let admittedExtensions: Set<String> = ["jpg", "jpeg", "png"]
    public static let encoderRefusedExtensions: Set<String> = ["dng", "heic", "heif", "tif", "tiff", "gif", "webp"]

    public static func admits(extension ext: String) -> Bool {
        admittedExtensions.contains(ext.lowercased())
    }

    public static func unsupportedReason(forExtension ext: String) -> String {
        let lower = ext.lowercased()
        if encoderRefusedExtensions.contains(lower) {
            return "encoder-refuses-\(lower)"
        }
        return "format-\(lower)-unsupported"
    }
}