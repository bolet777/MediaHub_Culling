import Foundation
import os

/// Slice 099 : instrumentation du banc de fluidité de la galerie. **Éteinte par défaut** ; la variable
/// d'environnement `MEDIAHUB_GALLERY_TRACE=1` l'allume au lancement du processus. Éteinte, un point de mesure se
/// résume à la lecture d'un booléen constant : aucun intervalle, aucun compteur, aucun verrou.
///
/// Allumée, elle émet des intervalles `OSSignposter` (catégorie « Gallery », visibles dans Instruments) et tient
/// des compteurs (nombre, temps cumulé, plus long) que le banc lit et remet à zéro entre deux passages. Elle ne
/// publie rien, ne change aucun état de l'application et ne produit aucun texte visible.
public enum GalleryTrace {
    /// Lue une fois : l'instrumentation ne s'allume ni ne s'éteint pendant l'exécution.
    public static let isEnabled: Bool = ProcessInfo.processInfo.environment["MEDIAHUB_GALLERY_TRACE"] == "1"

    static let signposter: OSSignposter = isEnabled
        ? OSSignposter(subsystem: "com.mediahub.culling", category: "Gallery")
        : .disabled

    /// Points mesurés. Les noms (valeurs brutes) sont des identifiants de mesure, pas des textes affichés.
    public enum Counter: String, CaseIterable, Sendable {
        /// `PhotoGridView.apply` : un état appliqué à la grille.
        case gridApply = "grid.apply"
        /// `PhotoGridView.reflectScrolledClipView` : un pas de défilement.
        case gridScroll = "grid.scroll"
        /// Configuration d'une cellule (`PhotoItem.configure`).
        case cellConfigure = "cell.configure"
        /// Image trouvée en mémoire à la configuration de la cellule.
        case cellMemoryHit = "cell.memoryHit"
        /// Cellule configurée sans image en mémoire.
        case cellMemoryMiss = "cell.memoryMiss"
        /// `AppModel.recomputeDisplayedPhotos`.
        case recompute = "model.recompute"
        /// `ToolbarSearchFieldWidthRelay` : une mesure de la barre d'outils.
        case toolbarRelayMeasure = "toolbar.relayMeasure"
        /// `ThumbnailLoader.load` : une demande.
        case loadRequest = "thumb.request"
        /// Demande servie par la mémoire avant la file de décodage.
        case loadMemoryHit = "thumb.memoryHit"
        /// Attente dans la file de décodage (temps entre la demande et l'entrée).
        case loadQueueWait = "thumb.queueWait"
        /// Demande annulée pendant son attente dans la file.
        case loadCancelledInQueue = "thumb.cancelledInQueue"
        /// Vignette lue dans le cache sur disque (lecture et décodage du JPEG).
        case loadDiskHit = "thumb.diskHit"
        /// Vignette produite depuis l'original (lecture et décodage de l'original).
        case loadOriginalDecode = "thumb.originalDecode"
        /// Écriture de la vignette produite dans le cache sur disque (réencodage compris).
        case loadStore = "thumb.store"
        /// Aucune image obtenue (illisible, absente, annulée après la file).
        case loadNoImage = "thumb.noImage"
        /// Réécriture de l'index de récence du cache.
        case cachePersistIndex = "cache.persistIndex"
        /// Consultation de la mémoire du cache depuis le fil principal (verrou compris).
        case cacheMainLookup = "cache.mainLookup"
    }

    /// Nombre, temps cumulé et plus long, en nanosecondes.
    public struct Stat: Sendable, Equatable {
        public var count: Int = 0
        public var totalNanoseconds: UInt64 = 0
        public var maxNanoseconds: UInt64 = 0

        public var totalMilliseconds: Double { Double(totalNanoseconds) / 1e6 }
        public var maxMilliseconds: Double { Double(maxNanoseconds) / 1e6 }
    }

    /// Un intervalle commencé ; `nil` quand l'instrumentation est éteinte.
    public struct Interval {
        let counter: Counter
        let start: UInt64
        let state: OSSignpostIntervalState
    }

    /// Commence un intervalle. Éteinte : `nil`, sans autre travail.
    @inline(__always)
    public static func begin(_ counter: Counter) -> Interval? {
        guard isEnabled else { return nil }
        return Interval(
            counter: counter, start: DispatchTime.now().uptimeNanoseconds,
            state: signposter.beginInterval(signpostName(counter))
        )
    }

    /// Termine un intervalle et l'ajoute à son compteur.
    @inline(__always)
    public static func end(_ interval: Interval?) {
        guard let interval else { return }
        signposter.endInterval(signpostName(interval.counter), interval.state)
        record(interval.counter, nanoseconds: DispatchTime.now().uptimeNanoseconds &- interval.start)
    }

    /// Ferme un intervalle sans l'ajouter à son compteur (cas qui ne relève pas de ce compteur).
    @inline(__always)
    public static func discard(_ interval: Interval?) {
        guard let interval else { return }
        signposter.endInterval(signpostName(interval.counter), interval.state)
    }

    /// Compte un évènement sans durée.
    @inline(__always)
    public static func count(_ counter: Counter) {
        guard isEnabled else { return }
        record(counter, nanoseconds: 0)
    }

    /// Ajoute une durée déjà mesurée.
    public static func record(_ counter: Counter, nanoseconds: UInt64) {
        guard isEnabled else { return }
        store.add(counter, nanoseconds: nanoseconds)
    }

    /// Compteurs depuis la dernière remise à zéro. Vide quand l'instrumentation est éteinte.
    public static func snapshot() -> [Counter: Stat] { store.snapshot() }

    public static func reset() { store.reset() }

    /// `OSSignposter` exige un nom statique.
    private static func signpostName(_ counter: Counter) -> StaticString {
        switch counter {
        case .gridApply: return "grid.apply"
        case .gridScroll: return "grid.scroll"
        case .cellConfigure: return "cell.configure"
        case .cellMemoryHit: return "cell.memoryHit"
        case .cellMemoryMiss: return "cell.memoryMiss"
        case .recompute: return "model.recompute"
        case .toolbarRelayMeasure: return "toolbar.relayMeasure"
        case .loadRequest: return "thumb.request"
        case .loadMemoryHit: return "thumb.memoryHit"
        case .loadQueueWait: return "thumb.queueWait"
        case .loadCancelledInQueue: return "thumb.cancelledInQueue"
        case .loadDiskHit: return "thumb.diskHit"
        case .loadOriginalDecode: return "thumb.originalDecode"
        case .loadStore: return "thumb.store"
        case .loadNoImage: return "thumb.noImage"
        case .cachePersistIndex: return "cache.persistIndex"
        case .cacheMainLookup: return "cache.mainLookup"
        }
    }

    // Seul état partagé de l'instrumentation : son propriétaire est `GalleryTrace`, chaque accès passe par le
    // verrou. `@unchecked Sendable` est justifié par ce verrou ; il n'est utilisé que si l'instrumentation est
    // allumée (banc de la slice 099).
    private final class Store: @unchecked Sendable {
        private let lock = NSLock()
        private var stats: [Counter: Stat] = [:]

        func add(_ counter: Counter, nanoseconds: UInt64) {
            lock.lock()
            var stat = stats[counter] ?? Stat()
            stat.count += 1
            stat.totalNanoseconds &+= nanoseconds
            stat.maxNanoseconds = max(stat.maxNanoseconds, nanoseconds)
            stats[counter] = stat
            lock.unlock()
        }

        func snapshot() -> [Counter: Stat] {
            lock.lock()
            defer { lock.unlock() }
            return stats
        }

        func reset() {
            lock.lock()
            stats.removeAll()
            lock.unlock()
        }
    }

    private static let store = Store()
}
