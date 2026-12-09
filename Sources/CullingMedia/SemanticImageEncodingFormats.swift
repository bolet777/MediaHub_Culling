import Foundation

/// Formats admis pour l’indexation sémantique image (slice 041, HEIC/HEIF en slice 042).
public enum SemanticImageEncodingFormats {
    public static let admittedExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "heif"]
    public static let encoderRefusedExtensions: Set<String> = ["dng", "tif", "tiff", "gif", "webp"]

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

    /// Ancienne ligne `unsupported` avec raison `encoder-refuses-*` : ré-analysable si l’extension est désormais admise.
    public static func shouldReencodeFormerEncoderRefusal(failureReason: String?, extension ext: String) -> Bool {
        guard admits(extension: ext) else { return false }
        guard let reason = failureReason, reason.hasPrefix("encoder-refuses-") else { return false }
        let refused = String(reason.dropFirst("encoder-refuses-".count)).lowercased()
        return admittedExtensions.contains(refused)
    }
}