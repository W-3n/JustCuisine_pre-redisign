import Foundation

// MARK: - BudgetCalculator (miroir de budget.py) — OPT-IN A3

/// Inerte si budget désactivé. Sinon valorise la liste de courses et indique le
/// respect de la limite. Le rôle « contrainte amont » est porté par le score.
public struct BudgetCalculator {
    public init() {}

    public func compute(shoppingList: ShoppingList, prefs: UserPreferences) -> Budget? {
        guard prefs.budgetEnabled else { return nil }
        var total = Money(0, currency: prefs.currency)
        var byCategory: [IngredientCategory: Money] = [:]
        for item in shoppingList.items {
            guard let cost = item.estimatedCost else { continue }
            total = total + cost
            byCategory[item.category] = (byCategory[item.category] ?? Money(0, currency: prefs.currency)) + cost
        }
        var within: Bool? = nil
        if let limit = prefs.budgetLimit {
            within = total.amount <= limit.amount
        }
        return Budget(total: total, byCategory: byCategory, limit: prefs.budgetLimit, isWithinLimit: within)
    }
}
