import Foundation

// MARK: - BreakfastPlanner (module métier)

/// Remplit les créneaux du MATIN selon la personnalisation choisie :
/// - `.none`     : rien (certaines personnes ne mangent pas le matin) ;
/// - `.fixed`    : le même petit-déjeuner chaque jour ;
/// - `.rotation` : sélection automatique parmi une liste (façon app d'habitudes).
///
/// Module dédié à responsabilité unique : le générateur principal ne gère que
/// midi/soir (chaînage, péremption, batch cooking). Les petits-déjeuners sont
/// des recettes du référentiel — aucune duplication de logique ni de données.
struct BreakfastPlanner {
    private let catalog: CatalogProviding

    init(catalog: CatalogProviding) {
        self.catalog = catalog
    }

    func fill(draft: PlanDraft, config: BreakfastConfig, prefs: UserPreferences, rng: inout SeededGenerator) {
        guard config.mode != .none else { return }
        let slots = draft.timeline.mealSlots
            .filter { $0.meal == .breakfast && !$0.isLeftoverSlot }
            .sorted { ($0.date, $0.meal.order) < ($1.date, $1.meal.order) }
        guard !slots.isEmpty else { return }

        switch config.mode {
        case .none:
            break

        case .fixed:
            guard let recipe = resolve(config.fixedRecipeID) else { return }
            let variant = recipe.activeVariant
            for slot in slots {
                addBatch(draft: draft, slot: slot, recipe: recipe, variant: variant, prefs: prefs)
            }

        case .rotation:
            let pool = config.rotationRecipeIDs.compactMap { resolve($0) }
            guard !pool.isEmpty else { return }
            var lastID: UUID? = nil
            for slot in slots {
                let recipe = pick(from: pool, avoiding: lastID, rng: &rng)
                addBatch(draft: draft, slot: slot, recipe: recipe, variant: recipe.activeVariant, prefs: prefs)
                lastID = recipe.id
            }
        }
    }

    // MARK: - Aides

    private func resolve(_ id: UUID?) -> Recipe? {
        guard let id = id else { return nil }
        return catalog.allRecipes.first { $0.id == id && !$0.isArchived }
    }

    /// Rotation : évite de répéter le même petit-déjeuner deux jours de suite si possible.
    private func pick(from pool: [Recipe], avoiding lastID: UUID?, rng: inout SeededGenerator) -> Recipe {
        let candidates = pool.filter { $0.id != lastID }
        let choices = candidates.isEmpty ? pool : candidates
        let index = Int(rng.next() % UInt64(choices.count))
        return choices[index]
    }

    private func addBatch(draft: PlanDraft, slot: MealSlot, recipe: Recipe, variant: RecipeVariant, prefs: UserPreferences) {
        let shelf = variant.shelfLifeDays ?? prefs.defaultShelfLifeDays
        let batch = DraftBatch(
            prepMomentID: UUID(), recipeID: recipe.id, variant: variant,
            totalServings: slot.persons, cookedDate: slot.date,
            expiryDate: CalendarUtil.addDays(shelf, to: slot.date), slotIDs: [slot.id])
        draft.batches.append(batch)
        draft.assignments.append(MealAssignment(
            mealSlotID: slot.id,
            fulfillment: .cooked(CookedFulfillment(batchID: batch.id, servings: slot.persons))))
    }
}
