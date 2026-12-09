import Foundation

public enum SemanticVectorFP16Error: Error, Equatable {
    case invalidByteCount(expected: Int, actual: Int)
    case nonFiniteValues
    case unsupportedNormalization(String)
    case normOutOfRange(actual: Double)
}

/// Validation et conversion des vecteurs FP16 (`dimension` × 2 octets).
public enum SemanticVectorFP16 {
    public static let l2UnitTolerance = 0.02

    public static func validate(_ data: Data, space: SemanticVectorSpace) throws {
        let expected = space.vectorByteLength
        guard data.count == expected else {
            throw SemanticVectorFP16Error.invalidByteCount(expected: expected, actual: data.count)
        }
        guard space.normalization == "l2-unit" else {
            throw SemanticVectorFP16Error.unsupportedNormalization(space.normalization)
        }
        let values = try decodeFloat32(data)
        guard values.count == space.dimension else {
            throw SemanticVectorFP16Error.invalidByteCount(expected: space.dimension, actual: values.count)
        }
        guard values.allSatisfy(\.isFinite) else {
            throw SemanticVectorFP16Error.nonFiniteValues
        }
        var sumSquares = 0.0
        for v in values { sumSquares += Double(v) * Double(v) }
        let norm = sumSquares.squareRoot()
        guard abs(norm - 1.0) <= l2UnitTolerance else {
            throw SemanticVectorFP16Error.normOutOfRange(actual: norm)
        }
    }

  public static func decodeFloat32(_ data: Data) throws -> [Float] {
        let count = data.count / MemoryLayout<Float16>.size
        guard data.count == count * MemoryLayout<Float16>.size else {
            throw SemanticVectorFP16Error.invalidByteCount(expected: count, actual: data.count)
        }
        return data.withUnsafeBytes { raw in
            let base = raw.bindMemory(to: Float16.self)
            return (0..<count).map { Float(base[$0]) }
        }
    }

    public static func l2Normalize(_ values: [Float]) -> [Float] {
        var sumSquares: Float = 0
        for v in values where v.isFinite { sumSquares += v * v }
        let norm = sumSquares.squareRoot()
        guard norm.isFinite, norm > 1e-12 else { return values }
        return values.map { $0 / norm }
    }

    public static func encodeL2Unit(_ values: [Float], dimension: Int) throws -> Data {
        guard values.count == dimension else {
            throw SemanticVectorFP16Error.invalidByteCount(expected: dimension, actual: values.count)
        }
        guard values.allSatisfy(\.isFinite) else { throw SemanticVectorFP16Error.nonFiniteValues }
        let normalized = l2Normalize(values)
        var half = [Float16]()
        half.reserveCapacity(dimension)
        for v in normalized { half.append(Float16(v)) }
        return half.withUnsafeBytes { Data($0) }
    }

    public static func cosineSimilarity(_ a: Data, _ b: Data, dimension: Int) throws -> Double {
        let va = try decodeFloat32(a)
        let vb = try decodeFloat32(b)
        guard va.count == dimension, vb.count == dimension else {
            throw SemanticVectorFP16Error.invalidByteCount(expected: dimension, actual: va.count)
        }
        var dot = 0.0
        var na = 0.0
        var nb = 0.0
        for i in 0..<dimension {
            let x = Double(va[i])
            let y = Double(vb[i])
            dot += x * y
            na += x * x
            nb += y * y
        }
        let denom = (na.squareRoot() * nb.squareRoot())
        guard denom > 1e-12 else { return 0 }
        return dot / denom
    }
}