import CullingTestSupport
import XCTest

/// Le lancement habituel reste `./Scripts/run-app.sh`. Ces essais n'ouvrent pas
/// l'application, ne lisent aucun catalogue réel et n'arrêtent aucun processus
/// en dehors de doubles temporaires.
final class RunAppScriptTests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        try CullingScriptTestsGate.skipUnlessFullIntegrationUIOrOptIn()
    }

    func testTheHabitualCommandKeepsItsBundleAndDoesNotForceStop() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let script = root.appendingPathComponent("Scripts/run-app.sh")
        let source = try String(contentsOf: script, encoding: .utf8)
        XCTAssertTrue(source.contains("HABITUAL_BUNDLE_ID=\"com.mediahub.MediaHubCulling\""))
        XCTAssertTrue(source.contains(".build/app/$app_name.app"))
        XCTAssertTrue(source.contains("CFBundleDevelopmentRegion"))
        XCTAssertTrue(source.contains("CULLING_BUILD_BIN=\"$build_bin\""))
        XCTAssertTrue(source.contains("open --env CULLING_FORCE_LANGUAGE="))
        XCTAssertTrue(source.contains("CULLING_FORCE_LANGUAGE est ignorée en configuration Release"))
        XCTAssertTrue(source.contains("config_lc=\"$(printf"))
        let code = source.split(separator: "\n").map(String.init).filter { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            return !trimmed.hasPrefix("#")
        }
        for line in code {
            XCTAssertFalse(line.contains("kill -9"), line)
            XCTAssertFalse(line.contains("kill -KILL"), line)
            XCTAssertFalse(line.contains("SIGKILL"), line)
            XCTAssertFalse(line.contains("/Applications"), line)
            if line.contains("rm ") {
                XCTAssertFalse(line.contains("Containers"), line)
            }
        }

        let probe = """
        set -euo pipefail
        source "$1"
        root=$(mktemp -d "${TMPDIR:-/tmp}/culling-run-app-check.XXXXXX")
        cleanup() {
            if [ -n "${holder:-}" ]; then kill -TERM "$holder" 2>/dev/null || true; fi
            if [ -n "${stub:-}" ]; then kill -KILL "$stub" 2>/dev/null || true; fi
            rm -rf "$root"
        }
        trap cleanup EXIT
        db="$root/catalog.sqlite"
        sqlite3 "$db" "CREATE TABLE t(x INTEGER); INSERT INTO t VALUES (1);"
        if catalog_write_in_progress "$db"; then
            echo "un catalogue au repos a été pris pour une écriture" >&2
            exit 1
        fi
        python3 -c 'import sqlite3,time,sys; c=sqlite3.connect(sys.argv[1]); c.isolation_level=None; c.execute("BEGIN IMMEDIATE"); time.sleep(30)' "$db" &
        holder=$!
        sleep 0.3
        busy=0
        if catalog_write_in_progress "$db"; then busy=1; fi
        kill -TERM "$holder" 2>/dev/null || true
        wait "$holder" 2>/dev/null || true
        holder=""
        [ "$busy" -eq 1 ]
        bash -c 'trap "exit 0" TERM; while true; do sleep 0.2; done' &
        coop=$!
        sleep 0.2
        signal_term_and_wait 4 "$coop"
        if kill -0 "$coop" 2>/dev/null; then
            echo "le processus coopératif est encore là" >&2
            exit 1
        fi
        bash -c 'trap "" TERM; while true; do sleep 0.2; done' &
        stub=$!
        sleep 0.2
        if signal_term_and_wait 2 "$stub"; then
            echo "un processus qui ignore TERM a été déclaré arrêté" >&2
            exit 1
        fi
        kill -0 "$stub"
        stage="$root/.build/stage.probe/MediaHubCulling.app"
        dest="$root/.build/app/MediaHubCulling.app"
        mkdir -p "$stage"
        printf 'probe\n' > "$stage/marker"
        install_bundle "$root" "$stage" "$dest"
        [ -f "$dest/marker" ]
        [ ! -e "$stage" ]
        """
        let checked = try runBash(probe, arguments: [script.path], limit: 20)
        XCTAssertEqual(checked.status, 0, checked.output)

        let refused = try runBash("", executable: script, arguments: ["--ailleurs"], limit: 5)
        XCTAssertNotEqual(refused.status, 0)
        XCTAssertTrue(refused.output.contains("argument inconnu"))
    }

    private func runBash(
        _ program: String, executable: URL? = nil, arguments: [String] = [], limit: TimeInterval
    ) throws -> (status: Int32, output: String) {
        let process = Process()
        let pipe = Pipe()
        if let executable {
            process.executableURL = executable
            process.arguments = arguments
        } else {
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = ["-c", program, "probe"] + arguments
        }
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let deadline = Date().addingTimeInterval(limit)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if process.isRunning {
            process.terminate()
            XCTFail("le script a dépassé \(limit) s")
            return (status: -1, output: "")
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(data: data, encoding: .utf8) ?? ""
        return (status: process.terminationStatus, output: output)
    }
}
