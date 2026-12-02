@testable import CullingCore
import XCTest

/// Slice 008 : règles PURES de rapprochement (`contracts/rapprochement-regles.md`, R0 à R13). Aucune base, aucun
/// fichier : seulement des valeurs. Le dernier test vérifie que le verdict ne dépend pas de l'ordre des entrées.
final class RelocationRulesTests: XCTestCase {
    private let volume = "VOLUME-A"

    private func observation(
        fileNo: UInt64? = 100, volume: String? = "VOLUME-A", fs: FSKind = .apfs, links: Int = 1,
        size: Int64 = 1_000, mtimeNs: Int64 = 1_700_000_000_000_000_000, observedAt: Double = 1_000,
        basis: Observation.Basis = .observed
    ) -> Observation {
        Observation(
            fileNo: fileNo, volumeUUID: volume, fsKind: fs, linkCount: links,
            size: size, mtimeNs: mtimeNs, observedAt: observedAt, basis: basis
        )
    }

    private func departure(
        _ id: Int64 = 1, observation: Observation? = nil, dataAt: Double? = 2_000, vetoes: Set<RelocationVetoKey> = []
    ) -> RelocationDeparture {
        RelocationDeparture(
            photoID: id, libraryID: 1, observation: observation ?? self.observation(),
            earliestDataAt: dataAt, vetoes: vetoes
        )
    }

    private func present(
        _ id: Int64, path: String = "new/a.jpg", observation: Observation? = nil, data: Bool = false, library: Int64 = 1
    ) -> RelocationPresent {
        RelocationPresent(
            photoID: id, libraryID: library, path: path, observation: observation ?? self.observation(),
            hasUserData: data
        )
    }

    private func verdict(_ departures: [RelocationDeparture], _ present: [RelocationPresent], for id: Int64 = 1) -> RelocationVerdict? {
        RelocationRules.match(departures: departures, present: present)[id]
    }

    // MARK: - Ce qu'est une observation utilisable

    func testAnIdentifierIsUsableOnlyOnApfsWithAKnownVolumeAndASingleLink() {
        XCTAssertNotNil(observation().fileNo)
        XCTAssertNil(observation(fs: .other).fileNo, "HFS+, exFAT, réseau : aucun identifiant utilisé")
        XCTAssertNil(observation(volume: nil).fileNo, "volume inconnu : aucun identifiant utilisé")
        XCTAssertNil(observation(links: 2).fileNo, "lien dur : aucun identifiant utilisé")
        XCTAssertNil(observation(links: 0).fileNo)
        XCTAssertNil(observation(fileNo: 0).fileNo, "zéro n'est pas un identifiant")
        XCTAssertNil(observation(fileNo: UInt64(Int64.max) + 1).fileNo, "hors de l'intervalle stockable")
        XCTAssertFalse(observation(fs: .other).isUsable)
    }

    // MARK: - Preuve forte (R1)

    func testSameFileSameSizeSameDateOnTheSameVolumeIsAnAutomaticMatch() throws {
        guard case let .automatic(candidate, evidence)? = verdict([departure()], [present(2)]) else {
            return XCTFail("\(String(describing: verdict([departure()], [present(2)])))")
        }
        XCTAssertEqual(candidate, 2)
        XCTAssertEqual(evidence.rule, "R1")
        XCTAssertEqual(evidence.mode, "auto")
        XCTAssertEqual(evidence.signals, .init(fileID: true, size: true, mtime: true))
        XCTAssertEqual(evidence.values.fileNo, 100)
        XCTAssertEqual(evidence.values.volumeUUID, volume)
        XCTAssertEqual(evidence.values.linkCount, 1)
        XCTAssertEqual(evidence.candidates, 1)
    }

    func testNoObservationAtDepartureIsNeverAMatch() {
        XCTAssertEqual(
            verdict([RelocationDeparture(photoID: 1, libraryID: 1, observation: nil, earliestDataAt: 2_000)], [present(2)]),
            .unresolved(.noObservation)
        )
    }

    func testAnUnusableObservationAtDepartureIsNeverAMatch() {
        for unusable in [observation(fs: .other), observation(links: 2), observation(volume: nil)] {
            XCTAssertEqual(
                verdict([departure(observation: unusable)], [present(2, observation: unusable)]),
                .unresolved(.unusableObservation)
            )
        }
    }

    func testAHardLinkCreatedAfterTheObservationMakesTheCandidateUnusable() {
        // Le départ avait un seul lien ; le candidat en a maintenant deux : son identifiant n'est plus utilisable.
        let linked = observation(links: 2)
        XCTAssertEqual(verdict([departure()], [present(2, observation: linked)]), .unresolved(.noCandidate))
    }

    func testDataOlderThanTheObservationIsNeverAMatchWithoutRetroactiveCertification() {
        // R12 : la décision date d'avant la première observation (donnée héritée d'avant la 008).
        XCTAssertEqual(verdict([departure(dataAt: 500)], [present(2)]), .unresolved(.dataBeforeObservation))
        XCTAssertEqual(verdict([departure(dataAt: nil)], [present(2)]), .unresolved(.dataBeforeObservation))
        // Frontière : une donnée écrite à l'instant exact de l'observation est admise (>=).
        guard case .automatic? = verdict([departure(dataAt: 1_000)], [present(2)]) else { return XCTFail("frontière") }
    }

    func testAChangedSizeOrDateIsAWeakCandidateAndNeverAMatch() {
        XCTAssertEqual(verdict([departure()], [present(2, observation: observation(size: 1_001))]), .unresolved(.weakCandidate))
        XCTAssertEqual(
            verdict([departure()], [present(2, observation: observation(mtimeNs: 1_700_000_000_000_000_001))]),
            .unresolved(.weakCandidate), "un écart d'une nanoseconde suffit"
        )
    }

    func testAnotherVolumeOrAnotherFileIsNoCandidate() {
        let otherVolume = observation(volume: "VOLUME-B")
        XCTAssertEqual(verdict([departure()], [present(2, observation: otherVolume)]), .unresolved(.noCandidate))
        XCTAssertEqual(verdict([departure()], [present(2, observation: observation(fileNo: 101))]), .unresolved(.noCandidate))
        XCTAssertEqual(verdict([departure()], []), .unresolved(.noCandidate))
    }

    // MARK: - Unicité et conflits (R2, R8)

    func testTwoPresentPhotosSharingTheIdentityAreAmbiguous() {
        XCTAssertEqual(
            verdict([departure()], [present(2, path: "x/a.jpg"), present(3, path: "y/a.jpg")]),
            .unresolved(.ambiguous)
        )
    }

    func testTwoDeparturesForOneCandidateAreBothAmbiguous() {
        let both = [departure(1), departure(4)]
        XCTAssertEqual(verdict(both, [present(2)], for: 1), .unresolved(.ambiguous))
        XCTAssertEqual(verdict(both, [present(2)], for: 4), .unresolved(.ambiguous))
    }

    func testACandidateThatCarriesUserDataIsAConflictAndIsRefused() {
        XCTAssertEqual(verdict([departure()], [present(2, data: true)]), .unresolved(.noCandidate))
    }

    func testACandidateInAnotherLibraryIsNotMatchedInThisDelivery() {
        XCTAssertEqual(verdict([departure()], [present(2, library: 2)]), .unresolved(.noCandidate))
    }

    // MARK: - Refus de l'utilisateur (Défaire)

    func testAVetoedPairIsNotProposedAgainButAChangedCandidateIs() {
        let key = RelocationVetoKey(libraryID: 1, path: "new/a.jpg", size: 1_000, mtimeNs: 1_700_000_000_000_000_000)
        XCTAssertEqual(verdict([departure(vetoes: [key])], [present(2)]), .unresolved(.vetoed))
        // Le refus vaut pour le candidat TEL QU'IL ÉTAIT : un autre chemin n'est pas le même refus.
        guard case .automatic? = verdict([departure(vetoes: [key])], [present(2, path: "new/b.jpg")]) else {
            return XCTFail("un autre chemin n'est pas refusé")
        }
    }

    // MARK: - Déterminisme (I9)

    func testTheVerdictsDoNotDependOnTheOrderOfTheInputs() {
        let departures = [departure(1), departure(4, observation: observation(fileNo: 200)), departure(6, observation: observation(fileNo: 300))]
        let presents = [
            present(2, path: "x/a.jpg"),
            present(5, path: "x/b.jpg", observation: observation(fileNo: 200)),
            present(7, path: "x/c.jpg", observation: observation(fileNo: 300, size: 5)),
        ]
        let reference = RelocationRules.match(departures: departures, present: presents)
        XCTAssertEqual(reference.count, 3)
        for _ in 0 ..< 20 {
            XCTAssertEqual(RelocationRules.match(departures: departures.shuffled(), present: presents.shuffled()), reference)
        }
        XCTAssertEqual(reference[6], .unresolved(.weakCandidate))
    }

    // MARK: - Preuve enregistrée

    func testTheStoredEvidenceRoundTripsIsSortedAndToleratesAnotherVersion() throws {
        guard case let .automatic(_, evidence)? = verdict([departure()], [present(2)]) else { return XCTFail() }
        let json = evidence.encoded()
        XCTAssertEqual(RelocationEvidence.read(json), .evidence(evidence))
        let keys = ["basis", "candidates", "mode", "observedAt", "rule", "signals", "v", "values"]
        let positions = keys.map { json.range(of: "\"\($0)\"")?.lowerBound }
        XCTAssertFalse(positions.contains { $0 == nil }, json)
        XCTAssertEqual(positions.compactMap { $0 }, positions.compactMap { $0 }.sorted(), "clés triées : rendu stable")
        XCTAssertFalse(json.contains("/"), "aucun chemin dans la preuve : elle ne contient que des signaux et des valeurs")

        XCTAssertEqual(RelocationEvidence.read(#"{"v": 2, "rule": "R9"}"#), .otherVersion(2))
        XCTAssertEqual(RelocationEvidence.read("pas du json"), .unreadable)
        XCTAssertEqual(RelocationEvidence.read(#"{"v": 1}"#), .unreadable)
    }
}
