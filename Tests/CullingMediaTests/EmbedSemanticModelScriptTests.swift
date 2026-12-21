import XCTest

final class EmbedSemanticModelScriptTests: XCTestCase {
    private var root: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    func testEmbedScriptRefusesMissingSource() throws {
        let embed = root.appendingPathComponent("Scripts/embed-semantic-model.sh")
        let stage = FileManager.default.temporaryDirectory
            .appendingPathComponent("embed-stage-\(UUID().uuidString)/MediaHubCulling.app", isDirectory: true)
        try FileManager.default.createDirectory(
            at: stage.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: stage.deletingLastPathComponent()) }

        let missingSource = stage.deletingLastPathComponent().appendingPathComponent("no-such-paquet")
        let result = try runBash(
            environment: ["MEDIAHUB_SEMANTIC_MODEL_SOURCE": missingSource.path],
            arguments: [embed.path, stage.path, "test-ref"],
            limit: 120
        )
        XCTAssertNotEqual(result.status, 0, result.output)
        XCTAssertTrue(result.output.contains("paquet source absent"), result.output)
    }

    func testRunAndInstallScriptsInvokeEmbedBeforeCodesign() throws {
        let run = try String(contentsOf: root.appendingPathComponent("Scripts/run-app.sh"), encoding: .utf8)
        let install = try String(contentsOf: root.appendingPathComponent("Scripts/install-app.sh"), encoding: .utf8)
        let assemble = try String(
            contentsOf: root.appendingPathComponent("Scripts/assemble-app.sh"), encoding: .utf8
        )
        // run-app.sh embarque lui-même ; install-app.sh passe par assemble-app.sh,
        // qui embarque et ne signe pas (slice 103).
        XCTAssertTrue(run.contains("embed-semantic-model.sh"))
        XCTAssertTrue(assemble.contains("embed-semantic-model.sh"))
        XCTAssertFalse(assemble.contains("codesign"))
        for (source, step) in [(run, "embed-semantic-model.sh"), (install, "Scripts/assemble-app.sh")] {
            let stepIndex = source.distance(
                from: source.startIndex,
                to: source.range(of: step)!.lowerBound
            )
            let signIndex = source.distance(
                from: source.startIndex,
                to: source.range(of: "codesign --force")!.lowerBound
            )
            XCTAssertLessThan(stepIndex, signIndex)
        }
        XCTAssertTrue(run.contains("CULLING_SKIP_EMBED_SEMANTIC_MODEL"))
    }

    func testIsolatedModeSkipsEmbedViaEnvironment() throws {
        let run = try String(contentsOf: root.appendingPathComponent("Scripts/run-app.sh"), encoding: .utf8)
        XCTAssertTrue(run.contains("[ \"$isolated\" -eq 1 ]"))
        XCTAssertTrue(run.contains("CULLING_SKIP_EMBED_SEMANTIC_MODEL=1"))
    }

    private struct BashOutcome {
        var status: Int32
        var output: String
    }

    private func runBash(
        environment: [String: String] = [:],
        arguments: [String] = [],
        limit: Int
    ) throws -> BashOutcome {
        let process = Process()
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = arguments
        var env = ProcessInfo.processInfo.environment
        for (key, value) in environment {
            env[key] = value
        }
        process.environment = env
        try process.run()
        let deadline = Date().addingTimeInterval(TimeInterval(limit))
        while process.isRunning, Date() < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if process.isRunning {
            process.terminate()
            XCTFail("timeout bash")
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return BashOutcome(status: process.terminationStatus, output: String(data: data, encoding: .utf8) ?? "")
    }
}