import CoreGraphics
import Foundation
import ImageIO

/// Versions dont le rendu r2 a réellement été exécuté.
/// Étendre cette liste n'exige pas de changer les formules.
/// Une version absente refuse, plutôt que d'annoncer une compatibilité.
public enum AnalysisRenderPolicy {
    public struct Branch: Equatable, Sendable {
        public var major: Int
        public var minor: Int
        public var patch: Int

        public init(major: Int, minor: Int, patch: Int) {
            self.major = major
            self.minor = minor
            self.patch = patch
        }
    }

    /// macOS 26.7.3, build observé 25G342. Le build n'ouvre pas une autre révision.
    public static let experimented = [Branch(major: 26, minor: 7, patch: 3)]

    public static let identifierPrefix = "srgb8-white-matte-exif-long-edge-1600-imageio-thumb-decode-to-sdr-luma-on-cg-srgb8-heif-r2-macos-"

    public static func allows(_ version: OperatingSystemVersion) -> Bool {
        experimented.contains {
            $0.major == version.majorVersion && $0.minor == version.minorVersion && $0.patch == version.patchVersion
        }
    }

    public static var allowsCurrent: Bool {
        allows(ProcessInfo.processInfo.operatingSystemVersion)
    }

    public static func parameterID(for version: OperatingSystemVersion) -> String {
        "\(identifierPrefix)\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
    }

    /// Identifiant du système qui exécute l'application. Il n'est admis que si `allowsCurrent` est vrai.
    public static var parameterID: String {
        parameterID(for: ProcessInfo.processInfo.operatingSystemVersion)
    }

    public static func isRenderIdentifier(_ value: String) -> Bool {
        value.hasPrefix(identifierPrefix)
    }

    /// Dictionnaire demandé à ImageIO. Le poser ne prouve pas que chaque clé a changé le bitmap.
    static func thumbnailOptions(maxPixel: Int = TechnicalReading.longEdge) -> [CFString: Any] {
        var options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldAllowFloat: false,
            kCGImageSourceDecodeRequest: kCGImageSourceDecodeToSDR,
        ]
        if #available(macOS 15, *) {
            options[kCGImageSourceGenerateImageSpecificLumaScaling] = true
        }
        return options
    }

    /// 8 bits, sans flottant, espace lu, transfert qui n'est pas Rec. 2100. Le large gamut ne refuse pas.
    struct BitmapGate: Equatable {
        var accepts: Bool
        var stillHDR: Bool
    }

    static func bitmapGate(_ image: CGImage) -> BitmapGate {
        let info = CGBitmapInfo(rawValue: image.bitmapInfo.rawValue)
        let space = image.colorSpace
        let stillHDR = (space.map(CGColorSpaceUsesITUR_2100TF) ?? false)
            || (space.map(CGColorSpaceIsPQBased) ?? false)
            || (space.map(CGColorSpaceIsHLGBased) ?? false)
        let accepts = image.bitsPerComponent == 8
            && !info.contains(.floatComponents)
            && space != nil
            && !stillHDR
        return BitmapGate(accepts: accepts, stillHDR: stillHDR)
    }
}
