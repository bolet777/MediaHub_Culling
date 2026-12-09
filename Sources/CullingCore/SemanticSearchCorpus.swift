import Foundation

public enum SemanticSearchCorpusError: Error, Equatable {
    case catalogInstanceMismatch(expected: UUID, found: UUID)
    case tooLarge(count: Int)
}

/// Instantané immuable des vecteurs `valid` d’une bibliothèque pour un espace.
public struct SemanticSearchCorpus: Sendable {
    public var catalogInstanceID: UUID
    public var vectorSpaceID: String
    public var libraryID: Int64
    public var dimension: Int
    public var rows: Int
    public var assetIDs: [Int64]
    public var bindings: [SemanticSourceBinding]
    public var matrix: Data
    public var token: SemanticIndex.CorpusInvalidationToken

    public init(
        catalogInstanceID: UUID,
        vectorSpaceID: String,
        libraryID: Int64,
        dimension: Int,
        rows: Int,
        assetIDs: [Int64],
        bindings: [SemanticSourceBinding],
        matrix: Data,
        token: SemanticIndex.CorpusInvalidationToken
    ) {
        self.catalogInstanceID = catalogInstanceID
        self.vectorSpaceID = vectorSpaceID
        self.libraryID = libraryID
        self.dimension = dimension
        self.rows = rows
        self.assetIDs = assetIDs
        self.bindings = bindings
        self.matrix = matrix
        self.token = token
    }

    public func rowIndex(assetID: Int64) -> Int? {
        assetIDs.firstIndex(of: assetID)
    }

    public static func build(
        index: SemanticIndex,
        catalogInstanceID: UUID,
        libraryID: Int64,
        vectorSpace: SemanticVectorSpace,
        rowLimit: Int = SearchCorpusLimit.rows,
        pageSize: Int = 4096
    ) throws -> SemanticSearchCorpus {
        guard index.catalogInstanceID == catalogInstanceID else {
            throw SemanticSearchCorpusError.catalogInstanceMismatch(
                expected: catalogInstanceID, found: index.catalogInstanceID
            )
        }
        let token = try index.corpusInvalidationToken(libraryID: libraryID, vectorSpaceID: vectorSpace.id)
        if token.validCount > rowLimit {
            throw SemanticSearchCorpusError.tooLarge(count: token.validCount)
        }

        var assetIDs: [Int64] = []
        var bindings: [SemanticSourceBinding] = []
        var matrix = Data()
        let rowBytes = vectorSpace.vectorByteLength
        matrix.reserveCapacity(token.validCount * rowBytes)

        try index.readValidEmbeddingPages(libraryID: libraryID, vectorSpace: vectorSpace, pageSize: pageSize) { page in
            for stored in page {
                guard let vector = stored.vector else { continue }
                guard (try? SemanticVectorFP16.validate(vector, space: vectorSpace)) != nil else { continue }
                assetIDs.append(stored.assetID)
                bindings.append(stored.sourceBinding)
                matrix.append(vector)
            }
        }

        return SemanticSearchCorpus(
            catalogInstanceID: catalogInstanceID,
            vectorSpaceID: vectorSpace.id,
            libraryID: libraryID,
            dimension: vectorSpace.dimension,
            rows: assetIDs.count,
            assetIDs: assetIDs,
            bindings: bindings,
            matrix: matrix,
            token: token
        )
    }

    /// Équivalent de `servedEmbeddingRecord` pour une photo et une ligne du corpus.
    public func servedRecord(
        atRow row: Int,
        photo: Photo?,
        context: SemanticEmbeddingServeContext,
        space: SemanticVectorSpace
    ) throws -> SemanticIndex.ServedEmbeddingRecord? {
        guard row >= 0, row < rows else { return nil }
        guard let photo, photo.id == assetIDs[row] else { return nil }
        guard photo.state == .present else { return nil }
        guard context.visibleLibraryIDs.contains(photo.libraryId) else { return nil }
        guard context.activeVectorSpaceID == vectorSpaceID else { return nil }
        let binding = bindings[row]
        guard binding.matches(photo: photo) else { return nil }
        let start = row * space.vectorByteLength
        let end = start + space.vectorByteLength
        guard matrix.count >= end else { return nil }
        let vector = matrix.subdata(in: start..<end)
        guard (try? SemanticVectorFP16.validate(vector, space: space)) != nil else { return nil }
        return SemanticIndex.ServedEmbeddingRecord(vector: vector, sourceBinding: binding)
    }
}