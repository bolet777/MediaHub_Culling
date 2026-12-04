import CullingCore
import XCTest

final class PickSyncRulesTests: XCTestCase {
    func testAbsenceDoesNotEraseALocalDecision() {
        let outcome = PickSyncRules.reconcile(local: .keep, file: .label(.absent), baseline: nil)
        guard case let .align(decision, setLocal, baseline, relation) = outcome else {
            return XCTFail("\(outcome)")
        }
        XCTAssertEqual(decision, .keep)
        XCTAssertFalse(setLocal)
        XCTAssertEqual(baseline, PickBaseline(label: .absent, decision: .keep))
        XCTAssertEqual(relation, .offerWrite)
    }

    func testExplicitZeroClearsOnlyWhenTheFileAloneMoved() {
        let first = PickSyncRules.reconcile(
            local: .keep, file: .label(.none), baseline: nil
        )
        XCTAssertEqual(first, .hold(.conflict))
        let moved = PickSyncRules.reconcile(
            local: .keep, file: .label(.none),
            baseline: PickBaseline(label: .keep, decision: .keep)
        )
        guard case let .align(decision, setLocal, baseline, relation) = moved else {
            return XCTFail("\(moved)")
        }
        XCTAssertNil(decision)
        XCTAssertTrue(setLocal)
        XCTAssertEqual(baseline.label, .none)
        XCTAssertEqual(relation, .synced)
    }

    func testInvalidStaysDistinctAndKeepsTheLocalDecision() {
        let outcome = PickSyncRules.reconcile(
            local: .reject, file: .label(.invalid),
            baseline: PickBaseline(label: .reject, decision: .reject)
        )
        XCTAssertEqual(outcome, .hold(.invalid))
        XCTAssertFalse(outcome.replacesFailure)
    }

    func testBothSidesChangingIsAConflict() {
        let outcome = PickSyncRules.reconcile(
            local: .maybe, file: .label(.reject),
            baseline: PickBaseline(label: .keep, decision: .keep)
        )
        XCTAssertEqual(outcome, .hold(.conflict))
        XCTAssertTrue(outcome.replacesFailure)
    }

    func testTheSameNewValueOnBothSidesSyncs() {
        let outcome = PickSyncRules.reconcile(
            local: .maybe, file: .label(.review),
            baseline: PickBaseline(label: .keep, decision: .keep)
        )
        guard case let .align(_, setLocal, baseline, relation) = outcome else {
            return XCTFail("\(outcome)")
        }
        XCTAssertFalse(setLocal)
        XCTAssertEqual(baseline, PickBaseline(label: .review, decision: .maybe))
        XCTAssertEqual(relation, .synced)
    }

    func testANewFileDecisionIsAdoptedWhenCullingDidNotMove() {
        let outcome = PickSyncRules.reconcile(
            local: nil, file: .label(.reject), baseline: PickBaseline(label: .absent, decision: nil)
        )
        guard case let .align(decision, setLocal, _, relation) = outcome else {
            return XCTFail("\(outcome)")
        }
        XCTAssertEqual(decision, .reject)
        XCTAssertTrue(setLocal)
        XCTAssertEqual(relation, .synced)
    }

    func testLocalChangeAloneAsksForAWrite() {
        let outcome = PickSyncRules.reconcile(
            local: .keep, file: .label(.absent),
            baseline: PickBaseline(label: .absent, decision: nil)
        )
        XCTAssertEqual(outcome, .hold(.needsWrite))
    }

    func testZeroAndNoDecisionAgreeOnFirstRead() {
        let outcome = PickSyncRules.reconcile(local: nil, file: .label(.none), baseline: nil)
        guard case let .align(decision, setLocal, baseline, _) = outcome else {
            return XCTFail("\(outcome)")
        }
        XCTAssertNil(decision)
        XCTAssertFalse(setLocal)
        XCTAssertEqual(baseline.label, .none)
    }

    func testAnAutomaticWriteRefusesAnExternalDecisionAndAnExplicitOneMayProceed() {
        let baseline = PickBaseline(label: .keep, decision: .keep)
        XCTAssertEqual(
            PickSyncRules.writeGate(
                local: .reject, file: .label(.review), baseline: baseline,
                identityMatches: false, ownWrite: false, force: false
            ),
            .conflict
        )
        XCTAssertEqual(
            PickSyncRules.writeGate(
                local: .reject, file: .label(.keep), baseline: baseline,
                identityMatches: false, ownWrite: false, force: false
            ),
            .externalChange
        )
        XCTAssertEqual(
            PickSyncRules.writeGate(
                local: .reject, file: .label(.keep), baseline: baseline,
                identityMatches: true, ownWrite: false, force: false
            ),
            .write
        )
        XCTAssertEqual(
            PickSyncRules.writeGate(
                local: .keep, file: .label(.reject), baseline: nil,
                identityMatches: true, ownWrite: false, force: false
            ),
            .conflict
        )
        XCTAssertEqual(
            PickSyncRules.writeGate(
                local: nil, file: .label(.keep), baseline: baseline,
                identityMatches: true, ownWrite: true, force: false
            ),
            .write
        )
        XCTAssertEqual(
            PickSyncRules.writeGate(
                local: .reject, file: .label(.review), baseline: baseline,
                identityMatches: false, ownWrite: false, force: true
            ),
            .write
        )
    }
}

final class PickPlanTests: XCTestCase {
    func testOneHundredThousandRowsSeparateTheCatalogueWalkFromMetadataReads() {
        var rows: [PickAssetRow] = []
        rows.reserveCapacity(100_000)
        for index in 0..<100_000 {
            let ext = index % 17 == 0 ? "png" : "jpg"
            let dirty = index < 250 || index == 99_000
            rows.append(PickAssetRow(
                id: Int64(index + 1), ext: ext, size: 1_000, mtime: dirty ? 2 : 1,
                state: .present, relativePath: "a/\(index).\(ext)",
                hasSync: true, observedSize: 1_000, observedMtime: 1, relation: .synced
            ))
        }
        for index in 0..<30 {
            rows.append(PickAssetRow(
                id: Int64(200_000 + index), ext: "png", size: 10, mtime: 1, state: .present,
                relativePath: "neuf/\(index).png", hasSync: false, observedSize: nil,
                observedMtime: nil, relation: nil
            ))
        }
        let expectedReads = rows.filter {
            PickFormats.isWritable($0.ext) && ($0.observedMtime != $0.mtime || !$0.hasSync)
        }.count
        let started = CFAbsoluteTimeGetCurrent()
        let plan = PickPlan.make(rows: rows, force: false, visible: [99_001, 2])
        let elapsed = CFAbsoluteTimeGetCurrent() - started
        print(String(
            format: "PICK plan %d lignes : %.3f s, parcours catalogue %d, lectures métadonnées %d, inchangés %d, formats non écrits %d",
            rows.count, elapsed, plan.considered, plan.metadataReads, plan.skippedUnchanged, plan.unsupportedMarks
        ))
        XCTAssertEqual(plan.considered, rows.count)
        XCTAssertEqual(plan.metadataReads, expectedReads)
        XCTAssertEqual(plan.metadataReads, plan.items.filter { $0.action == .readMetadata }.count)
        XCTAssertLessThan(plan.metadataReads, plan.considered / 10)
        XCTAssertEqual(plan.items.prefix(2).map(\.id), [99_001, 2])
        XCTAssertEqual(plan.unsupportedMarks, 30)

        let forced = PickPlan.make(rows: rows, force: true, visible: [])
        let writable = rows.filter { PickFormats.isWritable($0.ext) }.count
        XCTAssertEqual(forced.metadataReads, writable)
        XCTAssertGreaterThan(forced.metadataReads, plan.metadataReads)
    }
}
