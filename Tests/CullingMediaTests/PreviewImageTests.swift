import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

final class PreviewImageTests: XCTestCase {
    private var library: TemporaryLibrary!

    override func setUpWithError() throws {
        library = try TemporaryLibrary()
    }

    override func tearDown() {
        library.remove()
    }

    func testTwentySuccessiveRequestsReturnTheImageAndTheFileName() async throws {
        var files: [URL] = []
        for i in 1...20 {
            files.append(try library.addImage(
                "p/photo-\(i).jpg", format: .jpeg, width: 200 + i * 10, height: 100 + i * 5
            ))
        }
        let coordinator = PreviewCoordinator(maxPixel: 150)
        for (index, file) in files.enumerated() {
            let result = try await coordinator.request(fileURL: file)
            XCTAssertEqual(result.fileName, "photo-\(index + 1).jpg")
            // Réduite au maximum demandé, pas agrandie.
            XCTAssertEqual(max(result.image.width, result.image.height), 150)
            XCTAssertGreaterThan(result.image.width, result.image.height)
        }
    }

    func testSmallImagesAreNotUpscaled() async throws {
        let file = try library.addImage("tiny.png", format: .png, width: 40, height: 30)
        let result = try await PreviewCoordinator(maxPixel: 1600).request(fileURL: file)
        XCTAssertEqual(result.image.width, 40)
        XCTAssertEqual(result.image.height, 30)
    }

    func testAnUnreadableFileThrowsInsteadOfCrashing() async throws {
        let file = try library.addFile("broken.jpg")
        do {
            _ = try await PreviewCoordinator().request(fileURL: file)
            XCTFail("une erreur était attendue")
        } catch {
            XCTAssertEqual(error as? ImageDecodingError, .unreadable)
        }
    }

    func testANewRequestCancelsThePreviousOne() async throws {
        let slow = try library.addImage("slow.jpg")
        let fast = try library.addImage("fast.jpg")
        let started = expectation(description: "décodage lent commencé")
        let gate = DispatchSemaphore(value: 0)
        let coordinator = PreviewCoordinator(maxPixel: 100) { url, max in
            if url.lastPathComponent == "slow.jpg" {
                started.fulfill()
                gate.wait()
            }
            return try ImageDecoder.thumbnail(of: url, maxPixel: max)
        }

        let first = Task { try await coordinator.request(fileURL: slow) }
        await fulfillment(of: [started], timeout: 5)
        let second = Task { try await coordinator.request(fileURL: fast) }
        // Laisser la seconde demande remplacer la première avant de libérer le décodage lent.
        try await Task.sleep(nanoseconds: 100_000_000)
        gate.signal()

        let secondResult = try await second.value
        XCTAssertEqual(secondResult.fileName, "fast.jpg")
        do {
            _ = try await first.value
            XCTFail("la première demande aurait dû être annulée")
        } catch {
            XCTAssertTrue(error is CancellationError, "\(error)")
        }
    }

    func testCancellingTheCallerCancelsTheDecode() async throws {
        let slow = try library.addImage("slow.jpg")
        let started = expectation(description: "commencé")
        let gate = DispatchSemaphore(value: 0)
        let coordinator = PreviewCoordinator(maxPixel: 100) { url, max in
            started.fulfill()
            gate.wait()
            return try ImageDecoder.thumbnail(of: url, maxPixel: max)
        }
        let task = Task { try await coordinator.request(fileURL: slow) }
        await fulfillment(of: [started], timeout: 5)
        task.cancel()
        gate.signal()
        do {
            _ = try await task.value
            XCTFail("annulation attendue")
        } catch {
            XCTAssertTrue(error is CancellationError, "\(error)")
        }
    }
}
