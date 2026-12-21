import CullingTestSupport
import XCTest

/// Slice 103 : `./publish.sh` et ses scripts. Ces essais ne compilent pas,
/// ne signent rien, ne contactent ni Apple ni GitHub et ne poussent rien.
final class PublishScriptTests: XCTestCase {
    private var root: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    override func setUpWithError() throws {
        try super.setUpWithError()
        try CullingScriptTestsGate.skipUnlessFullIntegrationUIOrOptIn()
    }

    private func text(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    /// Lignes hors commentaires.
    private func code(_ source: String) -> [String] {
        source.split(separator: "\n").map(String.init).filter {
            !$0.trimmingCharacters(in: .whitespaces).hasPrefix("#")
        }
    }

    func testVersionFileIsTheOnlySource() throws {
        let checked = try runBash(
            """
            set -euo pipefail
            source "$1/Scripts/app-version.sh"
            read_app_version "$1"
            printf '%s %s\\n' "$APP_MARKETING_VERSION" "$APP_BUILD_NUMBER"
            """,
            arguments: [root.path], limit: 10
        )
        XCTAssertEqual(checked.status, 0, checked.output)
        XCTAssertTrue(
            checked.output.range(of: #"^[0-9]+\.[0-9]+\.[0-9]+ [1-9][0-9]*\n$"#, options: .regularExpression) != nil,
            checked.output
        )
        for script in ["Scripts/run-app.sh", "Scripts/assemble-app.sh", "Scripts/install-app.sh"] {
            let source = try text(script)
            XCTAssertFalse(source.contains("<string>0.1.0</string>"), script)
            XCTAssertFalse(source.contains("<key>CFBundleVersion</key><string>1</string>"), script)
        }
        XCTAssertTrue(try text("Scripts/run-app.sh").contains("<string>$APP_BUILD_NUMBER</string>"))
        XCTAssertTrue(try text("Scripts/assemble-app.sh").contains("<string>$APP_MARKETING_VERSION</string>"))
    }

    func testVersionValuesAreValidatedAndCompared() throws {
        let checked = try runBash(
            """
            set -uo pipefail
            source "$1/Scripts/app-version.sh"
            work=$(mktemp -d "${TMPDIR:-/tmp}/culling-version.XXXXXX")
            trap 'rm -rf "$work"' EXIT
            mkdir -p "$work/Config"
            printf 'MARKETING_VERSION=1.2\\nBUILD_NUMBER=3\\n' > "$work/Config/version.env"
            if read_app_version "$work" 2>/dev/null; then echo "1.2 acceptée"; exit 1; fi
            printf 'MARKETING_VERSION=1.2.0\\nBUILD_NUMBER=0\\n' > "$work/Config/version.env"
            if read_app_version "$work" 2>/dev/null; then echo "build 0 accepté"; exit 1; fi
            export PWNED="$work/pwned"
            printf 'MARKETING_VERSION=$(touch "$PWNED")\\nBUILD_NUMBER=2\\n' > "$work/Config/version.env"
            if read_app_version "$work" 2>/dev/null; then echo "commande acceptée"; exit 1; fi
            [ ! -e "$PWNED" ] || { echo "fichier exécuté"; exit 1; }
            printf 'MARKETING_VERSION=1.10.0\\nBUILD_NUMBER=12\\n' > "$work/Config/version.env"
            read_app_version "$work" || exit 1
            [ "$APP_MARKETING_VERSION $APP_BUILD_NUMBER" = "1.10.0 12" ] || exit 1
            version_greater 1.10.0 1.9.0 || { echo "1.10.0 > 1.9.0"; exit 1; }
            if version_greater 1.0.0 1.0.0; then echo "égales"; exit 1; fi
            if version_greater 0.9.9 1.0.0; then echo "inférieure"; exit 1; fi
            echo ok
            """,
            arguments: [root.path], limit: 10
        )
        XCTAssertEqual(checked.status, 0, checked.output)
        XCTAssertTrue(checked.output.hasSuffix("ok\n"), checked.output)
    }

    func testSkipTestsIsRefusedOutsideDryRunBeforeAnyWork() throws {
        let publish = root.appendingPathComponent("publish.sh")
        let refused = try runBash("", executable: publish, arguments: ["--skip-tests"], limit: 10)
        XCTAssertNotEqual(refused.status, 0)
        XCTAssertTrue(refused.output.contains("--skip-tests n'est accepté qu'avec --dry-run"), refused.output)
        XCTAssertFalse(refused.output.contains("Gardes"), refused.output)

        let unknown = try runBash("", executable: publish, arguments: ["--publier"], limit: 10)
        XCTAssertNotEqual(unknown.status, 0)
        XCTAssertTrue(unknown.output.contains("argument inconnu"), unknown.output)
    }

    func testGuardsAndDryRunStopBeforeNotarizationPushAndRelease() throws {
        let source = try text("Scripts/release/publish.sh")
        for guardText in [
            "\"$branch\" != \"main\"",
            "git status --porcelain",
            "git merge-base --is-ancestor origin/main HEAD",
            "refs/tags/$TAG",
            "git ls-remote --tags origin",
            "version_greater \"$VERSION\" \"$last_version\"",
            "\"$BUILD\" -le \"$last_build\"",
            "Scripts/test.sh\" full",
        ] {
            XCTAssertTrue(source.contains(guardText), guardText)
        }
        // Le tag et la version restent bloquants en --dry-run.
        XCTAssertTrue(source.contains("refuse \"le tag $TAG existe déjà en local"))
        XCTAssertTrue(source.contains("refuse \"MARKETING_VERSION"))

        let dryStart = try XCTUnwrap(source.range(of: "if [ \"$dry_run\" -eq 1 ]; then\n    \"$_RELEASE_DIR/notarize-app.sh\" --sign-only"))
        let dryEnd = try XCTUnwrap(source.range(of: "    exit 0\nfi", range: dryStart.upperBound..<source.endIndex))
        let dryBlock = String(source[dryStart.lowerBound..<dryEnd.upperBound])
        XCTAssertTrue(dryBlock.contains("package-dmg.sh\" --no-notarize"))
        for forbidden in ["git push", "publish-release.sh", "notarytool", "gh release"] {
            XCTAssertFalse(dryBlock.contains(forbidden), forbidden)
        }

        // Après l'essai à blanc : notarisation, confirmation, push, release.
        let notarize = try XCTUnwrap(source.range(of: "\"$_RELEASE_DIR/notarize-app.sh\"\n"))
        let confirmPush = try XCTUnwrap(source.range(of: "confirm \"Pousser main"))
        let push = try XCTUnwrap(source.range(of: "git push origin main"))
        let release = try XCTUnwrap(source.range(of: "\"$_RELEASE_DIR/publish-release.sh\""))
        XCTAssertLessThan(dryEnd.upperBound, notarize.lowerBound)
        XCTAssertLessThan(notarize.lowerBound, confirmPush.lowerBound)
        XCTAssertLessThan(confirmPush.lowerBound, push.lowerBound)
        XCTAssertLessThan(push.lowerBound, release.lowerBound)
        XCTAssertEqual(code(source).filter { $0.contains("git push") }.count, 1, "un seul git push")

        let releaseScript = try text("Scripts/release/publish-release.sh")
        let confirmRelease = try XCTUnwrap(releaseScript.range(of: "confirm \"Créer la release"))
        let create = try XCTUnwrap(releaseScript.range(of: "gh release create"))
        XCTAssertLessThan(confirmRelease.lowerBound, create.lowerBound)
        XCTAssertTrue(releaseScript.contains("--latest"))
        XCTAssertTrue(releaseScript.contains("--target \"$head_commit\""))
        XCTAssertTrue(releaseScript.contains("STABLE_NAME"))
        XCTAssertFalse(releaseScript.contains("--clobber"))
        XCTAssertTrue(releaseScript.contains("stapler validate \"$DMG\""))

        let common = try text("Scripts/release/common.sh")
        XCTAssertTrue(common.contains("if [ ! -t 0 ]; then"))
        XCTAssertTrue(common.contains("[ \"$answer\" = \"oui\" ]"))
        XCTAssertTrue(common.contains("STABLE_NAME=\"$APP_NAME-macos-$ARCH.dmg\""))
        XCTAssertTrue(common.contains("NOTARY_PROFILE=\"${MEDIAHUB_NOTARY_PROFILE:-mediahub-notary}\""))
    }

    func testSigningUsesDeveloperIDWithRuntimeAndTimestampAndNeverPrintsIdentity() throws {
        let notarize = try text("Scripts/release/notarize-app.sh")
        XCTAssertTrue(notarize.contains("codesign --force --options runtime --timestamp"))
        XCTAssertTrue(notarize.contains("--entitlements \"$ENTITLEMENTS\""))
        XCTAssertTrue(notarize.contains("Mach-O inattendus"))
        XCTAssertTrue(notarize.contains("xcrun stapler staple \"$APP\""))
        let dmg = try text("Scripts/release/package-dmg.sh")
        XCTAssertTrue(dmg.contains("codesign --force --timestamp --sign \"$identity\" \"$DMG\""))
        XCTAssertTrue(dmg.contains("ln -s /Applications"))
        XCTAssertTrue(dmg.contains("xcrun stapler staple \"$DMG\""))
        XCTAssertTrue(dmg.contains("GITHUB_ASSET_LIMIT"))

        let common = try text("Scripts/release/common.sh")
        XCTAssertTrue(common.contains("Developer ID Application: "))
        XCTAssertTrue(common.contains("grep -v '^origin='"))

        let scripts = [
            "publish.sh", "Scripts/release/publish.sh", "Scripts/release/common.sh",
            "Scripts/release/notarize-app.sh", "Scripts/release/package-dmg.sh",
            "Scripts/release/publish-release.sh", "Scripts/assemble-app.sh", "Scripts/app-version.sh",
        ]
        for script in scripts {
            for line in code(try text(script)) {
                XCTAssertFalse(line.contains("set -x"), "\(script): \(line)")
                XCTAssertFalse(line.contains("--password"), "\(script): \(line)")
                XCTAssertFalse(line.contains("--apple-id") && !line.contains("<votre Apple ID>"), "\(script): \(line)")
                XCTAssertFalse(line.contains("codesign -dvv"), "\(script): \(line)")
                if line.contains("echo") || line.contains("printf") {
                    XCTAssertFalse(line.contains("$identity"), "\(script): \(line)")
                    XCTAssertFalse(line.contains("find-identity"), "\(script): \(line)")
                }
                if line.contains("spctl") {
                    XCTAssertTrue(line.contains("grep -v '^origin='"), "\(script): \(line)")
                }
            }
        }
    }

    func testEveryResolvedDependencyShipsItsLicense() throws {
        let resolved = try text("Package.resolved")
        let identities = resolved.split(separator: "\n").compactMap { line -> String? in
            guard let range = line.range(of: #""identity" : "([^"]+)""#, options: .regularExpression) else {
                return nil
            }
            return String(line[range]).components(separatedBy: "\"")[3]
        }
        XCTAssertFalse(identities.isEmpty)
        let dir = root.appendingPathComponent("Resources/Licenses/ThirdParty")
        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path).map { $0.lowercased() }
        for identity in identities {
            XCTAssertTrue(names.contains("\(identity)-license.txt"), identity)
        }
        let notice = try text("Resources/Licenses/NOTICE.txt")
        XCTAssertTrue(notice.contains("8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6"))
        XCTAssertTrue(notice.contains("Core ML with FP16 weights"))
        XCTAssertTrue(notice.contains("Apache-2.0.txt"))
        let apache = try text("Resources/Licenses/Apache-2.0.txt")
        XCTAssertTrue(apache.contains("Apache License"))
        XCTAssertTrue(apache.contains("4. Redistribution."))
        let assemble = try text("Scripts/assemble-app.sh")
        XCTAssertTrue(assemble.contains("Contents/Resources/Licenses"))
        XCTAssertTrue(assemble.contains("check_third_party_licenses"))
        let ignore = try text(".gitignore")
        XCTAssertTrue(ignore.contains("\ndist/\n"))
        XCTAssertTrue(ignore.contains("\n*.dmg\n"))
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
