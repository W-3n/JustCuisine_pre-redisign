import Foundation

// MARK: - Module Restes : prompt LLM externe (miroir de domain.py §10)

public struct RestesPromptRequest: Sendable, Equatable {
    public let leftovers: LeftoverInventory
    public let equipment: EquipmentProfile
    public let maxActiveTime: TimeSpan?
    public let maxMentalLoad: String?

    public init(
        leftovers: LeftoverInventory,
        equipment: EquipmentProfile,
        maxActiveTime: TimeSpan? = nil,
        maxMentalLoad: String? = nil
    ) {
        self.leftovers = leftovers
        self.equipment = equipment
        self.maxActiveTime = maxActiveTime
        self.maxMentalLoad = maxMentalLoad
    }
}

public struct RestesPrompt: Sendable, Equatable {
    public let text: String

    public init(text: String) {
        self.text = text
    }
}
