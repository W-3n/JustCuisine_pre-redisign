import Foundation

// MARK: - TimelineBuilder (miroir de timeline_builder.py)

/// Instancie un WeeklyTemplate en Timeline datée. Gère la SEMAINE GLISSANTE
/// (ancre = jour de courses) et la résolution du nombre de personnes (A5).
public struct TimelineBuilder {
    public init() {}

    public func build(template: WeeklyTemplate, weekAnchor: Date, prefs: UserPreferences) -> Timeline {
        let anchor = CalendarUtil.startOfDay(weekAnchor)
        let shoppingDate = firstDate(onOrAfter: anchor, weekday: template.shoppingDay)

        var slots: [MealSlot] = []
        var keyToSlot: [SlotKey: MealSlot] = [:]
        for st in template.slots where st.isActive {
            let d = CalendarUtil.addDays(st.key.dayOffset, to: shoppingDate)
            let persons = resolvePersons(st, prefs: prefs)
            let isLeftover = (template.leftoverSlot == st.key)
            let slot = MealSlot(
                date: d, meal: st.key.meal, location: st.location,
                persons: persons, key: st.key, isLeftoverSlot: isLeftover)
            slots.append(slot)
            keyToSlot[st.key] = slot
        }

        var preps: [PrepMoment] = []
        for pt in template.prepMoments {
            let d = CalendarUtil.addDays(pt.dayOffset, to: shoppingDate)
            let covered = pt.covers.compactMap { key -> UUID? in
                guard let s = keyToSlot[key], !s.isLeftoverSlot else { return nil }
                return s.id
            }
            preps.append(PrepMoment(date: d, coversSlotIDs: covered))
        }

        return Timeline(weekStart: anchor, shoppingDate: shoppingDate, mealSlots: slots, prepMoments: preps)
    }

    // MARK: - Aides

    /// Première date >= anchor tombant sur le jour de courses.
    private func firstDate(onOrAfter anchor: Date, weekday: Weekday) -> Date {
        // Notre convention : lundi = 0 … dimanche = 6.
        let comp = CalendarUtil.calendar.component(.weekday, from: anchor) // 1=dim … 7=sam
        let anchorMondayBased = (comp + 5) % 7
        let delta = ((weekday.rawValue - anchorMondayBased) % 7 + 7) % 7
        return CalendarUtil.addDays(delta, to: anchor)
    }

    private func resolvePersons(_ st: SlotTemplate, prefs: UserPreferences) -> Int {
        if let o = st.personsOverride { return o }
        if let d = prefs.dayPersonsOverride[st.key.dayOffset] { return d }
        return prefs.defaultPersons
    }
}
