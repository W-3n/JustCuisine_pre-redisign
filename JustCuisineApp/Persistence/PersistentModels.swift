import Foundation
import SwiftData
import JustCuisineKit

// MARK: - Modèles de persistance SwiftData
//
// Choix d'architecture (Étape 6 §3) : on NE fait PAS dépendre le domaine de
// SwiftData. Chaque agrégat métier (struct pur, Codable) est stocké dans un
// @Model qui porte quelques champs interrogeables + un payload Codable.
// Le mapping @Model <-> struct est un simple encode/decode : la logique métier
// n'est jamais dupliquée.

@Model
final class StoredIngredient {
    @Attribute(.unique) var id: UUID
    var name: String
    var payload: Data

    init(id: UUID, name: String, payload: Data) {
        self.id = id
        self.name = name
        self.payload = payload
    }

    convenience init(_ ingredient: Ingredient) {
        self.init(id: ingredient.id, name: ingredient.name, payload: AppJSON.encode(ingredient))
    }

    func update(from ingredient: Ingredient) {
        name = ingredient.name
        payload = AppJSON.encode(ingredient)
    }

    var domain: Ingredient? { AppJSON.decode(Ingredient.self, from: payload) }
}

@Model
final class StoredRecipe {
    @Attribute(.unique) var id: UUID
    var name: String
    var isFavorite: Bool
    var isArchived: Bool
    var payload: Data

    init(id: UUID, name: String, isFavorite: Bool, isArchived: Bool, payload: Data) {
        self.id = id
        self.name = name
        self.isFavorite = isFavorite
        self.isArchived = isArchived
        self.payload = payload
    }

    convenience init(_ recipe: Recipe) {
        self.init(id: recipe.id, name: recipe.name, isFavorite: recipe.isFavorite,
                  isArchived: recipe.isArchived, payload: AppJSON.encode(recipe))
    }

    func update(from recipe: Recipe) {
        name = recipe.name
        isFavorite = recipe.isFavorite
        isArchived = recipe.isArchived
        payload = AppJSON.encode(recipe)
    }

    var domain: Recipe? { AppJSON.decode(Recipe.self, from: payload) }
}

@Model
final class StoredPlan {
    @Attribute(.unique) var id: UUID
    var generatedAt: Date
    var payload: Data

    init(id: UUID, generatedAt: Date, payload: Data) {
        self.id = id
        self.generatedAt = generatedAt
        self.payload = payload
    }

    convenience init(_ plan: WeeklyPlan) {
        self.init(id: plan.id, generatedAt: plan.generatedAt, payload: AppJSON.encode(plan))
    }

    var domain: WeeklyPlan? { AppJSON.decode(WeeklyPlan.self, from: payload) }
}

/// Réglages « singleton » : template, préférences, équipement, garde-manger.
@Model
final class StoredSettings {
    @Attribute(.unique) var slot: String   // toujours "main"
    var templateData: Data
    var preferencesData: Data
    var equipmentData: Data
    var pantryData: Data?
    /// Début de la dernière semaine pour laquelle le report d'inventaire
    /// (`PantryRoller`) a été effectué — évite de reporter deux fois la même
    /// semaine. `nil` = jamais encore reporté.
    var lastRolledWeekStart: Date?

    init(templateData: Data, preferencesData: Data, equipmentData: Data, pantryData: Data?,
         lastRolledWeekStart: Date? = nil) {
        self.slot = "main"
        self.templateData = templateData
        self.preferencesData = preferencesData
        self.equipmentData = equipmentData
        self.pantryData = pantryData
        self.lastRolledWeekStart = lastRolledWeekStart
    }

    var template: WeeklyTemplate? { AppJSON.decode(WeeklyTemplate.self, from: templateData) }
    var preferences: UserPreferences? { AppJSON.decode(UserPreferences.self, from: preferencesData) }
    var equipment: EquipmentProfile? { AppJSON.decode(EquipmentProfile.self, from: equipmentData) }
    var pantry: Pantry? { pantryData.flatMap { AppJSON.decode(Pantry.self, from: $0) } }

    func apply(template: WeeklyTemplate, preferences: UserPreferences, equipment: EquipmentProfile, pantry: Pantry?,
               lastRolledWeekStart: Date? = nil) {
        templateData = AppJSON.encode(template)
        preferencesData = AppJSON.encode(preferences)
        equipmentData = AppJSON.encode(equipment)
        pantryData = pantry.map { AppJSON.encode($0) }
        if let lastRolledWeekStart { self.lastRolledWeekStart = lastRolledWeekStart }
    }
}

/// Schéma complet exposé au ModelContainer.
enum PersistenceSchema {
    static let models: [any PersistentModel.Type] = [
        StoredIngredient.self, StoredRecipe.self, StoredPlan.self, StoredSettings.self,
    ]
}
