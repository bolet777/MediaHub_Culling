import CullingCore
import Foundation

public enum SemanticTextEncodingError: Error, Equatable {
    case invalidOutput
    case dimensionMismatch(expected: Int, actual: Int)
}

/// Encodage texte → vecteur unitaire (slice 042).
public protocol SemanticTextEncoding: Sendable {
    func encode(ids: [Int32]) async throws -> [Float]
}

public enum SemanticTextVectorValidation {
    public static let unitNormTolerance = 1e-3

    public static func validate(_ values: [Float], dimension: Int) throws {
        guard values.count == dimension else {
            throw SemanticTextEncodingError.dimensionMismatch(expected: dimension, actual: values.count)
        }
        guard values.allSatisfy(\.isFinite) else { throw SemanticTextEncodingError.invalidOutput }
        var sumSquares: Double = 0
        for v in values { sumSquares += Double(v) * Double(v) }
        let norm = sumSquares.squareRoot()
        guard abs(norm - 1.0) <= unitNormTolerance else { throw SemanticTextEncodingError.invalidOutput }
    }
}

/// Double déterministe pour les tests (vecteur unitaire dérivé des jetons).
public struct MockSemanticTextEncoder: SemanticTextEncoding, Sendable {
    public var dimension: Int

    public init(dimension: Int = 768) {
        self.dimension = dimension
    }

    public func encode(ids: [Int32]) async throws -> [Float] {
        guard !ids.isEmpty else { throw SemanticTextEncodingError.invalidOutput }
        var floats = [Float]()
        floats.reserveCapacity(dimension)
        for index in 0..<dimension {
            let token = ids[min(index, ids.count - 1)]
            floats.append(Float(token) * 0.000_1 + Float(index) * 0.000_01)
        }
        let normalized = SemanticVectorFP16.l2Normalize(floats)
        try SemanticTextVectorValidation.validate(normalized, dimension: dimension)
        return normalized
    }
}

/// Même politique de déchargement que `CoreMLSemanticTextEncoder` (double pour V-26).
public final class IdleUnloadingTextEncoder: SemanticTextEncoding, @unchecked Sendable {
    public let dimension: Int
    private let inner: SemanticTextEncoding
    private let clock: SemanticTextEncoderClock
    private let idleUnloadInterval: TimeInterval
    private let queue = DispatchQueue(label: "semantic.text.idle.mock")
    private var loadCount = 0
    private var lastActivity: Date?

    public init(
        inner: SemanticTextEncoding,
        dimension: Int = 768,
        clock: SemanticTextEncoderClock = ContinuousSemanticTextEncoderClock(),
        idleUnloadInterval: TimeInterval = 300
    ) {
        self.inner = inner
        self.dimension = dimension
        self.clock = clock
        self.idleUnloadInterval = idleUnloadInterval
    }

    public var testingLoadCount: Int {
        queue.sync { loadCount }
    }

    public func releaseResources() {
        queue.sync {
            loadCount = 0
            lastActivity = nil
        }
    }

    public func unloadIfIdle(now: Date? = nil) {
        queue.sync {
            unloadIfIdleOnQueue(now: now)
        }
    }

    public func encode(ids: [Int32]) async throws -> [Float] {
        await withCheckedContinuation { continuation in
            queue.async {
                self.unloadIfIdleOnQueue(now: self.clock.now())
                if self.loadCount == 0 { self.loadCount = 1 }
                self.lastActivity = self.clock.now()
                continuation.resume()
            }
        }
        return try await inner.encode(ids: ids)
    }

    private func unloadIfIdleOnQueue(now: Date?) {
        guard loadCount > 0, let last = lastActivity else { return }
        let moment = now ?? clock.now()
        if moment.timeIntervalSince(last) >= idleUnloadInterval {
            loadCount = 0
        }
    }
}

public enum SemanticTextSelfCheckError: Error, Equatable {
    case failed(String)
}

/// Contrôle de fidélité à l’import (trois phrases du manifeste).
public enum SemanticTextSelfCheck {
    public static func run(
        entries: [SemanticTextBundleManifest.SelfCheckEntry],
        dimension: Int,
        encodeText: (String) async throws -> [Float]
    ) async throws {
        for entry in entries {
            let produced = try await encodeText(entry.text)
            try SemanticTextVectorValidation.validate(produced, dimension: dimension)
            guard entry.expectedEmbedding.count == dimension else {
                throw SemanticTextSelfCheckError.failed("expectedEmbedding dimension")
            }
            let expected = entry.expectedEmbedding.map(Float.init)
            let cosine = cosineUnit(a: produced, b: expected)
            if cosine + 1e-9 < entry.minCosine {
                throw SemanticTextSelfCheckError.failed("cosine \(cosine) < \(entry.minCosine)")
            }
        }
    }

    private static func cosineUnit(a: [Float], b: [Float]) -> Double {
        var dot = 0.0
        for i in 0..<a.count {
            dot += Double(a[i]) * Double(b[i])
        }
        return dot
    }
}