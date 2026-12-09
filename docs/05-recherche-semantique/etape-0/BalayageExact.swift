// Outil jetable de l'étape 0. Hors des cibles du paquet, hors du code de production.
// Bibliothèques : Swift et Accelerate, rien d'autre.
//
// Données : vecteurs Float32 normalisés, dimension 768, identifiants 0..<n.
// Aucune photo, aucune métadonnée, aucune requête personnelle.
// Ces vecteurs ne disent rien de la qualité sémantique.
//
// Générateur : SplitMix64 (Steele, Lea, Flood). Graines fixes, documentées ci-dessous.
// Un flottant est tiré des 24 bits de poids fort, ramené dans [-1, 1), puis chaque
// vecteur est normalisé L2 en Float32 (somme des carrés scalaire, puis division).
//
// Graine de la matrice : 0xC0FFEE5EED. Le tirage est séquentiel. Les premières lignes
// d'une matrice plus petite sont donc les premières lignes d'une matrice plus grande.
// La ligne 0 est identique pour 10 000 et pour 100 000. La suite diffère dès que n change.
// Graine des requêtes : 0x5151515151515151. Cinq requêtes, indépendantes de n.
//
// Classement : score décroissant, puis identifiant croissant. L'identifiant tient
// lieu du chemin, absent de cet outil.
// Filtre : 100 % = tous les identifiants ; 10 % = identifiant multiple de 10 ;
// 1 % = identifiant multiple de 100. Ce sont des pas réguliers, pas un filtre réel.
//
// Tolérance scalaire / Accelerate : 5 × 10⁻⁴ en valeur absolue sur le produit.
// Borne lâche : 768 termes Float32, écart-type unitaire ~ 2⁻²³, deux ordres de
// sommation. La référence scalaire est marquée @_optimize(none) pour rester une
// boucle, pas un autre noyau vectoriel.
//
// Le cache système n'est pas vidé. Une lecture après l'écriture, dans le même
// processus, n'est pas une lecture disque froide.

import Foundation
import Accelerate
import Darwin

private let dimension = 768
private let topKLimit = 200
private let matrixSeed: UInt64 = 0xC0FFEE5EED
private let querySeed: UInt64 = 0x5151515151515151
private let queryCount = 5
private let warmupCount = 3
private let sampleCount = 20
private let scoreTolerance: Float = 5e-4
private let magic = Array("MHSCNv01".utf8)

private struct SplitMix64 {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func nextFloat() -> Float {
        let bits = next() >> 40
        return Float(bits) / Float(1 << 24) * 2 - 1
    }
}

private struct Scored {
    var score: Float
    var id: Int
}

private func isBetter(_ a: Scored, _ b: Scored) -> Bool {
    if a.score != b.score { return a.score > b.score }
    return a.id < b.id
}

private func isWorse(_ a: Scored, _ b: Scored) -> Bool {
    if a.score != b.score { return a.score < b.score }
    return a.id > b.id
}

private struct TopK {
    let k: Int
    private(set) var heap: [Scored] = []

    mutating func consider(_ item: Scored) {
        if heap.count < k {
            heap.append(item)
            siftUp(heap.count - 1)
            return
        }
        if heap.isEmpty || !isBetter(item, heap[0]) { return }
        heap[0] = item
        siftDown(0)
    }

    func ranked() -> [Scored] {
        heap.sorted(by: isBetter)
    }

    private mutating func siftUp(_ index: Int) {
        var i = index
        while i > 0 {
            let parent = (i - 1) / 2
            if !isWorse(heap[i], heap[parent]) { break }
            heap.swapAt(i, parent)
            i = parent
        }
    }

    private mutating func siftDown(_ index: Int) {
        var i = index
        while true {
            let left = 2 * i + 1
            let right = left + 1
            var worst = i
            if left < heap.count && isWorse(heap[left], heap[worst]) { worst = left }
            if right < heap.count && isWorse(heap[right], heap[worst]) { worst = right }
            if worst == i { break }
            heap.swapAt(i, worst)
            i = worst
        }
    }
}

@_optimize(none)
private func scalarDot(_ a: UnsafePointer<Float>, _ b: UnsafePointer<Float>, count: Int) -> Float {
    var sum: Float = 0
    for i in 0..<count {
        sum += a[i] * b[i]
    }
    return sum
}

private func gemv(matrix: [Float], rows: Int, query: [Float], into scores: inout [Float]) {
    precondition(matrix.count == rows * dimension)
    precondition(query.count == dimension)
    precondition(scores.count == rows)
    matrix.withUnsafeBufferPointer { m in
        query.withUnsafeBufferPointer { q in
            scores.withUnsafeMutableBufferPointer { s in
                cblas_sgemv(
                    CblasRowMajor, CblasNoTrans,
                    Int32(rows), Int32(dimension),
                    1,
                    m.baseAddress, Int32(dimension),
                    q.baseAddress, 1,
                    0,
                    s.baseAddress, 1
                )
            }
        }
    }
}

private func allowedIDs(n: Int, every: Int) -> [Int] {
    if every <= 1 { return Array(0..<n) }
    var ids: [Int] = []
    ids.reserveCapacity(n / every)
    var id = 0
    while id < n {
        ids.append(id)
        id += every
    }
    return ids
}

/// Alloue sans mettre à zéro : chaque valeur est écrasée par la copie.
private func gather(matrix: [Float], ids: [Int]) -> [Float] {
    matrix.withUnsafeBufferPointer { src in
        [Float](unsafeUninitializedCapacity: ids.count * dimension) { dst, initialized in
            for (row, id) in ids.enumerated() {
                dst.baseAddress!.advanced(by: row * dimension).update(
                    from: src.baseAddress!.advanced(by: id * dimension),
                    count: dimension
                )
            }
            initialized = ids.count * dimension
        }
    }
}

/// `scores[id]` est le score de l'identifiant. `ids == nil` parcourt tous les scores.
private func selectByID(scores: [Float], ids: [Int]?, limit: Int) -> [Scored] {
    let count = ids?.count ?? scores.count
    let k = min(limit, count)
    if k == 0 { return [] }
    var heap = TopK(k: k)
    if let ids {
        for id in ids {
            heap.consider(Scored(score: scores[id], id: id))
        }
    } else {
        for id in 0..<scores.count {
            heap.consider(Scored(score: scores[id], id: id))
        }
    }
    return heap.ranked()
}

/// `scores[row]` correspond à `ids[row]` (sous-ensemble recopié).
private func selectParallel(scores: [Float], ids: [Int], limit: Int) -> [Scored] {
    let k = min(limit, ids.count)
    if k == 0 { return [] }
    var heap = TopK(k: k)
    for (row, id) in ids.enumerated() {
        heap.consider(Scored(score: scores[row], id: id))
    }
    return heap.ranked()
}

private func fullSortByID(scores: [Float], ids: [Int]?, limit: Int) -> [Scored] {
    let items: [Scored]
    if let ids {
        items = ids.map { Scored(score: scores[$0], id: $0) }
    } else {
        items = scores.enumerated().map { Scored(score: $0.element, id: $0.offset) }
    }
    let k = min(limit, items.count)
    return Array(items.sorted(by: isBetter).prefix(k))
}

private struct MemorySnapshot {
    var footprint: UInt64
    var resident: UInt64
}

private func memoryNow() -> MemorySnapshot {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.stride / MemoryLayout<integer_t>.stride)
    let result = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    if result != KERN_SUCCESS { return MemorySnapshot(footprint: 0, resident: 0) }
    return MemorySnapshot(footprint: info.phys_footprint, resident: info.resident_size)
}

private func sysctlString(_ name: String) -> String {
    var size = 0
    guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return "" }
    var buffer = [CChar](repeating: 0, count: size)
    guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return "" }
    return String(cString: buffer)
}

private func sysctlUInt64(_ name: String) -> UInt64 {
    var value: UInt64 = 0
    var size = MemoryLayout<UInt64>.size
    sysctlbyname(name, &value, &size, nil, 0)
    return value
}

private func milliseconds(_ duration: Duration) -> Double {
    Double(duration.components.seconds) * 1000
        + Double(duration.components.attoseconds) / 1e15
}

private func summarize(_ values: [Double]) -> [String: Any] {
    precondition(!values.isEmpty)
    let sorted = values.sorted()
    let n = sorted.count
    let median: Double
    if n % 2 == 1 {
        median = sorted[n / 2]
    } else {
        median = (sorted[n / 2 - 1] + sorted[n / 2]) / 2
    }
    let rank = Int((0.95 * Double(n)).rounded(.up)) - 1
    return [
        "echantillons": n,
        "mediane_ms": median,
        "p95_ms": sorted[rank],
        "min_ms": sorted[0],
        "max_ms": sorted[n - 1],
        "ordre": "acquisition",
        "valeurs_ms": values,
    ]
}

private enum StepFailure: Error, CustomStringConvertible {
    case message(String)
    var description: String {
        switch self {
        case .message(let text): return text
        }
    }
}

private func generateMatrix(n: Int) -> (matrix: [Float], drawMs: Double, normMs: Double) {
    let count = n * dimension
    var matrix = [Float](repeating: 0, count: count)
    var rng = SplitMix64(state: matrixSeed)
    let clock = ContinuousClock()
    let drawStart = clock.now
    for i in 0..<count {
        matrix[i] = rng.nextFloat()
    }
    let drawMs = milliseconds(drawStart.duration(to: clock.now))
    let normStart = clock.now
    for row in 0..<n {
        let start = row * dimension
        var sum: Float = 0
        for i in 0..<dimension {
            let value = matrix[start + i]
            sum += value * value
        }
        if !(sum > 0) {
            fputs("vecteur nul, ligne \(row)\n", stderr)
            exit(1)
        }
        let inv = 1 / sqrt(sum)
        for i in 0..<dimension {
            matrix[start + i] *= inv
        }
    }
    let normMs = milliseconds(normStart.duration(to: clock.now))
    return (matrix, drawMs, normMs)
}

private func generateQueries() -> [Float] {
    var rng = SplitMix64(state: querySeed)
    var queries = [Float](repeating: 0, count: queryCount * dimension)
    for q in 0..<queryCount {
        let start = q * dimension
        var sum: Float = 0
        for i in 0..<dimension {
            let value = rng.nextFloat()
            queries[start + i] = value
            sum += value * value
        }
        let inv = 1 / sqrt(sum)
        for i in 0..<dimension {
            queries[start + i] *= inv
        }
    }
    return queries
}

private func writeFile(matrix: [Float], n: Int, to url: URL) throws -> Double {
    let clock = ContinuousClock()
    let start = clock.now
    FileManager.default.createFile(atPath: url.path, contents: nil)
    let handle = try FileHandle(forWritingTo: url)
    defer { try? handle.close() }
    var header = Data()
    header.append(contentsOf: magic)
    var seed = matrixSeed.littleEndian
    var count = UInt32(n).littleEndian
    var dim = UInt32(dimension).littleEndian
    withUnsafeBytes(of: &seed) { header.append(contentsOf: $0) }
    withUnsafeBytes(of: &count) { header.append(contentsOf: $0) }
    withUnsafeBytes(of: &dim) { header.append(contentsOf: $0) }
    try header.withUnsafeBytes { raw in
        try writeAll(handle.fileDescriptor, raw.baseAddress!, raw.count)
    }
    try matrix.withUnsafeBytes { raw in
        try writeAll(handle.fileDescriptor, raw.baseAddress!, raw.count)
    }
    return milliseconds(start.duration(to: clock.now))
}

private func readMatrix(from url: URL, n: Int) throws -> (matrix: [Float], ms: Double) {
    let clock = ContinuousClock()
    let start = clock.now
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    let headerCount = 8 + 8 + 4 + 4
    var header = [UInt8](repeating: 0, count: headerCount)
    try header.withUnsafeMutableBytes { raw in
        try readAll(handle.fileDescriptor, raw.baseAddress!, headerCount)
    }
    guard Array(header.prefix(8)) == magic else {
        throw StepFailure.message("en-tête inattendue")
    }
    var matrix = [Float](repeating: 0, count: n * dimension)
    try matrix.withUnsafeMutableBytes { raw in
        try readAll(handle.fileDescriptor, raw.baseAddress!, raw.count)
    }
    return (matrix, milliseconds(start.duration(to: clock.now)))
}

private func writeAll(_ fd: Int32, _ pointer: UnsafeRawPointer, _ count: Int) throws {
    var offset = 0
    while offset < count {
        let wrote = Darwin.write(fd, pointer.advanced(by: offset), count - offset)
        if wrote < 0 { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        if wrote == 0 { throw StepFailure.message("écriture incomplète") }
        offset += wrote
    }
}

private func readAll(_ fd: Int32, _ pointer: UnsafeMutableRawPointer, _ count: Int) throws {
    var offset = 0
    while offset < count {
        let got = Darwin.read(fd, pointer.advanced(by: offset), count - offset)
        if got < 0 { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        if got == 0 { throw StepFailure.message("lecture incomplète") }
        offset += got
    }
}

private func querySlice(_ queries: [Float], _ index: Int) -> [Float] {
    let start = index * dimension
    return Array(queries[start..<start + dimension])
}

private struct TimedCall {
    var prepareMs: Double
    var gemvMs: Double
    var topkMs: Double
    var totalMs: Double
    var ranked: [Scored]
}

private func timeStrategy(
    kind: String,
    matrix: [Float],
    n: Int,
    query: [Float],
    every: Int
) -> TimedCall {
    let clock = ContinuousClock()
    let totalStart = clock.now
    if kind == "matrice-complete" {
        let prepareStart = clock.now
        let restriction: [Int]? = every <= 1 ? nil : allowedIDs(n: n, every: every)
        let prepareMs = milliseconds(prepareStart.duration(to: clock.now))
        let gemvStart = clock.now
        var scores = [Float](repeating: 0, count: n)
        gemv(matrix: matrix, rows: n, query: query, into: &scores)
        let gemvMs = milliseconds(gemvStart.duration(to: clock.now))
        let topStart = clock.now
        let ranked = selectByID(scores: scores, ids: restriction, limit: topKLimit)
        let topkMs = milliseconds(topStart.duration(to: clock.now))
        return TimedCall(
            prepareMs: prepareMs,
            gemvMs: gemvMs,
            topkMs: topkMs,
            totalMs: milliseconds(totalStart.duration(to: clock.now)),
            ranked: ranked
        )
    }
    let prepareStart = clock.now
    let ids = allowedIDs(n: n, every: every)
    let subset = gather(matrix: matrix, ids: ids)
    let prepareMs = milliseconds(prepareStart.duration(to: clock.now))
    let gemvStart = clock.now
    var scores = [Float](repeating: 0, count: ids.count)
    gemv(matrix: subset, rows: ids.count, query: query, into: &scores)
    let gemvMs = milliseconds(gemvStart.duration(to: clock.now))
    let topStart = clock.now
    let ranked = selectParallel(scores: scores, ids: ids, limit: topKLimit)
    let topkMs = milliseconds(topStart.duration(to: clock.now))
    return TimedCall(
        prepareMs: prepareMs,
        gemvMs: gemvMs,
        topkMs: topkMs,
        totalMs: milliseconds(totalStart.duration(to: clock.now)),
        ranked: ranked
    )
}

private func checkTieBreak() -> [String] {
    var failures: [String] = []
    let scores: [Float] = [0.5, 0.5, 0.9, 0.1]
    let top2 = selectByID(scores: scores, ids: nil, limit: 2)
    let expected2 = [2, 0]
    if top2.map(\.id) != expected2 {
        failures.append("départage top 2 : \(top2.map(\.id)) au lieu de \(expected2)")
    }
    let top3 = selectByID(scores: scores, ids: nil, limit: 3)
    let expected3 = [2, 0, 1]
    if top3.map(\.id) != expected3 {
        failures.append("départage top 3 : \(top3.map(\.id)) au lieu de \(expected3)")
    }
    let sorted = fullSortByID(scores: scores, ids: nil, limit: 3)
    if sorted.map(\.id) != top3.map(\.id) {
        failures.append("tas et tri intégral divergent sur le jeu d'égalités")
    }
    return failures
}

private func checkNorms(_ matrix: [Float], n: Int, queries: [Float]) -> (maxGap: Float, failures: [String]) {
    var maxGap: Float = 0
    var failures: [String] = []
    let step = max(n / 64, 1)
    var row = 0
    while row < n {
        var sum: Float = 0
        let start = row * dimension
        for i in 0..<dimension {
            let value = matrix[start + i]
            sum += value * value
        }
        let gap = abs(sqrt(sum) - 1)
        if gap > maxGap { maxGap = gap }
        if gap > 1e-4 {
            failures.append("norme ligne \(row) écart \(gap)")
            break
        }
        row += step
    }
    for q in 0..<queryCount {
        var sum: Float = 0
        let start = q * dimension
        for i in 0..<dimension {
            let value = queries[start + i]
            sum += value * value
        }
        let gap = abs(sqrt(sum) - 1)
        if gap > maxGap { maxGap = gap }
        if gap > 1e-4 {
            failures.append("norme requête \(q) écart \(gap)")
        }
    }
    return (maxGap, failures)
}

private func scalarScores(matrix: [Float], n: Int, query: [Float]) -> [Float] {
    var scores = [Float](repeating: 0, count: n)
    matrix.withUnsafeBufferPointer { m in
        query.withUnsafeBufferPointer { q in
            for row in 0..<n {
                scores[row] = scalarDot(m.baseAddress!.advanced(by: row * dimension), q.baseAddress!, count: dimension)
            }
        }
    }
    return scores
}

private func checkQuery(
    matrix: [Float],
    n: Int,
    accel: [Float],
    scalar: [Float],
    query: [Float],
    queryIndex: Int,
    every: Int,
    ids: [Int]
) -> (maxAbs: Float, boundarySwaps: Int, failures: [String]) {
    var failures: [String] = []
    var maxAbs: Float = 0
    for i in 0..<n {
        let gap = abs(accel[i] - scalar[i])
        if gap > maxAbs { maxAbs = gap }
    }
    if maxAbs > scoreTolerance {
        failures.append("n=\(n) requête \(queryIndex) écart scalaire \(maxAbs) > \(scoreTolerance)")
    }

    let restriction: [Int]? = every <= 1 ? nil : ids
    let heap = selectByID(scores: accel, ids: restriction, limit: topKLimit)
    let sorted = fullSortByID(scores: accel, ids: restriction, limit: topKLimit)
    if heap.map(\.id) != sorted.map(\.id) {
        failures.append("n=\(n) requête \(queryIndex) filtre \(every) tas ≠ tri intégral")
    }
    let expected = min(topKLimit, ids.count)
    if heap.count != expected {
        failures.append("n=\(n) requête \(queryIndex) filtre \(every) compte \(heap.count) au lieu de \(expected)")
    }
    for (index, item) in heap.enumerated() {
        if every > 1 && item.id % every != 0 {
            failures.append("identifiant exclu renvoyé : \(item.id)")
        }
        if index > 0 && isBetter(heap[index], heap[index - 1]) {
            failures.append("ordre non décroissant à la place \(index)")
        }
    }
    if expected == ids.count {
        let got = Set(heap.map(\.id))
        if got != Set(ids) {
            failures.append("n=\(n) filtre \(every) ne renvoie pas tout le sous-ensemble")
        }
    }

    let subset = gather(matrix: matrix, ids: ids)
    var subsetScores = [Float](repeating: 0, count: ids.count)
    gemv(matrix: subset, rows: ids.count, query: query, into: &subsetScores)
    var subsetGap: Float = 0
    for (row, id) in ids.enumerated() {
        let gap = abs(subsetScores[row] - accel[id])
        if gap > subsetGap { subsetGap = gap }
    }
    if subsetGap > scoreTolerance {
        failures.append("n=\(n) requête \(queryIndex) filtre \(every) écart sous-ensemble \(subsetGap)")
    }
    let subsetRanked = selectParallel(scores: subsetScores, ids: ids, limit: topKLimit)
    if subsetRanked.map(\.id) != heap.map(\.id) {
        failures.append("n=\(n) requête \(queryIndex) filtre \(every) stratégies divergentes")
    }

    let scalarRanked = selectByID(scores: scalar, ids: restriction, limit: topKLimit)
    let accelIDs = Set(heap.map(\.id))
    let scalarIDs = Set(scalarRanked.map(\.id))
    var boundarySwaps = 0
    if accelIDs != scalarIDs {
        let cutoff = heap.last?.score ?? 0
        for id in accelIDs.symmetricDifference(scalarIDs) {
            if abs(accel[id] - cutoff) > scoreTolerance {
                failures.append("n=\(n) requête \(queryIndex) inversion loin du seuil, id \(id)")
            } else {
                boundarySwaps += 1
            }
        }
    }
    return (maxAbs, boundarySwaps, failures)
}

private func runCampaign(
    kind: String,
    matrix: [Float],
    n: Int,
    queries: [Float],
    every: Int
) -> [String: Any] {
    var first: TimedCall?
    var prepare: [Double] = []
    var gemvTimes: [Double] = []
    var topk: [Double] = []
    var total: [Double] = []
    var perQuery: [[String: Any]] = []
    for q in 0..<queryCount {
        let query = querySlice(queries, q)
        if q == 0 {
            first = timeStrategy(kind: kind, matrix: matrix, n: n, query: query, every: every)
        }
        for _ in 0..<warmupCount {
            _ = timeStrategy(kind: kind, matrix: matrix, n: n, query: query, every: every)
        }
        var qPrepare: [Double] = []
        var qGemv: [Double] = []
        var qTop: [Double] = []
        var qTotal: [Double] = []
        for _ in 0..<sampleCount {
            let call = timeStrategy(kind: kind, matrix: matrix, n: n, query: query, every: every)
            qPrepare.append(call.prepareMs)
            qGemv.append(call.gemvMs)
            qTop.append(call.topkMs)
            qTotal.append(call.totalMs)
        }
        prepare.append(contentsOf: qPrepare)
        gemvTimes.append(contentsOf: qGemv)
        topk.append(contentsOf: qTop)
        total.append(contentsOf: qTotal)
        perQuery.append([
            "requete": q,
            "preparation": summarize(qPrepare),
            "produit": summarize(qGemv),
            "topk": summarize(qTop),
            "total": summarize(qTotal),
        ])
    }
    let firstCall = first!
    return [
        "strategie": kind,
        "premier_appel": [
            "requete": 0,
            "note": "Premier appel chronométré de ce scénario. Les contrôles ont déjà calculé des produits sur cette matrice : ce n'est pas le premier calcul du processus.",
            "preparation_ms": firstCall.prepareMs,
            "produit_ms": firstCall.gemvMs,
            "topk_ms": firstCall.topkMs,
            "total_ms": firstCall.totalMs,
        ],
        "echauffement_par_requete": warmupCount,
        "a_chaud": [
            "preparation": summarize(prepare),
            "produit": summarize(gemvTimes),
            "topk": summarize(topk),
            "total": summarize(total),
        ],
        "par_requete": perQuery,
    ]
}

private func runSize(n: Int, queries: [Float], directory: URL) throws -> [String: Any] {
    fputs("génération \(n)\n", stderr)
    var generated: (matrix: [Float], drawMs: Double, normMs: Double)? = generateMatrix(n: n)
    let norms = checkNorms(generated!.matrix, n: n, queries: queries)
    let afterGeneration = memoryNow()
    let prefix = Array(generated!.matrix.prefix(3))
    let fileURL = directory.appendingPathComponent("vecteurs-\(n).bin")
    let writeMs = try writeFile(matrix: generated!.matrix, n: n, to: fileURL)
    let fileBytes = (try FileManager.default.attributesOfItem(atPath: fileURL.path)[.size] as? NSNumber)?.uint64Value ?? 0
    let drawMs = generated!.drawMs
    let normMs = generated!.normMs
    generated = nil
    let afterRelease = memoryNow()
    fputs("lecture \(n)\n", stderr)
    let loaded = try readMatrix(from: fileURL, n: n)
    let afterLoad = memoryNow()
    if Array(loaded.matrix.prefix(3)) != prefix {
        throw StepFailure.message("relecture différente de la matrice générée")
    }

    var failures = norms.failures
    var maxAbs: Float = 0
    var boundarySwaps = 0
    let filters = [1, 10, 100]
    for q in 0..<queryCount {
        fputs("contrôle n=\(n) requête \(q)\n", stderr)
        let query = querySlice(queries, q)
        var accel = [Float](repeating: 0, count: n)
        gemv(matrix: loaded.matrix, rows: n, query: query, into: &accel)
        let scalar = scalarScores(matrix: loaded.matrix, n: n, query: query)
        for every in filters {
            let ids = allowedIDs(n: n, every: every)
            let check = checkQuery(
                matrix: loaded.matrix, n: n, accel: accel, scalar: scalar,
                query: query, queryIndex: q, every: every, ids: ids
            )
            if check.maxAbs > maxAbs { maxAbs = check.maxAbs }
            boundarySwaps += check.boundarySwaps
            failures.append(contentsOf: check.failures)
        }
    }

    var subsetPeak = afterLoad
    let fullIDs = allowedIDs(n: n, every: 1)
    let subsetHold = gather(matrix: loaded.matrix, ids: fullIDs)
    let duringCopy = withExtendedLifetime(subsetHold) { memoryNow() }
    if duringCopy.footprint > subsetPeak.footprint { subsetPeak = duringCopy }

    var scenarios: [[String: Any]] = []
    if failures.isEmpty {
        for every in filters {
            let ids = allowedIDs(n: n, every: every)
            for kind in ["matrice-complete", "sous-ensemble"] {
                fputs("mesure n=\(n) \(kind) 1/\(every)\n", stderr)
                var scenario = runCampaign(
                    kind: kind, matrix: loaded.matrix, n: n, queries: queries, every: every
                )
                scenario["filtre"] = every == 1 ? "100 %" : (every == 10 ? "10 %" : "1 %")
                scenario["pas"] = every
                scenario["identifiants_autorises"] = ids.count
                scenario["k"] = min(topKLimit, ids.count)
                scenario["copie_transitoire_octets"] = kind == "sous-ensemble" ? ids.count * dimension * 4 : 0
                scenarios.append(scenario)
            }
        }
    }

    try? FileManager.default.removeItem(at: fileURL)
    return [
        "n": n,
        "generation": [
            "tirage_ms": drawMs,
            "normalisation_ms": normMs,
            "total_ms": drawMs + normMs,
        ],
        "ecriture": [
            "ms": writeMs,
            "octets": fileBytes,
            "note": "Durée de write(2) depuis le tampon déjà en mémoire. Pas un engagement disque (pas de fsync).",
        ],
        "lecture": [
            "ms": loaded.ms,
            "note": "Lecture dans un tampon applicatif neuf, après avoir relâché la matrice générée. Le cache système n'a pas été vidé : ce n'est pas une lecture disque froide.",
        ],
        "memoire": [
            "apres_generation": snapshotJSON(afterGeneration),
            "apres_relachement": snapshotJSON(afterRelease),
            "apres_lecture": snapshotJSON(afterLoad),
            "pendant_copie_100": snapshotJSON(subsetPeak),
            "matrice_comptee_octets": n * dimension * 4,
            "copie_100_comptee_octets": n * dimension * 4,
            "scores_comptes_octets": n * 4,
        ],
        "correctness": [
            "ecart_absolu_max": maxAbs,
            "tolerance": scoreTolerance,
            "inversions_pres_du_seuil": boundarySwaps,
            "ecart_norme_max_echantillon": norms.maxGap,
            "echecs": failures,
        ],
        "trois_premiers_flottants": prefix.map { Double($0) },
        "scenarios": scenarios,
    ]
}

private func snapshotJSON(_ snapshot: MemorySnapshot) -> [String: UInt64] {
    ["phys_footprint": snapshot.footprint, "resident_size": snapshot.resident]
}

private func machineJSON() -> [String: Any] {
    let version = ProcessInfo.processInfo.operatingSystemVersion
    let threads = ProcessInfo.processInfo.environment["VECLIB_MAXIMUM_THREADS"] ?? ""
    return [
        "modele": sysctlString("hw.model"),
        "puce": sysctlString("machdep.cpu.brand_string"),
        "memoire_octets": sysctlUInt64("hw.memsize"),
        "coeurs_physiques": sysctlUInt64("hw.physicalcpu"),
        "coeurs_logiques": sysctlUInt64("hw.logicalcpu"),
        "macos": "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)",
        "os_release": sysctlString("kern.osrelease"),
        "VECLIB_MAXIMUM_THREADS": threads.isEmpty ? "non fixé" : threads,
        "note_threads": "Le nombre de threads réellement pris par Accelerate n'est pas exposé. Seule la variable d'environnement et le nombre de cœurs sont relevés.",
    ]
}

let arguments = CommandLine.arguments
guard let outIndex = arguments.firstIndex(of: "--out"), arguments.count > outIndex + 1 else {
    fputs("usage : balayage-exact --out resultats.json\n", stderr)
    exit(2)
}
let outURL = URL(fileURLWithPath: arguments[outIndex + 1])
private let started = memoryNow()
let tieFailures = checkTieBreak()
let queries = generateQueries()
let directory = FileManager.default.temporaryDirectory
    .appendingPathComponent("mh-balayage-etape0-\(getpid())", isDirectory: true)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: directory) }

var sizes: [[String: Any]] = []
var runError: String?
do {
    sizes.append(try runSize(n: 10_000, queries: queries, directory: directory))
    sizes.append(try runSize(n: 100_000, queries: queries, directory: directory))
} catch {
    runError = String(describing: error)
}

var root: [String: Any] = [
    "etape": 0,
    "date": "2026-12-08",
    "dimension": dimension,
    "k": topKLimit,
    "graine_matrice": "0xC0FFEE5EED",
    "graine_requetes": "0x5151515151515151",
    "generateur": "SplitMix64, 24 bits de poids fort, [-1, 1), normalisation L2 Float32",
    "requetes": queryCount,
    "echauffement_par_requete": warmupCount,
    "mesures_par_requete": sampleCount,
    "echantillons_agreges": queryCount * sampleCount,
    "percentile": "p95 = élément d'index ceil(0.95 × n) − 1 de la série triée. Médiane : élément central, ou moyenne des deux centraux si n est pair.",
    "classement": "score décroissant, identifiant croissant",
    "cache_systeme": "non vidé",
    "compilation": "swiftc -O -DACCELERATE_NEW_LAPACK",
    "machine": machineJSON(),
    "memoire_debut_processus": snapshotJSON(started),
    "departage": ["echecs": tieFailures],
    "tailles": sizes,
]
if let runError { root["erreur"] = runError }
let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
try data.write(to: outURL)
let failed = !tieFailures.isEmpty || runError != nil || sizes.contains { size in
    let correctness = size["correctness"] as? [String: Any]
    let failures = correctness?["echecs"] as? [String] ?? ["contrôle absent"]
    return !failures.isEmpty
}
if failed {
    fputs("échecs de correction, voir \(outURL.path)\n", stderr)
    exit(1)
}
fputs("écrit \(outURL.path)\n", stderr)
