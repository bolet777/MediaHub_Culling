import CullingCore
import Foundation

public enum SimilarPhotoTestSupport {
    public static func unitVector(
        dimension: Int,
        axis: Int,
        sign: Float = 1
    ) -> [Float] {
        precondition(dimension > 0)
        precondition((0..<dimension).contains(axis))
        var vector = Array(repeating: Float.zero, count: dimension)
        vector[axis] = sign
        return vector
    }

    public static func encodedUnitVector(
        space: SemanticVectorSpace,
        axis: Int
    ) throws -> Data {
        try SemanticVectorFP16.encodeL2Unit(
            unitVector(dimension: space.dimension, axis: axis),
            dimension: space.dimension
        )
    }
}

public actor SimilarPhotoBoundedBarrier {
    private var arrivals = 0

    public init() {}

    public func arrive() {
        arrivals += 1
    }

    public func wait(
        until expected: Int,
        timeout: Duration = .seconds(3)
    ) async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                while await self.arrivals < expected {
                    await Task.yield()
                }
            }
            group.addTask {
                try await Task.sleep(for: timeout)
                throw CancellationError()
            }
            _ = try await group.next()
            group.cancelAll()
        }
    }
}
