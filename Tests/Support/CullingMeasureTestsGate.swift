import XCTest

/// Slice 048 : garde les tests de **mesure** hors des profils `core` / `fast` / `ui`.
/// `swift test` et `./Scripts/test.sh full` n’imposent pas `CULLING_MEASURE_TESTS` (profil implicite `full`).
public enum CullingMeasureTestsGate {
    public static func skipUnlessFullProfileOrMeasureOptIn() throws {
        if ProcessInfo.processInfo.environment["CULLING_MEASURE_TESTS"] == "1" { return }
        let profile = ProcessInfo.processInfo.environment["CULLING_TEST_PROFILE"] ?? "full"
        if profile == "full" || profile == "integration" { return }
        throw XCTSkip("CULLING_MEASURE_TESTS=1 pour exécuter cette mesure (profil \(profile)).")
    }
}