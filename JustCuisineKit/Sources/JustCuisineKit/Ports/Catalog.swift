import Foundation

// MARK: - Port Catalog + adapter in-memory (miroir de InMemoryCatalog)

/// Contrat d'accès au référentiel recettes + ingrédients (résolution par id).
public protocol CatalogProviding {
    var allIngredients: [Ingredient] { get }
    var allRecipes: [Recipe] { get }
    func ingredient(_ id: UUID) -> Ingredient
    func recipe(_ id: UUID) -> Recipe
    func variant(_ id: UUID) -> RecipeVariant
    func recipeID(ofVariant variantID: UUID) -> UUID
    func activeRecipes() -> [Recipe]
}

public struct InMemoryCatalog: CatalogProviding {
    public let allIngredients: [Ingredient]
    public let allRecipes: [Recipe]
    private let ingredientsByID: [UUID: Ingredient]
    private let recipesByID: [UUID: Recipe]
    private let variantsByID: [UUID: RecipeVariant]
    private let recipeIDByVariant: [UUID: UUID]

    public init(ingredients: [Ingredient], recipes: [Recipe]) {
        self.allIngredients = ingredients
        self.allRecipes = recipes
        var ib = [UUID: Ingredient]()
        for i in ingredients { ib[i.id] = i }
        var rb = [UUID: Recipe]()
        var vb = [UUID: RecipeVariant]()
        var rv = [UUID: UUID]()
        for r in recipes {
            rb[r.id] = r
            for v in r.variants {
                vb[v.id] = v
                rv[v.id] = r.id
            }
        }
        self.ingredientsByID = ib
        self.recipesByID = rb
        self.variantsByID = vb
        self.recipeIDByVariant = rv
    }

    public func ingredient(_ id: UUID) -> Ingredient {
        guard let i = ingredientsByID[id] else { preconditionFailure("Ingrédient inconnu: \(id)") }
        return i
    }

    public func recipe(_ id: UUID) -> Recipe {
        guard let r = recipesByID[id] else { preconditionFailure("Recette inconnue: \(id)") }
        return r
    }

    public func variant(_ id: UUID) -> RecipeVariant {
        guard let v = variantsByID[id] else { preconditionFailure("Variante inconnue: \(id)") }
        return v
    }

    public func recipeID(ofVariant variantID: UUID) -> UUID {
        guard let r = recipeIDByVariant[variantID] else { preconditionFailure("Variante inconnue: \(variantID)") }
        return r
    }

    public func activeRecipes() -> [Recipe] {
        allRecipes.filter { !$0.isArchived }
    }
}
