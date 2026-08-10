import Foundation

// MARK: - Plan généré (miroir de domain.py §7)

public struct CookedBatch: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let prepMomentID: UUID
    public let recipeID: UUID
    public let variantID: UUID
    public let totalServings: Int
    public let cookedDate: Date
    public let expiryDate: Date

    public init(
        id: UUID = UUID(),
        prepMomentID: UUID,
        recipeID: UUID,
        variantID: UUID,
        totalServings: Int,
        cookedDate: Date,
        expiryDate: Date
    ) {
        self.id = id
        self.prepMomentID = prepMomentID
        self.recipeID = recipeID
        self.variantID = variantID
        self.totalServings = totalServings
        self.cookedDate = cookedDate
        self.expiryDate = expiryDate
    }
}

public struct LeftoverDraw: Codable, Sendable, Equatable {
    public let batchID: UUID
    public let servings: Int

    public init(batchID: UUID, servings: Int) {
        self.batchID = batchID
        self.servings = servings
    }
}

public struct CookedFulfillment: Codable, Sendable, Equatable {
    public let batchID: UUID
    public let servings: Int

    public init(batchID: UUID, servings: Int) {
        self.batchID = batchID
        self.servings = servings
    }
}

public struct LeftoverFulfillment: Codable, Sendable, Equatable {
    public let draws: [LeftoverDraw]

    public init(draws: [LeftoverDraw]) {
        self.draws = draws
    }
}

/// Comment un créneau est satisfait : plat cuisiné OU restes accumulés.
public enum SlotFulfillment: Codable, Sendable, Equatable {
    case cooked(CookedFulfillment)
    case leftovers(LeftoverFulfillment)
}

public struct MealAssignment: Codable, Sendable, Equatable {
    public let mealSlotID: UUID
    public let fulfillment: SlotFulfillment

    public init(mealSlotID: UUID, fulfillment: SlotFulfillment) {
        self.mealSlotID = mealSlotID
        self.fulfillment = fulfillment
    }
}

public struct WeeklyPlan: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let timeline: Timeline
    public let batches: [CookedBatch]
    public let assignments: [MealAssignment]
    public let generatedAt: Date
    public let seed: UInt64
    public let warnings: [String]

    public init(
        id: UUID = UUID(),
        timeline: Timeline,
        batches: [CookedBatch],
        assignments: [MealAssignment],
        generatedAt: Date,
        seed: UInt64,
        warnings: [String] = []
    ) {
        self.id = id
        self.timeline = timeline
        self.batches = batches
        self.assignments = assignments
        self.generatedAt = generatedAt
        self.seed = seed
        self.warnings = warnings
    }

    public func assignment(for slotID: UUID) -> MealAssignment? {
        assignments.first(where: { $0.mealSlotID == slotID })
    }

    public func batch(_ id: UUID) -> CookedBatch? {
        batches.first(where: { $0.id == id })
    }
}
