import Foundation

// MARK: - RecipeMatcher (module métier, pur)

/// Un ingrédient manquant pour réaliser une recette (quantité à acheter).
public struct MissingIngredient: Sendable, Equatable {
    public let ingredientID: UUID
    public let quantity: Quantity

    public init(ingredientID: UUID, quantity: Quantity) {
        self.ingredientID = ingredientID
        self.quantity = quantity
    }
}

/// Résultat : une recette réalisable (au moins en partie) avec les ingrédients dispo.
public struct RecipeMatch: Sendable, Equatable {
    public let recipeID: UUID
    public let variantID: UUID
    public let coverage: Double        // 0…1 (fraction d'ingrédients non-staple couverts)
    public let availableCount: Int
    public let neededCount: Int
    public let missing: [MissingIngredient]

    public init(recipeID: UUID, variantID: UUID, coverage: Double,
                availableCount: Int, neededCount: Int, missing: [MissingIngredient]) {
        self.recipeID = recipeID
        self.variantID = variantID
        self.coverage = coverage
        self.availableCount = availableCount
        self.neededCount = neededCount
        self.missing = missing
    }
}

/// Propose des recettes existantes réalisables à partir d'un inventaire d'ingrédients.
/// Les ingrédients de base (sel, beurre…) sont supposés disponibles et ne comptent pas.
public struct RecipeMatcher {
    private let catalog: CatalogProviding
    private let converter: UnitConverter

    public init(catalog: CatalogProviding, converter: UnitConverter) {
        self.catalog = catalog
        self.converter = converter
    }

    /// `available` : quantité disponible par ingrédient. Retour trié par couverture décroissante.
    public func matches(available: [UUID: Quantity], threshold: Double) -> [RecipeMatch] {
        var results: [RecipeMatch] = []

        for recipe in catalog.activeRecipes() {
            let variant = recipe.activeVariant

            // Besoins = ingrédients NON facultatifs et NON staple, agrégés par id.
            var needed: [UUID: Quantity] = [:]
            for ri in variant.ingredients where !ri.optional {
                let ing = catalog.ingredient(ri.ingredientID)
                if ing.isStaple { continue }
                if let existing = needed[ri.ingredientID] {
                    needed[ri.ingredientID] = (try? converter.add(existing, ri.quantity, densityGPerML: ing.densityGPerML)) ?? existing
                } else {
                    needed[ri.ingredientID] = ri.quantity
                }
            }
            guard !needed.isEmpty else { continue }

            var have = 0
            var missing: [MissingIngredient] = []
            for (id, need) in needed {
                let ing = catalog.ingredient(id)
                let availConverted = available[id].flatMap { try? converter.convert($0, to: need.unit, densityGPerML: ing.densityGPerML) }
                if let a = availConverted, a.value >= need.value {
                    have += 1
                } else {
                    let short = Quantity(max(0, need.value - (availConverted?.value ?? 0)), need.unit)
                    missing.append(MissingIngredient(ingredientID: id, quantity: short))
                }
            }

            let total = needed.count
            let coverage = Double(have) / Double(total)
            if coverage >= threshold {
                results.append(RecipeMatch(
                    recipeID: recipe.id, variantID: variant.id, coverage: coverage,
                    availableCount: have, neededCount: total,
                    missing: missing.sorted { $0.ingredientID.uuidString < $1.ingredientID.uuidString }))
            }
        }

        // Tri stable : couverture décroissante puis nom de recette.
        return results.sorted {
            if $0.coverage != $1.coverage { return $0.coverage > $1.coverage }
            return catalog.recipe($0.recipeID).name < catalog.recipe($1.recipeID).name
        }
    }
}
