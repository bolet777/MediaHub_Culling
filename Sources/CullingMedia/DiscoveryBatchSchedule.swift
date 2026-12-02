import Foundation

/// Tailles des lots d'écriture de la découverte : `first`, `2·first`, `4·first`, … bornées par `max(first, maximum)`
/// (slice 012). Les premières photos apparaissent vite ; le débit monte ensuite.
public enum DiscoveryBatchSchedule {
    /// Taille du lot numéro `index` (0 pour le premier).
    public static func size(at index: Int, first: Int, maximum: Int) -> Int {
        let first = max(1, first)
        let ceiling = max(first, maximum)
        var size = first
        var step = 0
        while step < index, size < ceiling {
            size = size > ceiling / 2 ? ceiling : size * 2
            step += 1
        }
        return min(size, ceiling)
    }

    /// Les `count` premières tailles.
    public static func sizes(first: Int, maximum: Int, count: Int) -> [Int] {
        (0 ..< max(0, count)).map { size(at: $0, first: first, maximum: maximum) }
    }

    /// Nombre de lots nécessaires pour `total` photos.
    public static func batchCount(total: Int, first: Int, maximum: Int) -> Int {
        var remaining = max(0, total)
        var index = 0
        while remaining > 0 {
            remaining -= size(at: index, first: first, maximum: maximum)
            index += 1
        }
        return index
    }
}
