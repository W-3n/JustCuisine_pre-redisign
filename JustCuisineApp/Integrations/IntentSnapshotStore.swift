import Foundation
import JustCuisineKit

/// Instantané léger du dernier plan + du référentiel, écrit par l'app et lu par
/// les App Intents. Évite d'accéder à SwiftData depuis un contexte d'Intent :
/// les intents restent de fines coquilles qui lisent des données déjà calculées.
struct IntentSnapshot: Codable {
    struct ShoppingLine: Codable {
        let name: String
        let quantity: String
        let category: String
        /// Emoji de l'ingrédient, s'il en possède un : ajouté en tête du titre du
        /// rappel pour repérer visuellement le produit dans l'app Rappels.
        var iconEmoji: String?

        init(name: String, quantity: String, category: String, iconEmoji: String? = nil) {
            self.name = name
            self.quantity = quantity
            self.category = category
            self.iconEmoji = iconEmoji
        }
    }
    struct Meal: Codable {
        let date: Date
        let mealLabel: String
        let recipe: String
        let location: String
        let isLeftover: Bool
    }
    struct InventoryLine: Codable {
        let name: String
        let quantity: String
        let price: String?          // prix indicatif (référence), déjà formaté
    }
    struct RecipeLine: Codable {
        let name: String
        let tags: [String]
        let rating: Int?
        let isFavorite: Bool
        let isArchived: Bool
        let isBuiltIn: Bool
        let servings: Int
        let activeMinutes: Int
        let totalMinutes: Int
    }
    struct SettingsLine: Codable {
        let persons: Int
        let budgetEnabled: Bool
        let budgetLimit: String?
        let packagingEnabled: Bool
        let antiRedundancy: Bool
    }
    struct EquipmentLine: Codable {
        let homeCooking: [String]
        let awayStorage: String
        let awayReheat: [String]
    }

    let generatedAt: Date
    let shoppingLines: [ShoppingLine]
    let leftoverLines: [String]
    let promptText: String
    let meals: [Meal]
    // Enrichissements pour les intents de consultation
    let inventory: [InventoryLine]
    let recipes: [RecipeLine]
    let settings: SettingsLine
    let equipment: EquipmentLine
    let leftoverDay: String?
    let budgetTotal: String?
}

enum IntentSnapshotStore {
    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("JustCuisine", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("intent_snapshot.json")
    }

    static func write(
        result: WeeklyPlanResult,
        equipment: EquipmentProfile,
        catalog: CatalogProviding,
        preferences: UserPreferences,
        pantry: Pantry,
        recipes: [Recipe],
        ingredients: [Ingredient]
    ) {
        func emoji(for id: UUID) -> String? {
            guard let icon = ingredients.first(where: { $0.id == id })?.icon,
                  case .emoji(let e) = icon else { return nil }
            return e
        }
        let shopping = result.shoppingList.items.map {
            IntentSnapshot.ShoppingLine(name: $0.name, quantity: $0.toBuy.display,
                                        category: $0.category.displayName, iconEmoji: emoji(for: $0.ingredientID))
        }
        let leftovers = result.leftovers.portions.map {
            "\($0.servingsRemaining)× \(catalog.recipe($0.recipeID).name)"
        }
        let prompt = RestesPromptGenerator(catalog: catalog)
            .build(RestesPromptRequest(leftovers: result.leftovers, equipment: equipment)).text

        let df = DateFormatter()
        df.dateStyle = .full
        df.locale = Locale.autoupdatingCurrent

        let meals: [IntentSnapshot.Meal] = result.plan.timeline.mealSlots
            .sorted { ($0.date, $0.meal.order) < ($1.date, $1.meal.order) }
            .map { slot in
                let recipeName: String
                if let a = result.plan.assignment(for: slot.id) {
                    switch a.fulfillment {
                    case .cooked(let f):
                        recipeName = result.plan.batch(f.batchID).map { catalog.recipe($0.recipeID).name } ?? "—"
                    case .leftovers:
                        recipeName = "Restes"
                    }
                } else {
                    recipeName = "—"
                }
                return IntentSnapshot.Meal(
                    date: slot.date,
                    mealLabel: "\(slot.meal.displayName)",
                    recipe: recipeName,
                    location: slot.location.displayName,
                    isLeftover: slot.isLeftoverSlot)
            }

        // Inventaire (frigo / placard) avec prix indicatif de référence.
        let nameByID = Dictionary(ingredients.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let inventory: [IntentSnapshot.InventoryLine] = pantry.stock
            .compactMap { stock -> IntentSnapshot.InventoryLine? in
                guard let ing = nameByID[stock.ingredientID] else { return nil }
                return IntentSnapshot.InventoryLine(
                    name: ing.name, quantity: stock.quantity.display,
                    price: Self.referencePrice(for: ing))
            }
            .sorted { $0.name < $1.name }

        let recipeLines: [IntentSnapshot.RecipeLine] = recipes
            .sorted { $0.name < $1.name }
            .map { r in
                let v = r.activeVariant
                return IntentSnapshot.RecipeLine(
                    name: r.name, tags: r.tags.sorted(), rating: v.rating,
                    isFavorite: r.isFavorite, isArchived: r.isArchived, isBuiltIn: r.isBuiltIn,
                    servings: v.servingsBase, activeMinutes: v.effectiveActivePrep.minutes,
                    totalMinutes: v.totalTime.minutes)
            }

        let settings = IntentSnapshot.SettingsLine(
            persons: preferences.defaultPersons,
            budgetEnabled: preferences.budgetEnabled,
            budgetLimit: preferences.budgetLimit?.display,
            packagingEnabled: preferences.packagingEnabled,
            antiRedundancy: preferences.antiRedundancy)

        let equip = IntentSnapshot.EquipmentLine(
            homeCooking: equipment.homeCooking.map { $0.displayName }.sorted(),
            // `promptDescription` et non `displayName` : ce texte est LU À VOIX
            // HAUTE par Siri. Le libellé court de l'interface (« Une demi-journée »)
            // n'a de sens que sous son en-tête ; la formulation complète, elle,
            // se comprend seule.
            awayStorage: equipment.awayStorage.promptDescription,
            awayReheat: equipment.awayReheat.map { $0.displayName }.sorted())

        let leftoverDay = result.plan.timeline.mealSlots
            .first(where: { $0.isLeftoverSlot })
            .map { df.string(from: $0.date) }

        let snapshot = IntentSnapshot(
            generatedAt: result.plan.generatedAt, shoppingLines: shopping,
            leftoverLines: leftovers, promptText: prompt, meals: meals,
            inventory: inventory, recipes: recipeLines, settings: settings,
            equipment: equip, leftoverDay: leftoverDay,
            budgetTotal: result.budget?.total.display)
        try? AppJSON.prettyEncoder.encode(snapshot).write(to: fileURL, options: .atomic)
    }

    /// Prix par unité de référence (€/kg, €/L, €/pièce) formaté, ou nil.
    private static func referencePrice(for ing: Ingredient) -> String? {
        guard let up = ing.unitPrice else { return nil }
        let factor: Decimal = (ing.defaultUnit.symbol == "g" || ing.defaultUnit.symbol == "ml") ? 1000 : 1
        let label: String
        switch ing.defaultUnit.symbol {
        case "g", "kg": label = "kg"
        case "ml", "l": label = "L"
        case "piece": label = "pièce"
        default: label = ing.defaultUnit.symbol
        }
        let value = up.amount * factor
        return "\(Money(value).display) / \(label)"
    }

    static func read() -> IntentSnapshot? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return AppJSON.decode(IntentSnapshot.self, from: data)
    }
}
