import Foundation

public struct SemanticIndexingRetryPolicy: Sendable, Equatable {
    public var maxAttempts: Int
    public var minBackoffSeconds: TimeInterval

    public init(maxAttempts: Int = 3, minBackoffSeconds: TimeInterval = 60) {
        self.maxAttempts = maxAttempts
        self.minBackoffSeconds = minBackoffSeconds
    }

    public static let production = SemanticIndexingRetryPolicy()
}