import CullingMedia
import CoreGraphics
import Darwin
import Foundation
import ImageIO

/// Expérimentation native de la slice 013. Aucune fenêtre, aucun catalogue.
/// Elle ne part qu'avec `--technical-experiment` et `CULLING_TECHNICAL_EXPERIMENT=1`.
enum TechnicalExperimentLaunch {
    static var isRequested: Bool {
        CommandLine.arguments.contains("--technical-experiment")
            || CommandLine.arguments.contains("--scope-probe")
    }

    static func runAndExit() -> Never {
        if CommandLine.arguments.contains("--scope-probe") {
            runScopeProbe()
        }
        guard ProcessInfo.processInfo.environment["CULLING_TECHNICAL_EXPERIMENT"] == "1" else {
            fail(2, L10n.text("TechnicalExperimentLaunch.missingExperimentFlag"))
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TechnicalExperiment", isDirectory: true)
        let fixtures = support.appendingPathComponent("fixtures", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: fixtures, withIntermediateDirectories: true)
            if let outside = value(for: "--outside"), readString(outside) != nil {
                fail(3, L10n.text("TechnicalExperimentLaunch.sandboxReadOutside"))
            }
            let outsideDenied = value(for: "--outside").map { readString($0) == nil } ?? true
            let paths = try writeFixtures(in: fixtures)
            let before = residentBytes()
            let oneStart = Date()
            _ = try TechnicalReading.measure(file: paths[0].url)
            let oneSeconds = Date().timeIntervalSince(oneStart)
            let first = try measureAll(paths)
            let second = try measureAll(paths)
            let after = residentBytes()
            let comparable = first.readings == second.readings
            let payload: [String: Any] = [
                "formula_id": TechnicalReading.formulaID,
                "parameter_id": TechnicalReading.parameterID,
                "statement": L10n.text(TechnicalReading.statementLocalizationKey),
                "outside_denied": outsideDenied,
                "resident_before": before,
                "resident_after": after,
                "seconds_one": oneSeconds,
                "seconds_twelve_first": first.seconds,
                "seconds_twelve_second": second.seconds,
                "reproducible": comparable,
                "images": first.rows,
            ]
            let data = try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: support.appendingPathComponent("native-report.json"))
            FileHandle.standardOutput.write(data)
            FileHandle.standardOutput.write(Data("\n".utf8))
            exit(comparable && outsideDenied ? 0 : 1)
        } catch {
            fail(1, L10n.text("TechnicalExperimentLaunch.experimentInterrupted", String(describing: error)))
        }
    }

    private struct Pass {
        var seconds: Double
        var readings: [TechnicalReading.Indicators]
        var rows: [[String: Any]]
    }

    private static func measureAll(_ paths: [(name: String, url: URL)]) throws -> Pass {
        let start = Date()
        var readings: [TechnicalReading.Indicators] = []
        var rows: [[String: Any]] = []
        for item in paths {
            do {
                let reading = try TechnicalReading.measure(file: item.url)
                readings.append(reading)
                rows.append(row(name: item.name, reading: reading))
            } catch let error as TechnicalReading.Failure {
                rows.append(["name": item.name, "error": String(describing: error)])
            }
        }
        return Pass(seconds: Date().timeIntervalSince(start), readings: readings, rows: rows)
    }

    private static func row(name: String, reading: TechnicalReading.Indicators) -> [String: Any] {
        let row: [String: Any] = [
            "name": name,
            "laplacian_variance": reading.laplacianVariance.map { NSNumber(value: $0) } ?? NSNull(),
            "mean_luminance": reading.meanLuminance,
            "shadow_proportion": reading.shadowProportion,
            "highlight_proportion": reading.highlightProportion,
            "stored": "\(reading.storedWidth)x\(reading.storedHeight)",
            "source": "\(reading.sourceWidth)x\(reading.sourceHeight)",
            "analyzed": "\(reading.analyzedWidth)x\(reading.analyzedHeight)",
            "orientation_tag": reading.orientationTag,
            "orientation_applied": reading.orientationApplied,
            "resized": reading.resized,
        ]
        return row
    }

    private static func writeFixtures(in directory: URL) throws -> [(name: String, url: URL)] {
        let sharp = stripes(width: 64, height: 48)
        let specs: [(String, [UInt8], Int, Int, Int?)] = [
            ("01-black.png", fill(32, 32, 0), 32, 32, nil),
            ("02-white.png", fill(32, 32, 255), 32, 32, nil),
            ("03-gray.png", fill(32, 32, 128), 32, 32, nil),
            ("04-halves.png", halves(width: 32, height: 32), 32, 32, nil),
            ("05-stripes.png", sharp, 64, 48, nil),
            ("06-blur-1.png", boxBlur(sharp, width: 64, height: 48, radius: 1), 64, 48, nil),
            ("07-blur-3.png", boxBlur(sharp, width: 64, height: 48, radius: 3), 64, 48, nil),
            ("08-blur-6.png", boxBlur(sharp, width: 64, height: 48, radius: 6), 64, 48, nil),
            ("09-orientation.png", fill(40, 16, 90), 40, 16, 6),
            ("10-small.png", fill(8, 8, 30), 8, 8, nil),
            ("11-wide.png", fill(1800, 20, 40), 1800, 20, nil),
        ]
        var paths: [(String, URL)] = []
        for spec in specs {
            let url = directory.appendingPathComponent(spec.0)
            try writePNG(spec.1, width: spec.2, height: spec.3, orientation: spec.4, to: url)
            paths.append((spec.0, url))
        }
        let garbage = directory.appendingPathComponent("12-garbage.jpg")
        try Data("not an image".utf8).write(to: garbage)
        paths.append(("12-garbage.jpg", garbage))
        return paths
    }

    private static func fill(_ width: Int, _ height: Int, _ value: UInt8) -> [UInt8] {
        [UInt8](repeating: value, count: width * height * 3)
    }

    private static func halves(width: Int, height: Int) -> [UInt8] {
        var pixels = fill(width, height, 0)
        for y in 0..<height {
            for x in width / 2..<width {
                let index = (y * width + x) * 3
                pixels[index] = 255
                pixels[index + 1] = 255
                pixels[index + 2] = 255
            }
        }
        return pixels
    }

    private static func stripes(width: Int, height: Int) -> [UInt8] {
        var pixels = fill(width, height, 0)
        for y in 0..<height {
            for x in stride(from: 0, to: width, by: 2) {
                let index = (y * width + x) * 3
                pixels[index] = 255
                pixels[index + 1] = 255
                pixels[index + 2] = 255
            }
        }
        return pixels
    }

    private static func boxBlur(_ rgb: [UInt8], width: Int, height: Int, radius: Int) -> [UInt8] {
        var output = [UInt8](repeating: 0, count: rgb.count)
        for y in 0..<height {
            for x in 0..<width {
                var red = 0, green = 0, blue = 0, count = 0
                for dy in -radius...radius {
                    for dx in -radius...radius {
                        let column = min(width - 1, max(0, x + dx))
                        let row = min(height - 1, max(0, y + dy))
                        let index = (row * width + column) * 3
                        red += Int(rgb[index])
                        green += Int(rgb[index + 1])
                        blue += Int(rgb[index + 2])
                        count += 1
                    }
                }
                let index = (y * width + x) * 3
                output[index] = UInt8(red / count)
                output[index + 1] = UInt8(green / count)
                output[index + 2] = UInt8(blue / count)
            }
        }
        return output
    }

    private static func writePNG(_ rgb: [UInt8], width: Int, height: Int, orientation: Int?, to url: URL) throws {
        var rgba = [UInt8](repeating: 255, count: width * height * 4)
        for pixel in 0..<(width * height) {
            rgba[pixel * 4] = rgb[pixel * 3]
            rgba[pixel * 4 + 1] = rgb[pixel * 3 + 1]
            rgba[pixel * 4 + 2] = rgb[pixel * 3 + 2]
        }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let provider = CGDataProvider(data: Data(rgba) as CFData)!
        guard let image = CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        ), let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
            throw TechnicalReading.Failure.unreadable
        }
        var properties: [CFString: Any] = [:]
        if let orientation { properties[kCGImagePropertyOrientation] = orientation }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw TechnicalReading.Failure.unreadable }
    }

    /// Lit un fichier d'un dossier déjà choisi dans le panneau, via son signet.
    /// N'écrit ni le catalogue, ni le dossier. `--outside` doit rester illisible.
    private static func runScopeProbe() -> Never {
        guard ProcessInfo.processInfo.environment["CULLING_TECHNICAL_EXPERIMENT"] == "1" else {
            fail(2, L10n.text("TechnicalExperimentLaunch.missingExperimentFlag"))
        }
        guard let bookmarkPath = value(for: "--bookmark"), let target = value(for: "--file") else {
            fail(2, L10n.text("TechnicalExperimentLaunch.missingProbeInput"))
        }
        let outside = value(for: "--outside")
        do {
            let blocked = (try? Data(contentsOf: URL(fileURLWithPath: target))) == nil
            let data = try Data(contentsOf: URL(fileURLWithPath: bookmarkPath))
            var stale = false
            let resolved = try URL(
                resolvingBookmarkData: data,
                options: [.withSecurityScope, .withoutUI],
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            )
            let started = resolved.startAccessingSecurityScopedResource()
            defer { if started { resolved.stopAccessingSecurityScopedResource() } }
            let bytes = try? Data(contentsOf: URL(fileURLWithPath: target))
            let outsideDenied = outside.map { (try? Data(contentsOf: URL(fileURLWithPath: $0))) == nil } ?? true
            let payload: [String: Any] = [
                "blocked_before_scope": blocked,
                "scope_started": started,
                "bookmark_stale": stale,
                "resolved_is_directory": resolved.hasDirectoryPath,
                "bytes_read": bytes?.count ?? 0,
                "outside_denied": outsideDenied,
            ]
            let encoded = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
            FileHandle.standardOutput.write(encoded)
            FileHandle.standardOutput.write(Data("\n".utf8))
            exit(started && (bytes?.isEmpty == false) && outsideDenied && blocked ? 0 : 1)
        } catch {
            fail(1, L10n.text("TechnicalExperimentLaunch.probeInterrupted", String(describing: error)))
        }
    }

    private static func readString(_ path: String) -> String? {
        try? String(contentsOfFile: path, encoding: .utf8)
    }

    private static func residentBytes() -> UInt64 {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info.resident_size : 0
    }

    private static func value(for flag: String) -> String? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    private static func fail(_ status: Int32, _ message: String) -> Never {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        exit(status)
    }
}
