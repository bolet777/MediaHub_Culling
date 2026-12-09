import CoreML
import CullingCore
import Foundation

public enum CoreMLSemanticTextEncoderError: Error, Equatable {
    case modelLoadFailed
    case missingOutput
    case invalidOutput
    case inputFeatureMismatch
    case outputFeatureMismatch
}

public protocol SemanticTextEncoderClock: Sendable {
    func now() -> Date
}

public struct ContinuousSemanticTextEncoderClock: SemanticTextEncoderClock, Sendable {
    public init() {}
    public func now() -> Date { Date() }
}

/// Horloge avançable pour les tests (aucune attente réelle).
public final class SteppingSemanticTextEncoderClock: SemanticTextEncoderClock, @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    public init(start: Date = Date(timeIntervalSince1970: 0)) {
        current = start
    }

    public func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    public func advance(by seconds: TimeInterval) {
        lock.lock()
        current = current.addingTimeInterval(seconds)
        lock.unlock()
    }
}

/// Encodeur Core ML CPU, une requête à la fois, déchargement après inactivité.
public final class CoreMLSemanticTextEncoder: SemanticTextEncoding, @unchecked Sendable {
    public let dimension: Int

    private let bundle: SemanticTextBundle
    private let clock: SemanticTextEncoderClock
    private let idleUnloadInterval: TimeInterval
    private let encodeQueue = DispatchQueue(label: "semantic.coreml.text.encode", qos: .userInitiated)
    private var model: MLModel?
    private var lastActivity: Date?

    public init(
        bundle: SemanticTextBundle,
        clock: SemanticTextEncoderClock = ContinuousSemanticTextEncoderClock(),
        idleUnloadInterval: TimeInterval = 300
    ) throws {
        self.bundle = bundle
        self.clock = clock
        self.idleUnloadInterval = idleUnloadInterval
        self.dimension = bundle.manifest.dimension
    }

    public func releaseResources() {
        encodeQueue.sync {
            model = nil
            lastActivity = nil
        }
    }

    /// Chargement d’essai à l’import (vérifie les formes d’E/S sans conserver le modèle).
    public func warmLoad() throws {
        try encodeQueue.sync {
            try loadModelIfNeeded()
            model = nil
            lastActivity = nil
        }
    }

    /// Libère le modèle si l’horloge injectée indique une inactivité suffisante (tests).
    public func unloadIfIdle(now: Date? = nil) {
        encodeQueue.sync {
            unloadIfIdleOnQueue(now: now)
        }
    }

    private func unloadIfIdleOnQueue(now: Date?) {
        guard let last = lastActivity else { return }
        let moment = now ?? clock.now()
        if moment.timeIntervalSince(last) >= idleUnloadInterval {
            model = nil
        }
    }

    public func encode(ids: [Int32]) async throws -> [Float] {
        try await withCheckedThrowingContinuation { continuation in
            encodeQueue.async {
                do {
                    let vector = try self.encodeOnQueue(ids: ids)
                    continuation.resume(returning: vector)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func loadModelIfNeeded() throws {
        if model != nil { return }
        var configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuOnly
        guard let loaded = try? MLModel(contentsOf: bundle.compiledModelURL, configuration: configuration) else {
            throw CoreMLSemanticTextEncoderError.modelLoadFailed
        }
        try validateModelIO(model: loaded)
        model = loaded
    }

    private func encodeOnQueue(ids: [Int32]) throws -> [Float] {
        unloadIfIdleOnQueue(now: clock.now())
        try loadModelIfNeeded()
        lastActivity = clock.now()

        guard let model else { throw CoreMLSemanticTextEncoderError.modelLoadFailed }
        guard ids.count == bundle.manifest.maxTokens else { throw CoreMLSemanticTextEncoderError.inputFeatureMismatch }
        let input = try makeInputMultiArray(ids: ids)
        let provider = try MLDictionaryFeatureProvider(dictionary: [
            bundle.manifest.inputFeatureName: MLFeatureValue(multiArray: input),
        ])
        let output = try model.prediction(from: provider)
        guard let feature = output.featureValue(for: bundle.manifest.outputFeatureName),
              let array = feature.multiArrayValue
        else {
            throw CoreMLSemanticTextEncoderError.missingOutput
        }
        var floats = try extractFloatVector(from: array, dimension: dimension)
        if bundle.manifest.outputFeatureName == "embedding" {
            floats = SemanticVectorFP16.l2Normalize(floats)
        }
        try SemanticTextVectorValidation.validate(floats, dimension: dimension)
        return floats
    }

    private func validateModelIO(model: MLModel) throws {
        let descriptions = model.modelDescription
        guard let input = descriptions.inputDescriptionsByName[bundle.manifest.inputFeatureName],
              input.type == .multiArray,
              let inputConstraint = input.multiArrayConstraint,
              inputConstraint.dataType == .int32
        else {
            throw CoreMLSemanticTextEncoderError.inputFeatureMismatch
        }
        let expectedInputShape = [1, NSNumber(value: bundle.manifest.maxTokens)]
        let inputShape = inputConstraint.shape.map(\.intValue)
        guard inputShape == expectedInputShape.map(\.intValue) else {
            throw CoreMLSemanticTextEncoderError.inputFeatureMismatch
        }

        guard let output = descriptions.outputDescriptionsByName[bundle.manifest.outputFeatureName],
              output.type == .multiArray,
              let outputConstraint = output.multiArrayConstraint,
              outputConstraint.dataType == .float32 || outputConstraint.dataType == .float16
        else {
            throw CoreMLSemanticTextEncoderError.outputFeatureMismatch
        }
        let outputShape = outputConstraint.shape.map(\.intValue)
        guard outputShape == [1, dimension] || outputShape == [dimension] else {
            throw CoreMLSemanticTextEncoderError.outputFeatureMismatch
        }
    }

    private func makeInputMultiArray(ids: [Int32]) throws -> MLMultiArray {
        let array = try MLMultiArray(
            shape: [1, NSNumber(value: bundle.manifest.maxTokens)], dataType: .int32
        )
        for index in 0..<bundle.manifest.maxTokens {
            array[index] = NSNumber(value: ids[index])
        }
        return array
    }

    private func extractFloatVector(from array: MLMultiArray, dimension: Int) throws -> [Float] {
        guard array.count == dimension else { throw CoreMLSemanticTextEncoderError.invalidOutput }
        var values = [Float]()
        values.reserveCapacity(dimension)
        if array.dataType == .float16 {
            let ptr = array.dataPointer.assumingMemoryBound(to: Float16.self)
            for i in 0..<dimension { values.append(Float(ptr[i])) }
            return values
        }
        if array.dataType == .float32 {
            let ptr = array.dataPointer.assumingMemoryBound(to: Float.self)
            for i in 0..<dimension { values.append(ptr[i]) }
            return values
        }
        for i in 0..<dimension {
            values.append(Float(truncating: array[i]))
        }
        return values
    }
}