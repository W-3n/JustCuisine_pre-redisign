import Foundation

// MARK: - Ports (interfaces) & adapters déterministes (miroir de ports.py)

/// Horloge injectable (déterminisme des tests : « repas du jour », péremption).
public protocol ClockProviding: Sendable {
    func today() -> Date
}

public struct SystemClock: ClockProviding {
    public init() {}
    public func today() -> Date { CalendarUtil.startOfDay(Date()) }
}

public struct FixedClock: ClockProviding {
    private let date: Date
    public init(_ date: Date) { self.date = date }
    public func today() -> Date { date }
}

/// Générateur pseudo-aléatoire SEEDABLE (SplitMix64), miroir de `SeededRandom`.
/// `SystemRandomNumberGenerator` n'étant pas seedable, on implémente le nôtre
/// pour garantir la reproductibilité (même graine ⇒ même planning).
public struct SeededGenerator: RandomNumberGenerator {
    public let seed: UInt64
    private var state: UInt64

    public init(seed: UInt64) {
        self.seed = seed
        self.state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
    }

    public mutating func next() -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Réel dans [0, 1).
    public mutating func unitDouble() -> Double {
        Double(next() >> 11) * (1.0 / 9_007_199_254_740_992.0)
    }

    /// Tirage pondéré par le score (variété entre graines).
    public mutating func weightedChoice<T>(_ items: [T], _ weights: [Double]) -> T {
        precondition(!items.isEmpty)
        let total = weights.reduce(0, +)
        if total <= 0 {
            return items[Int(next() % UInt64(items.count))]
        }
        let r = unitDouble() * total
        var upto = 0.0
        for (item, w) in zip(items, weights) {
            upto += w
            if upto >= r { return item }
        }
        return items[items.count - 1]
    }
}
