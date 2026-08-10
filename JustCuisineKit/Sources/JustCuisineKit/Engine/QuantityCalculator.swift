import Foundation

// MARK: - QuantityCalculator (miroir de quantities.py)

/// Agrège les besoins d'ingrédients : facteur d'échelle = totalServings /
/// servingsBase (gère personnes ET batch cooking). Agrégation via UnitConverter.
public struct QuantityCalculator {
    private let catalog: CatalogProviding
    private let converter: UnitConverter

    public init(catalog: CatalogProviding, converter: UnitConverter) {
        self.catalog = catalog
        self.converter = converter
    }

    public func computeNeeds(_ plan: WeeklyPlan) throws -> [IngredientNeed] {
        var needs: [UUID: Quantity] = [:]
        var contrib: [UUID: Set<UUID>] = [:]
        var order: [UUID] = []

        for b in plan.batches {
            let v = catalog.variant(b.variantID)
            let scale = Decimal(b.totalServings) / Decimal(v.servingsBase)
            for ri in v.ingredients {
                let ing = catalog.ingredient(ri.ingredientID)
                var q = ri.quantity.scaled(by: scale)
                q = try converter.convert(q, to: ing.defaultUnit, densityGPerML: ing.densityGPerML)
                if let existing = needs[ri.ingredientID] {
                    needs[ri.ingredientID] = try converter.add(existing, q, densityGPerML: ing.densityGPerML)
                } else {
                    needs[ri.ingredientID] = q
                    order.append(ri.ingredientID)
                }
                contrib[ri.ingredientID, default: []].insert(b.id)
            }
        }

        return order.map {
            IngredientNeed(ingredientID: $0, totalNeeded: needs[$0]!, contributingBatchIDs: Array(contrib[$0]!))
        }
    }
}
