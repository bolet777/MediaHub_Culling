import CullingCore
import CullingMedia
import Foundation

final class SemanticModelImportCancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    func isCancelled() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }
}

/// Tokenizer de production : refusé tant qu'aucun paquet n'est prêt.
struct RefusedContentQueryTokenizer: ContentQueryTokenizing {
    func encode(_ text: String) throws -> TokenizedQuery {
        guard !text.isEmpty else {
            return TokenizedQuery(ids: Array(repeating: 1, count: 64), truncated: false, isEmpty: true)
        }
        throw MSigLIPTokenizerError.tokenizerMissing
    }
}

/// Tokenizer chargé depuis le paquet importé.
struct PackageContentQueryTokenizer: ContentQueryTokenizing {
    var tokenizer: MSigLIPTokenizer

    func encode(_ text: String) throws -> TokenizedQuery {
        try tokenizer.encode(text)
    }
}