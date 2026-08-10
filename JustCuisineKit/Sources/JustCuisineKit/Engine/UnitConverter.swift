import Foundation

// MARK: - UnitConverter (miroir de converter.py)

public struct IncompatibleUnitsError: Error, CustomStringConvertible {
    public let message: String
    public var description: String { message }
}

/// SEUL endroit où vivent les conversions d'unités (zéro duplication).
public struct UnitConverter {
    public init() {}

    public func convert(_ q: Quantity, to unit: Unit, densityGPerML: Decimal? = nil) throws -> Quantity {
        if q.unit == unit { return q }
        if q.unit.dimension == unit.dimension {
            let base = q.value * q.unit.toBaseFactor
            return Quantity(base / unit.toBaseFactor, unit)
        }
        // Conversion croisée masse <-> volume via densité (g/ml)
        let dims: Set<Dimension> = [q.unit.dimension, unit.dimension]
        if let d = densityGPerML, dims == [.mass, .volume] {
            let base = q.value * q.unit.toBaseFactor
            if q.unit.dimension == .mass {
                let baseML = base / d
                return Quantity(baseML / unit.toBaseFactor, unit)
            } else {
                let baseG = base * d
                return Quantity(baseG / unit.toBaseFactor, unit)
            }
        }
        throw IncompatibleUnitsError(
            message: "Conversion impossible \(q.unit.symbol) -> \(unit.symbol) "
                + "(dimensions \(q.unit.dimension.rawValue)/\(unit.dimension.rawValue))")
    }

    public func add(_ a: Quantity, _ b: Quantity, densityGPerML: Decimal? = nil) throws -> Quantity {
        let b2 = try convert(b, to: a.unit, densityGPerML: densityGPerML)
        return Quantity(a.value + b2.value, a.unit)
    }

    /// a − b borné à 0 (besoin net après stock garde-manger).
    public func subtractFloor0(_ a: Quantity, _ b: Quantity?, densityGPerML: Decimal? = nil) throws -> Quantity {
        guard let b = b else { return a }
        let b2 = try convert(b, to: a.unit, densityGPerML: densityGPerML)
        let v = a.value - b2.value
        return Quantity(v < 0 ? 0 : v, a.unit)
    }
}
