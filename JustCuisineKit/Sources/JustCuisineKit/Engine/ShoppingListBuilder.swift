import Foundation

// MARK: - ShoppingListBuilder (miroir de shopping.py)

/// Besoin net = besoin agrégé − stock garde-manger (opt-in A2).
/// Conditionnement (opt-in A3) : sans info -> dose brute ; sinon arrondi au pack,
/// le surplus devient un IngredientRemainder (affiché comme restant).
public struct ShoppingListBuilder {
    private let catalog: CatalogProviding
    private let converter: UnitConverter

    public init(catalog: CatalogProviding, converter: UnitConverter) {
        self.catalog = catalog
        self.converter = converter
    }

    public func build(
        needs: [IngredientNeed],
        planID: UUID,
        prefs: UserPreferences,
        pantry: Pantry?,
        now: Date = Date()
    ) throws -> (list: ShoppingList, remainders: [IngredientRemainder]) {
        var items: [ShoppingItem] = []
        var remainders: [IngredientRemainder] = []
        var usedIngredientIDs: Set<UUID> = []

        for need in needs {
            let ing = catalog.ingredient(need.ingredientID)
            usedIngredientIDs.insert(ing.id)
            // L'inventaire (garde-manger) est TOUJOURS déduit du besoin : ce qu'on a
            // déjà n'a pas à être racheté, indépendamment de l'option « budget ».
            // Une entrée périmée à `now` (péremption du garde-manger, cf.
            // PantryRoller) n'est plus déduite : il faut la racheter.
            let available = pantry?.quantity(of: ing.id, on: now)
            let remaining = try converter.subtractFloor0(need.totalNeeded, available, densityGPerML: ing.densityGPerML)

            // Ce qui reste au frigo une fois le besoin de la semaine couvert
            // (ex. 500 g déclarés dans l'inventaire, 300 g nécessaires -> 200 g
            // restent disponibles) : c'est un reste, affiché dans l'onglet Restes
            // et utilisable dans le prompt LLM. Toute modification de la quantité
            // en inventaire (page Inventaire) se répercute donc ici.
            if let available {
                let leftInPantry = try converter.subtractFloor0(available, need.totalNeeded, densityGPerML: ing.densityGPerML)
                if leftInPantry.value > 0 {
                    remainders.append(IngredientRemainder(ingredientID: ing.id, quantity: leftInPantry, isStaple: ing.isStaple))
                }
            }

            if prefs.packagingEnabled, let pack = ing.packaging {
                let packSize = pack.packSize
                let remInPack = try converter.convert(remaining, to: packSize.unit, densityGPerML: ing.densityGPerML)
                let packs = remInPack.value > 0 ? DecimalMath.ceilDiv(remInPack.value, packSize.value) : 0
                let toBuy = Quantity(packSize.value * Decimal(packs), packSize.unit)
                let surplusVal = toBuy.value - remInPack.value
                let surplus = Quantity(surplusVal, packSize.unit)
                let cost = prefs.budgetEnabled ? estimatedCost(ing: ing, toBuy: toBuy, packs: packs, packPrice: pack.pricePerPack) : nil
                items.append(ShoppingItem(
                    ingredientID: ing.id, name: ing.name, category: ing.category,
                    needed: remaining, toBuy: toBuy, packsToBuy: packs, surplus: surplus, estimatedCost: cost))
                if surplusVal > 0 {
                    remainders.append(IngredientRemainder(ingredientID: ing.id, quantity: surplus, isStaple: ing.isStaple))
                }
            } else {
                // défaut A3 : dose brute, l'utilisateur se débrouille au magasin
                let cost = prefs.budgetEnabled ? estimatedCost(ing: ing, toBuy: remaining, packs: 0, packPrice: nil) : nil
                items.append(ShoppingItem(
                    ingredientID: ing.id, name: ing.name, category: ing.category,
                    needed: remaining, toBuy: remaining, packsToBuy: nil, surplus: nil, estimatedCost: cost))
            }
        }

        // Ingrédients déclarés en inventaire mais non nécessaires cette semaine
        // (aucune recette du plan ne les utilise) : ils restent intégralement
        // disponibles, donc « en reste » eux aussi.
        if let pantry {
            for stock in pantry.stock where !usedIngredientIDs.contains(stock.ingredientID) {
                if let expiry = stock.expiryDate, expiry < now { continue }
                guard stock.quantity.value > 0 else { continue }
                let ing = catalog.ingredient(stock.ingredientID)
                remainders.append(IngredientRemainder(ingredientID: ing.id, quantity: stock.quantity, isStaple: ing.isStaple))
            }
        }

        return (ShoppingList(items: items, generatedForPlanID: planID), merged(remainders))
    }

    /// Fusionne les entrées d'un même ingrédient (ex. reste d'inventaire +
    /// surplus de conditionnement) en une seule ligne, en conservant l'ordre
    /// d'apparition.
    private func merged(_ remainders: [IngredientRemainder]) -> [IngredientRemainder] {
        var order: [UUID] = []
        var byIngredient: [UUID: IngredientRemainder] = [:]
        for r in remainders {
            if let existing = byIngredient[r.ingredientID] {
                let sum = (try? converter.add(existing.quantity, r.quantity)) ?? existing.quantity
                byIngredient[r.ingredientID] = IngredientRemainder(ingredientID: r.ingredientID, quantity: sum, isStaple: r.isStaple)
            } else {
                byIngredient[r.ingredientID] = r
                order.append(r.ingredientID)
            }
        }
        return order.compactMap { byIngredient[$0] }
    }

    /// Coût estimé d'une ligne. Priorité au prix au conditionnement (si fourni),
    /// sinon prix à l'unité par défaut de l'ingrédient, avec conversion d'unité.
    private func estimatedCost(ing: Ingredient, toBuy: Quantity, packs: Int, packPrice: Money?) -> Money? {
        if let packPrice, packs > 0 {
            return packPrice.times(packs)
        }
        guard let unitPrice = ing.unitPrice else { return nil }
        // Convertit la quantité à acheter dans l'unité par défaut (celle du prix).
        guard let converted = try? converter.convert(toBuy, to: ing.defaultUnit, densityGPerML: ing.densityGPerML),
              converted.value > 0 else { return nil }
        return Money(unitPrice.amount * converted.value, currency: unitPrice.currency)
    }
}
