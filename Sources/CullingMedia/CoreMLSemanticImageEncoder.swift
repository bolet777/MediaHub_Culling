import CoreML
import CullingCore
import Foundation

public enum CoreMLSemanticImageEncoderError: Error, Equatable {
    case modelLoadFailed
    case missingOutput
    case invalidOutput
    case inputFeatureMismatch
    case outputFeatureMismatch
}

/// Encodeur image Core ML CPU, concurrence bornée à 1 (file d’attente dédiée, hors MainActor).
public final class CoreMLSemanticImageEncoder: SemanticImageEncoding, @unchecked Sendable {
    public let space: SemanticVectorSpace
    public let isSimulated = false

    private let bundle: SemanticModelBundle
    /// Seule recette du chemin `encode` (production).
    private let preprocessor = MSigLIPImagePreprocessorV2()
    private let model: MLModel
    private let encodeQueue = DispatchQueue(label: "semantic.coreml.encode", qos: .utility)
    /// Essai opt-in slice 044 : (prétraitement ms, Core ML ms).
    public var encodePhaseTimingHandler: (@Sendable (Double, Double) -> Void)?
    /// Essai opt-in slice 044 étape 0 : décomposition prétraitement v2.
    public var encodePreprocessBreakdownHandler: (@Sendable (MSigLIPPreprocessorV2PhaseTimings) -> Void)?

    public init(bundle: SemanticModelBundle) throws {
        self.bundle = bundle
        self.space = bundle.vectorSpace
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuOnly
        guard let loaded = try? MLModel(contentsOf: bundle.compiledModelURL, configuration: configuration) else {
            throw CoreMLSemanticImageEncoderError.modelLoadFailed
        }
        self.model = loaded
        try validateModelIO(model: loaded)
    }

    private func validateModelIO(model: MLModel) throws {
        let descriptions = model.modelDescription
        guard let input = descriptions.inputDescriptionsByName[bundle.manifest.inputFeatureName],
              input.type == .multiArray,
              let inputConstraint = input.multiArrayConstraint,
              inputConstraint.dataType == .float32
        else {
            throw CoreMLSemanticImageEncoderError.inputFeatureMismatch
        }
        let edge = MSigLIPImagePreprocessor.edgeSize
        let expectedInputShape = [1, 3, edge, edge]
        let inputShape = inputConstraint.shape.map(\.intValue)
        guard inputShape == expectedInputShape else {
            throw CoreMLSemanticImageEncoderError.inputFeatureMismatch
        }

        guard let output = descriptions.outputDescriptionsByName[bundle.manifest.outputFeatureName],
              output.type == .multiArray,
              let outputConstraint = output.multiArrayConstraint,
              outputConstraint.dataType == .float32 || outputConstraint.dataType == .float16
        else {
            throw CoreMLSemanticImageEncoderError.outputFeatureMismatch
        }
        let outputShape = outputConstraint.shape.map(\.intValue)
        guard outputShape == [1, space.dimension] || outputShape == [space.dimension] else {
            throw CoreMLSemanticImageEncoderError.outputFeatureMismatch
        }
    }

    public func encode(
        photo: Photo,
        sourceFileURL: URL,
        fingerprint: SemanticSourceFingerprint
    ) throws -> Data {
        try encodeQueue.sync {
            try self.encodeOnQueue(photo: photo, sourceFileURL: sourceFileURL, fingerprint: fingerprint)
        }
    }

    private func encodeOnQueue(
        photo: Photo,
        sourceFileURL: URL,
        fingerprint: SemanticSourceFingerprint
    ) throws -> Data {
        _ = photo
        _ = fingerprint
        guard FileManager.default.isReadableFile(atPath: sourceFileURL.path) else {
            throw MSigLIPPreprocessorError.sourceImage
        }
        let breakdownHandler = encodePreprocessBreakdownHandler
        let preprocessStart = CFAbsoluteTimeGetCurrent()
        let pixels = try preprocessor.pixelValuesNCHW(fileURL: sourceFileURL) { breakdown in
            breakdownHandler?(breakdown)
        }
        let preprocessMs = (CFAbsoluteTimeGetCurrent() - preprocessStart) * 1000
        let coreMLStart = CFAbsoluteTimeGetCurrent()
        let data = try vectorData(from: pixels)
        let coreMLMs = (CFAbsoluteTimeGetCurrent() - coreMLStart) * 1000
        encodePhaseTimingHandler?(preprocessMs, coreMLMs)
        return data
    }

    /// Référence historique `pillow-bicubic-v1`, pour les essais qui comparent à la référence Python v1.
    /// `encode` (production) n’appelle pas cette méthode.
    public func encodeHistoricalPillowV1(
        photo: Photo,
        sourceFileURL: URL,
        fingerprint: SemanticSourceFingerprint
    ) throws -> Data {
        try encodeQueue.sync {
            _ = photo
            _ = fingerprint
            guard FileManager.default.isReadableFile(atPath: sourceFileURL.path) else {
                throw MSigLIPPreprocessorError.sourceImage
            }
            let pixels = try MSigLIPImagePreprocessor().pixelValuesNCHW(fileURL: sourceFileURL)
            return try self.vectorData(from: pixels)
        }
    }

    private func vectorData(from pixels: [Float]) throws -> Data {
        let input = try makePixelValuesMultiArray(pixels)
        let provider = try MLDictionaryFeatureProvider(dictionary: [
            bundle.manifest.inputFeatureName: MLFeatureValue(multiArray: input),
        ])
        let output = try model.prediction(from: provider)
        guard let feature = output.featureValue(for: bundle.manifest.outputFeatureName),
              let array = feature.multiArrayValue
        else {
            throw CoreMLSemanticImageEncoderError.missingOutput
        }
        let floats = try extractFloatVector(from: array, dimension: space.dimension)
        guard floats.allSatisfy(\.isFinite) else { throw CoreMLSemanticImageEncoderError.invalidOutput }
        let normalized = SemanticVectorFP16.l2Normalize(floats)
        let data = try SemanticVectorFP16.encodeL2Unit(normalized, dimension: space.dimension)
        try SemanticVectorFP16.validate(data, space: space)
        return data
    }

    private func makePixelValuesMultiArray(_ values: [Float]) throws -> MLMultiArray {
        let edge = MSigLIPImagePreprocessor.edgeSize
        guard values.count == 3 * edge * edge else { throw MSigLIPPreprocessorError.unexpectedSize }
        let array = try MLMultiArray(shape: [1, 3, NSNumber(value: edge), NSNumber(value: edge)], dataType: .float32)
        let strides = array.strides.map { $0.intValue }
        if strides == [3 * edge * edge, edge * edge, edge, 1] {
            values.withUnsafeBufferPointer { buf in
                array.dataPointer.copyMemory(from: buf.baseAddress!, byteCount: buf.count * MemoryLayout<Float>.size)
            }
            return array
        }
        var index = 0
        for c in 0..<3 {
            for y in 0..<edge {
                for x in 0..<edge {
                    let offset = c * strides[1] + y * strides[2] + x * strides[3]
                    array.dataPointer.advanced(by: offset * MemoryLayout<Float>.size)
                        .assumingMemoryBound(to: Float.self).pointee = values[index]
                    index += 1
                }
            }
        }
        return array
    }

    private func extractFloatVector(from array: MLMultiArray, dimension: Int) throws -> [Float] {
        let count = array.count
        guard count == dimension else { throw CoreMLSemanticImageEncoderError.invalidOutput }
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