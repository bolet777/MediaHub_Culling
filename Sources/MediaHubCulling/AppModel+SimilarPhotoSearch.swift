import Combine
import CullingCore
import CullingMedia
import Foundation

extension AppModel {
    var similarPhotoSearchState: SimilarPhotoSearchState {
        similarPhotoSearchController?.state ?? .inactive
    }

    var isSimilarPhotoSearchActive: Bool {
        similarPhotoSearchController?.isActive == true
    }

    var isProximitySearchActive: Bool {
        isContentSearchActive || isSimilarPhotoSearchActive
    }

    var similarPhotoReferenceName: String? {
        switch similarPhotoSearchState {
        case let .resolvingReference(request, _),
             let .referenceNeedsAnalysis(request, _, _):
            return request.displayFileName
        case let .searching(reference, _),
             let .result(reference, _, _),
             let .noComparableCandidate(reference, _, _):
            return reference.displayFileName
        case .failed:
            return similarPhotoSearchController?.session?.reference.displayFileName
                ?? similarPhotoSearchController?.requestedReference?.displayFileName
        case .inactive:
            return nil
        }
    }

    func installSimilarPhotoSearchController() {
        guard similarPhotoSearchController == nil else { return }
        let controller = SimilarPhotoSearchController(
            dependencies: .init(
                resolveReference: { [weak self] request in
                    guard let self else { throw CancellationError() }
                    return try await self.resolveSimilarPhotoReference(request)
                },
                rank: { [weak self] input in
                    guard let self else { throw CancellationError() }
                    return try await self.rankSimilarPhotos(input: input)
                }
            )
        )
        similarPhotoSearchController = controller
        similarPhotoSearchStateSink = controller.objectWillChange.sink { [weak self] in
            Task { @MainActor [weak self] in
                await Task.yield()
                self?.recomputeDisplayedPhotos()
                self?.objectWillChange.send()
            }
        }
    }

    func beginSimilarPhotoSearch(entryIdentity: Int64) {
        guard let libraryID = selectedLibraryID,
              let photo = photos.first(where: { $0.id == entryIdentity })
        else { return }

        if isContentSearchActive {
            contentSearchController?.removeActiveSearch()
            contentSearchSessionSort = nil
            contentSearchClearFrozenCorpusToken()
            contentSearchClearCorpusRuntimeState()
        }
        installSimilarPhotoSearchController()
        isContentSearchDetailsPresented = false
        contentSearchSessionSort = .proximity
        similarPhotoSearchController?.start(
            reference: SimilarPhotoReferenceRequest(
                entryIdentity: entryIdentity,
                libraryID: libraryID,
                displayFileName: URL(fileURLWithPath: photo.relativePath).lastPathComponent
            )
        )
        requestGridFocus()
    }

    func removeSimilarPhotoSearch() {
        similarPhotoSearchController?.removeActiveSearch()
        similarPhotoRankedScope = nil
        isContentSearchDetailsPresented = false
        contentSearchSessionSort = nil
        recomputeDisplayedPhotos()
        requestGridFocus()
    }

    func similarPhotoSearchWillChangeLibrary() {
        similarPhotoSearchController?.libraryWillChange()
        similarPhotoRankedScope = nil
    }

    func openAnalysisForSimilarPhotoReference() {
        setFilterSearchMode(.content)
        isContentSearchDetailsPresented = true
    }

    private func resolveSimilarPhotoReference(
        _ request: SimilarPhotoReferenceRequest
    ) async throws -> SimilarPhotoReferenceResolution {
        try Task.checkCancellation()
        guard selectedLibraryID == request.libraryID,
              let photo = photos.first(where: {
                  $0.id == request.entryIdentity && $0.libraryId == request.libraryID
              }),
              photo.state == .present
        else {
            return .needsAnalysis(.notAnalyzed)
        }
        guard let record = try await servedSemanticEmbeddingRecord(assetID: request.entryIdentity) else {
            return .needsAnalysis(.notAnalyzed)
        }
        let space = semanticServices.configuration.activeVectorSpace
        do {
            try SemanticVectorFP16.validate(record.vector, space: space)
        } catch {
            return .needsAnalysis(.invalidVector)
        }
        let vector = try SemanticVectorFP16.decodeFloat32(record.vector)
        let kind = browseEntries.first(where: { $0.identity == request.entryIdentity })?.kind
        return .available(
            SimilarPhotoReference(
                entryIdentity: request.entryIdentity,
                analyzedAssetID: request.entryIdentity,
                libraryID: request.libraryID,
                displayFileName: request.displayFileName,
                vectorSpaceID: space.id,
                sourceBinding: record.sourceBinding,
                vector: vector,
                provenance: kind == .couple ? .jpegOfCouple : .own
            )
        )
    }

    private func rankSimilarPhotos(
        input: SimilarPhotoRankingInput
    ) async throws -> SimilarPhotoRankingOutput {
        try Task.checkCancellation()
        guard selectedLibraryID == input.reference.libraryID,
              semanticServices.configuration.activeVectorSpace.id == input.reference.vectorSpaceID,
              let catalog,
              let context = semanticEmbeddingServeContext()
        else { throw CancellationError() }

        let snapshot = try buildBrowseSnapshotForContentSearch()
        let entries = snapshot.entries.filter { $0.identity != input.reference.entryIdentity }
        let libraryID = input.reference.libraryID
        let space = semanticServices.configuration.activeVectorSpace
        let candidateSnapshot = SimilarPhotoCandidateSnapshot(
            libraryID: libraryID,
            generation: input.generation,
            entries: entries,
            photosByID: Dictionary(
                uniqueKeysWithValues: photos.map { ($0.id, $0) }
            ),
            pairs: snapshot.capturePairs,
            serveContext: context
        )
        let catalogInstanceID = try catalog.catalogInstanceID()
        guard let token = try await currentContentSearchCorpusToken() else {
            throw CancellationError()
        }
        let corpus = try await contentSearchCorpusCache.corpus(
            catalog: catalog,
            libraryID: libraryID,
            space: space,
            token: token,
            catalogInstanceID: catalogInstanceID
        )
        let output = try await Self.rankSimilarPhotosDetached(
            snapshot: candidateSnapshot,
            corpus: corpus,
            catalog: catalog,
            space: space,
            reference: input.reference
        )
        try Task.checkCancellation()

        guard selectedLibraryID == libraryID,
              semanticServices.configuration.activeVectorSpace.id == input.reference.vectorSpaceID,
              similarPhotoSearchController?.latestGeneration == input.generation,
              let current = try await servedSemanticEmbeddingRecord(
                  assetID: input.reference.analyzedAssetID
              ),
              current.sourceBinding == input.reference.sourceBinding,
              try SemanticVectorFP16.decodeFloat32(current.vector)
                  == input.reference.vector
        else { throw CancellationError() }
        similarPhotoRankedScope = (
            generation: input.generation,
            entryIDs: Set(entries.map(\.identity))
        )
        return output
    }

    func applySimilarPhotoRankingIfNeeded(
        entries: [BrowseEntry],
        displayed: inout [Photo],
        result: inout [BrowseEntry]
    ) {
        guard let controller = similarPhotoSearchController, controller.isActive else { return }
        let referenceID = controller.session?.reference.entryIdentity
        let candidateIDs = Set(
            entries.lazy.map(\.identity).filter { $0 != referenceID }
        )
        let generation: UInt64
        switch controller.state {
        case let .result(_, _, value), let .noComparableCandidate(_, _, value):
            generation = value
        default:
            return
        }
        guard let rankedScope = similarPhotoRankedScope,
              rankedScope.generation == generation,
              rankedScope.entryIDs == candidateIDs
        else {
            controller.refreshRanking()
            return
        }

        if case .noComparableCandidate = controller.state {
            result = []
            displayed = []
            return
        }
        let entryByID = Dictionary(
            uniqueKeysWithValues: entries.map { ($0.identity, $0) }
        )
        var rankedEntries = controller.rankedEntries.compactMap {
            entryByID[$0.entryIdentity]
        }
        if let sessionSort = contentSearchSessionSort, sessionSort != .proximity {
            let pathByID = Dictionary(
                uniqueKeysWithValues: photos.map { ($0.id, $0.relativePath) }
            )
            rankedEntries.sort { lhs, rhs in
                let ascending = LibraryPathOrder.comesBefore(
                    pathByID[lhs.identity] ?? "",
                    pathByID[rhs.identity] ?? ""
                )
                return sessionSort == .pathAscending ? ascending : !ascending
            }
        }
        result = rankedEntries
        let photoByID = Dictionary(
            uniqueKeysWithValues: photos.map { ($0.id, $0) }
        )
        displayed = rankedEntries.compactMap { photoByID[$0.identity] }
    }

    nonisolated private static func rankSimilarPhotosDetached(
        snapshot: SimilarPhotoCandidateSnapshot,
        corpus: SemanticSearchCorpus,
        catalog: Catalog,
        space: SemanticVectorSpace,
        reference: SimilarPhotoReference
    ) async throws -> SimilarPhotoRankingOutput {
        try await Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            guard reference.libraryID == snapshot.libraryID,
                  reference.vectorSpaceID == space.id,
                  snapshot.generation > 0
            else { throw CancellationError() }
            let index = try SemanticIndex.openOrCreate(
                catalog: catalog,
                activeVectorSpace: space
            )
            defer { try? index.shutDown() }
            let (ranked, coverage) = try ContentRanking.rank(
                entries: snapshot.entries,
                corpus: corpus,
                index: index,
                photosByID: snapshot.photosByID,
                pairs: snapshot.pairs,
                queryVector: reference.vector,
                context: snapshot.serveContext,
                space: space,
                limit: SimilarPhotoSearchCut.limit
            )
            return SimilarPhotoRankingOutput(ranked: ranked, coverage: coverage)
        }.value
    }
}
