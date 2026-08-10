import Foundation

// MARK: - DTO du catalogue par défaut (DefaultCatalog.fr.json)
//
// Chaque ingrédient est identifié par NOM (sans UUID stables) ; les UUIDs
// sont assignés dynamiquement au chargement, exactement comme avant.
// Les recettes réutilisent RecipeImportDTO.DTOIngredient et DTOStep pour
// rester cohérentes avec le format d'import unique.
// WeeklyTemplate, UserPreferences et EquipmentProfile sont inclus tels quels
// (déjà Codable) sans couche intermédiaire.

/// Enveloppe racine du fichier DefaultCatalog.fr.json.
public struct DefaultCatalogDTO: Codable, Sendable {
    public var ingredients: [DefaultIngredientDTO]
    public var recipes: [DefaultRecipeEntryDTO]
    public var template: WeeklyTemplate
    public var preferences: UserPreferences
    public var equipment: EquipmentProfile
    /// Ancre de semaine au format ISO-8601 : "yyyy-MM-dd".
    public var weekAnchorISO: String
}

/// Ingrédient sans UUID — assigné dynamiquement à la résolution.
public struct DefaultIngredientDTO: Codable, Sendable {
    public var name: String
    /// Valeur brute de `IngredientCategory` (ex. "dairy", "produce"…).
    public var category: String
    /// Symbole d'unité : "g", "ml", "piece", "kg", "l", "tbsp", "tsp".
    public var defaultUnit: String
    public var isStaple: Bool?
    /// Prix par unité par défaut, en chaîne décimale ("0.016") pour éviter
    /// toute perte de précision lors du round-trip JSON ↔ Decimal.
    public var unitPrice: String?
    /// Emoji représentant l'ingrédient (ex. "🧈").
    public var icon: String?
    public var packaging: DefaultPackagingDTO?
}

public struct DefaultPackagingDTO: Codable, Sendable {
    public var amount: Double
    public var unit: String
    public var pricePerPack: String?
    public var label: String?
}

/// Recette (une ou plusieurs variantes) dans le catalogue par défaut.
public struct DefaultRecipeEntryDTO: Codable, Sendable {
    public var name: String
    public var tags: [String]?
    public var isFavorite: Bool?
    /// Label de la variante par défaut ; nil → première variante du tableau.
    public var defaultVariantLabel: String?
    public var variants: [DefaultVariantDTO]
}

/// Variante d'une recette du catalogue par défaut.
public struct DefaultVariantDTO: Codable, Sendable {
    public var label: String
    public var servings: Int?
    public var activeMinutes: Int
    public var totalMinutes: Int
    public var shelfLifeDays: Int?
    public var rating: Int?
    /// Réutilise le type existant : ingrédient référencé par nom + quantité.
    public var ingredients: [RecipeImportDTO.DTOIngredient]
    /// Réutilise le type existant : étape simple (chaîne) ou objet pédagogique.
    public var steps: [RecipeImportDTO.DTOStep]?
    public var constraints: DefaultConstraintsDTO?
}

/// Contraintes d'une variante dans le catalogue par défaut.
public struct DefaultConstraintsDTO: Codable, Sendable {
    /// Valeurs brutes de `CookingAppliance` (ex. ["oven", "stovetop"]).
    public var requiredEquipment: [String]?
    public var canBeEatenCold: Bool?
    public var isTransportable: Bool?
    public var requiresRefrigeration: Bool?
}
