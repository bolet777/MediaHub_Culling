@testable import CullingCore
import XCTest

/// Slice 008 (livraison 2) : règle PURE des propositions (R5). Aucune base, aucun fichier. Une proposition n'est
/// jamais une preuve ; elle ne vient jamais d'un nom, d'une taille seule ni d'une date seule.
final class RelocationProposalRulesTests: XCTestCase {
    private let date: Int64 = 1_700_000_000_000_000_000

    private func observation(
        fileNo: UInt64? = 100, volume: String? = "VOLUME-A", fs: FSKind = .apfs, links: Int = 1,
        size: Int64 = 1_000, mtimeNs: Int64? = nil
    ) -> Observation {
        Observation(
            fileNo: fileNo, volumeUUID: volume, fsKind: fs, linkCount: links,
            size: size, mtimeNs: mtimeNs ?? date, observedAt: 1_000, basis: .observed
        )
    }

    private func key(_ path: String, size: Int64 = 1_000, mtimeNs: Int64? = nil) -> RelocationVetoKey {
        RelocationVetoKey(libraryID: 1, path: path, size: size, mtimeNs: mtimeNs ?? date)
    }

    private func departure(
        _ relocation: Int64, photo: Int64, path: String = "old/a.jpg", observation: Observation?? = nil,
        vetoes: Set<RelocationVetoKey> = []
    ) -> ProposalDeparture {
        ProposalDeparture(
            relocationID: relocation, photoID: photo, path: path,
            observation: observation ?? self.observation(), vetoes: vetoes
        )
    }

    private func present(_ photo: Int64, path: String, observation: Observation? = nil, size: Int64 = 1_000, mtimeNs: Int64? = nil)
        -> ProposalPresent {
        let observed = observation ?? self.observation(fileNo: UInt64(photo) + 500, size: size, mtimeNs: mtimeNs)
        return ProposalPresent(
            photoID: photo, path: path, observation: observed, key: key(path, size: observed.size, mtimeNs: observed.mtimeNs)
        )
    }

    // MARK: - Ce qui est proposé

    func testACopyWithTheSameSizeAndDateIsProposedWithADifferentFileIdentifier() {
        let result = RelocationProposalRules.propose(
            departures: [departure(1, photo: 1)], present: [present(9, path: "new/copy.jpg")]
        )
        XCTAssertEqual(result[1]?.map(\.photoID), [9])
        XCTAssertEqual(result[1]?.first?.reasons, [.sameSizeAndDate(.different)])
    }

    func testAnUnusableIdentifierGivesUnavailableNeverEqual() {
        let noIdentifier = observation(fileNo: 100, fs: .other)
        let result = RelocationProposalRules.propose(
            departures: [departure(1, photo: 1)],
            present: [present(9, path: "new/x.jpg", observation: noIdentifier)]
        )
        XCTAssertEqual(result[1]?.first?.reasons, [.sameSizeAndDate(.unavailable)])
        let noVolume = RelocationProposalRules.propose(
            departures: [departure(1, photo: 1, observation: .some(observation(volume: nil)))],
            present: [present(9, path: "new/x.jpg")]
        )
        XCTAssertEqual(noVolume[1]?.first?.reasons, [.sameSizeAndDate(.unavailable)], "volume inconnu : jamais « égal »")
    }

    func testTheSameIdentifierOnTwoDifferentVolumesIsNeverEqual() {
        let other = observation(fileNo: 100, volume: "VOLUME-B")
        let result = RelocationProposalRules.propose(
            departures: [departure(1, photo: 1)], present: [present(9, path: "new/x.jpg", observation: other)]
        )
        XCTAssertEqual(result[1]?.first?.reasons, [.sameSizeAndDate(.unavailable)], "un identifiant n'a de sens que sur son volume")
    }

    func testTheSameVolumeAndIdentifierIsReportedAsEqualWhenItWasNotApplied() {
        let same = observation(fileNo: 100)
        let result = RelocationProposalRules.propose(
            departures: [departure(1, photo: 1)], present: [present(9, path: "new/x.jpg", observation: same)]
        )
        XCTAssertEqual(result[1]?.first?.reasons, [.sameSizeAndDate(.equal)])
    }

    func testTheSamePathAloneIsProposedWithoutAnyObservation() {
        let result = RelocationProposalRules.propose(
            departures: [departure(1, photo: 1, path: "a/two.jpg", observation: .some(nil))],
            present: [present(9, path: "a/two.jpg", size: 5, mtimeNs: 5)]
        )
        XCTAssertEqual(result[1]?.first?.reasons, [.samePath])
    }

    func testBothReasonsAreReportedTogether() {
        let result = RelocationProposalRules.propose(
            departures: [departure(1, photo: 1, path: "a/two.jpg")], present: [present(9, path: "a/two.jpg")]
        )
        XCTAssertEqual(result[1]?.first?.reasons, [.sameSizeAndDate(.different), .samePath])
    }

    // MARK: - Ce qui n'est JAMAIS proposé

    func testNeverFromANameASizeAloneOrADateAlone() {
        let present = [
            present(2, path: "z/a.jpg", size: 1_000, mtimeNs: 5),      // même taille seule, même nom de fichier
            present(3, path: "z/b.jpg", size: 7, mtimeNs: 1_700_000_000_000_000_000), // même date seule
            present(4, path: "z/c.jpg", size: 7, mtimeNs: 6),
        ]
        XCTAssertEqual(
            RelocationProposalRules.propose(departures: [departure(1, photo: 1, path: "old/a.jpg")], present: present), [:]
        )
    }

    func testADateOneNanosecondApartIsNotTheSameDate() {
        XCTAssertEqual(
            RelocationProposalRules.propose(
                departures: [departure(1, photo: 1)],
                present: [present(9, path: "x.jpg", mtimeNs: date + 1)]
            ), [:]
        )
    }

    func testADepartureWithoutObservationOnlyGetsTheSamePath() {
        let result = RelocationProposalRules.propose(
            departures: [departure(1, photo: 1, path: "old/a.jpg", observation: .some(nil))],
            present: [present(9, path: "elsewhere/a.jpg")]
        )
        XCTAssertEqual(result, [:])
    }

    func testARefusedPairIsNotProposedAgainWhileTheCandidateIsUnchanged() {
        let refused = key("new/copy.jpg")
        let candidates = [present(9, path: "new/copy.jpg")]
        XCTAssertEqual(
            RelocationProposalRules.propose(departures: [departure(1, photo: 1, vetoes: [refused])], present: candidates), [:]
        )
        // Le refus ne vaut que pour ce fichier tel qu'il est : autre chemin, autre taille ou autre date → reproposé.
        let moved = [present(9, path: "newer/copy.jpg")]
        XCTAssertNotNil(
            RelocationProposalRules.propose(departures: [departure(1, photo: 1, vetoes: [refused])], present: moved)[1]
        )
    }

    func testAVetoForAnotherPhotoDoesNotHideTheCandidateFromThisOne() {
        let result = RelocationProposalRules.propose(
            departures: [departure(1, photo: 1, vetoes: []), departure(2, photo: 2, vetoes: [key("new/copy.jpg")])],
            present: [present(9, path: "new/copy.jpg")]
        )
        XCTAssertNotNil(result[1])
        XCTAssertNil(result[2])
    }

    func testAPhotoIsNeverProposedForItself() {
        XCTAssertEqual(
            RelocationProposalRules.propose(
                departures: [departure(1, photo: 1, path: "a.jpg")], present: [present(1, path: "a.jpg")]
            ), [:]
        )
    }

    // MARK: - Plusieurs candidats, plusieurs départs

    func testSeveralCandidatesAreAllReturnedInAStableOrderAndNoneIsChosen() {
        let candidates = [present(9, path: "z/copy.jpg"), present(7, path: "b/copy.jpg"), present(8, path: "b/copy.jpg")]
        let result = RelocationProposalRules.propose(departures: [departure(1, photo: 1)], present: candidates)
        XCTAssertEqual(result[1]?.map(\.photoID), [7, 8, 9], "triés par chemin puis identifiant")
    }

    func testACandidateThatIsStronglyTheFileOfAnotherDepartureIsNotProposedForThisOne() {
        // La photo 9 a le même identifiant de fichier que le départ 2 : preuve plus forte pour 2 que pour 1.
        let owner = observation(fileNo: 42)
        let result = RelocationProposalRules.propose(
            departures: [
                departure(1, photo: 1, observation: .some(observation(fileNo: 41))),
                departure(2, photo: 2, observation: .some(owner)),
            ],
            present: [present(9, path: "new/x.jpg", observation: owner)]
        )
        XCTAssertNil(result[1], "ne pas proposer pour 1 un fichier qui est manifestement celui de 2")
        XCTAssertEqual(result[2]?.first?.reasons, [.sameSizeAndDate(.equal)])
    }

    func testTwoDeparturesWithoutAnyOwnerCanBothBeOfferedTheSameCandidate() {
        let result = RelocationProposalRules.propose(
            departures: [
                departure(1, photo: 1, observation: .some(observation(fileNo: 41))),
                departure(2, photo: 2, observation: .some(observation(fileNo: 42))),
            ],
            present: [present(9, path: "new/x.jpg")]
        )
        XCTAssertEqual(result[1]?.map(\.photoID), [9])
        XCTAssertEqual(result[2]?.map(\.photoID), [9], "l'ambiguïté est montrée, pas résolue")
    }

    func testTheResultDoesNotDependOnTheOrderOfTheInputs() {
        let departures = [departure(1, photo: 1), departure(2, photo: 2, path: "old/b.jpg")]
        let candidates = [present(9, path: "n/a.jpg"), present(8, path: "n/b.jpg"), present(7, path: "old/b.jpg")]
        let reference = RelocationProposalRules.propose(departures: departures, present: candidates)
        XCTAssertEqual(RelocationProposalRules.propose(departures: departures.reversed(), present: candidates.reversed()), reference)
        XCTAssertEqual(RelocationProposalRules.propose(departures: departures, present: candidates.shuffled()), reference)
    }

    // MARK: - Relevé confirmé

    func testTheEvidenceOfAL1RelocationStaysReadableAndTheCarryIsOptional() throws {
        let l1 = RelocationEvidence(
            v: 1, rule: "R1", mode: "auto", signals: .init(fileID: true, size: true, mtime: true),
            values: .init(fileNo: 1, volumeUUID: "V", fsKind: "apfs", linkCount: 1, size: 2, mtimeNs: 3),
            basis: "observed", observedAt: 4, candidates: 1
        )
        let json = l1.encoded()
        XCTAssertFalse(json.contains("carry"), "un relevé de la livraison 1 ne change pas")
        XCTAssertFalse(json.contains("kind"))
        guard case let .evidence(read) = RelocationEvidence.read(json) else { return XCTFail(json) }
        XCTAssertNil(read.carry)
        XCTAssertNil(read.kind)

        var confirmed = l1
        confirmed.kind = "confirmed"
        confirmed.carry = RelocationCarry(
            candidateID: 9, choice: "candidate", finalDecision: .init(flag: "keep", updatedAt: 5),
            finalDecisionFromCandidate: true, displacedFromDeparture: .init(flag: "reject", updatedAt: 6),
            displacedFromCandidate: nil, movedMembers: [.init(collectionID: 1, addedAt: 7)],
            droppedMembers: [], finalMembers: [1]
        )
        guard case let .evidence(back) = RelocationEvidence.read(confirmed.encoded()) else { return XCTFail() }
        XCTAssertEqual(back.carry, confirmed.carry)
        XCTAssertEqual(back.kind, "confirmed")
    }
}
