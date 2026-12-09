import Foundation
import Hub
import Tokenizers

public struct TokenizedQuery: Sendable, Equatable {
    public var ids: [Int32]
    public var truncated: Bool
    public var isEmpty: Bool

    public init(ids: [Int32], truncated: Bool, isEmpty: Bool) {
        self.ids = ids
        self.truncated = truncated
        self.isEmpty = isEmpty
    }
}

public enum MSigLIPTokenizerError: Error, Equatable, Sendable {
    case tokenizerMissing
    case tokenizerInvalid(String)
    case lengthMismatch(Int)
    case eosMissing

    public var localizedDescription: String {
        switch self {
        case .tokenizerMissing: return "tokenizer.json absent"
        case let .tokenizerInvalid(reason): return "tokenizer.json invalide : \(reason)"
        case let .lengthMismatch(count): return "longueur \(count) ≠ 64"
        case .eosMissing: return "dernier jeton ≠ eos"
        }
    }
}

/// Moteur Unigram minimal pour les tests (vocabulaire synthétique, Viterbi).
public struct MSigLIPUnigramEngine: Sendable {
    public struct Piece: Sendable, Equatable {
        public var token: String
        public var score: Float
    }

    private let vocab: [Piece]
    private let unkId: Int
    private let unkScore: Float
    private let tokenToId: [String: Int]
    private let trie: MSigLIPTrie<Unicode.Scalar>

    public init(vocab: [Piece], unkId: Int) {
        self.vocab = vocab
        self.unkId = unkId
        let minScore = vocab.map(\.score).min() ?? 0
        self.unkScore = minScore - 10
        self.tokenToId = Dictionary(uniqueKeysWithValues: vocab.enumerated().map { ($0.element.token, $0.offset) })
        var trie = MSigLIPTrie<Unicode.Scalar>()
        for piece in vocab {
            trie.insert(piece.token.unicodeScalars)
        }
        self.trie = trie
    }

  /// Pré-découpage Metaspace simplifié (`prepend_scheme = always`).
    public func metaspacePieces(from text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        let replaced = text.replacingOccurrences(of: " ", with: "▁")
        let withPrefix = replaced.hasPrefix("▁") ? replaced : "▁" + replaced
        return withPrefix.split(separator: "▁", omittingEmptySubsequences: false).map { part in
            part.isEmpty ? "▁" : "▁" + part
        }
    }

    public func tokenIds(forPieces pieces: [String]) -> [Int] {
        pieces.map { tokenToId[$0] ?? unkId }
    }

    public func tokenizeUnigram(text: String) -> [Int] {
        let scalars = Array(text.unicodeScalars)
        var lattice = MSigLIPTokenLattice(chars: scalars, bosTokenId: 0, eosTokenId: 0)
        var begin = 0
        while begin < scalars.count {
            let suffix = scalars[begin...]
            var hasSingle = false
            for tokenScalars in trie.commonPrefixSearch(suffix) {
                let token = String(String.UnicodeScalarView(tokenScalars))
                guard let id = tokenToId[token] else { continue }
                lattice.insert(startOffset: begin, length: tokenScalars.count, score: vocab[id].score, tokenId: id)
                if tokenScalars.count == 1 { hasSingle = true }
            }
            if !hasSingle {
                lattice.insert(startOffset: begin, length: 1, score: unkScore, tokenId: unkId)
            }
            begin += 1
        }
        return lattice.tokenIds
    }
}

/// Découpage mSigLIP : normalisation du `tokenizer.json`, retrait `/ < >`, troncature et remplissage à 64.
public struct MSigLIPTokenizer: Sendable {
    public static let maxTokenLength = 64
    public static let eosTokenID: Int32 = 1

    private let backend: any Tokenizer

    public init(backend: any Tokenizer) {
        self.backend = backend
    }

    /// Charge le tokenizer **uniquement** depuis le dossier empreint du manifeste de texte (après `SemanticTextBundle.load`).
    public static func load(from textBundle: SemanticTextBundle) async throws -> MSigLIPTokenizer {
        let modelDirectory = textBundle.tokenizerDirectoryURL
        let tokenizerURL = textBundle.tokenizerJSONURL
        guard FileManager.default.fileExists(atPath: tokenizerURL.path) else {
            throw MSigLIPTokenizerError.tokenizerMissing
        }
        guard textBundle.manifest.tokenizerArtifacts.contains(where: { $0.role == "tokenizer-config" }) else {
            throw MSigLIPTokenizerError.tokenizerInvalid("tokenizer_config.json absent du manifeste")
        }
        let configURL = modelDirectory.appendingPathComponent("tokenizer_config.json")
        guard FileManager.default.fileExists(atPath: configURL.path) else {
            throw MSigLIPTokenizerError.tokenizerInvalid("tokenizer_config.json absent")
        }
        var configDict = try JSONSerialization.jsonObject(with: Data(contentsOf: configURL)) as! [String: Any]
        // SigLIP n’est pas enregistré ; le pipeline local est Unigram (comme T5).
        configDict["tokenizer_class"] = "T5Tokenizer"
        let tokenizerConfig = Config(configDict as [NSString: Any])
        let hub = LanguageModelConfigurationFromHub(modelFolder: modelDirectory)
        let tokenizerData = try await hub.tokenizerData
        let tokenizer = try PreTrainedTokenizer(tokenizerConfig: tokenizerConfig, tokenizerData: tokenizerData, strict: true)
        return MSigLIPTokenizer(backend: tokenizer)
    }

    public func encode(_ text: String) throws -> TokenizedQuery {
        let eos = Int(backend.eosTokenId ?? Int(Self.eosTokenID))
        let normalised = Self.removePunctuationGapsMissingFromTokenizerJSON(text)
        var raw = backend.encode(text: normalised, addSpecialTokens: true)
        let contentBeforeEOS = raw.prefix(while: { $0 != eos })
        let isEmpty = contentBeforeEOS.isEmpty

        var truncated = false
        if raw.count > Self.maxTokenLength {
            truncated = true
        }
        raw = Self.padTruncateFill(ids: raw, eosID: eos, maxLength: Self.maxTokenLength)

        guard raw.count == Self.maxTokenLength else {
            throw MSigLIPTokenizerError.lengthMismatch(raw.count)
        }
        guard raw.last == eos else {
            throw MSigLIPTokenizerError.eosMissing
        }
        return TokenizedQuery(
            ids: raw.map { Int32($0) },
            truncated: truncated,
            isEmpty: isEmpty
        )
    }

    /// Écart SiglipTokenizer / `tokenizer.json` (ponctuation `/ < >`).
    public static func removePunctuationGapsMissingFromTokenizerJSON(_ text: String) -> String {
        text.replacingOccurrences(of: "/", with: "")
            .replacingOccurrences(of: "<", with: "")
            .replacingOccurrences(of: ">", with: "")
    }

    /// Troncature puis remplissage par `eos`, aligné sur `evaluer.preparer_identifiants`.
    public static func padTruncateFill(ids: [Int], eosID: Int, maxLength: Int) -> [Int] {
        var ids = ids
        if ids.count > maxLength {
            if ids.last == eosID {
                var body = Array(ids.dropLast())
                if body.count >= maxLength {
                    body = Array(body.prefix(maxLength - 1))
                }
                ids = body + [eosID]
            } else {
                ids = Array(ids.prefix(maxLength))
            }
        }
        while ids.count < maxLength {
            ids.append(eosID)
        }
        if ids.count > maxLength {
            ids = Array(ids.prefix(maxLength))
        }
        return ids
    }
}

// MARK: - Trie / lattice (port minimal pour tests Unigram)

struct MSigLIPTrie<T: Hashable>: Sendable {
    private final class Node: @unchecked Sendable {
        var isLeaf = false
        var children: [T: Node] = [:]
    }

    private let root = Node()

    mutating func insert(_ sequence: any Sequence<T>) {
        var node = root
        for item in sequence {
            if let child = node.children[item] {
                node = child
            } else {
                let child = Node()
                node.children[item] = child
                node = child
            }
        }
        node.isLeaf = true
    }

    func commonPrefixSearch(_ text: any Sequence<T>) -> [[T]] {
        var node = root
        var seqs: [[T]] = []
        var seq: [T] = []
        for item in text {
            seq.append(item)
            guard let child = node.children[item] else { return seqs }
            node = child
            if node.isLeaf {
                seqs.append(seq)
            }
        }
        return seqs
    }
}

struct MSigLIPTokenLattice {
    private let chars: [Unicode.Scalar]
    private var beginNodes: [[MSigLIPLatticeNode]]
    private var endNodes: [[MSigLIPLatticeNode]]

    init(chars: [Unicode.Scalar], bosTokenId: Int, eosTokenId: Int) {
        self.chars = chars
        beginNodes = Array(repeating: [], count: chars.count + 1)
        endNodes = Array(repeating: [], count: chars.count + 1)
        let bos = MSigLIPLatticeNode(tokenId: bosTokenId, startOffset: 0, length: 0, score: 0)
        let eos = MSigLIPLatticeNode(tokenId: eosTokenId, startOffset: chars.count, length: 0, score: 0)
        beginNodes[chars.count].append(eos)
        endNodes[0].append(bos)
    }

    mutating func insert(startOffset: Int, length: Int, score: Float, tokenId: Int) {
        let node = MSigLIPLatticeNode(tokenId: tokenId, startOffset: startOffset, length: length, score: score)
        beginNodes[startOffset].append(node)
        endNodes[startOffset + length].append(node)
    }

    var tokenIds: [Int] {
        viterbi().map(\.tokenId)
    }

    private func viterbi() -> [MSigLIPLatticeNode] {
        let count = chars.count
        for offset in 0 ... count {
            guard !beginNodes[offset].isEmpty else { return [] }
            for rnode in beginNodes[offset] {
                rnode.prev = nil
                var bestScore: Float = 0
                var bestNode: MSigLIPLatticeNode?
                for lnode in endNodes[offset] {
                    let score = lnode.backtraceScore + rnode.score
                    if bestNode == nil || score > bestScore {
                        bestNode = lnode.copy()
                        bestScore = score
                    }
                }
                if let bestNode {
                    rnode.prev = bestNode
                    rnode.backtraceScore = bestScore
                }
            }
        }
        guard let root = beginNodes[count].first, let prev = root.prev else { return [] }
        var result: [MSigLIPLatticeNode] = []
        var node = prev
        while node.prev != nil {
            result.append(node.copy())
            node = node.prev!
        }
        return result.reversed()
    }
}

final class MSigLIPLatticeNode {
    let tokenId: Int
    let startOffset: Int
    let length: Int
    let score: Float
    var prev: MSigLIPLatticeNode?
    var backtraceScore: Float = 0

    init(tokenId: Int, startOffset: Int, length: Int, score: Float) {
        self.tokenId = tokenId
        self.startOffset = startOffset
        self.length = length
        self.score = score
    }

    func copy() -> MSigLIPLatticeNode {
        let node = MSigLIPLatticeNode(tokenId: tokenId, startOffset: startOffset, length: length, score: score)
        node.prev = prev
        node.backtraceScore = backtraceScore
        return node
    }
}