import Foundation

/// Budget **partagé** des pleines résolutions des deux volets (slice 010, `data-model.md`, section 3).
///
/// Il compte des **pixels pondérés** (16 bits = ×2) d'images pleine résolution **vivantes ou en cours de
/// décodage**, et rien d'autre. **Ce n'est pas une garantie de mémoire réelle** : il ne voit ni les tampons
/// temporaires d'ImageIO (la crête d'un décodage vaut environ trois fois l'image décodée), ni les images ajustées,
/// ni les décodages annulés qui s'achèvent en arrière-plan sans qu'on puisse les interrompre. Ces coûts sont bornés
/// par d'autres moyens (un seul décodage de pleine résolution, deux décodages ajustés au plus, `ViewerSharedResources`)
/// et **mesurés**, jamais supposés (`research.md`, section 3).
///
/// Chaque réservation est un **billet** : un décodage de pleine résolution en prend un au moment où il commence
/// (`pending`), le **garde jusqu'à sa fin réelle**, même annulé (ImageIO ne s'interrompt pas), puis le billet est
/// soit **rendu**, soit **conservé** (`settled`) tant que le volet garde l'image. Une nouvelle réservation d'un volet
/// **remplace** son billet conservé (un volet n'a jamais deux pleines résolutions vivantes) ; elle ne touche jamais
/// ses décodages en cours, ni ceux de l'autre volet. Jamais d'éviction silencieuse : un dépassement est **refusé**.
///
/// Classe protégée par un verrou plutôt qu'acteur : le volet rend son billet **de façon synchrone** quand il lâche
/// une image, sans dépendre de l'ordre d'exécution de tâches (un acteur pourrait servir une nouvelle réservation avant
/// la libération demandée juste avant, et refuser à tort).
public final class ViewerMemoryBudget: @unchecked Sendable {
    public struct Ticket: Hashable, Sendable {
        public let id: Int
    }

    public enum State: Equatable, Sendable { case pending, settled }

    public struct Reservation: Equatable, Sendable {
        public let ticket: Ticket
        public let owner: ViewerPane
        public let weighted: Int
        public let state: State
    }

    public enum Outcome: Equatable, Sendable {
        case granted(Ticket)
        /// `requested` : poids demandé ; `others` : poids déjà réservé par ailleurs (l'autre volet, et les décodages
        /// en cours de ce volet) ; `total` : le budget. `requested + others > total`.
        case refused(requested: Int, others: Int, total: Int)
    }

    /// Un événement du registre, pour les tests (SC-005).
    public enum Event: Equatable, Sendable {
        case reserved(Ticket, owner: ViewerPane, weighted: Int, inUse: Int)
        case refused(owner: ViewerPane, requested: Int, others: Int)
        case settled(Ticket)
        case released(Ticket, inUse: Int)
    }

    public let total: Int
    private let lock = NSLock()
    private var reservations: [Ticket: Reservation] = [:]
    private var nextID = 0
    private var events: [Event] = []
    private var peak = 0

    public init(total: Int = ViewerImageLoader.defaultPixelLimit) {
        self.total = total
    }

    /// Pixels pondérés réservés en ce moment (billets en cours et conservés).
    public var inUse: Int {
        lock.lock(); defer { lock.unlock() }
        return reservations.values.reduce(0) { $0 + $1.weighted }
    }

    /// Plus grande valeur de `inUse` observée : **ne dépasse jamais `total`**.
    public var peakInUse: Int {
        lock.lock(); defer { lock.unlock() }
        return peak
    }

    public var isEmpty: Bool {
        lock.lock(); defer { lock.unlock() }
        return reservations.isEmpty
    }

    public var current: [Reservation] {
        lock.lock(); defer { lock.unlock() }
        return reservations.values.sorted { $0.ticket.id < $1.ticket.id }
    }

    public var journal: [Event] {
        lock.lock(); defer { lock.unlock() }
        return events
    }

    /// Pré-contrôle **sans rien réserver**, avant la file d'attente : refuse déjà si les images **conservées** par
    /// l'autre volet (seules à durer) laissent trop peu de place. Les décodages en cours ne comptent pas ici : ils
    /// finiront (ou seront rendus) avant que celui-ci ne commence, puisqu'un seul décodage tourne à la fois ; le
    /// contrôle qui compte est `reserve`, au moment où le décodage commence. Ainsi un décodage annulé encore en cours
    /// ne fait pas refuser à tort une demande qui n'aura plus rien devant elle.
    public func refusal(forWeight weighted: Int, owner: ViewerPane) -> (requested: Int, others: Int, total: Int)? {
        lock.lock(); defer { lock.unlock() }
        let others = reservations.values
            .filter { $0.owner != owner && $0.state == .settled }
            .reduce(0) { $0 + $1.weighted }
        return Self.fits(weighted, others: others, total: total) ? nil : (weighted, others, total)
    }

    /// Réserve `weighted` pixels pour `owner`, **en cours** (`pending`). Remplace d'abord le billet conservé de ce
    /// volet. Refuse (sans rien changer) si le total dépasserait le budget.
    public func reserve(_ weighted: Int, owner: ViewerPane) -> Outcome {
        lock.lock(); defer { lock.unlock() }
        let kept = reservations.values.filter { !($0.owner == owner && $0.state == .settled) }
        let others = kept.reduce(0) { $0 + $1.weighted }
        guard Self.fits(weighted, others: others, total: total) else {
            record(.refused(owner: owner, requested: weighted, others: others))
            return .refused(requested: weighted, others: others, total: total)
        }
        for stale in reservations.values where stale.owner == owner && stale.state == .settled {
            remove(stale.ticket)
        }
        nextID += 1
        let ticket = Ticket(id: nextID)
        reservations[ticket] = Reservation(ticket: ticket, owner: owner, weighted: weighted, state: .pending)
        let used = reservations.values.reduce(0) { $0 + $1.weighted }
        peak = max(peak, used)
        record(.reserved(ticket, owner: owner, weighted: weighted, inUse: used))
        return .granted(ticket)
    }

    /// Le décodage a livré son image au volet : le billet est conservé tant que le volet la garde.
    public func settle(_ ticket: Ticket) {
        lock.lock(); defer { lock.unlock() }
        guard let reservation = reservations[ticket], reservation.state == .pending else { return }
        reservations[ticket] = Reservation(
            ticket: ticket, owner: reservation.owner, weighted: reservation.weighted, state: .settled
        )
        record(.settled(ticket))
    }

    /// Rend un billet (idempotent : un billet déjà rendu ou remplacé ne fait rien).
    public func release(_ ticket: Ticket?) {
        guard let ticket else { return }
        lock.lock(); defer { lock.unlock() }
        remove(ticket)
    }

    /// Rend les billets **conservés** d'un volet (il ne garde plus d'image). Les décodages en cours ne sont pas
    /// touchés : ils rendent leur billet à leur fin réelle.
    public func releaseSettled(owner: ViewerPane) {
        lock.lock(); defer { lock.unlock() }
        for reservation in reservations.values where reservation.owner == owner && reservation.state == .settled {
            remove(reservation.ticket)
        }
    }

    private func remove(_ ticket: Ticket) {
        guard reservations.removeValue(forKey: ticket) != nil else { return }
        record(.released(ticket, inUse: reservations.values.reduce(0) { $0 + $1.weighted }))
    }

    private func record(_ event: Event) {
        events.append(event)
        if events.count > 2_000 { events.removeFirst(events.count - 2_000) }
    }

    /// `weighted + others <= total`, sans débordement.
    private static func fits(_ weighted: Int, others: Int, total: Int) -> Bool {
        let (sum, overflow) = weighted.addingReportingOverflow(others)
        return !overflow && sum <= total
    }
}

/// Ce que les deux volets **partagent** (slice 010) : un seul décodage de pleine résolution à la fois, le budget de
/// pixels, et un plafond **commun** de décodages d'images ajustées simultanés.
///
/// Les images ajustées ont leur **propre file** (une pleine résolution en cours ne fait pas attendre une image
/// ajustée : mesure M3), mais cette file est **bornée globalement** : au plus `fitDecodes` décodages ajustés à la
/// fois pour les deux volets, **décodages annulés compris** (le créneau n'est rendu qu'à la fin réelle du décodage,
/// car ImageIO ne s'interrompt pas). Sans ce plafond, des remplacements rapides empilent des décodages annulés
/// encore en cours (mesure M5). Il ne contourne pas les protections de la pleine résolution : il s'y ajoute.
public final class ViewerSharedResources: @unchecked Sendable {
    public static let defaultFitDecodes = 2

    public let fullLimiter: ConcurrencyLimiter
    public let fitLimiter: ConcurrencyLimiter
    public let budget: ViewerMemoryBudget
    public let fitDecodes: Int

    public init(
        budgetTotal: Int = ViewerImageLoader.defaultPixelLimit, fullDecodes: Int = 1,
        fitDecodes: Int = ViewerSharedResources.defaultFitDecodes
    ) {
        budget = ViewerMemoryBudget(total: budgetTotal)
        fullLimiter = ConcurrencyLimiter(limit: fullDecodes)
        fitLimiter = ConcurrencyLimiter(limit: fitDecodes)
        self.fitDecodes = max(1, fitDecodes)
    }
}
