import Foundation

// MARK: - EquipmentFilter (miroir de equipment.py)

/// Couple (recette, variante active) éligible pour un créneau.
public struct EligiblePick: Sendable {
    public let recipe: Recipe
    public let variant: RecipeVariant
}

/// Éligibilité PERMISSIVE / opt-out (A7) : on n'exclut que sur incompatibilité
/// EXPLICITE. Gère matériel, repas froids et repas transportables en un lieu.
public struct EquipmentFilter {
    public init() {}

    public func isEligible(_ variant: RecipeVariant, slot: MealSlot, equipment: EquipmentProfile) -> Bool {
        let c = variant.constraints

        // (a) Équipement de cuisine requis (maison)
        if !c.requiredEquipment.isEmpty && !c.requiredEquipment.isSubset(of: equipment.homeCooking) {
            return false
        }

        // (b) Contraintes du lieu de repas : seulement si AWAY
        if slot.location == .away {
            // Un plat à conserver au frais n'est écarté que si le repas passe la
            // journée entière à température ambiante ; un trajet du matin dans un
            // sac (`.shortTrip`) reste acceptable — voir `StorageOption`.
            if c.requiresRefrigeration == true && !equipment.awayStorage.allowsRefrigeratedDishes {
                return false
            }
            if equipment.awayReheat.isEmpty {           // aucun réchauffage -> repas froids
                if c.requiresReheating == true { return false }
                if c.canBeEatenCold == false { return false }
                // nil (inconnu) => permissif (A7)
            }
            if c.isTransportable == false { return false }  // repas transportables
        }

        return true
    }

    /// dict[slot_id -> [EligiblePick]] (les créneaux de restes sont exclus).
    /// `menuFilter` applique le filtre configurable de l'utilisateur (tags
    /// inclus/exclus, note minimale, temps, origine…) à l'ensemble du pool de
    /// candidats — SEULE source d'exclusion par tag : c'est aussi ce mécanisme
    /// qui retire les recettes de petit-déjeuner des repas midi/soir (le tag
    /// petit-déj est ajouté à `excludeTags` par `UserPreferences.allowBreakfastRecipesAnywhere`).
    public func eligibleBySlot(
        catalog: CatalogProviding,
        timeline: Timeline,
        equipment: EquipmentProfile,
        menuFilter: RecipeFilterSet? = nil
    ) -> [UUID: [EligiblePick]] {
        var result: [UUID: [EligiblePick]] = [:]
        let recipes = catalog.activeRecipes().filter { recipe in
            guard let menuFilter, !menuFilter.isEmpty else { return true }
            return menuFilter.matches(recipe)
        }
        for slot in timeline.mealSlots where !slot.isLeftoverSlot {
            var pool: [EligiblePick] = []
            for r in recipes {
                let v = r.activeVariant
                if isEligible(v, slot: slot, equipment: equipment) {
                    pool.append(EligiblePick(recipe: r, variant: v))
                }
            }
            result[slot.id] = pool
        }
        return result
    }
}
