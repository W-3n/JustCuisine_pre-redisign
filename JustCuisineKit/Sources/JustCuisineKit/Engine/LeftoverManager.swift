import Foundation

// MARK: - LeftoverManager (miroir de leftovers.py)

/// Objectif : VIDER LE FRIGO en combinant plusieurs plats. Casse la boucle
/// restes<->jour des restes en une 2e passe : remplit les créneaux de restes,
/// priorise l'anti-gaspillage, propose d'avancer le jour des restes si besoin.
public struct LeftoverManager {
    private let catalog: CatalogProviding
    private let filter: EquipmentFilter

    public init(catalog: CatalogProviding, filter: EquipmentFilter) {
        self.catalog = catalog
        self.filter = filter
    }

    /// 2e passe : remplit les créneaux « jour des restes » (mute le brouillon).
    func fillLeftoverDays(draft: PlanDraft, equipment: EquipmentProfile) {
        let leftoverSlots = draft.timeline.mealSlots
            .filter { $0.isLeftoverSlot }
            .sorted { ($0.date, $0.meal.order) < ($1.date, $1.meal.order) }

        for ls in leftoverSlots {
            var needed = ls.persons
            let cands = draft.batches
                .filter { $0.cookedDate <= ls.date && ls.date <= $0.expiryDate
                    && filter.isEligible($0.variant, slot: ls, equipment: equipment) }
                .sorted { $0.expiryDate < $1.expiryDate }   // écouler ce qui périme tôt

            var counts: [UUID: Int] = [:]
            var order: [UUID] = []
            var i = 0
            var guardCount = 0
            while needed > 0 && !cands.isEmpty && guardCount < 10_000 {
                let b = cands[i % cands.count]   // round-robin => COMBINE plusieurs plats
                b.totalServings += 1
                if counts[b.id] == nil { order.append(b.id) }
                counts[b.id, default: 0] += 1
                needed -= 1
                i += 1
                guardCount += 1
            }

            if !counts.isEmpty {
                let draws = order.map { LeftoverDraw(batchID: $0, servings: counts[$0]!) }
                draft.assignments.append(MealAssignment(
                    mealSlotID: ls.id, fulfillment: .leftovers(LeftoverFulfillment(draws: draws))))
            }

            if needed > 0 {
                let dateStr = CalendarUtil.dateStr(ls.date)
                draft.warnings.append(AppLanguage.isFrench
                    ? "Jour des restes \(dateStr) partiellement couvert (\(needed) portion(s) manquante(s))."
                    : "Leftovers day \(dateStr) is only partially covered (\(needed) serving(s) missing).")
                let expired = draft.batches.filter { $0.expiryDate < ls.date }
                if let d = expired.map({ $0.expiryDate }).min() {
                    let expiredDateStr = CalendarUtil.dateStr(d)
                    draft.warnings.append(PlanWarnings.markedAdvanceSuggestion(AppLanguage.isFrench
                        ? "Proposition : avancer une partie du jour des restes au \(expiredDateStr) (des plats périment avant le \(dateStr))."
                        : "Suggestion: move part of the leftovers day to \(expiredDateStr) (some dishes expire before \(dateStr))."))
                }
            }
        }
    }

    /// Inventaire des restes pour l'affichage & le prompt LLM.
    /// Les ingrédients de base (isStaple) n'apparaissent jamais en portions.
    public func buildInventory(plan: WeeklyPlan, ingredientRemainders: [IngredientRemainder] = []) -> LeftoverInventory {
        var portions: [LeftoverPortion] = []
        for a in plan.assignments {
            if case .leftovers(let f) = a.fulfillment {
                for draw in f.draws {
                    guard let b = plan.batch(draw.batchID) else { continue }
                    portions.append(LeftoverPortion(
                        sourceBatchID: b.id, recipeID: b.recipeID, variantID: b.variantID,
                        servingsRemaining: draw.servings, availableFrom: b.cookedDate, expiryDate: b.expiryDate))
                }
            }
        }
        return LeftoverInventory(portions: portions, ingredientRemainders: ingredientRemainders)
    }
}
