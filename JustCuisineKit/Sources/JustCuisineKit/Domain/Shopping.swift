import Foundation

// MARK: - Quantités, courses, budget (miroir de domain.py §9)

public struct IngredientNeed: Codable, Sendable, Equatable {
    public let ingredientID: UUID
    public let totalNeeded: Quantity
    public let contributingBatchIDs: [UUID]

    public init(ingredientID: UUID, totalNeeded: Quantity, contributingBatchIDs: [UUID]) {
        self.ingredientID = ingredientID
        self.totalNeeded = totalNeeded
        self.contributingBatchIDs = contributingBatchIDs
    }
}

public struct ShoppingItem: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID { ingredientID }
    public let ingredientID: UUID
    public let name: String
    public let category: IngredientCategory
    public let needed: Quantity
    public let toBuy: Quantity
    public let packsToBuy: Int?
    public let surplus: Quantity?
    public let estimatedCost: Money?

    public init(
        ingredientID: UUID,
        name: String,
        category: IngredientCategory,
        needed: Quantity,
        toBuy: Quantity,
        packsToBuy: Int? = nil,
        surplus: Quantity? = nil,
        estimatedCost: Money? = nil
    ) {
        self.ingredientID = ingredientID
        self.name = name
        self.category = category
        self.needed = needed
        self.toBuy = toBuy
        self.packsToBuy = packsToBuy
        self.surplus = surplus
        self.estimatedCost = estimatedCost
    }
}

public struct ShoppingList: Codable, Sendable, Equatable {
    public let items: [ShoppingItem]
    public let generatedForPlanID: UUID

    public init(items: [ShoppingItem], generatedForPlanID: UUID) {
        self.items = items
        self.generatedForPlanID = generatedForPlanID
    }

    /// Regroupement par catégorie pour l'affichage.
    public var groupedByCategory: [(category: IngredientCategory, items: [ShoppingItem])] {
        Dictionary(grouping: items, by: { $0.category })
            .map { (category: $0.key, items: $0.value.sorted { $0.name < $1.name }) }
            .sorted { $0.category.displayName < $1.category.displayName }
    }
}

public struct Budget: Codable, Sendable, Equatable {
    public let total: Money
    public let byCategory: [IngredientCategory: Money]
    public let limit: Money?
    public let isWithinLimit: Bool?

    public init(total: Money, byCategory: [IngredientCategory: Money], limit: Money?, isWithinLimit: Bool?) {
        self.total = total
        self.byCategory = byCategory
        self.limit = limit
        self.isWithinLimit = isWithinLimit
    }
}
