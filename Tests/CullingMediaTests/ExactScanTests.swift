import Accelerate
import CullingCore
import CullingMedia
import XCTest

final class ExactScanTests: XCTestCase {
    private let dimension = 768

    func testTopKMatchesScalarReference() throws {
        let rows = 48
        let query = try normalizedVector(seed: 7)
        let corpus = try makeCorpus(rows: rows)
        let allowed = Set(0..<rows)
        let fast = ExactScan.topK(corpus: corpus, query: query, allowedRows: allowed, k: 10)
        let reference = scalarTopK(corpus: corpus, query: query, allowed: allowed, k: 10)
        XCTAssertEqual(fast.count, reference.count)
        for (lhs, rhs) in zip(fast, reference) {
            XCTAssertEqual(lhs.row, rhs.row)
            XCTAssertEqual(lhs.assetID, rhs.assetID)
            XCTAssertLessThan(abs(lhs.score - rhs.score), ExactScan.scoreTolerance)
        }
    }

    func testTieBreakUsesPathOrder() throws {
        var corpus = try makeCorpus(rows: 3)
        corpus.bindings[0].relativePath = "z-last.jpg"
        corpus.bindings[1].relativePath = "a-first.jpg"
        corpus.bindings[2].relativePath = "m-middle.jpg"
        let query = try normalizedVector(seed: 3)
        let same = Float(0.42)
        for row in 0..<3 {
            try writeRow(&corpus, row: row, vector: try vectorWithConstantDot(query: query, dot: same))
        }
        let fast = ExactScan.topK(corpus: corpus, query: query, allowedRows: Set(0..<3), k: 3)
        XCTAssertEqual(fast.map(\.row), [1, 2, 0])
    }

    func testKGreaterThanNReturnsAll() throws {
        let corpus = try makeCorpus(rows: 4)
        let query = try normalizedVector(seed: 1)
        let results = ExactScan.topK(corpus: corpus, query: query, allowedRows: Set(0..<4), k: 99)
        XCTAssertEqual(results.count, 4)
    }

    func testZeroKReturnsEmpty() throws {
        let corpus = try makeCorpus(rows: 4)
        let query = try normalizedVector(seed: 1)
        XCTAssertTrue(ExactScan.topK(corpus: corpus, query: query, allowedRows: Set(0..<4), k: 0).isEmpty)
    }

    /// Référence indépendante du pipeline prod : FP16 → `Double`, produit scalaire en `Double`, comparaison des rangs.
    func testTopKRankOrderMatchesIndependentDoubleReference() throws {
        let rows = 64
        let query = try normalizedVector(seed: 11)
        let corpus = try makeCorpus(rows: rows)
        let allowed = Set(0..<rows)
        let fast = ExactScan.topK(corpus: corpus, query: query, allowedRows: allowed, k: 20)
        let reference = try independentDoubleTopK(corpus: corpus, query: query, allowed: allowed, k: 20)
        assertRankOrderMatchesIndependentReference(fast: fast, reference: reference)
    }

    /// Même ensemble en tête ; ordre contraint seulement quand les scores indépendants diffèrent au-delà de la tolérance.
    private func assertRankOrderMatchesIndependentReference(
        fast: [ExactScanResult],
        reference: [ExactScanResult]
    ) {
        XCTAssertEqual(fast.count, reference.count)
        XCTAssertEqual(Set(fast.map(\.row)), Set(reference.map(\.row)))
        let refPosition = Dictionary(uniqueKeysWithValues: reference.enumerated().map { ($1.row, $0) })
        let refScores = Dictionary(uniqueKeysWithValues: reference.map { ($0.row, $0.score) })
        let fastScores = Dictionary(uniqueKeysWithValues: fast.map { ($0.row, $0.score) })
        for row in fast.map(\.row) {
            XCTAssertLessThan(abs(fastScores[row]! - refScores[row]!), ExactScan.scoreTolerance)
        }
        for i in 0..<fast.count {
            for j in (i + 1)..<fast.count {
                let left = fast[i].row
                let right = fast[j].row
                let scoreGap = refScores[left]! - refScores[right]!
                if scoreGap > ExactScan.scoreTolerance {
                    XCTAssertLessThan(refPosition[left]!, refPosition[right]!, "rang indépendant pour \(left) avant \(right)")
                }
            }
        }
    }

    private func makeCorpus(rows: Int) throws -> SemanticSearchCorpus {
        var matrix = Data()
        var assetIDs: [Int64] = []
        var bindings: [SemanticSourceBinding] = []
        let space = SemanticVectorSpace.testMockV1
        for row in 0..<rows {
            let vector = try normalizedVector(seed: UInt8(row + 1))
            matrix.append(try SemanticVectorFP16.encodeL2Unit(vector, dimension: dimension))
            assetIDs.append(Int64(row + 1))
            bindings.append(
                SemanticSourceBinding(
                    libraryId: 1,
                    relativePath: String(format: "img-%03d.jpg", row),
                    fingerprint: SemanticSourceFingerprint(byteSize: 100, contentModificationTime: 1)
                )
            )
        }
        return SemanticSearchCorpus(
            catalogInstanceID: UUID(),
            vectorSpaceID: space.id,
            libraryID: 1,
            dimension: dimension,
            rows: rows,
            assetIDs: assetIDs,
            bindings: bindings,
            matrix: matrix,
            token: SemanticIndex.CorpusInvalidationToken(
                vectorSpaceID: space.id, encodingEpoch: 1, validCount: rows, maxUpdatedAt: 0
            )
        )
    }

    private func writeRow(_ corpus: inout SemanticSearchCorpus, row: Int, vector: [Float]) throws {
        let data = try SemanticVectorFP16.encodeL2Unit(vector, dimension: dimension)
        let start = row * corpus.dimension * MemoryLayout<Float16>.size
        corpus.matrix.replaceSubrange(start..<(start + data.count), with: data)
    }

    private func vectorWithConstantDot(query: [Float], dot: Float) throws -> [Float] {
        var v = query.map { $0 * dot }
        return SemanticVectorFP16.l2Normalize(v)
    }

    private func normalizedVector(seed: UInt8) throws -> [Float] {
        var values = (0..<dimension).map { Float(Int($0) + Int(seed)) * 0.001 }
        return SemanticVectorFP16.l2Normalize(values)
    }

    private func scalarTopK(
        corpus: SemanticSearchCorpus,
        query: [Float],
        allowed: Set<Int>,
        k: Int
    ) -> [ExactScanResult] {
        let allowedSorted = allowed.sorted()
        guard !allowedSorted.isEmpty else { return [] }
        let rowBytes = dimension * MemoryLayout<Float16>.size
        var scored: [ExactScanResult] = []
        scored.reserveCapacity(allowedSorted.count)

        for blockStart in stride(from: 0, to: corpus.rows, by: ExactScan.blockRows) {
            let blockCount = min(ExactScan.blockRows, corpus.rows - blockStart)
            var blockScores = [Float](repeating: 0, count: blockCount)
            let byteStart = blockStart * rowBytes
            let blockData = corpus.matrix.subdata(in: byteStart..<(byteStart + blockCount * rowBytes))
            blockData.withUnsafeBytes { rawHalf in
                let halfPtr = rawHalf.bindMemory(to: Float16.self)
                var floatBlock = [Float](repeating: 0, count: blockCount * dimension)
                floatBlock.withUnsafeMutableBufferPointer { fbuf in
                    var source = vImage_Buffer(
                        data: UnsafeMutableRawPointer(mutating: halfPtr.baseAddress),
                        height: vImagePixelCount(blockCount),
                        width: vImagePixelCount(dimension),
                        rowBytes: dimension * MemoryLayout<Float16>.size
                    )
                    var destination = vImage_Buffer(
                        data: fbuf.baseAddress,
                        height: vImagePixelCount(blockCount),
                        width: vImagePixelCount(dimension),
                        rowBytes: dimension * MemoryLayout<Float>.size
                    )
                    vImageConvert_Planar16FtoPlanarF(&source, &destination, 0)
                }
                query.withUnsafeBufferPointer { q in
                    blockScores.withUnsafeMutableBufferPointer { scores in
                        floatBlock.withUnsafeBufferPointer { matrix in
                            cblas_sgemv(
                                CblasRowMajor, CblasNoTrans,
                                Int32(blockCount), Int32(dimension), 1,
                                matrix.baseAddress, Int32(dimension), q.baseAddress, 1, 0,
                                scores.baseAddress, 1
                            )
                        }
                    }
                }
            }
            for offset in 0..<blockCount {
                let row = blockStart + offset
                guard allowed.contains(row) else { continue }
                scored.append(
                    ExactScanResult(row: row, assetID: corpus.assetIDs[row], score: blockScores[offset])
                )
            }
        }
        let sorted = scored.sorted {
            if $0.score != $1.score { return $0.score > $1.score }
            let l = corpus.bindings[$0.row].relativePath
            let r = corpus.bindings[$1.row].relativePath
            if l != r { return LibraryPathOrder.comesBefore(l, r) }
            return $0.assetID < $1.assetID
        }
        return Array(sorted.prefix(k))
    }

    private func independentDoubleTopK(
        corpus: SemanticSearchCorpus,
        query: [Float],
        allowed: Set<Int>,
        k: Int
    ) throws -> [ExactScanResult] {
        let queryDouble = query.map(Double.init)
        let allowedSorted = allowed.sorted()
        var scored: [ExactScanResult] = []
        scored.reserveCapacity(allowedSorted.count)
        let rowBytes = dimension * MemoryLayout<Float16>.size
        for row in allowedSorted {
            let start = row * rowBytes
            let rowData = corpus.matrix.subdata(in: start..<(start + rowBytes))
            let rowFloat = try SemanticVectorFP16.decodeFloat32(rowData)
            var dot = 0.0
            for index in 0..<dimension { dot += queryDouble[index] * Double(rowFloat[index]) }
            scored.append(ExactScanResult(row: row, assetID: corpus.assetIDs[row], score: Float(dot)))
        }
        let sorted = scored.sorted {
            if $0.score != $1.score { return $0.score > $1.score }
            let l = corpus.bindings[$0.row].relativePath
            let r = corpus.bindings[$1.row].relativePath
            if l != r { return LibraryPathOrder.comesBefore(l, r) }
            return $0.assetID < $1.assetID
        }
        return Array(sorted.prefix(k))
    }
}