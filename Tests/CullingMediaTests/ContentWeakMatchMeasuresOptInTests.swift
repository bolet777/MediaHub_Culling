import CullingTestSupport
import Darwin
import Foundation
import XCTest

/// Mesures slice 046 — `MEDIAHUB_WEAK_MATCH_MEASURES=1`
final class ContentWeakMatchMeasuresOptInTests: XCTestCase {
    func testSyntheticScoreFeaturesAndCandidateRules() {
        let probe = ContentWeakMatchMeasureSupport.ProbeThresholds(
            tauAbs: 0.18,
            tauGap: 0.02,
            tauRatio: 1.05,
            tauStep: 0.01,
            tauZ: 1.0,
            tauZGap: 0.2,
            tauP: 0.05,
            negativeMedianS1: 0.16,
            note: "test"
        )
        let ctxHigh = ContentWeakMatchMeasureSupport.RuleContext(
            scoresDescending: [0.22, 0.21, 0.20],
            eligible: 50,
            s1: 0.22,
            gap1_10: 0.01,
            z1: 0.5,
            z10: 0.4,
            p1: 0.2
        )
        XCTAssertFalse(
            ContentWeakMatchMeasureSupport.evaluateWeak(rule: .cA1, context: ctxHigh, probe: probe)
        )
        let ctxLow = ContentWeakMatchMeasureSupport.RuleContext(
            scoresDescending: [0.12, 0.11, 0.10],
            eligible: 50,
            s1: 0.12,
            gap1_10: 0.01,
            z1: -2,
            z10: -2.1,
            p1: 0.001
        )
        XCTAssertTrue(
            ContentWeakMatchMeasureSupport.evaluateWeak(rule: .cH1, context: ctxLow, probe: probe)
        )
        XCTAssertTrue(
            ContentWeakMatchMeasureSupport.evaluateWeak(rule: .cS, context: ctxLow, probe: probe)
        )
    }

    func testSigmoidMonotoneWithCosine() {
        let low = MSigLIPSigmoidCalibration.probability(cosine: 0.05)
        let high = MSigLIPSigmoidCalibration.probability(cosine: 0.15)
        XCTAssertLessThan(low, high)
    }

    func testFalseRates_positiveMustHitTop50() {
        let positive = ContentWeakMatchMeasureSupport.QueryMeasureRow(
            query: "chien",
            labelKind: .positive,
            eligible: 100,
            entriesInView: 100,
            k: 10,
            scoresDescending: [0.2, 0.19, 0.18],
            top50Paths: ["a.jpg", "b.jpg"],
            s1: 0.2,
            s10: 0.18,
            s50: 0.15,
            s200: 0.1,
            medianTopK: 0.17,
            stdevTopK: 0.01,
            gap1_10: 0.02,
            muQ: 0.05,
            sigmaQ: 0.02,
            z1: 7.5,
            z10: 6.5,
            p1: 0.5,
            ruleWeak: [.cH1: true]
        )
        let negative = ContentWeakMatchMeasureSupport.QueryMeasureRow(
            query: "éléphant",
            labelKind: .negative,
            eligible: 100,
            entriesInView: 100,
            k: 10,
            scoresDescending: [0.12, 0.11, 0.10],
            top50Paths: ["x.jpg"],
            s1: 0.12,
            s10: 0.10,
            s50: 0.09,
            s200: 0.08,
            medianTopK: 0.1,
            stdevTopK: 0.01,
            gap1_10: 0.02,
            muQ: 0.05,
            sigmaQ: 0.02,
            z1: 3.5,
            z10: 2.5,
            p1: 0.02,
            ruleWeak: [.cH1: false]
        )
        let rates = ContentWeakMatchMeasureSupport.falseRates(
            rows: [positive, negative],
            labels: ["chien": ["a.jpg"], "éléphant": []]
        )
        XCTAssertNotNil(rates)
        XCTAssertEqual(rates?.positiveLabeled, 1)
        XCTAssertEqual(rates?.negativeLabeled, 1)
        XCTAssertEqual(rates?.falseNothing[.cH1], 1.0)
        XCTAssertEqual(rates?.falseSomething[.cH1], 1.0)
    }

    func testWeakMatchMeasuresOnRealLibraryOptIn() async throws {
        guard ProcessInfo.processInfo.environment["MEDIAHUB_WEAK_MATCH_MEASURES"] == "1" else {
            throw XCTSkip("MEDIAHUB_WEAK_MATCH_MEASURES=1")
        }
        guard let libraryRoot = Self.realLibraryRoot() else {
            throw XCTSkip("MEDIAHUB_REAL_LIBRARY_ROOT absent ou bibliothèque illisible")
        }
        guard let packageRoot = WeakMatchRealLibrarySession.semanticPackageRoot() else {
            throw XCTSkip("paquet sémantique introuvable")
        }

        let labelsPath = ProcessInfo.processInfo.environment["MEDIAHUB_REAL_LIBRARY_LABELS"]
        let queriesFile = ProcessInfo.processInfo.environment["MEDIAHUB_SLICE046_QUERIES"].map {
            URL(fileURLWithPath: $0)
        }
        do {
            let outcome = try await WeakMatchMeasuresRunner.run(
                libraryRoot: libraryRoot,
                packageRoot: packageRoot,
                labelsPath: labelsPath,
                queriesFile: queriesFile
            )
            print("Journal : \(outcome.logURL.path)")
            print("Brouillon : \(outcome.draftMeasuresURL.path)")
        } catch let error as NSError where error.domain == "Slice046" && error.code == 4 {
            throw XCTSkip(error.localizedDescription)
        }
    }

    private static func realLibraryRoot() -> URL? {
        let env = ProcessInfo.processInfo.environment["MEDIAHUB_REAL_LIBRARY_ROOT"]
        let path = (env?.isEmpty == false) ? env! : "/Users/cyril/Pictures/TestMediaHubCulling"
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else { return nil }
        return URL(fileURLWithPath: path)
    }
}