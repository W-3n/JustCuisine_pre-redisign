import Foundation

// MARK: - Scorer (miroir de scoring.py)

/// Contexte de génération (état glissant partagé pendant le remplissage).
public final class GenerationContext {
    /// Ingrédients « disponibles » du point de vue du scoring : ceux déjà engagés
    /// par les plats retenus PLUS ceux présents dans l'inventaire (garde-manger)
    /// au démarrage. Le chaînage, l'anti-gaspillage et la pénalité budget en
    /// tiennent compte : privilégier ce qu'on a déjà réduit courses et gaspillage.
    public var usedIngredients: Set<UUID> = []
    public var recentRecipes: [UUID] = []      // fenêtre glissante
    public var lastRecipe: UUID?
    let window: Int

    /// - Parameter availableIngredients: inventaire initial (ids d'ingrédients du
    ///   garde-manger). Amorce `usedIngredients` pour orienter la sélection vers
    ///   les recettes réutilisant ce que l'utilisateur possède déjà.
    public init(window: Int = 3, availableIngredients: Set<UUID> = []) {
        self.window = window
        self.usedIngredients = availableIngredients
    }

    func register(recipe: Recipe, variant: RecipeVariant) {
        lastRecipe = recipe.id
        recentRecipes.append(recipe.id)
        if recentRecipes.count > window { recentRecipes.removeFirst() }
        for ri in variant.ingredients { usedIngredients.insert(ri.ingredientID) }
    }
}

/// Score composite multi-objectifs. Point UNIQUE d'arbitrage. Chaque composante
/// de base est normalisée dans [0,1] ; l'équilibre est piloté par les poids.
///
/// Le score se décompose en deux étages :
///  1. un **score de base** (critères objectifs : chaînage, diversité,
///     anti-gaspillage, budget) qui reste le facteur PRINCIPAL de sélection ;
///  2. une **couche de personnalisation** (`adjustments`) qui vient seulement
///     *ajuster* ce score par des facteurs multiplicatifs — aujourd'hui la note
///     utilisateur (`RatingAdjustment`), demain d'autres signaux (nouveauté,
///     historique…) ajoutés sans toucher au moteur. Voir `ScoreAdjustment`.
public struct Scorer {
    private let catalog: CatalogProviding
    private let adjustments: [ScoreAdjustment]
    static let perishable: Set<IngredientCategory> = [.produce, .meatFish, .dairy]

    /// Couche de personnalisation par défaut. Point d'extension : ajouter ici un
    /// futur `ScoreAdjustment` suffit à l'activer dans toute l'app.
    public static let defaultAdjustments: [ScoreAdjustment] = [RatingAdjustment()]

    public init(catalog: CatalogProviding, adjustments: [ScoreAdjustment] = Scorer.defaultAdjustments) {
        self.catalog = catalog
        self.adjustments = adjustments
    }

    func chainingScore(_ v: RecipeVariant, used: Set<UUID>) -> Double {
        let ing = Set(v.ingredients.map { $0.ingredientID }.filter { !catalog.ingredient($0).isStaple })
        if ing.isEmpty { return 0 }
        return Double(ing.intersection(used).count) / Double(ing.count)
    }

    func diversityScore(recipeID: UUID, recent: [UUID]) -> Double {
        recent.contains(recipeID) ? 0 : 1
    }

    func wasteScore(_ v: RecipeVariant, used: Set<UUID>) -> Double {
        let per = Set(v.ingredients.map { $0.ingredientID }
            .filter { Scorer.perishable.contains(catalog.ingredient($0).category) })
        if per.isEmpty { return 0.5 }
        return Double(per.intersection(used).count) / Double(per.count)
    }

    func budgetPenalty(_ v: RecipeVariant, used: Set<UUID>, prefs: UserPreferences) -> Double {
        guard prefs.budgetEnabled else { return 0 }
        let ing = Set(v.ingredients.map { $0.ingredientID })
        if ing.isEmpty { return 0 }
        return Double(ing.subtracting(used).count) / Double(ing.count)
    }

    func favoriteBonus(_ r: Recipe) -> Double { r.isFavorite ? 0.15 : 0 }

    public func score(
        recipe: Recipe,
        variant: RecipeVariant,
        context: GenerationContext,
        weights w: GenerationWeights,
        prefs: UserPreferences
    ) -> Double {
        // 1. Score de base multi-objectifs : critère PRINCIPAL de sélection.
        //    La note utilisateur n'intervient PLUS ici (voir étage 2).
        let base = DecimalMath.double(w.chaining) * chainingScore(variant, used: context.usedIngredients)
            + DecimalMath.double(w.diversity) * diversityScore(recipeID: recipe.id, recent: context.recentRecipes)
            + DecimalMath.double(w.waste) * wasteScore(variant, used: context.usedIngredients)
            - DecimalMath.double(w.budget) * budgetPenalty(variant, used: context.usedIngredients, prefs: prefs)
            + favoriteBonus(recipe)
        let baseScore = max(base, 0.0001)

        // 2. Couche de personnalisation : n'AJUSTE que le score de base par un
        //    produit de facteurs centrés sur 1.0 (note utilisateur, etc.).
        let personalization = adjustments.reduce(1.0) { acc, adjustment in
            acc * adjustment.factor(recipe: recipe, variant: variant, context: context, weights: w, prefs: prefs)
        }
        return max(baseScore * personalization, 0.0001)
    }
}
