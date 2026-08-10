import Foundation
import JustCuisineKit

extension WeeklyTemplate {
    func with(
        shoppingDay: Weekday? = nil,
        granularity: Granularity? = nil,
        slots: [SlotTemplate]? = nil,
        prepMoments: [PrepTemplate]? = nil,
        leftoverSlot: SlotKey?? = nil
    ) -> WeeklyTemplate {
        WeeklyTemplate(
            shoppingDay: shoppingDay ?? self.shoppingDay,
            granularity: granularity ?? self.granularity,
            slots: slots ?? self.slots,
            prepMoments: prepMoments ?? self.prepMoments,
            leftoverSlot: leftoverSlot ?? self.leftoverSlot)
    }
}

/// Édition du calendrier depuis l'UI. Après tout changement de créneaux, on
/// régénère les moments de préparation selon une politique sûre « cuisiner le
/// jour même » (couverture garantie, péremption respectée). Le modèle supporte
/// des schémas de batch cooking plus riches via l'import JSON.
extension AppEnvironment {
    func isSlotActive(_ key: SlotKey) -> Bool {
        template.slots.contains { $0.key == key && $0.isActive }
    }

    func slotLocation(_ key: SlotKey) -> Location {
        template.slots.first { $0.key == key }?.location ?? .home
    }

    var activeSlotKeys: [SlotKey] {
        template.slots.filter { $0.isActive }
            .map { $0.key }
            .sorted { ($0.dayOffset, $0.meal.order) < ($1.dayOffset, $1.meal.order) }
    }

    func setSlot(_ key: SlotKey, active: Bool) {
        var slots = template.slots.filter { $0.key != key }
        if active {
            slots.append(SlotTemplate(key: key, isActive: true, location: slotLocation(key)))
        }
        var newLeftover = template.leftoverSlot
        if !active && template.leftoverSlot == key { newLeftover = nil }
        template = template.with(slots: slots, leftoverSlot: .some(newLeftover))
        regeneratePrepMoments()
        persistSettings()
    }

    func setSlotLocation(_ key: SlotKey, _ location: Location) {
        guard isSlotActive(key) else { return }
        var slots = template.slots.filter { $0.key != key }
        slots.append(SlotTemplate(key: key, isActive: true, location: location))
        template = template.with(slots: slots)
        persistSettings()
    }

    func setShoppingDay(_ day: Weekday) {
        template = template.with(shoppingDay: day)
        persistSettings()
    }

    func setGranularity(_ granularity: Granularity) {
        template = template.with(granularity: granularity)
        preferences.granularity = granularity
        persistSettings()
    }

    func setLeftoverSlot(_ key: SlotKey?) {
        template = template.with(leftoverSlot: .some(key))
        regeneratePrepMoments()
        persistSettings()
    }

    /// Politique par défaut : une prépa par jour couvrant les repas de ce jour.
    func regeneratePrepMoments() {
        let active = template.slots.filter { $0.isActive && $0.key != template.leftoverSlot }
        let byDay = Dictionary(grouping: active) { $0.key.dayOffset }
        let preps = byDay.keys.sorted().map { day in
            PrepTemplate(dayOffset: day, covers: byDay[day]!.map { $0.key }.sorted { $0.meal.order < $1.meal.order })
        }
        template = template.with(prepMoments: preps)
    }
}
