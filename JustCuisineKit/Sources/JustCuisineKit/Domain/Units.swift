import Foundation

// MARK: - Unités & quantités (miroir de domain.py §1)

/// Dimensions physiques compatibles entre elles.
public enum Dimension: String, Codable, Sendable {
    case mass, volume, count
}

/// Unité de mesure : symbole + dimension + facteur vers l'unité de base.
/// Ajouter une unité = ajouter une valeur, pas du code.
public struct Unit: Codable, Sendable, Equatable, Hashable {
    public let symbol: String
    public let dimension: Dimension
    public let toBaseFactor: Decimal

    public init(symbol: String, dimension: Dimension, toBaseFactor: Decimal) {
        self.symbol = symbol
        self.dimension = dimension
        self.toBaseFactor = toBaseFactor
    }
}

/// Unités usuelles (base MASS = g, base VOLUME = ml, base COUNT = pièce).
public enum Units {
    public static let gram = Unit(symbol: "g", dimension: .mass, toBaseFactor: 1)
    public static let kilogram = Unit(symbol: "kg", dimension: .mass, toBaseFactor: 1000)
    public static let milliliter = Unit(symbol: "ml", dimension: .volume, toBaseFactor: 1)
    public static let liter = Unit(symbol: "l", dimension: .volume, toBaseFactor: 1000)
    public static let piece = Unit(symbol: "piece", dimension: .count, toBaseFactor: 1)
    public static let tablespoon = Unit(symbol: "tbsp", dimension: .volume, toBaseFactor: 15)
    public static let teaspoon = Unit(symbol: "tsp", dimension: .volume, toBaseFactor: 5)
}

/// Quantité typée : aucune quantité n'est un simple nombre.
public struct Quantity: Codable, Sendable, Equatable {
    public let value: Decimal
    public let unit: Unit

    public init(_ value: Decimal, _ unit: Unit) {
        self.value = value
        self.unit = unit
    }

    public func scaled(by factor: Decimal) -> Quantity {
        Quantity(value * factor, unit)
    }

    /// Affichage sans notation scientifique ni zéros superflus.
    public var display: String {
        "\(DecimalFormat.plain(value)) \(displaySymbol)"
    }

    /// Symbole affiché : les pièces s'accordent (« 1 pièce » / « 2 pièces » en français,
    /// « 1 piece » / « 2 pieces » en anglais). Le symbole interne reste « piece »
    /// (conversions inchangées).
    private var displaySymbol: String {
        if unit.dimension == .count && unit.symbol == "piece" {
            if AppLanguage.isFrench {
                return value < 2 ? "pièce" : "pièces"
            }
            return value < 2 ? "piece" : "pieces"
        }
        return unit.symbol
    }
}

/// Montant monétaire (Decimal pour éviter les erreurs d'arrondi).
public struct Money: Codable, Sendable, Equatable {
    public let amount: Decimal
    public let currency: String

    public init(_ amount: Decimal, currency: String = "EUR") {
        self.amount = amount
        self.currency = currency
    }

    public static func + (lhs: Money, rhs: Money) -> Money {
        Money(lhs.amount + rhs.amount, currency: lhs.currency)
    }

    public func times(_ n: Int) -> Money {
        Money(amount * Decimal(n), currency: currency)
    }

    public var display: String {
        var rounded = Decimal()
        var v = amount
        NSDecimalRound(&rounded, &v, 2, .plain)
        return "\(DecimalFormat.plain(rounded)) \(currency)"
    }
}

/// Durée en minutes (renommée pour éviter tout conflit avec `Swift.Duration`).
public struct TimeSpan: Codable, Sendable, Equatable {
    public let minutes: Int

    public init(_ minutes: Int) {
        self.minutes = minutes
    }

    public var display: String {
        let h = minutes / 60
        let m = minutes % 60
        return h > 0 ? "\(h) h \(String(format: "%02d", m))" : "\(m) min"
    }
}

/// Formatage décimal stable, sans exposant.
enum DecimalFormat {
    static func plain(_ d: Decimal) -> String {
        let n = NSDecimalNumber(decimal: d)
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = ""
        f.maximumFractionDigits = 4
        f.minimumFractionDigits = 0
        return f.string(from: n) ?? n.stringValue
    }
}
