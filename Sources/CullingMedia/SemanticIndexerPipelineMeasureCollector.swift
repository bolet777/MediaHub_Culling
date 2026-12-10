import Foundation

public enum SemanticIndexerPipelineImageFormat: String, Sendable, Equatable {
    case jpeg
    case heic
    case other
}

/// Échantillon par photo encodée et validée (essai opt-in slice 044).
public struct SemanticIndexerPipelinePhaseSample: Sendable, Equatable {
    public var admissionWaitMs: Double
    public var fileSerializerWaitMs: Double
    public var indexWriteMs: Double
    public var limiterWaitMs: Double
    public var decodePreprocessMs: Double
    public var decodeImageIOMs: Double
    public var bicubicPathMs: Double
    public var coreMLMs: Double
    public var totalMs: Double
    public var imageFormat: SemanticIndexerPipelineImageFormat

    public init(
        admissionWaitMs: Double,
        fileSerializerWaitMs: Double,
        indexWriteMs: Double,
        limiterWaitMs: Double,
        decodePreprocessMs: Double,
        decodeImageIOMs: Double = 0,
        bicubicPathMs: Double = 0,
        coreMLMs: Double,
        totalMs: Double,
        imageFormat: SemanticIndexerPipelineImageFormat = .other
    ) {
        self.admissionWaitMs = admissionWaitMs
        self.fileSerializerWaitMs = fileSerializerWaitMs
        self.indexWriteMs = indexWriteMs
        self.limiterWaitMs = limiterWaitMs
        self.decodePreprocessMs = decodePreprocessMs
        self.decodeImageIOMs = decodeImageIOMs
        self.bicubicPathMs = bicubicPathMs
        self.coreMLMs = coreMLMs
        self.totalMs = totalMs
        self.imageFormat = imageFormat
    }
}

/// Agrégat médiane / p90 pour [measures.md](specs/044-analyse-arriere-plan/measures.md) M7.
public struct SemanticIndexerPipelinePhaseAggregate: Sendable {
    public var admissionWait: (median: Double, p90: Double)
    public var fileSerializerWait: (median: Double, p90: Double)
    public var indexWrite: (median: Double, p90: Double)
    public var limiterWait: (median: Double, p90: Double)
    public var decodePreprocess: (median: Double, p90: Double)
    public var decodeImageIO: (median: Double, p90: Double)
    public var bicubicPath: (median: Double, p90: Double)
    public var coreML: (median: Double, p90: Double)
    public var total: (median: Double, p90: Double)

    public var shareOfTotal: (
        admission: Double,
        fileSerializerWait: Double,
        indexWrite: Double,
        limiterWait: Double,
        decodePreprocess: Double,
        decodeImageIO: Double,
        bicubicPath: Double,
        coreML: Double
    ) {
        let medTotal = max(total.median, 0.001)
        return (
            admission: admissionWait.median / medTotal,
            fileSerializerWait: fileSerializerWait.median / medTotal,
            indexWrite: indexWrite.median / medTotal,
            limiterWait: limiterWait.median / medTotal,
            decodePreprocess: decodePreprocess.median / medTotal,
            decodeImageIO: decodeImageIO.median / medTotal,
            bicubicPath: bicubicPath.median / medTotal,
            coreML: coreML.median / medTotal
        )
    }
}

public actor SemanticIndexerPipelineMeasureCollector {
    private var samples: [SemanticIndexerPipelinePhaseSample] = []

    public init() {}

    public func record(_ sample: SemanticIndexerPipelinePhaseSample) {
        samples.append(sample)
    }

    public func snapshot() -> [SemanticIndexerPipelinePhaseSample] {
        samples
    }

    public func aggregate() -> SemanticIndexerPipelinePhaseAggregate? {
        Self.aggregate(samples: samples)
    }

    public func aggregate(format: SemanticIndexerPipelineImageFormat) -> SemanticIndexerPipelinePhaseAggregate? {
        Self.aggregate(samples: samples.filter { $0.imageFormat == format })
    }

    private static func aggregate(samples: [SemanticIndexerPipelinePhaseSample]) -> SemanticIndexerPipelinePhaseAggregate? {
        guard !samples.isEmpty else { return nil }
        func stats(_ keyPath: KeyPath<SemanticIndexerPipelinePhaseSample, Double>) -> (median: Double, p90: Double) {
            let values = samples.map { $0[keyPath: keyPath] }
            return medianP90(values)
        }
        return SemanticIndexerPipelinePhaseAggregate(
            admissionWait: stats(\.admissionWaitMs),
            fileSerializerWait: stats(\.fileSerializerWaitMs),
            indexWrite: stats(\.indexWriteMs),
            limiterWait: stats(\.limiterWaitMs),
            decodePreprocess: stats(\.decodePreprocessMs),
            decodeImageIO: stats(\.decodeImageIOMs),
            bicubicPath: stats(\.bicubicPathMs),
            coreML: stats(\.coreMLMs),
            total: stats(\.totalMs)
        )
    }

    private static func medianP90(_ values: [Double]) -> (median: Double, p90: Double) {
        guard !values.isEmpty else { return (0, 0) }
        let sorted = values.sorted()
        let median = sorted[sorted.count / 2]
        let p90Index = min(sorted.count - 1, Int(ceil(0.9 * Double(sorted.count))) - 1)
        return (median, sorted[max(0, p90Index)])
    }
}