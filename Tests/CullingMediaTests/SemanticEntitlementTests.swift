import CullingMedia
import XCTest

final class SemanticEntitlementTests: XCTestCase {
    func testRepositoryEntitlementsDoNotDeclareNetworkClient() throws {
        let source = URL(fileURLWithPath: #filePath)
        let url = try XCTUnwrap(SemanticEntitlementAudit.repositoryEntitlementsURL(near: source))
        let text = try XCTUnwrap(SemanticEntitlementAudit.text(of: url))
        XCTAssertTrue(SemanticEntitlementAudit.declaresAppSandbox(text))
        XCTAssertFalse(SemanticEntitlementAudit.declaresClientNetwork(text))
    }

    func testSandboxExecNetworkDenyProfileIsEnforced() throws {
        let sandbox = URL(fileURLWithPath: "/usr/bin/sandbox-exec")
        guard FileManager.default.isExecutableFile(atPath: sandbox.path) else {
            throw XCTSkip("sandbox-exec unavailable")
        }
        let profile = "(version 1)(deny network*)(allow default)"
        let probe = Process()
        probe.executableURL = sandbox
        probe.arguments = ["-p", profile, "/usr/bin/curl", "-s", "--max-time", "1", "http://127.0.0.1:9"]
        let pipe = Pipe()
        probe.standardOutput = pipe
        probe.standardError = pipe
        try probe.run()
        probe.waitUntilExit()
        XCTAssertNotEqual(probe.terminationStatus, 0, "network deny profile should block curl")
    }
}