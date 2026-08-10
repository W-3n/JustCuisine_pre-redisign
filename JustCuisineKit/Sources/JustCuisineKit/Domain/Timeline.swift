import Foundation

// MARK: - Timeline concrète (miroir de domain.py §6)

public struct MealSlot: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let date: Date
    public let meal: MealType
    public let location: Location
    public let persons: Int
    public let key: SlotKey
    public let isLeftoverSlot: Bool

    public init(
        id: UUID = UUID(),
        date: Date,
        meal: MealType,
        location: Location,
        persons: Int,
        key: SlotKey,
        isLeftoverSlot: Bool = false
    ) {
        self.id = id
        self.date = date
        self.meal = meal
        self.location = location
        self.persons = persons
        self.key = key
        self.isLeftoverSlot = isLeftoverSlot
    }

    /// Clé d'ordonnancement chronologique (date puis moment du repas).
    public var order: (Date, Int) { (date, meal.order) }
}

public struct PrepMoment: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let date: Date
    public let coversSlotIDs: [UUID]

    public init(id: UUID = UUID(), date: Date, coversSlotIDs: [UUID]) {
        self.id = id
        self.date = date
        self.coversSlotIDs = coversSlotIDs
    }
}

public struct Timeline: Codable, Sendable, Equatable {
    public let weekStart: Date
    public let shoppingDate: Date
    public let mealSlots: [MealSlot]
    public let prepMoments: [PrepMoment]

    public init(weekStart: Date, shoppingDate: Date, mealSlots: [MealSlot], prepMoments: [PrepMoment]) {
        self.weekStart = weekStart
        self.shoppingDate = shoppingDate
        self.mealSlots = mealSlots
        self.prepMoments = prepMoments
    }

    public func slot(_ id: UUID) -> MealSlot? {
        mealSlots.first(where: { $0.id == id })
    }
}
