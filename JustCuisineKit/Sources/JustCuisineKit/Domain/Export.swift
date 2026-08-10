import Foundation

// MARK: - Racine d'export / import JSON (miroir de domain.py §11)

/// Intégralité de la base, versionnée pour migration d'appareil (CdC §F).
/// Les vidéos sont RÉFÉRENCÉES (MediaRef.relativePath), jamais incluses en base64.
public struct ExportBundle: Codable, Sendable, Equatable {
    public static let currentSchemaVersion = 1

    public let schemaVersion: Int
    public let exportedAt: Date
    public let ingredients: [Ingredient]
    public let recipes: [Recipe]
    public let template: WeeklyTemplate
    public let preferences: UserPreferences
    public let equipment: EquipmentProfile
    public let pantry: Pantry?
    public let plans: [WeeklyPlan]

    public init(
        schemaVersion: Int = ExportBundle.currentSchemaVersion,
        exportedAt: Date = Date(),
        ingredients: [Ingredient],
        recipes: [Recipe],
        template: WeeklyTemplate,
        preferences: UserPreferences,
        equipment: EquipmentProfile,
        pantry: Pantry?,
        plans: [WeeklyPlan]
    ) {
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.ingredients = ingredients
        self.recipes = recipes
        self.template = template
        self.preferences = preferences
        self.equipment = equipment
        self.pantry = pantry
        self.plans = plans
    }
}

/// Collection de recettes partageable (un sous-ensemble à envoyer à un autre
/// utilisateur). Inclut les ingrédients référencés pour que l'import puisse les
/// résoudre. L'import FUSIONNE (ajoute) sans écraser la base existante.
public struct RecipeCollection: Codable, Sendable, Equatable {
    public static let currentSchemaVersion = 1

    public let schemaVersion: Int
    public let exportedAt: Date
    public let title: String?
    public let recipes: [Recipe]
    public let ingredients: [Ingredient]

    public init(
        schemaVersion: Int = RecipeCollection.currentSchemaVersion,
        exportedAt: Date = Date(),
        title: String? = nil,
        recipes: [Recipe],
        ingredients: [Ingredient]
    ) {
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.title = title
        self.recipes = recipes
        self.ingredients = ingredients
    }
}
