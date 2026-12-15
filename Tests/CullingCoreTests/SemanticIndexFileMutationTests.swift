@testable import CullingCore
import CullingTestSupport
import XCTest

final class SemanticIndexFileMutationTests: XCTestCase {
    private var store: TestCatalog!
    private let coordination = SemanticIndexPathCoordination.shared

    override func setUpWithError() throws {
        store = try TestCatalog()
        SemanticIndexLiveCoordination.activeEncodingSessions = { [] }
        SemanticIndexLiveCoordination.activeEncodingSessionsForDatabasePath = { _ in [] }
    }

    override func tearDown() {
        coordination.testingAfterOpeningAdmissionBarrier = nil
        coordination.testingAfterSessionAdmissionBarrier = nil
        coordination.testingBeforeInitialDatabasePoolOpen = nil
        coordination.testingAfterInitialDatabasePoolOpen = nil
        coordination.testingFileMutationBarrier = nil
        coordination.testingFileMutationProceed = nil
        SemanticIndexLiveCoordination.activeEncodingSessions = { [] }
        SemanticIndexLiveCoordination.activeEncodingSessionsForDatabasePath = { _ in [] }
        store?.remove()
        store = nil
    }

    func testOpenRefusedWhileEraseHoldsExclusiveMutation() throws {
        let space = SemanticVectorSpace.testMockV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let url = index.databaseURL
        let catalog = store.catalog
        let mutationHeld = expectation(description: "mutation barrier")
        let releaseMutation = DispatchSemaphore(value: 0)
        coordination.testingFileMutationBarrier = {
            mutationHeld.fulfill()
            releaseMutation.wait()
        }

        let eraseFinished = expectation(description: "erase finished")
        let eraseError = LockedBox<Error>()
        DispatchQueue.global(qos: .userInitiated).async {
            defer { eraseFinished.fulfill() }
            do {
                _ = try SemanticIndex.erase(for: catalog, closing: index)
            } catch {
                eraseError.set(error)
            }
        }

        wait(for: [mutationHeld], timeout: 3)
        XCTAssertThrowsError(try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: space)) { error in
            XCTAssertEqual(error as? SemanticIndexError, .fileMutationInProgress)
        }
        releaseMutation.signal()
        wait(for: [eraseFinished], timeout: 3)
        XCTAssertNil(eraseError.get())
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        _ = try SemanticIndex.create(catalog: catalog, activeVectorSpace: space)
    }

    func testEraseRefusedWhileOpeningAdmissionHeld() throws {
        let space = SemanticVectorSpace.testMockV1
        _ = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let catalog = store.catalog
        let admissionHeld = expectation(description: "opening admission")
        let releaseAdmission = DispatchSemaphore(value: 0)
        coordination.testingAfterOpeningAdmissionBarrier = {
            admissionHeld.fulfill()
            releaseAdmission.wait()
        }

        let openFinished = expectation(description: "open finished")
        DispatchQueue.global(qos: .userInitiated).async {
            defer { openFinished.fulfill() }
            _ = try? SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: space)
        }

        wait(for: [admissionHeld], timeout: 3)
        XCTAssertThrowsError(try SemanticIndex.erase(for: catalog)) { error in
            XCTAssertEqual(error as? SemanticIndexError, .fileMutationInProgress)
        }
        releaseAdmission.signal()
        wait(for: [openFinished], timeout: 3)
    }

    func testQuarantineRefusedWhileSessionAdmissionHeld() throws {
        let space = SemanticVectorSpace.testMockV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let url = index.databaseURL
        try index.shutDown()
        let catalog = store.catalog

        let admissionHeld = expectation(description: "session admission")
        let releaseAdmission = DispatchSemaphore(value: 0)
        coordination.testingAfterSessionAdmissionBarrier = {
            admissionHeld.fulfill()
            releaseAdmission.wait()
        }

        let pathCoord = SemanticIndexPathCoordination.shared
        let sessionFinished = expectation(description: "session scope finished")
        DispatchQueue.global(qos: .userInitiated).async {
            defer { sessionFinished.fulfill() }
            try? pathCoord.withOpeningAdmission(databaseURL: url) {
                try pathCoord.withSessionAdmission(databaseURL: url) {}
            }
        }

        wait(for: [admissionHeld], timeout: 3)
        XCTAssertThrowsError(try SemanticIndex.quarantineCorruptSemanticFile(catalog: catalog)) { error in
            XCTAssertEqual(error as? SemanticIndexError, .fileMutationInProgress)
        }
        releaseAdmission.signal()
        wait(for: [sessionFinished], timeout: 3)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }

    func testConcurrentExclusiveMutationsRefuseSecond() throws {
        let space = SemanticVectorSpace.testMockV1
        _ = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let catalog = store.catalog
        let firstHeld = expectation(description: "first mutation")
        let releaseFirst = DispatchSemaphore(value: 0)
        coordination.testingFileMutationBarrier = {
            firstHeld.fulfill()
            releaseFirst.wait()
        }

        let firstFinished = expectation(description: "first erase finished")
        DispatchQueue.global(qos: .userInitiated).async {
            defer { firstFinished.fulfill() }
            _ = try? SemanticIndex.erase(for: catalog)
        }

        wait(for: [firstHeld], timeout: 3)
        XCTAssertThrowsError(try SemanticIndex.quarantineCorruptSemanticFile(catalog: catalog)) { error in
            XCTAssertEqual(error as? SemanticIndexError, .fileMutationInProgress)
        }
        releaseFirst.signal()
        wait(for: [firstFinished], timeout: 3)
    }

    func testSymlinkedCatalogIndexDirectorySharesCoordinationAndOpenCount() throws {
        let space = SemanticVectorSpace.testMockV1
        let instance = try store.catalog.catalogInstanceID()
        let hold = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let realDB = hold.databaseURL

        let aliasRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("semantic-alias-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: aliasRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: aliasRoot) }

        let realIndexDir = SemanticIndexPaths.indexDirectory(beneath: store.catalog.catalogDirectory)
        let aliasIndexDir = aliasRoot.appendingPathComponent(SemanticIndexPaths.subdirectoryName, isDirectory: true)
        try FileManager.default.createSymbolicLink(at: aliasIndexDir, withDestinationURL: realIndexDir)

        let aliasDB = SemanticIndexPaths.databaseURL(catalogInstanceID: instance, in: aliasRoot)
        XCTAssertEqual(
            SemanticIndexPaths.coordinationPathKey(for: realDB),
            SemanticIndexPaths.coordinationPathKey(for: aliasDB)
        )

        let viaAlias = try coordination.withOpeningAdmission(databaseURL: aliasDB) {
            try SemanticIndex(databaseURL: aliasDB, catalogInstanceID: instance)
        }
        defer { try? viaAlias.shutDown() }

        XCTAssertEqual(SemanticIndexOpenHandleRegistry.shared.openCount(for: realDB), 2)
        XCTAssertThrowsError(try SemanticIndex.erase(for: store.catalog, closing: hold)) { error in
            guard case .eraseRefusedOpenHandles(let count) = error as? SemanticIndexError else {
                return XCTFail("\(error)")
            }
            XCTAssertEqual(count, 2)
        }
        try viaAlias.shutDown()
        XCTAssertEqual(SemanticIndexOpenHandleRegistry.shared.openCount(for: realDB), 1)
    }

    func testConcurrentInitialOpenOrCreatePreservesFirstWrittenVector() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.testMockV1
        let catalog = store.catalog
        let instanceID = try catalog.catalogInstanceID()
        let vector = try SemanticTestSupport.mockValidVector(space: space, seed: 0xA1)
        let photo = photos[0]

        let bootstrapHeld = expectation(description: "first bootstrap before pool")
        let releaseBootstrap = DispatchSemaphore(value: 0)
        let bootstrapLock = NSLock()
        var bootstrapBarrierActive = false
        coordination.testingBeforeInitialDatabasePoolOpen = {
            var hold = false
            bootstrapLock.lock()
            if !bootstrapBarrierActive {
                bootstrapBarrierActive = true
                hold = true
            }
            bootstrapLock.unlock()
            if hold {
                bootstrapHeld.fulfill()
                releaseBootstrap.wait()
            }
        }
        defer { coordination.testingBeforeInitialDatabasePoolOpen = nil }

        let firstDone = expectation(description: "first open finished")
        var firstError: Error?
        DispatchQueue.global(qos: .userInitiated).async {
            defer { firstDone.fulfill() }
            do {
                let opened = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: space)
                try opened.storeValid(photo: photo, vectorSpaceID: space.id, vector: vector)
                try opened.shutDown()
            } catch {
                firstError = error
            }
        }

        wait(for: [bootstrapHeld], timeout: 3)

        let secondDone = expectation(description: "second open finished")
        var secondError: Error?
        DispatchQueue.global(qos: .userInitiated).async {
            defer { secondDone.fulfill() }
            do {
                let opened = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: space)
                try opened.shutDown()
            } catch {
                secondError = error
            }
        }

        releaseBootstrap.signal()
        wait(for: [firstDone, secondDone], timeout: 10)

        XCTAssertNil(firstError)
        if let secondError = secondError as? SemanticIndexError {
            XCTAssertEqual(secondError, .databaseUnavailable)
        } else {
            XCTAssertNil(secondError)
        }

        let reopened = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: space)
        defer { try? reopened.shutDown() }
        XCTAssertEqual(reopened.catalogInstanceID, instanceID)
        let stored = try XCTUnwrap(
            try reopened.storedEmbedding(assetID: photo.id, vectorSpaceID: space.id)?.vector
        )
        XCTAssertEqual(stored, vector)

        let url = reopened.databaseURL
        let quarantined = try FileManager.default.contentsOfDirectory(
            at: url.deletingLastPathComponent(), includingPropertiesForKeys: nil
        ).filter {
            $0.lastPathComponent.contains("-quarantine-")
                && $0.lastPathComponent.hasSuffix(SemanticIndexPaths.fileSuffix)
        }
        XCTAssertTrue(quarantined.isEmpty)
    }

    func testEraseRefusesSessionRegisteredOnSameDatabasePath() throws {
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: .testMockV1)
        let path = SemanticIndexPaths.coordinationPathKey(for: index.databaseURL)
        let session = UUID()
        SemanticIndexLiveCoordination.activeEncodingSessionsForDatabasePath = { databasePath in
            databasePath == path ? [session] : []
        }
        XCTAssertThrowsError(try SemanticIndex.erase(for: store.catalog, closing: index)) { error in
            guard case .eraseRefusedActiveSessions(let set) = error as? SemanticIndexError else {
                return XCTFail("\(error)")
            }
            XCTAssertEqual(set, [session])
        }
    }
}

// MARK: - Slice 068 : ouverture concurrente pendant la création initiale

extension SemanticIndexFileMutationTests {
    /// La première ouverture a créé le fichier (pool ouvert) mais pas encore migré. Une seconde ouverture concurrente
    /// attend la fin de la création au lieu de migrer en parallèle (`duplicate column`) ou de refuser un fichier
    /// « sans identité ». Avant la slice 068, la seconde ouverture échouait aussitôt.
    func testSecondOpenWaitsForTheInitialBootstrapMigrations() throws {
        let library = try store.addLibrary()
        let photo = try store.insertPhotos(1, inLibrary: library.id)[0]
        let space = SemanticVectorSpace.testMockV1
        let catalog = store.catalog
        let vector = try SemanticTestSupport.mockValidVector(space: space, seed: 0xB2)

        let poolOpened = expectation(description: "first pool opened, migrations pending")
        let release = DispatchSemaphore(value: 0)
        let hookLock = NSLock()
        var held = false
        coordination.testingAfterInitialDatabasePoolOpen = {
            hookLock.lock()
            let hold = !held
            held = true
            hookLock.unlock()
            if hold {
                poolOpened.fulfill()
                release.wait()
            }
        }

        let firstDone = expectation(description: "first open finished")
        let firstError = LockedBox<Error>()
        DispatchQueue.global(qos: .userInitiated).async {
            defer { firstDone.fulfill() }
            do {
                let opened = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: space)
                try opened.storeValid(photo: photo, vectorSpaceID: space.id, vector: vector)
                try opened.shutDown()
            } catch {
                firstError.set(error)
            }
        }
        wait(for: [poolOpened], timeout: 3)

        let secondDone = expectation(description: "second open finished")
        let secondFinished = LockedBox<Bool>()
        let secondError = LockedBox<Error>()
        DispatchQueue.global(qos: .userInitiated).async {
            defer {
                secondFinished.set(true)
                secondDone.fulfill()
            }
            do {
                let opened = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: space)
                try opened.shutDown()
            } catch {
                secondError.set(error)
            }
        }

        Thread.sleep(forTimeInterval: 0.3)
        XCTAssertNil(secondFinished.get(), "la seconde ouverture doit attendre la fin de la création initiale")
        release.signal()
        wait(for: [firstDone, secondDone], timeout: 10)

        XCTAssertNil(firstError.get())
        XCTAssertNil(secondError.get())
        let reopened = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: space)
        defer { try? reopened.shutDown() }
        XCTAssertEqual(try reopened.storedEmbedding(assetID: photo.id, vectorSpaceID: space.id)?.vector, vector)
    }
}

private final class LockedBox<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: T?

    func set(_ value: T) {
        lock.lock()
        stored = value
        lock.unlock()
    }

    func get() -> T? {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }
}