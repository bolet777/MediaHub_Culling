import CullingCore
import Foundation

public enum ContentRanking {
    public static func rank(
        entries: [BrowseEntry],
        corpus: SemanticSearchCorpus,
        index: SemanticIndex,
        photosByID: [Int64: Photo],
        pairs: [StoredCapturePair],
        queryVector: [Float],
        context: SemanticEmbeddingServeContext,
        space: SemanticVectorSpace,
        limit: Int = SearchCut.limit,
        scanEntryLimit: Int? = nil
    ) throws -> (ranked: [RankedEntry], coverage: CoverageReport) {
        precondition(queryVector.count == space.dimension)
        precondition(limit >= 0)

        var ineligible: [IneligibleReason: Int] = [:]
        var eligibleItems: [(entry: BrowseEntry, row: Int)] = []

        for entry in entries {
            let photo = photosByID[entry.identity]
            if try index.servedEmbeddingRecord(
                assetID: entry.identity, context: context, photoInCatalog: photo
            ) != nil, let row = corpus.rowIndex(assetID: entry.identity) {
                eligibleItems.append((entry, row))
            } else {
                let reason = try ineligibleReason(
                    entry: entry,
                    photo: photo,
                    index: index,
                    context: context,
                    space: space,
                    pairs: pairs,
                    photosByID: photosByID
                )
                ineligible[reason, default: 0] += 1
            }
        }

        let eligibleCount = eligibleItems.count
        let shown = CoverageReport.shownCount(eligible: eligibleCount, limit: limit)
        let coverage = CoverageReport(
            entriesInView: entries.count,
            eligible: eligibleCount,
            shown: shown,
            ineligible: ineligible
        )
        precondition(coverage.satisfiesInvariant)

        guard shown > 0 else { return ([], coverage) }

        let allowedRows = Set(eligibleItems.map(\.row))
        let scanK = min(eligibleCount, max(shown, scanEntryLimit ?? shown))
        let scan = ExactScan.topK(corpus: corpus, query: queryVector, allowedRows: allowedRows, k: scanK)
        let entryByAsset = Dictionary(eligibleItems.map { ($0.entry.identity, $0.entry) }, uniquingKeysWith: { first, _ in first })

        let ranked: [RankedEntry] = scan.enumerated().map { offset, result in
            let entry = entryByAsset[result.assetID]!
            let provenance: RankedEntry.Provenance = entry.kind == .couple ? .jpegOfCouple : .own
            return RankedEntry(
                entryIdentity: entry.identity,
                analyzedFileID: entry.identity,
                rank: offset + 1,
                provenance: provenance,
                score: result.score
            )
        }

        return (ranked, coverage)
    }

    private static func ineligibleReason(
        entry: BrowseEntry,
        photo: Photo?,
        index: SemanticIndex,
        context: SemanticEmbeddingServeContext,
        space: SemanticVectorSpace,
        pairs: [StoredCapturePair],
        photosByID: [Int64: Photo]
    ) throws -> IneligibleReason {
        if let coupleReason = try coupleIneligibleReason(
            entry: entry, pairs: pairs, photosByID: photosByID, index: index, context: context, space: space
        ) {
            return coupleReason
        }

        guard let photo else { return .missingPhoto }
        guard photo.state == .present else { return .missingPhoto }
        guard context.visibleLibraryIDs.contains(photo.libraryId) else { return .hiddenLibrary }

        guard let stored = try index.storedEmbedding(assetID: photo.id, vectorSpaceID: space.id) else {
            if space.id == SemanticVectorSpace.msiglipImageFP16V2.id,
               let legacy = try index.storedEmbedding(
                   assetID: photo.id,
                   vectorSpaceID: SemanticVectorSpace.msiglipImageFP16V1.id
               ),
               legacy.state == .valid
            {
                return .legacyRecipe
            }
            return .notIndexed
        }
        if stored.vectorSpaceID != context.activeVectorSpaceID { return .otherSpace }

        switch stored.state {
        case .pending: return .pending
        case .inProgress: return .inProgress
        case .failed: return .failed
        case .unsupported: return .unsupported
        case .stale: return .stale
        case .valid:
            if !stored.sourceBinding.matches(photo: photo) { return .stale }
            if let vector = stored.vector,
               (try? SemanticVectorFP16.validate(vector, space: space)) != nil
            {
                return .stale
            }
            return .stale
        }
    }

  private static func coupleIneligibleReason(
        entry: BrowseEntry,
        pairs: [StoredCapturePair],
        photosByID: [Int64: Photo],
        index: SemanticIndex,
        context: SemanticEmbeddingServeContext,
        space: SemanticVectorSpace
    ) throws -> IneligibleReason? {
        guard let pair = pairs.first(where: { $0.separated && $0.dngAssetID == entry.identity }) else {
            return nil
        }
        guard let jpegID = pair.jpegAssetID else { return .coupleMemberWithoutOwnVector }
        let jpegPhoto = photosByID[jpegID]
        if try index.servedEmbeddingRecord(assetID: jpegID, context: context, photoInCatalog: jpegPhoto) != nil {
            return .coupleMemberWithoutOwnVector
        }
        return .coveredByJPEG
    }
}