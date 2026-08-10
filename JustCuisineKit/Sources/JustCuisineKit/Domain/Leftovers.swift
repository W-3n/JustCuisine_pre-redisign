import Foundation

// MARK: - Restes & garde-manger (miroir de domain.py §8)

public struct LeftoverPortion: Codable, Sendable, Equatable {
    public let sourceBatchID: UUID
    public let recipeID: UUID
    public let variantID: UUID
    public let servingsRemaining: Int
    public let availableFrom: Date
    public let expiryDate: Date

    public init(
        sourceBatchID: UUID,
        recipeID: UUID,
        variantID: UUID,
        servingsRemaining: Int,
        availableFrom: Date,
        expiryDate: Date
    ) {
        self.sourceBatchID = sourceBatchID
        self.recipeID = recipeID
        self.variantID = variantID
        self.servingsRemaining = servingsRemaining
        self.availableFrom = availableFrom
        self.expiryDate = expiryDate
    }
}

/// Surplus d'ingrédient (ex. beurre acheté en trop) — AFFICHÉ, non « à manger ».
public struct IngredientRemainder: Codable, Sendable, Equatable {
    public let ingredientID: UUID
    public let quantity: Quantity
    public let isStaple: Bool

    public init(ingredientID: UUID, quantity: Quantity, isStaple: Bool) {
        self.ingredientID = ingredientID
        self.quantity = quantity
        self.isStaple = isStaple
    }
}

public struct LeftoverInventory: Codable, Sendable, Equatable {
    public let portions: [LeftoverPortion]
    public let ingredientRemainders: [IngredientRemainder]

    public init(portions: [LeftoverPortion], ingredientRemainders: [IngredientRemainder]) {
        self.portions = portions
        self.ingredientRemainders = ingredientRemainders
    }
}

public struct IngredientStock: Codable, Sendable, Equatable {
    public let ingredientID: UUID
    public let quantity: Quantity
    /// `nil` = non périssable (épices, conserves, staples…). Sert à purger une
    /// entrée périmée lors du report d'inventaire d'une semaine à l'autre
    /// (voir `PantryRoller`).
    public let expiryDate: Date?

    public init(ingredientID: UUID, quantity: Quantity, expiryDate: Date? = nil) {
        self.ingredientID = ingredientID
        self.quantity = quantity
        self.expiryDate = expiryDate
    }

    enum CodingKeys: String, CodingKey { case ingredientID, quantity, expiryDate }

    /// Décodage tolérant : les entrées existantes (avant cette version) n'ont
    /// pas de champ `expiryDate` -> considérées non périssables.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ingredientID = try c.decode(UUID.self, forKey: .ingredientID)
        quantity = try c.decode(Quantity.self, forKey: .quantity)
        expiryDate = try c.decodeIfPresent(Date.self, forKey: .expiryDate)
    }
}

/// Inventaire persistant OPTIONNEL (opt-in A2).
public struct Pantry: Codable, Sendable, Equatable {
    public let stock: [IngredientStock]

    public init(stock: [IngredientStock] = []) {
        self.stock = stock
    }

    /// Quantité disponible d'un ingrédient. Si `on` est fourni, une entrée
    /// périmée à cette date (`expiryDate < on`) est ignorée : elle ne doit
    /// plus être déduite des courses ni proposée pour cuisiner.
    public func quantity(of ingredientID: UUID, on: Date? = nil) -> Quantity? {
        guard let entry = stock.first(where: { $0.ingredientID == ingredientID }) else { return nil }
        if let on, let expiry = entry.expiryDate, expiry < on { return nil }
        return entry.quantity
    }
}
