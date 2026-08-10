import Foundation

// MARK: - PantryRoller (miroir de pantry_roller.py)
//
// Comble un manque du cahier des charges (Module Restes / Jour des Restes) :
// les ingrédients restants en fin de semaine (surplus de conditionnement, cf.
// ShoppingListBuilder) ne réapparaissaient nulle part au début de la semaine
// suivante — l'inventaire de départ n'existait que si l'utilisateur le
// ressaisissait à la main dans l'onglet Inventaire. Ce module fusionne ces
// restes dans le Pantry persistant, avec une péremption dérivée de la
// catégorie de l'ingrédient (un périssable ne reste pas indéfiniment
// « disponible »), et purge ce qui est déjà périmé au moment du report.

public struct PantryRollResult: Sendable, Equatable {
    public let pantry: Pantry
    /// Restes effectivement fusionnés (pour informer l'utilisateur).
    public let addedItems: [IngredientRemainder]
    /// Entrées du garde-manger précédent retirées car périmées avant `now`.
    public let discardedExpired: [IngredientStock]
}

public struct PantryRoller {
    private let defaultPerishableShelfLifeDays: Int

    public init(defaultPerishableShelfLifeDays: Int = 5) {
        self.defaultPerishableShelfLifeDays = defaultPerishableShelfLifeDays
    }

    /// Catégories dont un reste physique se périme réellement (contrairement à
    /// l'épicerie sèche, aux épices/condiments ou au surgelé).
    private static let perishableCategories: Set<IngredientCategory> = [
        .produce, .dairy, .meatFish, .bakery,
    ]

    /// À appeler UNE FOIS au passage à une nouvelle semaine. Ne modifie rien
    /// d'autre : c'est à l'appelant de persister le `Pantry` retourné.
    public func rollForward(
        pantry: Pantry?,
        remainders: [IngredientRemainder],
        catalog: CatalogProviding,
        converter: UnitConverter,
        now: Date
    ) -> PantryRollResult {
        var stock: [UUID: IngredientStock] = [:]
        for s in (pantry?.stock ?? []) { stock[s.ingredientID] = s }

        var discarded: [IngredientStock] = []
        for (id, s) in stock {
            if let expiry = s.expiryDate, expiry < now {
                discarded.append(s)
                stock.removeValue(forKey: id)
            }
        }

        var added: [IngredientRemainder] = []
        for remainder in remainders where remainder.quantity.value > 0 {
            let ingredient = catalog.ingredient(remainder.ingredientID)
            let expiry = expiryDate(for: ingredient, from: now)

            if let existing = stock[remainder.ingredientID] {
                let combinedQuantity = (try? converter.add(
                    existing.quantity, remainder.quantity, densityGPerML: ingredient.densityGPerML))
                    ?? existing.quantity
                let combinedExpiry = soonest(existing.expiryDate, expiry)
                stock[remainder.ingredientID] = IngredientStock(
                    ingredientID: remainder.ingredientID, quantity: combinedQuantity, expiryDate: combinedExpiry)
            } else {
                stock[remainder.ingredientID] = IngredientStock(
                    ingredientID: remainder.ingredientID, quantity: remainder.quantity, expiryDate: expiry)
            }
            added.append(remainder)
        }

        return PantryRollResult(
            pantry: Pantry(stock: Array(stock.values)),
            addedItems: added,
            discardedExpired: discarded)
    }

    /// `nil` = non périssable (staples, épicerie, épices, surgelé…).
    private func expiryDate(for ingredient: Ingredient, from now: Date) -> Date? {
        guard !ingredient.isStaple, Self.perishableCategories.contains(ingredient.category) else { return nil }
        return CalendarUtil.addDays(defaultPerishableShelfLifeDays, to: now)
    }

    private func soonest(_ a: Date?, _ b: Date?) -> Date? {
        switch (a, b) {
        case (nil, nil): return nil
        case (let a?, nil): return a
        case (nil, let b?): return b
        case (let a?, let b?): return min(a, b)
        }
    }
}
