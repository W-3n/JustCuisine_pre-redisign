import Foundation

// MARK: - MenuGenerator (miroir de generator.py) — cœur du moteur

/// Glouton à score pondéré. `antiRedundancy` commute entre affectation ALTERNÉE
/// (A,B,A,B) et en BLOCS (A,A,B,B). Péremption intégrée. Tirage pondéré.
public struct MenuGenerator {
    private let catalog: CatalogProviding
    private let scorer: Scorer

    public init(catalog: CatalogProviding, scorer: Scorer) {
        self.catalog = catalog
        self.scorer = scorer
    }

    private enum MoveKind {
        case reuse(DraftBatch)
        case fresh(EligiblePick)
    }

    private struct Move {
        let kind: MoveKind
        let weight: Double
    }

    // MARK: - Génération

    func generate(
        timeline: Timeline,
        eligibleBySlot: [UUID: [EligiblePick]],
        prefs: UserPreferences,
        weights: GenerationWeights,
        rng: inout SeededGenerator,
        pantry: Pantry? = nil
    ) -> PlanDraft {
        let draft = PlanDraft(timeline: timeline, seed: rng.seed)
        // L'inventaire du frigo amorce les ingrédients « disponibles » : les
        // recettes qui les réutilisent sont favorisées (moins de courses / gâchis).
        let available = Set((pantry?.stock ?? []).map { $0.ingredientID })
        let ctx = GenerationContext(availableIngredients: available)

        // Index rapide : slot_id -> [variant_id: EligiblePick]
        var elig: [UUID: [UUID: EligiblePick]] = [:]
        for (sid, pool) in eligibleBySlot {
            var m: [UUID: EligiblePick] = [:]
            for pick in pool { m[pick.variant.id] = pick }
            elig[sid] = m
        }
        let slotByID = Dictionary(uniqueKeysWithValues: timeline.mealSlots.map { ($0.id, $0) })

        for prep in timeline.prepMoments.sorted(by: { $0.date < $1.date }) {
            // Le matin est traité séparément par BreakfastPlanner : on l'exclut ici.
            let covered = prep.coversSlotIDs.compactMap { slotByID[$0] }.filter { $0.meal != .breakfast }
            let units = self.units(covered, granularity: prefs.granularity)
            var active: [DraftBatch] = []
            for unit in units {
                assignUnit(unit, prep: prep, active: &active, elig: elig,
                           ctx: ctx, prefs: prefs, weights: weights, draft: draft, rng: &rng)
            }
        }
        return draft
    }

    // MARK: - Affectation d'une « unité » (créneau seul ou jour groupé)

    private func assignUnit(
        _ unit: [MealSlot],
        prep: PrepMoment,
        active: inout [DraftBatch],
        elig: [UUID: [UUID: EligiblePick]],
        ctx: GenerationContext,
        prefs: UserPreferences,
        weights: GenerationWeights,
        draft: PlanDraft,
        rng: inout SeededGenerator
    ) {
        // Variantes éligibles pour TOUS les créneaux de l'unité (intersection).
        var common: Set<UUID>? = nil
        for slot in unit {
            let ids = Set((elig[slot.id] ?? [:]).keys)
            common = (common == nil) ? ids : common!.intersection(ids)
        }
        let commonIDs = common ?? []
        let unitPersons = unit.reduce(0) { $0 + $1.persons }
        let unitLastDate = unit.map { $0.date }.max()!

        var moves = candidateMoves(unit: unit, commonIDs: commonIDs, active: active,
                                   elig: elig, ctx: ctx, prefs: prefs, weights: weights, allowRepeat: false)
        if moves.isEmpty {  // dégradation 1 : autoriser la répétition (A10)
            moves = candidateMoves(unit: unit, commonIDs: commonIDs, active: active,
                                   elig: elig, ctx: ctx, prefs: prefs, weights: weights, allowRepeat: true)
            if !moves.isEmpty {
                let dateStr = CalendarUtil.dateStr(unitLastDate)
                draft.warnings.append(AppLanguage.isFrench
                    ? "Pool insuffisant le \(dateStr) : répétition d'une recette autorisée."
                    : "Not enough recipe options on \(dateStr): repeating a recipe was allowed.")
            }
        }
        if moves.isEmpty {  // rien d'éligible -> l'UI proposera d'assouplir les filtres
            let dateStr = CalendarUtil.dateStr(unitLastDate)
            draft.warnings.append(AppLanguage.isFrench
                ? "Aucune recette éligible pour le créneau du \(dateStr) — assouplir les filtres."
                : "No eligible recipe for the \(dateStr) slot — try loosening the filters.")
            return
        }

        let weightList = moves.map { $0.weight }
        let chosen = prefs.variety ? rng.weightedChoice(moves, weightList) : Self.argmax(moves)

        let recipe: Recipe
        let variant: RecipeVariant
        let batch: DraftBatch
        switch chosen.kind {
        case .reuse(let b):
            b.totalServings += unitPersons
            b.slotIDs.append(contentsOf: unit.map { $0.id })
            recipe = catalog.recipe(b.recipeID)
            variant = b.variant
            batch = b
        case .fresh(let pick):
            let shelf = pick.variant.shelfLifeDays ?? prefs.defaultShelfLifeDays
            let expiry = CalendarUtil.addDays(shelf, to: prep.date)
            let b = DraftBatch(
                prepMomentID: prep.id, recipeID: pick.recipe.id, variant: pick.variant,
                totalServings: unitPersons, cookedDate: prep.date, expiryDate: expiry,
                slotIDs: unit.map { $0.id })
            active.append(b)
            draft.batches.append(b)
            recipe = pick.recipe
            variant = pick.variant
            batch = b
        }

        for slot in unit {
            draft.assignments.append(MealAssignment(
                mealSlotID: slot.id,
                fulfillment: .cooked(CookedFulfillment(batchID: batch.id, servings: slot.persons))))
        }
        ctx.register(recipe: recipe, variant: variant)
    }

    // MARK: - Génération des candidats

    private func candidateMoves(
        unit: [MealSlot],
        commonIDs: Set<UUID>,
        active: [DraftBatch],
        elig: [UUID: [UUID: EligiblePick]],
        ctx: GenerationContext,
        prefs: UserPreferences,
        weights: GenerationWeights,
        allowRepeat: Bool
    ) -> [Move] {
        let unitLastDate = unit.map { $0.date }.max()!
        let firstSlot = unit[0]
        let slotPicks = elig[firstSlot.id] ?? [:]
        var moves: [Move] = []

        // Réutiliser un batch actif (pas de cuisson neuve, péremption OK)
        for b in active {
            guard commonIDs.contains(b.variant.id), unitLastDate <= b.expiryDate else { continue }
            let recipe = catalog.recipe(b.recipeID)
            if prefs.antiRedundancy, !allowRepeat, recipe.id == ctx.lastRecipe { continue }
            let w = scorer.score(recipe: recipe, variant: b.variant, context: ctx, weights: weights, prefs: prefs)
            moves.append(Move(kind: .reuse(b), weight: w))
        }

        // Cuisiner un nouveau plat — ordre STABLE (indépendant du hash des UUID).
        let ordered = commonIDs.sorted { a, b in
            guard let pa = slotPicks[a], let pb = slotPicks[b] else { return a.uuidString < b.uuidString }
            if pa.recipe.name != pb.recipe.name { return pa.recipe.name < pb.recipe.name }
            return pa.variant.label < pb.variant.label
        }
        for vid in ordered {
            guard let pick = slotPicks[vid] else { continue }
            if prefs.antiRedundancy, !allowRepeat, pick.recipe.id == ctx.lastRecipe { continue }
            let w = scorer.score(recipe: pick.recipe, variant: pick.variant, context: ctx, weights: weights, prefs: prefs)
            moves.append(Move(kind: .fresh(pick), weight: w))
        }
        return moves
    }

    private static func argmax(_ moves: [Move]) -> Move {
        var best = moves[0]
        for m in moves where m.weight > best.weight { best = m }
        return best
    }

    // MARK: - Regroupement selon la granularité

    private func units(_ slots: [MealSlot], granularity: Granularity) -> [[MealSlot]] {
        let sorted = slots.sorted { ($0.date, $0.meal.order) < ($1.date, $1.meal.order) }
        if granularity == .perMeal {
            return sorted.map { [$0] }
        }
        // PER_DAY : les repas d'un même jour partagent un plat unique
        var byDay: [Date: [MealSlot]] = [:]
        for s in sorted { byDay[s.date, default: []].append(s) }
        return byDay.keys.sorted().map { byDay[$0]! }
    }
}
