import Foundation

// MARK: - PlanningCoordinator (miroir de coordinator.py) — couche application

/// Résultat complet d'une génération/édition.
public struct WeeklyPlanResult: Sendable, Equatable {
    public let plan: WeeklyPlan
    public let needs: [IngredientNeed]
    public let shoppingList: ShoppingList
    public let budget: Budget?
    public let leftovers: LeftoverInventory

    public var warnings: [String] { plan.warnings }
}

public enum PlanningError: Error {
    case unknownSlot(UUID)
}

/// Orchestre les modules pour les cas d'usage. NE contient aucune règle métier
/// propre : il compose. Point d'entrée unique de l'UI et des App Intents.
public final class PlanningCoordinator {
    private let catalog: CatalogProviding
    private let converter = UnitConverter()
    private let filter = EquipmentFilter()
    private let timelineBuilder = TimelineBuilder()
    private let scorer: Scorer
    private let quantities: QuantityCalculator
    private let shoppingBuilder: ShoppingListBuilder
    private let budgetCalc = BudgetCalculator()
    private let leftovers: LeftoverManager
    private let breakfastPlanner: BreakfastPlanner
    private let matcher: RecipeMatcher
    private let promptGen: RestesPromptGenerator
    private let pantryRoller = PantryRoller()

    public init(catalog: CatalogProviding) {
        self.catalog = catalog
        self.scorer = Scorer(catalog: catalog)
        self.quantities = QuantityCalculator(catalog: catalog, converter: converter)
        self.shoppingBuilder = ShoppingListBuilder(catalog: catalog, converter: converter)
        self.leftovers = LeftoverManager(catalog: catalog, filter: filter)
        self.breakfastPlanner = BreakfastPlanner(catalog: catalog)
        self.matcher = RecipeMatcher(catalog: catalog, converter: converter)
        self.promptGen = RestesPromptGenerator(catalog: catalog)
    }

    // MARK: - Cas d'usage : générer une semaine

    public func generateWeek(
        template: WeeklyTemplate,
        weekAnchor: Date,
        prefs: UserPreferences,
        equipment: EquipmentProfile,
        seed: UInt64,
        pantry: Pantry? = nil,
        now: Date = Date()
    ) throws -> WeeklyPlanResult {
        var rng = SeededGenerator(seed: seed)
        let timeline = timelineBuilder.build(template: template, weekAnchor: weekAnchor, prefs: prefs)
        // `prefs.menuFilter` porte déjà l'exclusion du petit-déjeuner (tag
        // ajouté/retiré par `allowBreakfastRecipesAnywhere`, source unique de
        // vérité) : un seul mécanisme de filtrage, jamais deux qui divergent.
        let eligible = filter.eligibleBySlot(
            catalog: catalog, timeline: timeline, equipment: equipment, menuFilter: prefs.menuFilter)
        let generator = MenuGenerator(catalog: catalog, scorer: scorer)
        let draft = generator.generate(
            timeline: timeline, eligibleBySlot: eligible, prefs: prefs, weights: prefs.weights,
            rng: &rng, pantry: pantry)
        breakfastPlanner.fill(draft: draft, config: prefs.breakfast, prefs: prefs, rng: &rng)
        leftovers.fillLeftoverDays(draft: draft, equipment: equipment)
        let plan = draft.finalize(generatedAt: now)
        return try assemble(plan: plan, prefs: prefs, pantry: pantry, now: now)
    }

    // MARK: - Cas d'usage : reporter l'inventaire d'une semaine à l'autre

    /// À appeler UNE FOIS au passage à une nouvelle semaine (jour de courses
    /// suivant atteint). Fusionne les `ingredientRemainders` de la semaine
    /// écoulée dans le `Pantry` persistant, avec péremption, et purge ce qui
    /// est déjà périmé. Ne modifie rien d'autre : c'est à l'appelant de
    /// persister le `Pantry` retourné et de régénérer la semaine.
    public func rollPantryForward(
        previousResult: WeeklyPlanResult,
        pantry: Pantry?,
        now: Date = Date()
    ) -> PantryRollResult {
        pantryRoller.rollForward(
            pantry: pantry, remainders: previousResult.leftovers.ingredientRemainders,
            catalog: catalog, converter: converter, now: now)
    }

    // MARK: - Cas d'usage : modifier un repas + RECALCUL EN CASCADE

    public func editMeal(
        plan: WeeklyPlan,
        slotID: UUID,
        newVariantID: UUID,
        prefs: UserPreferences,
        pantry: Pantry? = nil,
        now: Date = Date()
    ) throws -> WeeklyPlanResult {
        guard let slot = plan.timeline.slot(slotID) else { throw PlanningError.unknownSlot(slotID) }
        let variant = catalog.variant(newVariantID)
        let recipeID = catalog.recipeID(ofVariant: newVariantID)

        // Retirer le créneau édité de son ancien batch.
        var servings: [UUID: Int] = [:]
        for b in plan.batches { servings[b.id] = b.totalServings }
        if let old = plan.assignment(for: slotID), case .cooked(let f) = old.fulfillment {
            servings[f.batchID, default: 0] -= slot.persons
        }

        // Nouveau batch dédié au créneau édité.
        let prep = plan.timeline.prepMoments.first(where: { $0.coversSlotIDs.contains(slotID) })
        let cookedDate = prep?.date ?? slot.date
        let prepID = prep?.id ?? UUID()
        let shelf = variant.shelfLifeDays ?? prefs.defaultShelfLifeDays
        let newBatch = CookedBatch(
            prepMomentID: prepID, recipeID: recipeID, variantID: variant.id,
            totalServings: slot.persons, cookedDate: cookedDate,
            expiryDate: CalendarUtil.addDays(shelf, to: cookedDate))

        var batches = plan.batches
            .filter { (servings[$0.id] ?? 0) > 0 }
            .map { b in
                CookedBatch(
                    id: b.id, prepMomentID: b.prepMomentID, recipeID: b.recipeID, variantID: b.variantID,
                    totalServings: servings[b.id]!, cookedDate: b.cookedDate, expiryDate: b.expiryDate)
            }
        batches.append(newBatch)

        var assignments = plan.assignments.filter { $0.mealSlotID != slotID }
        assignments.append(MealAssignment(
            mealSlotID: slotID, fulfillment: .cooked(CookedFulfillment(batchID: newBatch.id, servings: slot.persons))))

        let newPlan = WeeklyPlan(
            timeline: plan.timeline, batches: batches, assignments: assignments,
            generatedAt: now, seed: plan.seed,
            warnings: plan.warnings + [AppLanguage.isFrench
                ? "Repas modifié manuellement : restes et courses recalculés."
                : "Meal edited manually: leftovers and shopping list recalculated."])
        return try assemble(plan: newPlan, prefs: prefs, pantry: pantry, now: now)
    }

    // MARK: - Cas d'usage : prompt restes / repas du jour

    public func makeRestesPrompt(
        result: WeeklyPlanResult,
        equipment: EquipmentProfile,
        maxActiveTime: TimeSpan? = nil,
        maxMentalLoad: String? = nil
    ) -> RestesPrompt {
        let req = RestesPromptRequest(
            leftovers: result.leftovers, equipment: equipment,
            maxActiveTime: maxActiveTime, maxMentalLoad: maxMentalLoad)
        return promptGen.build(req)
    }

    /// Recalcule les dérivés (quantités, courses, budget, restes) d'un plan déjà
    /// existant — utilisé pour réhydrater un plan chargé depuis la persistance,
    /// sans régénérer le planning. Aucune duplication : réutilise l'assemblage.
    public func reassemble(plan: WeeklyPlan, prefs: UserPreferences, pantry: Pantry? = nil, now: Date = Date()) throws -> WeeklyPlanResult {
        try assemble(plan: plan, prefs: prefs, pantry: pantry, now: now)
    }

    /// Résultat « affichage seul » : le planning tel quel, sans dérivés recalculés.
    /// Permet de conserver le menu quand les dérivés ne peuvent pas être recalculés
    /// (ex. données partielles après une mise à jour) SANS jamais régénérer.
    public func displayOnly(plan: WeeklyPlan) -> WeeklyPlanResult {
        WeeklyPlanResult(
            plan: plan,
            needs: [],
            shoppingList: ShoppingList(items: [], generatedForPlanID: plan.id),
            budget: nil,
            leftovers: LeftoverInventory(portions: [], ingredientRemainders: []))
    }

    /// Recettes réalisables à partir d'un inventaire d'ingrédients (seuil 0…1).
    public func matchRecipes(available: [UUID: Quantity], threshold: Double) -> [RecipeMatch] {
        matcher.matches(available: available, threshold: threshold)
    }

    /// Prochain repas prévu à partir d'une date (App Intent « Repas du jour »).
    public func nextMeal(plan: WeeklyPlan, on date: Date) -> MealSlot? {
        let day = CalendarUtil.startOfDay(date)
        return plan.timeline.mealSlots
            .filter { CalendarUtil.startOfDay($0.date) >= day }
            .sorted { ($0.date, $0.meal.order) < ($1.date, $1.meal.order) }
            .first
    }

    // MARK: - Assemblage aval (quantités -> courses -> budget -> restes)

    private func assemble(plan: WeeklyPlan, prefs: UserPreferences, pantry: Pantry?, now: Date = Date()) throws -> WeeklyPlanResult {
        let needs = try quantities.computeNeeds(plan)
        let (list, remainders) = try shoppingBuilder.build(needs: needs, planID: plan.id, prefs: prefs, pantry: pantry, now: now)
        let budget = budgetCalc.compute(shoppingList: list, prefs: prefs)
        let inventory = leftovers.buildInventory(plan: plan, ingredientRemainders: remainders)
        return WeeklyPlanResult(plan: plan, needs: needs, shoppingList: list, budget: budget, leftovers: inventory)
    }
}
