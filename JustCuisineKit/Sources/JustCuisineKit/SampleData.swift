import Foundation

// MARK: - Jeu de données fictif

/// Monde d'exemple prêt à l'emploi : sert aux tests, aux aperçus SwiftUI et à
/// l'amorçage de la base au premier lancement.
public struct SampleWorld: Sendable {
    public let ingredients: [Ingredient]
    public let recipes: [Recipe]
    public let template: WeeklyTemplate
    public let preferences: UserPreferences
    public let equipment: EquipmentProfile
    public let weekAnchor: Date

    public var catalog: InMemoryCatalog { InMemoryCatalog(ingredients: ingredients, recipes: recipes) }

    public func ingredient(named name: String) -> Ingredient {
        ingredients.first { $0.name == name }!
    }

    public func recipe(named name: String) -> Recipe {
        recipes.first { $0.name == name }!
    }
}

public enum SampleData {
    /// Nom de ressource du catalogue par défaut (fr/en) selon la langue préférée de
    /// l'utilisateur : français si sa langue préférée est le français, anglais pour
    /// toute autre langue (l'anglais sert de secours universel non-français).
    /// N'affecte QUE l'amorçage initial (premier lancement, base SwiftData vide) —
    /// voir `AppEnvironment.load()`/`seedFromSample()` : une fois des recettes/ingrédients
    /// persistés, ce catalogue n'est plus relu, donc un changement de langue ultérieur
    /// ne touche jamais aux données déjà enregistrées par l'utilisateur.
    static var catalogResourceName: String {
        AppLanguage.isFrench ? "DefaultCatalog.fr" : "DefaultCatalog.en"
    }

    /// Charge le monde d'exemple depuis DefaultCatalog.fr.json ou DefaultCatalog.en.json
    /// (bundle du package), selon la langue de l'utilisateur.
    public static func build() -> SampleWorld {
        let resourceName = catalogResourceName
        guard
            let url = Bundle.module.url(forResource: resourceName, withExtension: "json")
                ?? Bundle.module.url(forResource: "DefaultCatalog.fr", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let dto = try? JSONDecoder().decode(DefaultCatalogDTO.self, from: data)
        else {
            preconditionFailure("JustCuisineKit : impossible de charger \(resourceName).json")
        }
        return resolve(dto)
    }

    // MARK: - Résolution DTO → domaine

    private static func resolve(_ dto: DefaultCatalogDTO) -> SampleWorld {
        let ingredients = dto.ingredients.map(makeIngredient)
        let nameMap = Dictionary(ingredients.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        let recipes = dto.recipes.map { makeRecipe($0, nameMap: nameMap) }

        let isoFormatter = {
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withFullDate, .withDashSeparatorInDate]
            return f
        }()
        let anchor = isoFormatter.date(from: dto.weekAnchorISO) ?? Date()

        return SampleWorld(ingredients: ingredients, recipes: recipes,
                           template: dto.template, preferences: dto.preferences,
                           equipment: dto.equipment, weekAnchor: anchor)
    }

    private static func makeIngredient(_ dto: DefaultIngredientDTO) -> Ingredient {
        let category = IngredientCategory(rawValue: dto.category) ?? .other
        let unit = resolveUnit(dto.defaultUnit)
        let unitPrice: Money? = dto.unitPrice.flatMap { Decimal(string: $0) }.map { Money($0) }
        let icon: RecipeIcon? = dto.icon.map { .emoji($0) }
        let packaging: PackagingUnit? = dto.packaging.map { pkg in
            let size = Quantity(Decimal(pkg.amount), resolveUnit(pkg.unit))
            let price: Money? = pkg.pricePerPack.flatMap { Decimal(string: $0) }.map { Money($0) }
            return PackagingUnit(packSize: size, pricePerPack: price, label: pkg.label)
        }
        return Ingredient(name: dto.name, category: category, defaultUnit: unit,
                          isStaple: dto.isStaple ?? false, packaging: packaging,
                          unitPrice: unitPrice, icon: icon)
    }

    private static func makeRecipe(_ dto: DefaultRecipeEntryDTO,
                                   nameMap: [String: Ingredient]) -> Recipe {
        let variants = dto.variants.map { makeVariant($0, nameMap: nameMap) }
        let defaultID: UUID
        if let label = dto.defaultVariantLabel,
           let match = variants.first(where: { $0.label == label }) {
            defaultID = match.id
        } else {
            defaultID = variants[0].id
        }
        return Recipe(name: dto.name, variants: variants, defaultVariantID: defaultID,
                      isFavorite: dto.isFavorite ?? false,
                      tags: Set(dto.tags ?? []), isBuiltIn: true)
    }

    private static func makeVariant(_ dto: DefaultVariantDTO,
                                    nameMap: [String: Ingredient]) -> RecipeVariant {
        let recipeIngredients: [RecipeIngredient] = dto.ingredients.compactMap { ingDTO in
            guard let ing = nameMap[ingDTO.name] else { return nil }
            let unit = ingDTO.unit.map(resolveUnit) ?? ing.defaultUnit
            let qty = Quantity(Decimal(ingDTO.amount ?? 1), unit)
            return RecipeIngredient(ingredientID: ing.id, quantity: qty)
        }
        let steps: [RecipeStep] = dto.steps?.map { $0.domainStep } ?? []
        let constraints = makeConstraints(dto.constraints)
        return RecipeVariant(label: dto.label,
                             ingredients: recipeIngredients,
                             servingsBase: dto.servings ?? 2,
                             activePrepTime: TimeSpan(dto.activeMinutes),
                             totalTime: TimeSpan(dto.totalMinutes),
                             shelfLifeDays: dto.shelfLifeDays,
                             rating: dto.rating,
                             constraints: constraints,
                             steps: steps)
    }

    private static func makeConstraints(_ dto: DefaultConstraintsDTO?) -> RecipeConstraints {
        guard let dto else { return RecipeConstraints() }
        let equipment = Set((dto.requiredEquipment ?? []).compactMap { CookingAppliance(rawValue: $0) })
        return RecipeConstraints(requiredEquipment: equipment,
                                 requiresRefrigeration: dto.requiresRefrigeration,
                                 canBeEatenCold: dto.canBeEatenCold,
                                 isTransportable: dto.isTransportable)
    }

    private static func resolveUnit(_ symbol: String) -> Unit {
        switch symbol {
        case "g":     return Units.gram
        case "kg":    return Units.kilogram
        case "ml":    return Units.milliliter
        case "l":     return Units.liter
        case "piece": return Units.piece
        case "tbsp":  return Units.tablespoon
        case "tsp":   return Units.teaspoon
        default:      return Units.gram
        }
    }
}
