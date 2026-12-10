import CullingCore
import CullingMedia
import Darwin
import Foundation
import XCTest

/// Mesures slice 045 (M2–M5). Sauté sans `MEDIAHUB_EMBEDDED_SEMANTIC_MEASURES=1`.
///
/// Lit `.vendor/semantic-msiglip-paquet-v2` (ou `MEDIAHUB_EMBEDDED_SEMANTIC_MEASURES_ROOT`)
/// sans y écrire : le cache et le marqueur de la mesure « cache » vont dans un dossier temporaire.
final class EmbeddedSemanticPackageMeasuresOptInTests: XCTestCase {
    func testEmbeddedSemanticPackageMeasuresOptIn() async throws {
        guard ProcessInfo.processInfo.environment["MEDIAHUB_EMBEDDED_SEMANTIC_MEASURES"] == "1" else {
            throw XCTSkip("MEDIAHUB_EMBEDDED_SEMANTIC_MEASURES=1")
        }

        let package = try packageRoot()
        let before = try Self.treeSignature(package)
        let scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("embedded-semantic-measures-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }

        let shaStart = CFAbsoluteTimeGetCurrent()
        let verified = try SemanticPackageIntegrity.verifyManifestFingerprints(at: package)
        let shaFull = CFAbsoluteTimeGetCurrent() - shaStart

        let markerRoot = scratch.appendingPathComponent("marker-only", isDirectory: true)
        try FileManager.default.createDirectory(at: markerRoot, withIntermediateDirectories: true)
        let buildRef = "045-measures"
        try SemanticPackageIntegrity.writeIntegrityMarker(
            SemanticModelBundleIntegrityMarker(
                packageID: verified.packageID,
                imageManifestSHA256: verified.imageManifestSHA256,
                textManifestSHA256: verified.textManifestSHA256,
                artifactManifestDigest: verified.artifactManifestDigest,
                appBuildReference: buildRef
            ),
            to: markerRoot
        )
        try EmbeddedSemanticPackageGuard.saveCache(
            SemanticIntegrityCache(
                appBuildReference: buildRef,
                packageID: verified.packageID,
                artifactManifestDigest: verified.artifactManifestDigest,
                verifiedAt: "2026-01-01T00:00:00Z"
            ),
            applicationSupport: scratch
        )
        let cacheStart = CFAbsoluteTimeGetCurrent()
        let cacheOutcome = EmbeddedSemanticPackageGuard.verifyEmbeddedPackage(
            at: markerRoot,
            applicationSupport: scratch,
            appBuildReference: buildRef
        )
        let cacheHit = CFAbsoluteTimeGetCurrent() - cacheStart
        XCTAssertEqual(cacheOutcome, .valid)

        let textBundle = try SemanticTextBundle.load(
            from: package,
            pairedImageSpace: .msiglipImageFP16V2
        )
        let tokenizer = try await MSigLIPTokenizer.load(from: textBundle)
        let ids = try tokenizer.encode("chien").ids
        XCTAssertEqual(ids.count, textBundle.manifest.maxTokens)

        let encoder = try CoreMLSemanticTextEncoder(bundle: textBundle)
        let rssBefore = Self.residentMegabytes()
        let coldStart = CFAbsoluteTimeGetCurrent()
        try encoder.warmLoad()
        let coldLoad = CFAbsoluteTimeGetCurrent() - coldStart
        let warmStart = CFAbsoluteTimeGetCurrent()
        try encoder.warmLoad()
        let warmLoad = CFAbsoluteTimeGetCurrent() - warmStart

        let kept = try await encoder.encode(ids: ids)
        let rssLoaded = Self.residentMegabytes()
        XCTAssertEqual(kept.count, textBundle.manifest.dimension)

        let after = try Self.treeSignature(package)
        XCTAssertEqual(after, before, "le paquet mesuré a été modifié")

        let lines = [
            "MEASURE machine=\(Self.machineDescription())",
            "MEASURE package=\(package.path)",
            "MEASURE package_id=\(verified.packageID)",
            "MEASURE sha_full_s=\(Self.format(shaFull))",
            "MEASURE cache_hit_s=\(String(format: "%.6f", cacheHit))",
            "MEASURE text_load_cold_s=\(Self.format(coldLoad))",
            "MEASURE text_load_warm_s=\(Self.format(warmLoad))",
            "MEASURE rss_before_mib=\(Self.format(rssBefore))",
            "MEASURE rss_text_loaded_mib=\(Self.format(rssLoaded))",
            "MEASURE mlmodel_load=pass",
            "MEASURE readonly=pass",
        ]
        print(lines.joined(separator: "\n"))
    }

    private func packageRoot() throws -> URL {
        if let override = ProcessInfo.processInfo.environment["MEDIAHUB_EMBEDDED_SEMANTIC_MEASURES_ROOT"],
           !override.isEmpty
        {
            let url = URL(fileURLWithPath: override, isDirectory: true)
            guard FileManager.default.fileExists(atPath: url.path) else {
                XCTFail("MEDIAHUB_EMBEDDED_SEMANTIC_MEASURES_ROOT absent : \(override)")
                throw CocoaError(.fileNoSuchFile)
            }
            return url
        }
        let vendor = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(".vendor/semantic-msiglip-paquet-v2", isDirectory: true)
        guard FileManager.default.fileExists(atPath: vendor.path) else {
            XCTFail("paquet absent : \(vendor.path)")
            throw CocoaError(.fileNoSuchFile)
        }
        return vendor
    }

    /// Chemin relatif, taille et date de modification. Sert à refuser toute écriture dans le paquet.
    private static func treeSignature(_ root: URL) throws -> [String] {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey]
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles]
        ) else {
            throw CocoaError(.fileReadUnknown)
        }
        var lines: [String] = []
        let prefix = root.standardizedFileURL.path
        for case let url as URL in enumerator {
            let values = try url.resourceValues(forKeys: keys)
            if values.isDirectory == true { continue }
            let relative = url.standardizedFileURL.path.dropFirst(prefix.count)
            let size = values.fileSize ?? -1
            let modified = values.contentModificationDate?.timeIntervalSince1970 ?? -1
            lines.append("\(relative) \(size) \(modified)")
        }
        lines.sort()
        return lines
    }

    private static func residentMegabytes() -> Double {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        return Double(info.resident_size) / (1024 * 1024)
    }

    private static func machineDescription() -> String {
        var model = [CChar](repeating: 0, count: 256)
        var length = model.count
        sysctlbyname("hw.model", &model, &length, nil, 0)
        var memory: UInt64 = 0
        var memoryLength = MemoryLayout<UInt64>.size
        sysctlbyname("hw.memsize", &memory, &memoryLength, nil, 0)
        let gibibytes = Double(memory) / 1_073_741_824
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "\(String(cString: model)), \(String(format: "%.0f", gibibytes)) Gio, macOS \(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
    }

    private static func format(_ value: Double) -> String {
        String(format: "%.3f", value)
    }
}
