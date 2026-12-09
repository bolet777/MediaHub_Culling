// Port minimal de Pillow `src/libImaging/Resample.c` (filtre BICUBIC, passes H/V, UINT8).
// Licence : voir vendor/PILLOW-EMPRUNT.md

import Foundation

public enum PillowBicubicResizeError: Error {
    case invalidDimensions
}

/// Redimensionnement bicubique aligné Pillow (`pillow-bicubic-v1`). Voir `Resources/PILLOW-BICUBIC-EMPRUNT.md`.
public enum PillowBicubicResize {
    private static let precisionBits = 22
    private static let filterSupport = 2.0

    private struct Coefs {
        var ksize: Int
        var bounds: [Int]
        var kk: [Int32]
    }

    private static func bicubicFilter(_ x: Double) -> Double {
        let a = -0.5
        var t = x
        if t < 0 { t = -t }
        if t < 1 { return ((a + 2) * t - (a + 3)) * t * t + 1 }
        if t < 2 { return (((t - 5) * t + 8) * t - 4) * a }
        return 0
    }

    private static func clip8(_ v: Int) -> UInt8 {
        let shifted = v >> precisionBits
        if shifted < 0 { return 0 }
        if shifted > 255 { return 255 }
        return UInt8(shifted)
    }

    private static func precomputeCoefficients(
        inSize: Int,
        in0: Float,
        in1: Float,
        outSize: Int
    ) -> Coefs {
        let scale = Double(in1 - in0) / Double(outSize)
        let filterscale = max(scale, 1.0)
        let supportScaled = filterSupport * filterscale
        let ksize = Int(ceil(supportScaled)) * 2 + 1
        var kkD = [Double](repeating: 0, count: outSize * ksize)
        var bounds = [Int](repeating: 0, count: outSize * 2)
        let inv = 1.0 / filterscale
        for xx in 0..<outSize {
            let center = Double(in0) + (Double(xx) + 0.5) * scale
            var xmin = Int(center - supportScaled + 0.5)
            if xmin < 0 { xmin = 0 }
            var xmax = Int(center + supportScaled + 0.5)
            if xmax > inSize { xmax = inSize }
            let span = xmax - xmin
            var ww = 0.0
            let base = xx * ksize
            for x in 0..<span {
                let w = bicubicFilter((Double(x + xmin) - center + 0.5) * inv)
                kkD[base + x] = w
                ww += w
            }
            if ww != 0 {
                for x in 0..<span { kkD[base + x] /= ww }
            }
            bounds[xx * 2] = xmin
            bounds[xx * 2 + 1] = span
        }
        var kk = [Int32](repeating: 0, count: outSize * ksize)
        for i in 0..<kk.count {
            let v = kkD[i]
            kk[i] = Int32(v < 0 ? -0.5 + v * Double(1 << precisionBits) : 0.5 + v * Double(1 << precisionBits))
        }
        return Coefs(ksize: ksize, bounds: bounds, kk: kk)
    }

    public static func resize(
        rgb: [UInt8],
        inputWidth: Int,
        inputHeight: Int,
        outputWidth: Int,
        outputHeight: Int
    ) throws -> [UInt8] {
        guard rgb.count == inputWidth * inputHeight * 3 else { throw PillowBicubicResizeError.invalidDimensions }
        if inputWidth == outputWidth && inputHeight == outputHeight { return rgb }
        let largeurEntree = inputWidth
        let hauteurEntree = inputHeight
        let largeurSortie = outputWidth
        let hauteurSortie = outputHeight

        let needH = largeurSortie != largeurEntree
        let needV = hauteurSortie != hauteurEntree
        let dw = largeurEntree - largeurSortie
        let dh = hauteurEntree - hauteurSortie
        let horizontalFirst = !(dh > 0 && dh > dw * 2)

        let coefsH = needH
            ? precomputeCoefficients(inSize: largeurEntree, in0: 0, in1: Float(largeurEntree), outSize: largeurSortie)
            : nil
        var coefsV = needV
            ? precomputeCoefficients(inSize: hauteurEntree, in0: 0, in1: Float(hauteurEntree), outSize: hauteurSortie)
            : nil

        var work = rgb
        var w = largeurEntree
        var h = hauteurEntree

        if horizontalFirst {
            if needH, needV, var cv = coefsV, let ch = coefsH {
                let yboxFirst = cv.bounds[0]
                let last = cv.bounds[(hauteurSortie - 1) * 2]
                let lastSpan = cv.bounds[(hauteurSortie - 1) * 2 + 1]
                let yboxLast = last + lastSpan
                if yboxFirst != 0 {
                    for i in 0..<hauteurSortie { cv.bounds[i * 2] -= yboxFirst }
                }
                coefsV = cv
                let croppedH = yboxLast - yboxFirst
                work = resampleHorizontal(
                    rgb: work,
                    inW: w,
                    inH: h,
                    outW: largeurSortie,
                    rowOffset: yboxFirst,
                    outH: croppedH,
                    coefs: ch
                )
                w = largeurSortie
                h = croppedH
                work = resampleVertical(rgb: work, inW: w, inH: h, outH: hauteurSortie, coefs: cv)
            } else if needH, let ch = coefsH {
                work = resampleHorizontal(
                    rgb: work, inW: w, inH: h, outW: largeurSortie, rowOffset: 0, outH: h, coefs: ch
                )
            } else if needV, let cv = coefsV {
                work = resampleVertical(rgb: work, inW: w, inH: h, outH: hauteurSortie, coefs: cv)
            }
        } else {
            if needV, let cv = coefsV {
                work = resampleVertical(rgb: work, inW: w, inH: h, outH: hauteurSortie, coefs: cv)
                h = hauteurSortie
            }
            if needH, let ch = coefsH {
                work = resampleHorizontal(
                    rgb: work, inW: w, inH: h, outW: largeurSortie, rowOffset: 0, outH: h, coefs: ch
                )
            }
        }
        return work
    }

    private static func resampleHorizontal(
        rgb: [UInt8],
        inW: Int,
        inH: Int,
        outW: Int,
        rowOffset: Int,
        outH: Int,
        coefs: Coefs
    ) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: outW * outH * 3)
        let ksize = coefs.ksize
        let bias = 1 << (precisionBits - 1)
        for y in 0..<outH {
            let srcY = y + rowOffset
            let rowIn = srcY * inW * 3
            let rowOut = y * outW * 3
            for xx in 0..<outW {
                let xmin = coefs.bounds[xx * 2]
                let span = coefs.bounds[xx * 2 + 1]
                var ss0 = bias, ss1 = bias, ss2 = bias
                let kBase = xx * ksize
                for x in 0..<span {
                    let px = (xmin + x) * 3 + rowIn
                    let k = Int(coefs.kk[kBase + x])
                    ss0 += Int(rgb[px]) * k
                    ss1 += Int(rgb[px + 1]) * k
                    ss2 += Int(rgb[px + 2]) * k
                }
                let o = rowOut + xx * 3
                out[o] = clip8(ss0)
                out[o + 1] = clip8(ss1)
                out[o + 2] = clip8(ss2)
            }
        }
        return out
    }

    private static func resampleVertical(
        rgb: [UInt8],
        inW: Int,
        inH: Int,
        outH: Int,
        coefs: Coefs
    ) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: inW * outH * 3)
        let ksize = coefs.ksize
        let bias = 1 << (precisionBits - 1)
        for yy in 0..<outH {
            let ymin = coefs.bounds[yy * 2]
            let span = coefs.bounds[yy * 2 + 1]
            let kBase = yy * ksize
            for xx in 0..<inW {
                var ss0 = bias, ss1 = bias, ss2 = bias
                for y in 0..<span {
                    let row = (ymin + y) * inW * 3 + xx * 3
                    let k = Int(coefs.kk[kBase + y])
                    ss0 += Int(rgb[row]) * k
                    ss1 += Int(rgb[row + 1]) * k
                    ss2 += Int(rgb[row + 2]) * k
                }
                let o = yy * inW * 3 + xx * 3
                out[o] = clip8(ss0)
                out[o + 1] = clip8(ss1)
                out[o + 2] = clip8(ss2)
            }
        }
        return out
    }
}