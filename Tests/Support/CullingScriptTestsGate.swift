import XCTest

/// Slice 048 : scripts `install-app` / `run-app` hors profils `core` et `fast` (sauf opt-in).
public enum CullingScriptTestsGate {
    public static func skipUnlessFullIntegrationUIOrOptIn() throws {
        if ProcessInfo.processInfo.environment["CULLING_SCRIPT_BUILD_TESTS"] == "1" { return }
        let profile = ProcessInfo.processInfo.environment["CULLING_TEST_PROFILE"] ?? "full"
        switch profile {
        case "full", "integration":
            return
        case "ui":
            throw XCTSkip("CULLING_SCRIPT_BUILD_TESTS=1 pour les tests de script en profil ui (profil \(profile)).")
        default:
            throw XCTSkip("CULLING_SCRIPT_BUILD_TESTS=1 ou profil integration/full (profil \(profile)).")
        }
    }
}