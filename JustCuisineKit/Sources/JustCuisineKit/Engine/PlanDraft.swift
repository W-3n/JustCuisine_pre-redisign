import Foundation

// MARK: - Représentation de CONSTRUCTION du plan (miroir de draft.py)

/// Batch mutable pendant la génération (référence). Le plan final est immuable.
final class DraftBatch {
    let id: UUID
    let prepMomentID: UUID
    let recipeID: UUID
    let variant: RecipeVariant
    var totalServings: Int
    let cookedDate: Date
    let expiryDate: Date
    var slotIDs: [UUID]

    init(
        id: UUID = UUID(),
        prepMomentID: UUID,
        recipeID: UUID,
        variant: RecipeVariant,
        totalServings: Int,
        cookedDate: Date,
        expiryDate: Date,
        slotIDs: [UUID]
    ) {
        self.id = id
        self.prepMomentID = prepMomentID
        self.recipeID = recipeID
        self.variant = variant
        self.totalServings = totalServings
        self.cookedDate = cookedDate
        self.expiryDate = expiryDate
        self.slotIDs = slotIDs
    }
}

/// Brouillon mutable, finalisé en WeeklyPlan immuable par le coordinateur.
final class PlanDraft {
    let timeline: Timeline
    let seed: UInt64
    var batches: [DraftBatch] = []
    var assignments: [MealAssignment] = []
    var warnings: [String] = []

    init(timeline: Timeline, seed: UInt64) {
        self.timeline = timeline
        self.seed = seed
    }

    func finalize(generatedAt: Date) -> WeeklyPlan {
        let frozen = batches.map {
            CookedBatch(
                id: $0.id, prepMomentID: $0.prepMomentID, recipeID: $0.recipeID,
                variantID: $0.variant.id, totalServings: $0.totalServings,
                cookedDate: $0.cookedDate, expiryDate: $0.expiryDate)
        }
        return WeeklyPlan(
            timeline: timeline, batches: frozen, assignments: assignments,
            generatedAt: generatedAt, seed: seed, warnings: warnings)
    }
}
