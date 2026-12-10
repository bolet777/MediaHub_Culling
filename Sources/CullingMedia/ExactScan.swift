import Accelerate
import CullingCore
import Foundation

@_silgen_name("culling_exact_scan_sgemv")
private func cullingExactScanSgemv(
    _ blockCount: Int32,
    _ dimension: Int32,
    _ matrixRowMajor: UnsafePointer<Float>,
    _ matrixLeadingDimension: Int32,
    _ query: UnsafePointer<Float>,
    _ scores: UnsafeMutablePointer<Float>
)

public struct ExactScanResult: Sendable, Equatable {
    public var row: Int
    public var assetID: Int64
    public var score: Float

    public init(row: Int, assetID: Int64, score: Float) {
        self.row = row
        self.assetID = assetID
        self.score = score
    }
}

public enum ExactScan {
    public static let blockRows = 4096
    public static let scoreTolerance: Float = 5e-4

    public static func topK(
        corpus: SemanticSearchCorpus,
        query: [Float],
        allowedRows: Set<Int>?,
        k: Int
    ) -> [ExactScanResult] {
        guard corpus.rows > 0, k > 0, query.count == corpus.dimension else { return [] }
        let limit = min(k, allowedRows?.count ?? corpus.rows)
        if limit == 0 { return [] }

        var heap = BoundedScoreHeap(capacity: limit)
        var blockScores = [Float]()
        blockScores.reserveCapacity(blockRows)

        let rowBytes = corpus.dimension * MemoryLayout<Float16>.size
        for blockStart in stride(from: 0, to: corpus.rows, by: blockRows) {
            let blockCount = min(blockRows, corpus.rows - blockStart)
            blockScores = [Float](repeating: 0, count: blockCount)
            let byteStart = blockStart * rowBytes
            let byteEnd = byteStart + blockCount * rowBytes
            let blockData = corpus.matrix.subdata(in: byteStart..<byteEnd)

            blockData.withUnsafeBytes { rawHalf in
                let halfPtr = rawHalf.bindMemory(to: Float16.self)
                var floatBlock = [Float](repeating: 0, count: blockCount * corpus.dimension)
                floatBlock.withUnsafeMutableBufferPointer { fbuf in
                    var source = vImage_Buffer(
                        data: UnsafeMutableRawPointer(mutating: halfPtr.baseAddress),
                        height: vImagePixelCount(blockCount),
                        width: vImagePixelCount(corpus.dimension),
                        rowBytes: corpus.dimension * MemoryLayout<Float16>.size
                    )
                    var destination = vImage_Buffer(
                        data: fbuf.baseAddress,
                        height: vImagePixelCount(blockCount),
                        width: vImagePixelCount(corpus.dimension),
                        rowBytes: corpus.dimension * MemoryLayout<Float>.size
                    )
                    vImageConvert_Planar16FtoPlanarF(&source, &destination, 0)
                }

                query.withUnsafeBufferPointer { q in
                    blockScores.withUnsafeMutableBufferPointer { scores in
                        floatBlock.withUnsafeBufferPointer { rows in
                            cullingExactScanSgemv(
                                Int32(blockCount),
                                Int32(corpus.dimension),
                                rows.baseAddress!,
                                Int32(corpus.dimension),
                                q.baseAddress!,
                                scores.baseAddress!
                            )
                        }
                    }
                }
            }

            for offset in 0..<blockCount {
                let row = blockStart + offset
                if let allowedRows, !allowedRows.contains(row) { continue }
                heap.consider(
                    row: row,
                    score: blockScores[offset],
                    relativePath: corpus.bindings[row].relativePath,
                    assetID: corpus.assetIDs[row]
                )
            }
        }

        return heap.sortedResults()
    }
}

private struct BoundedScoreHeap {
    private struct Item {
        var row: Int
        var score: Float
        var relativePath: String
        var assetID: Int64
    }

    let capacity: Int
    private var storage: [Item] = []

    init(capacity: Int) {
        self.capacity = max(0, capacity)
    }

    mutating func consider(row: Int, score: Float, relativePath: String, assetID: Int64) {
        guard capacity > 0 else { return }
        let item = Item(row: row, score: score, relativePath: relativePath, assetID: assetID)
        if storage.count < capacity {
            storage.append(item)
            siftUp(storage.count - 1)
            return
        }
        if isBetter(item, storage[0]) {
            storage[0] = item
            siftDown(0)
        }
    }

    func sortedResults() -> [ExactScanResult] {
        storage.sorted(by: isBetter).map {
            ExactScanResult(row: $0.row, assetID: $0.assetID, score: $0.score)
        }
    }

    private func isBetter(_ lhs: Item, _ rhs: Item) -> Bool {
        if lhs.score != rhs.score { return lhs.score > rhs.score }
        if lhs.relativePath != rhs.relativePath {
            return LibraryPathOrder.comesBefore(lhs.relativePath, rhs.relativePath)
        }
        return lhs.assetID < rhs.assetID
    }

    private func isWorse(_ lhs: Item, _ rhs: Item) -> Bool {
        if lhs.score != rhs.score { return lhs.score < rhs.score }
        if lhs.relativePath != rhs.relativePath {
            return LibraryPathOrder.comesBefore(rhs.relativePath, lhs.relativePath)
        }
        return lhs.assetID > rhs.assetID
    }

    private mutating func siftUp(_ index: Int) {
        var i = index
        while i > 0 {
            let parent = (i - 1) / 2
            if !isWorse(storage[i], storage[parent]) { break }
            storage.swapAt(i, parent)
            i = parent
        }
    }

    private mutating func siftDown(_ index: Int) {
        var i = index
        while true {
            let left = 2 * i + 1
            let right = left + 1
            var worst = i
            if left < storage.count && isWorse(storage[left], storage[worst]) { worst = left }
            if right < storage.count && isWorse(storage[right], storage[worst]) { worst = right }
            if worst == i { break }
            storage.swapAt(i, worst)
            i = worst
        }
    }
}