import Foundation

// Slice 081 : intervalle de jours de prise de vue d'un filtre. Type pur : ni base, ni fichier, ni fuseau
// (`specs/081-filtre-date/spec.md`, FR-001).

/// Deux jours de prise de vue, **bornes incluses**. `from <= to` est garanti par construction : des bornes
/// inversées sont échangées (décision Q3), une seule borne donne ce jour-là.
public struct CaptureDayRange: Hashable, Sendable {
    public let from: CaptureDay
    public let to: CaptureDay

    /// Un intervalle ; des bornes inversées sont échangées.
    public init(_ first: CaptureDay, _ second: CaptureDay) {
        from = min(first, second)
        to = max(first, second)
    }

    /// Un seul jour.
    public init(day: CaptureDay) {
        self.init(day, day)
    }

    /// Les bornes telles que saisies : une seule suffit (ce jour-là), aucune ne donne `nil`.
    public init?(from: CaptureDay?, to: CaptureDay?) {
        switch (from, to) {
        case let (from?, to?): self.init(from, to)
        case let (day?, nil), let (nil, day?): self.init(day: day)
        case (nil, nil): return nil
        }
    }

    public var isSingleDay: Bool { from == to }

    public func contains(_ day: CaptureDay) -> Bool {
        from <= day && day <= to
    }
}
