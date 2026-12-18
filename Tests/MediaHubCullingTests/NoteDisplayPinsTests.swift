import CullingCore
@testable import MediaHubCulling
import XCTest

/// Slice 089 : une relecture commencée avant le clic ne ramène pas l'ancienne note.
final class NoteDisplayPinsTests: XCTestCase {
    private let id: Int64 = 7
    private let other: Int64 = 8
    private let clicked = Date(timeIntervalSince1970: 1_000)

    func testAStaleSnapshotKeepsTheNoteJustRecorded() {
        var pins = pinned(rating: 5)
        var stale = snapshot(ratings: [id: PhotoRating(4)!, other: PhotoRating(1)!])
        pins.protect(&stale, now: clicked.addingTimeInterval(0.2))
        XCTAssertEqual(stale.ratings[id], PhotoRating(5))
        XCTAssertEqual(stale.ratings[other], PhotoRating(1), "les autres photos suivent la relecture")
        XCTAssertFalse(pins.isEmpty)
    }

    func testTheSnapshotThatConfirmsTheNoteRemovesThePin() {
        var pins = pinned(rating: 5)
        var confirmed = snapshot(ratings: [id: PhotoRating(5)!])
        pins.protect(&confirmed, now: clicked.addingTimeInterval(0.2))
        XCTAssertTrue(pins.isEmpty)
        var later = snapshot(ratings: [id: PhotoRating(2)!])
        pins.protect(&later, now: clicked.addingTimeInterval(0.4))
        XCTAssertEqual(later.ratings[id], PhotoRating(2), "après confirmation, la relecture fait foi")
    }

    func testAPinOlderThanItsLifetimeGivesWayToTheSnapshot() {
        var pins = pinned(rating: 5)
        var snapshot = snapshot(ratings: [id: PhotoRating(3)!])
        pins.protect(&snapshot, now: clicked.addingTimeInterval(NoteDisplayPins.lifetime + 0.1))
        XCTAssertEqual(snapshot.ratings[id], PhotoRating(3))
        XCTAssertTrue(pins.isEmpty)
    }

    func testAClearJustRecordedIsKeptAgainstTheOldStars() {
        var pins = NoteDisplayPins()
        pins.pin(id, from: snapshot(clears: [id: "image:4"]), at: clicked)
        var stale = snapshot(ratings: [id: PhotoRating(4)!])
        pins.protect(&stale, now: clicked.addingTimeInterval(0.1))
        XCTAssertNil(stale.ratings[id])
        XCTAssertEqual(stale.clears[id], "image:4")
    }

    func testOnlyCullingIntentionIsPinnedNotTheFileState() {
        var pins = pinned(rating: 5)
        var stale = snapshot(ratings: [id: PhotoRating(4)!])
        stale.fileWrites[id] = FileWriteRecord(
            assetID: id, kind: .verified, failureReason: nil, stars: 5, requestedClear: false,
            backupName: nil, writtenSHA256: nil, contentSHA256: nil, updatedAt: clicked
        )
        pins.protect(&stale, now: clicked.addingTimeInterval(0.1))
        XCTAssertEqual(stale.fileWrites[id]?.kind, .verified, "l'état d'écriture vient toujours de la relecture")
    }

    private func pinned(rating: Int) -> NoteDisplayPins {
        var pins = NoteDisplayPins()
        pins.pin(id, from: snapshot(ratings: [id: PhotoRating(rating)!]), at: clicked)
        return pins
    }

    private func snapshot(
        ratings: [Int64: PhotoRating] = [:], clears: [Int64: String] = [:]
    ) -> NoteSourcesSnapshot {
        NoteSourcesSnapshot(ratings: ratings, clears: clears)
    }
}
