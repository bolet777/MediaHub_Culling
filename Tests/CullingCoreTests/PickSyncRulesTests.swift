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

    /// Slice 092 : à la première lecture, la décision posée dans Culling reste et attend d'être écrite.
    /// La valeur du fichier devient la référence.
    func testExplicitZeroClearsOnlyWhenTheFileAloneMoved() {
        let first = PickSyncRules.reconcile(
            local: .keep, file: .label(.none), baseline: nil
        )
        XCTAssertEqual(first, .align(
            decision: .keep, setLocal: false,
            baseline: PickBaseline(label: .none, decision: nil), relation: .needsWrite
        ))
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

    /// Slice 092 : le dernier changement gagne. Le fichier a bougé vers une valeur explicite : elle est adoptée.
    func testBothSidesChangingAdoptsTheFile() {
        let outcome = PickSyncRules.reconcile(
            local: .maybe, file: .label(.reject),
            baseline: PickBaseline(label: .keep, decision: .keep)
        )
        XCTAssertEqual(outcome, .align(
            decision: .reject, setLocal: true,
            baseline: PickBaseline(label: .reject, decision: .reject), relation: .synced
        ))
        XCTAssertTrue(outcome.replacesFailure)
    }

    /// Slice 092 : une première lecture différente garde Culling ; si le fichier bouge ensuite, il gagne.
    func testAFirstReadKeepsCullingThenAFileThatMovesWins() {
        let first = PickSyncRules.reconcile(local: .maybe, file: .label(.keep), baseline: nil)
        guard case let .align(decision, setLocal, baseline, relation) = first else {
            return XCTFail("\(first)")
        }
        XCTAssertEqual(decision, .maybe)
        XCTAssertFalse(setLocal)
        XCTAssertEqual(relation, .needsWrite)
        XCTAssertEqual(baseline, PickBaseline(label: .keep, decision: .keep))
        XCTAssertEqual(
            PickSyncRules.reconcile(local: .maybe, file: .label(.keep), baseline: baseline),
            .hold(.needsWrite)
        )
        let moved = PickSyncRules.reconcile(local: .maybe, file: .label(.reject), baseline: baseline)
        guard case let .align(adopted, adopt, _, movedRelation) = moved else {
            return XCTFail("\(moved)")
        }
        XCTAssertEqual(adopted, .reject)
        XCTAssertTrue(adopt)
        XCTAssertEqual(movedRelation, .synced)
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

    /// Slice 092 : une écriture ne passe jamais sur une version plus récente. Une autre valeur explicite
    /// apparue ailleurs est adoptée ; sans valeur à adopter, le changement externe est un échec.
    func testTheWriteGateAdoptsANewerFileDecisionAndNeverWritesOverIt() {
        let baseline = PickBaseline(label: .keep, decision: .keep)
        func gate(
            _ local: PhotoDecision?, _ label: PickFileLabel, _ baseline: PickBaseline?,
            identity: Bool, own: Bool = false
        ) -> PickWriteGate {
            PickSyncRules.writeGate(
                local: local, file: .label(label), baseline: baseline, identityMatches: identity, ownWrite: own
            )
        }
        XCTAssertEqual(gate(.reject, .review, baseline, identity: false), .adoptFile(.review))
        XCTAssertEqual(gate(.reject, .review, baseline, identity: true), .adoptFile(.review))
        XCTAssertEqual(gate(.reject, .keep, baseline, identity: false), .externalChange)
        XCTAssertEqual(gate(.reject, .invalid, baseline, identity: false), .externalChange)
        XCTAssertEqual(gate(.reject, .keep, baseline, identity: true), .write)
        XCTAssertEqual(gate(.reject, .invalid, baseline, identity: true), .write)
        XCTAssertEqual(gate(.keep, .reject, nil, identity: true), .write)
        XCTAssertEqual(gate(.keep, .reject, nil, identity: false), .adoptFile(.reject))
        XCTAssertEqual(gate(nil, .keep, baseline, identity: true, own: true), .write)
        XCTAssertEqual(gate(.keep, .keep, baseline, identity: true), .already)
        XCTAssertEqual(
            PickSyncRules.writeGate(
                local: .keep, file: .unreadable, baseline: baseline, identityMatches: false, ownWrite: false
            ),
            .externalChange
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
