import CullingTestSupport
import XCTest

/// `./Scripts/install-app.sh` installe une copie Release. Ces essais ne compilent
/// pas, n'ouvrent pas l'application, ne lisent aucun catalogue réel et n'arrêtent
/// aucun processus en dehors de doubles temporaires.
final class InstallAppScriptTests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        try CullingScriptTestsGate.skipUnlessFullIntegrationUIOrOptIn()
    }

    func testReleaseInstallReplacesOnlyTheBundleAndDoesNotForceStop() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let script = root.appendingPathComponent("Scripts/install-app.sh")
        let source = try String(contentsOf: script, encoding: .utf8)
        // Compilation et assemblage : Scripts/assemble-app.sh (slice 103).
        let assemble = try String(
            contentsOf: root.appendingPathComponent("Scripts/assemble-app.sh"), encoding: .utf8
        )
        XCTAssertTrue(assemble.contains("swift build -c release --product"))
        XCTAssertTrue(assemble.contains("BUNDLE_ID=\"com.mediahub.MediaHubCulling\""))
        XCTAssertTrue(assemble.contains("CFBundleDevelopmentRegion"))
        XCTAssertTrue(assemble.contains("CULLING_BUILD_BIN=\"$build_bin\""))
        XCTAssertFalse(assemble.contains("codesign"))
        XCTAssertTrue(source.contains("Scripts/assemble-app.sh\" --output \"$stage_root\""))
        XCTAssertTrue(source.contains("DEFAULT_DESTINATION=\"/Applications\""))
        XCTAssertTrue(source.contains("BUNDLE_ID=\"com.mediahub.MediaHubCulling\""))
        XCTAssertFalse(source.contains("run-app.sh :"))
        let code = source.split(separator: "\n").map(String.init).filter { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            return !trimmed.hasPrefix("#")
        }
        for line in code {
            XCTAssertFalse(line.contains("kill -9"), line)
            XCTAssertFalse(line.contains("kill -KILL"), line)
            XCTAssertFalse(line.contains("SIGKILL"), line)
            XCTAssertFalse(line.contains("pkill"), line)
            if line.contains("rm ") {
                XCTAssertFalse(line.contains("Containers"), line)
                XCTAssertFalse(line.contains("Application Support"), line)
            }
        }

        let probe = """
        set -euo pipefail
        source "$1"
        root=$(cd "$2" && pwd -P)
        work=$(mktemp -d "${TMPDIR:-/tmp}/culling-install-check.XXXXXX")
        cleanup() {
            if [ -n "${holder:-}" ]; then kill -TERM "$holder" 2>/dev/null || true; fi
            if [ -n "${coop:-}" ]; then kill -TERM "$coop" 2>/dev/null || true; fi
            if [ -n "${stub:-}" ]; then kill -TERM "$stub" 2>/dev/null || true; kill -KILL "$stub" 2>/dev/null || true; fi
            rm -rf "$work"
        }
        trap cleanup EXIT

        db="$work/catalog.sqlite"
        sqlite3 "$db" "CREATE TABLE t(x INTEGER); INSERT INTO t VALUES (1);"
        if catalog_write_in_progress "$db"; then
            echo "un catalogue au repos a été pris pour une écriture" >&2
            exit 1
        fi
        rows=$(sqlite3 "$db" "SELECT x FROM t;")
        [ "$rows" = "1" ]

        python3 -c 'import sqlite3,time,sys; c=sqlite3.connect(sys.argv[1]); c.isolation_level=None; c.execute("BEGIN IMMEDIATE"); time.sleep(30)' "$db" &
        holder=$!
        sleep 0.3
        busy=0
        if catalog_write_in_progress "$db"; then busy=1; fi
        kill -TERM "$holder" 2>/dev/null || true
        wait "$holder" 2>/dev/null || true
        holder=""
        [ "$busy" -eq 1 ]
        [ "$(sqlite3 "$db" "SELECT x FROM t;")" = "1" ]

        if prepare_destination "$root" "$root" >/dev/null; then
            echo "le dépôt a été accepté comme destination" >&2
            exit 1
        fi
        mkdir -p "$work/Library/Containers/X"
        if prepare_destination "$root" "$work/Library/Containers/X" >/dev/null; then
            echo "un dossier de données a été accepté" >&2
            exit 1
        fi
        mkdir -p "$work/Library/Application Support/X"
        if prepare_destination "$root" "$work/Library/Application Support/X" >/dev/null; then
            echo "Application Support a été accepté" >&2
            exit 1
        fi

        dest_parent="$work/dest"
        mkdir -p "$dest_parent"
        echo "sentinel" > "$dest_parent/ne-pas-toucher.txt"
        mkdir -p "$dest_parent/MediaHubCulling.app"
        echo "old" > "$dest_parent/MediaHubCulling.app/marker"
        got=$(prepare_destination "$root" "$dest_parent")
        [ "$got" = "$(cd "$dest_parent" && pwd -P)/MediaHubCulling.app" ]

        stage_parent=$(mktemp -d "$work/stage.XXXXXX")
        mkdir -p "$stage_parent/MediaHubCulling.app"
        echo "new" > "$stage_parent/MediaHubCulling.app/marker"
        replace_bundle "$stage_parent/MediaHubCulling.app" "$got"
        [ "$(cat "$got/marker")" = "new" ]
        [ ! -e "$dest_parent/MediaHubCulling.app.previous" ]
        [ ! -e "$dest_parent/MediaHubCulling.app.incoming" ]
        [ "$(cat "$dest_parent/ne-pas-toucher.txt")" = "sentinel" ]

        if replace_bundle "$work/absent/MediaHubCulling.app" "$got"; then
            echo "une copie absente a remplacé le bundle" >&2
            exit 1
        fi
        [ "$(cat "$got/marker")" = "new" ]

        canary=$(mktemp -d "$work/canary.XXXXXX")
        echo "safe" > "$canary/safe"
        ln -s "$canary" "$dest_parent/MediaHubCulling.app.previous"
        if replace_bundle "$stage_parent/MediaHubCulling.app" "$got"; then
            echo "un lien .previous a été suivi" >&2
            exit 1
        fi
        [ -L "$dest_parent/MediaHubCulling.app.previous" ]
        [ "$(cat "$canary/safe")" = "safe" ]
        [ "$(cat "$got/marker")" = "new" ]
        rm "$dest_parent/MediaHubCulling.app.previous"

        link_parent="$work/link"
        mkdir -p "$link_parent/real"
        ln -s "$link_parent/real" "$link_parent/MediaHubCulling.app"
        if prepare_destination "$root" "$link_parent" >/dev/null; then
            echo "un bundle lien symbolique a été accepté" >&2
            exit 1
        fi
        [ -L "$link_parent/MediaHubCulling.app" ]
        [ -d "$link_parent/real" ]

        app="$work/running/MediaHubCulling.app"
        mkdir -p "$app/Contents/MacOS"
        printf '%s\\n' \
            '#include <signal.h>' \
            '#include <unistd.h>' \
            'static volatile sig_atomic_t stop;' \
            'static void on_term(int sig) { (void)sig; stop = 1; }' \
            'int main(void) {' \
            '    signal(SIGTERM, on_term);' \
            '    while (!stop) pause();' \
            '    return 0;' \
            '}' > "$work/coop.c"
        cc -o "$app/Contents/MacOS/MediaHubCulling" "$work/coop.c"
        "$app/Contents/MacOS/MediaHubCulling" &
        coop=$!
        sleep 0.2
        quit_running_copy "$app" "$db"
        if kill -0 "$coop" 2>/dev/null; then
            echo "la copie au repos est encore là" >&2
            exit 1
        fi
        coop=""
        [ "$(sqlite3 "$db" "SELECT x FROM t;")" = "1" ]

        printf '%s\\n' \
            '#include <signal.h>' \
            '#include <unistd.h>' \
            'int main(void) {' \
            '    signal(SIGTERM, SIG_IGN);' \
            '    for (;;) pause();' \
            '}' > "$work/stub.c"
        cc -o "$app/Contents/MacOS/MediaHubCulling" "$work/stub.c"
        "$app/Contents/MacOS/MediaHubCulling" &
        stub=$!
        sleep 0.2
        python3 -c 'import sqlite3,time,sys; c=sqlite3.connect(sys.argv[1]); c.isolation_level=None; c.execute("BEGIN IMMEDIATE"); time.sleep(30)' "$db" &
        holder=$!
        sleep 0.3
        if quit_running_copy "$app" "$db"; then
            echo "une écriture en cours a été quittée" >&2
            exit 1
        fi
        kill -0 "$stub"
        kill -TERM "$holder" 2>/dev/null || true
        wait "$holder" 2>/dev/null || true
        holder=""
        [ "$(sqlite3 "$db" "SELECT x FROM t;")" = "1" ]
        """
        let checked = try runBash(probe, arguments: [script.path, root.path], limit: 30)
        XCTAssertEqual(checked.status, 0, checked.output)

        let refused = try runBash("", executable: script, arguments: ["--ailleurs"], limit: 5)
        XCTAssertNotEqual(refused.status, 0)
        XCTAssertTrue(refused.output.contains("argument inconnu"))
        XCTAssertFalse(refused.output.contains("Compiling"))

        let missing = try runBash(
            "", executable: script, arguments: ["--destination", "/no/such-culling-install-dir"], limit: 5
        )
        XCTAssertNotEqual(missing.status, 0)
        XCTAssertTrue(missing.output.contains("n'existe pas"))
        XCTAssertFalse(missing.output.contains("Compiling"))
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
