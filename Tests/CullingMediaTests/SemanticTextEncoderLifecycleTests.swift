import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

final class SemanticTextEncoderLifecycleTests: XCTestCase {
    func testIdleUnloadReloadsOnNextEncode() async throws {
        let clock = SteppingSemanticTextEncoderClock()
        let inner = MockSemanticTextEncoder()
        let encoder = IdleUnloadingTextEncoder(inner: inner, clock: clock, idleUnloadInterval: 300)
        let ids = Array(repeating: Int32(4), count: 64)
        _ = try await encoder.encode(ids: ids)
        XCTAssertEqual(encoder.testingLoadCount, 1)
        clock.advance(by: 301)
        encoder.unloadIfIdle()
        XCTAssertEqual(encoder.testingLoadCount, 0)
        _ = try await encoder.encode(ids: ids)
        XCTAssertEqual(encoder.testingLoadCount, 1)
    }

    func testReleaseClearsLoadState() async throws {
        let encoder = IdleUnloadingTextEncoder(inner: MockSemanticTextEncoder())
        _ = try await encoder.encode(ids: Array(repeating: 1, count: 64))
        XCTAssertEqual(encoder.testingLoadCount, 1)
        encoder.releaseResources()
        XCTAssertEqual(encoder.testingLoadCount, 0)
    }

    func testCoreMLReleaseResourcesDoesNotCrash() throws {
        let built = try SemanticTextPackageFixtures.writeImportablePackage()
        defer { try? FileManager.default.removeItem(at: built.root) }
        _ = try SemanticModelBundle.load(from: built.root, expectedSpace: built.imageSpace)
        let textBundle = try SemanticTextBundle.load(from: built.root, pairedImageSpace: built.imageSpace)
        let encoder = try CoreMLSemanticTextEncoder(bundle: textBundle, clock: SteppingSemanticTextEncoderClock())
        encoder.releaseResources()
        encoder.unloadIfIdle()
    }
}