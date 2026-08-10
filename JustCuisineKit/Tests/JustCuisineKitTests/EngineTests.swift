import XCTest
@testable import JustCuisineKit

// Traduction des 27 tests du prototype Python (test_engine.py).
// Couvre les 8 invariants + les scénarios clés de l'Étape 4.

final class UnitConverterTests: XCTestCase {
    let c = UnitConverter()

    func testKgToG() throws {
        let q = try c.convert(Quantity(2, Units.kilogram), to: Units.gram)
        XCTAssertEqual(q.value, 2000)
    }

    func testAddSameDimension() throws {
        let r = try c.add(Quantity(500, Units.gram), Quantity(1, Units.kilogram))
        XCTAssertEqual(r.value, 1500)
        XCTAssertEqual(r.unit, Units.gram)
    }

    func testIncompatibleThrows() {
        XCTAssertThrowsError(try c.convert(Quantity(1, Units.gram), to: Units.piece))
    }

    func testMassVolumeViaDensity() throws {
        let r = try c.convert(Quantity(100, Units.gram), to: Units.milliliter, densityGPerML: 1)
        XCTAssertEqual(r.value, 100)
    }
}

final class EquipmentFilterTests: XCTestCase {
    let world = SampleData.build()
    let filter = EquipmentFilter()

    private func timeline() -> Timeline {
        TimelineBuilder().build(template: world.template, weekAnchor: world.weekAnchor, prefs: world.preferences)
    }

    func testOvenRecipeExcludedWithoutOven() {
        let noOven = EquipmentProfile(homeCooking: [.stovetop], awayStorage: .fridge, awayReheat: [.microwave])
        let homeSlot = timeline().mealSlots.first { $0.location == .home }!
        XCTAssertFalse(filter.isEligible(world.recipe(named: "Gratin de pâtes").activeVariant, slot: homeSlot, equipment: noOven))
        XCTAssertTrue(filter.isEligible(world.recipe(named: "Riz cantonais").activeVariant, slot: homeSlot, equipment: noOven))
    }

    func testColdMealEligibleWhenNoReheat() {
        let noReheat = EquipmentProfile(homeCooking: [.stovetop, .oven], awayStorage: .noFridge, awayReheat: [])
        let awaySlot = timeline().mealSlots.first { $0.location == .away }!
        XCTAssertTrue(filter.isEligible(world.recipe(named: "Salade de thon").activeVariant, slot: awaySlot, equipment: noReheat))
    }

    func testPermissiveWhenNoFlags() {
        let noReheat = EquipmentProfile(homeCooking: [.stovetop], awayStorage: .fridge, awayReheat: [])
        let awaySlot = timeline().mealSlots.first { $0.location == .away }!
        XCTAssertTrue(filter.isEligible(world.recipe(named: "Riz cantonais").activeVariant, slot: awaySlot, equipment: noReheat))
    }

    // MARK: - Conservation sur le lieu de repas (3 situations)

    /// Variante fictive marquée « doit rester au frais », pour tester les trois
    /// options de conservation sans dépendre du jeu d'exemple.
    private func chilledVariant() -> RecipeVariant {
        RecipeVariant(
            label: "A", ingredients: [], servingsBase: 2,
            activePrepTime: TimeSpan(10), totalTime: TimeSpan(10),
            constraints: RecipeConstraints(requiresRefrigeration: true, canBeEatenCold: true))
    }

    /// Cas central du réglage : le plat sort du frigo le matin et se mange le
    /// midi. Il doit rester proposé — c'est tout l'objet de l'option `shortTrip`.
    func testChilledDishAllowedOnShortTrip() {
        let shortTrip = EquipmentProfile(homeCooking: [.stovetop], awayStorage: .shortTrip, awayReheat: [])
        let awaySlot = timeline().mealSlots.first { $0.location == .away }!
        XCTAssertTrue(filter.isEligible(chilledVariant(), slot: awaySlot, equipment: shortTrip))
    }

    /// À l'inverse, un plat qui passerait la journée entière hors du froid est
    /// bien écarté.
    func testChilledDishExcludedWithoutAnyCold() {
        let none = EquipmentProfile(homeCooking: [.stovetop], awayStorage: .noFridge, awayReheat: [])
        let awaySlot = timeline().mealSlots.first { $0.location == .away }!
        XCTAssertFalse(filter.isEligible(chilledVariant(), slot: awaySlot, equipment: none))
    }

    /// La contrainte ne concerne QUE les repas pris à l'extérieur : à la maison,
    /// le frigo est là, et aucune de ces options ne doit filtrer quoi que ce soit.
    func testChilledDishAlwaysAllowedAtHome() {
        let none = EquipmentProfile(homeCooking: [.stovetop], awayStorage: .noFridge, awayReheat: [])
        let homeSlot = timeline().mealSlots.first { $0.location == .home }!
        XCTAssertTrue(filter.isEligible(chilledVariant(), slot: homeSlot, equipment: none))
    }

    /// Rétro-compatibilité : une ancienne sauvegarde ne connaît pas la nouvelle
    /// option et doit se relire sans perte.
    func testStorageOptionDecodesLegacyValues() throws {
        let legacy = #"{"homeCooking":["stovetop"],"awayStorage":"noFridge","awayReheat":[]}"#.data(using: .utf8)!
        let profile = try JSONDecoder().decode(EquipmentProfile.self, from: legacy)
        XCTAssertEqual(profile.awayStorage, .noFridge)
    }
}

final class TimelineTests: XCTestCase {
    func testShoppingAnchorAndLeftoverFlag() {
        let world = SampleData.build()
        let tl = TimelineBuilder().build(template: world.template, weekAnchor: world.weekAnchor, prefs: world.preferences)
        // shoppingDate = dimanche (weekday 1 dans Calendar)
        XCTAssertEqual(CalendarUtil.calendar.component(.weekday, from: tl.shoppingDate), 1)
        let leftovers = tl.mealSlots.filter { $0.isLeftoverSlot }
        XCTAssertEqual(leftovers.count, 1)
    }

    func testPersonsResolution() {
        let world = SampleData.build()
        var prefs = world.preferences
        prefs.defaultPersons = 3
        let tl = TimelineBuilder().build(template: world.template, weekAnchor: world.weekAnchor, prefs: prefs)
        XCTAssertTrue(tl.mealSlots.allSatisfy { $0.persons == 3 })
    }
}

final class GenerationTests: XCTestCase {
    let world = SampleData.build()

    private func coord() -> PlanningCoordinator { PlanningCoordinator(catalog: world.catalog) }

    private func gen(_ prefs: UserPreferences? = nil, seed: UInt64 = 42) throws -> WeeklyPlanResult {
        try coord().generateWeek(template: world.template, weekAnchor: world.weekAnchor,
                                 prefs: prefs ?? world.preferences, equipment: world.equipment, seed: seed)
    }

    func testAllRegularSlotsCovered() throws {
        let r = try gen()
        for slot in r.plan.timeline.mealSlots where !slot.isLeftoverSlot {
            XCTAssertNotNil(r.plan.assignment(for: slot.id), "créneau non couvert")
        }
    }

    func testShelfLifeNeverViolated() throws {   // INVARIANT #3
        let r = try gen()
        for slot in r.plan.timeline.mealSlots {
            guard let a = r.plan.assignment(for: slot.id) else { continue }
            switch a.fulfillment {
            case .cooked(let f):
                let b = r.plan.batch(f.batchID)!
                XCTAssertLessThanOrEqual(b.cookedDate, slot.date)
                XCTAssertLessThanOrEqual(slot.date, b.expiryDate)
            case .leftovers(let f):
                for d in f.draws {
                    XCTAssertLessThanOrEqual(slot.date, r.plan.batch(d.batchID)!.expiryDate)
                }
            }
        }
    }

    func testAntiRedundancyNoConsecutiveRepeat() throws {
        let r = try gen()
        let ordered = r.plan.timeline.mealSlots.filter { !$0.isLeftoverSlot }
            .sorted { ($0.date, $0.meal.order) < ($1.date, $1.meal.order) }
        var prev: UUID? = nil
        for slot in ordered {
            guard case .cooked(let f)? = r.plan.assignment(for: slot.id)?.fulfillment else { continue }
            let rid = r.plan.batch(f.batchID)!.recipeID
            if let prev, r.plan.warnings.isEmpty { XCTAssertNotEqual(rid, prev) }
            prev = rid
        }
    }

    func testAntiRedundancyOffAllowsBlocks() throws {
        var prefs = world.preferences
        prefs.antiRedundancy = false
        let r = try gen(prefs)
        let ordered = r.plan.timeline.mealSlots.filter { !$0.isLeftoverSlot }
            .sorted { ($0.date, $0.meal.order) < ($1.date, $1.meal.order) }
        var seq: [UUID] = []
        for slot in ordered {
            if case .cooked(let f)? = r.plan.assignment(for: slot.id)?.fulfillment {
                seq.append(r.plan.batch(f.batchID)!.recipeID)
            }
        }
        let hasBlock = (0..<max(0, seq.count - 1)).contains { seq[$0] == seq[$0 + 1] }
        XCTAssertTrue(hasBlock)
    }

    func testDeterminismSameSeed() throws {
        XCTAssertEqual(signature(try gen(seed: 7)), signature(try gen(seed: 7)))
    }

    func testDifferentSeedMayDiffer() throws {
        let base = signature(try gen(seed: 1))
        var differs = false
        for s in UInt64(2)...11 {
            if signature(try gen(seed: s)) != base { differs = true }
        }
        XCTAssertTrue(differs)
    }

    private func signature(_ r: WeeklyPlanResult) -> String {
        r.plan.timeline.mealSlots
            .sorted { ($0.date, $0.meal.order) < ($1.date, $1.meal.order) }
            .map { slot -> String in
                guard let a = r.plan.assignment(for: slot.id) else { return "nil" }
                switch a.fulfillment {
                case .cooked(let f): return r.plan.batch(f.batchID)!.recipeID.uuidString
                case .leftovers: return "leftovers"
                }
            }
            .joined(separator: "|")
    }
}

final class QuantitiesShoppingTests: XCTestCase {
    let world = SampleData.build()
    private func coord() -> PlanningCoordinator { PlanningCoordinator(catalog: world.catalog) }

    func testQuantitiesScaleWithPersons() throws {
        var p1 = world.preferences; p1.defaultPersons = 1
        var p2 = world.preferences; p2.defaultPersons = 2
        let r1 = try coord().generateWeek(template: world.template, weekAnchor: world.weekAnchor, prefs: p1, equipment: world.equipment, seed: 3)
        let r2 = try coord().generateWeek(template: world.template, weekAnchor: world.weekAnchor, prefs: p2, equipment: world.equipment, seed: 3)
        let t1 = r1.shoppingList.items.reduce(Decimal(0)) { $0 + $1.toBuy.value }
        let t2 = r2.shoppingList.items.reduce(Decimal(0)) { $0 + $1.toBuy.value }
        XCTAssertGreaterThan(t2, t1)
    }

    func testNoPackagingDefaultToBuyEqualsNeeded() throws {   // INVARIANT #7
        let r = try coord().generateWeek(template: world.template, weekAnchor: world.weekAnchor, prefs: world.preferences, equipment: world.equipment, seed: 5)
        for it in r.shoppingList.items {
            XCTAssertEqual(it.toBuy, it.needed)
            XCTAssertNil(it.packsToBuy)
        }
    }

    func testPackagingRoundsUp() throws {
        var prefs = world.preferences; prefs.packagingEnabled = true
        let r = try coord().generateWeek(template: world.template, weekAnchor: world.weekAnchor, prefs: prefs, equipment: world.equipment, seed: 5)
        if let butter = r.shoppingList.items.first(where: { $0.name == "Beurre" }), butter.needed.value > 0 {
            XCTAssertNotNil(butter.packsToBuy)
            XCTAssertEqual(butter.toBuy.value.truncatingMultiple(of: 25), 0)
        }
    }

    func testPantryReducesPurchase() throws {
        let prefs = world.preferences
        let onion = world.ingredient(named: "Oignon")
        let pantry = Pantry(stock: [IngredientStock(ingredientID: onion.id, quantity: Quantity(100, Units.piece))])
        let r = try coord().generateWeek(template: world.template, weekAnchor: world.weekAnchor, prefs: prefs, equipment: world.equipment, seed: 5, pantry: pantry)
        if let item = r.shoppingList.items.first(where: { $0.ingredientID == onion.id }) {
            XCTAssertEqual(item.toBuy.value, 0)
        }
    }
}

final class BudgetTests: XCTestCase {
    let world = SampleData.build()
    private func coord() -> PlanningCoordinator { PlanningCoordinator(catalog: world.catalog) }

    func testBudgetDisabledReturnsNil() throws {   // INVARIANT #6
        let r = try coord().generateWeek(template: world.template, weekAnchor: world.weekAnchor, prefs: world.preferences, equipment: world.equipment, seed: 1)
        XCTAssertNil(r.budget)
    }

    func testBudgetEnabledSumsCosts() throws {
        var prefs = world.preferences
        prefs.budgetEnabled = true; prefs.packagingEnabled = true; prefs.budgetLimit = Money(100)
        let r = try coord().generateWeek(template: world.template, weekAnchor: world.weekAnchor, prefs: prefs, equipment: world.equipment, seed: 1)
        XCTAssertNotNil(r.budget)
        XCTAssertNotNil(r.budget?.isWithinLimit)
    }
}

final class RecipeModelTests: XCTestCase {
    func testStepArrayDecodesMixedStringAndObject() throws {
        // Rétro-compat : une étape peut être une simple chaîne OU un objet complet.
        let json = """
        ["Étape simple", {"instruction":"Étape riche","duration":{"minutes":5},"explanation":{"science":"gélatinisation","tips":["Sécher la viande"]}}]
        """.data(using: .utf8)!
        let steps = try JSONDecoder().decode([RecipeStep].self, from: json)
        XCTAssertEqual(steps.count, 2)
        XCTAssertEqual(steps[0].instruction, "Étape simple")
        XCTAssertFalse(steps[0].hasExplanation)
        XCTAssertEqual(steps[1].duration?.minutes, 5)
        XCTAssertTrue(steps[1].hasExplanation)
        XCTAssertEqual(steps[1].explanation?.tips, ["Sécher la viande"])
    }

    func testStepRoundTripEncodesAsObject() throws {
        let step = RecipeStep(instruction: "Mijoter", duration: TimeSpan(20),
                              explanation: StepExplanation(importance: "Concentre les saveurs"))
        let data = try JSONEncoder().encode([step])
        let decoded = try JSONDecoder().decode([RecipeStep].self, from: data)
        XCTAssertEqual(decoded.first?.instruction, "Mijoter")
        XCTAssertEqual(decoded.first?.explanation?.importance, "Concentre les saveurs")
    }

    func testRecipeDecodesWithoutIsBuiltIn() throws {
        // Anciennes données sans le champ isBuiltIn -> false (pas de crash).
        let variant = RecipeVariant(label: "A", ingredients: [],
                                    activePrepTime: TimeSpan(10), totalTime: TimeSpan(20))
        let recipe = Recipe(name: "R", variants: [variant], defaultVariantID: variant.id, isBuiltIn: true)
        var obj = try JSONSerialization.jsonObject(with: JSONEncoder().encode(recipe)) as! [String: Any]
        obj.removeValue(forKey: "isBuiltIn")
        let data = try JSONSerialization.data(withJSONObject: obj)
        let decoded = try JSONDecoder().decode(Recipe.self, from: data)
        XCTAssertFalse(decoded.isBuiltIn)
    }

    func testSampleRecipesAreBuiltIn() {
        XCTAssertTrue(SampleData.build().recipes.allSatisfy { $0.isBuiltIn })
    }

    func testRecipeDecodesWithoutAddedAt() throws {
        // Anciennes données sans addedAt -> nil (pas de crash).
        let variant = RecipeVariant(label: "A", ingredients: [],
                                    activePrepTime: TimeSpan(10), totalTime: TimeSpan(20))
        let recipe = Recipe(name: "R", variants: [variant], defaultVariantID: variant.id, addedAt: Date())
        var obj = try JSONSerialization.jsonObject(with: JSONEncoder().encode(recipe)) as! [String: Any]
        obj.removeValue(forKey: "addedAt")
        let data = try JSONSerialization.data(withJSONObject: obj)
        let decoded = try JSONDecoder().decode(Recipe.self, from: data)
        XCTAssertNil(decoded.addedAt)
    }
}

final class RecipeCreationPromptTests: XCTestCase {
    func testPromptContainsSchemaAndHints() {
        let input = RecipeCreationPromptInput(
            dishType: "plat principal", cuisine: "italienne",
            dietaryConstraints: "végétarien", requiredIngredients: "courgette",
            servings: 4, maxActiveMinutes: 20)
        let prompt = RecipeCreationPromptBuilder.build(input)
        XCTAssertTrue(prompt.contains("plat principal"))
        XCTAssertTrue(prompt.contains("italienne"))
        XCTAssertTrue(prompt.contains("végétarien"))
        XCTAssertTrue(prompt.contains("courgette"))
        XCTAssertTrue(prompt.contains("\"ingredients\""))   // schéma JSON inclus
        XCTAssertTrue(prompt.contains("Pourquoi"))          // consigne pédagogique
    }

    func testPromptWithoutHintsStillValid() {
        let prompt = RecipeCreationPromptBuilder.build(RecipeCreationPromptInput())
        XCTAssertTrue(prompt.contains("aucune contrainte particulière"))
        XCTAssertTrue(prompt.contains("\"name\""))
    }
}

final class PricingInventoryTests: XCTestCase {
    let world = SampleData.build()
    private func coord() -> PlanningCoordinator { PlanningCoordinator(catalog: world.catalog) }

    func testPiecePluralizationFrench() {
        XCTAssertEqual(Quantity(1, Units.piece).display, "1 pièce")
        XCTAssertEqual(Quantity(2, Units.piece).display, "2 pièces")
        XCTAssertEqual(Quantity(0, Units.piece).display, "0 pièce")
    }

    func testBudgetFromUnitPriceWithoutPackaging() throws {
        var prefs = world.preferences
        prefs.budgetEnabled = true; prefs.packagingEnabled = false; prefs.budgetLimit = Money(100)
        let r = try coord().generateWeek(template: world.template, weekAnchor: world.weekAnchor,
                                         prefs: prefs, equipment: world.equipment, seed: 1)
        XCTAssertNotNil(r.budget)
        XCTAssertTrue(r.shoppingList.items.contains { $0.estimatedCost != nil })
        XCTAssertGreaterThan(r.budget?.total.amount ?? 0, 0)
    }

    func testUnitPriceConvertsAcrossUnits() throws {
        let rice = world.ingredient(named: "Riz")              // 0.002 €/g
        let builder = ShoppingListBuilder(catalog: world.catalog, converter: UnitConverter())
        let need = IngredientNeed(ingredientID: rice.id, totalNeeded: Quantity(1, Units.kilogram),
                                  contributingBatchIDs: [])
        var prefs = world.preferences; prefs.budgetEnabled = true; prefs.packagingEnabled = false
        let (list, _) = try builder.build(needs: [need], planID: UUID(), prefs: prefs, pantry: nil)
        XCTAssertEqual(list.items.first?.estimatedCost?.amount, Decimal(string: "2.000"))
    }

    func testInventoryAlwaysSubtracted() throws {
        let prefs = world.preferences   // aucune option : la déduction est inconditionnelle
        let onion = world.ingredient(named: "Oignon")
        let pantry = Pantry(stock: [IngredientStock(ingredientID: onion.id, quantity: Quantity(100, Units.piece))])
        let r = try coord().generateWeek(template: world.template, weekAnchor: world.weekAnchor,
                                         prefs: prefs, equipment: world.equipment, seed: 5, pantry: pantry)
        if let item = r.shoppingList.items.first(where: { $0.ingredientID == onion.id }) {
            XCTAssertEqual(item.toBuy.value, 0)
        }
    }
}

final class LeftoverTests: XCTestCase {
    let world = SampleData.build()
    private func coord() -> PlanningCoordinator { PlanningCoordinator(catalog: world.catalog) }

    func testLeftoverDayAlwaysFilled() throws {
        for seed in UInt64(1)...7 {
            let r = try coord().generateWeek(template: world.template, weekAnchor: world.weekAnchor, prefs: world.preferences, equipment: world.equipment, seed: seed)
            let filled = r.plan.assignments.contains { if case .leftovers = $0.fulfillment { return true } else { return false } }
            XCTAssertTrue(filled, "jour des restes vide (graine \(seed))")
        }
    }

    func testLeftoverDayCanCombineMultipleDishes() throws {
        var combined = false
        for seed in UInt64(1)...14 {
            let r = try coord().generateWeek(template: world.template, weekAnchor: world.weekAnchor, prefs: world.preferences, equipment: world.equipment, seed: seed)
            for a in r.plan.assignments {
                if case .leftovers(let f) = a.fulfillment, f.draws.count >= 2 { combined = true }
            }
        }
        XCTAssertTrue(combined, "aucun jour des restes ne combine >= 2 plats sur 14 graines")
    }

    func testStapleNeverInLeftoverPortions() throws {   // INVARIANT #5
        var prefs = world.preferences; prefs.packagingEnabled = true
        let r = try coord().generateWeek(template: world.template, weekAnchor: world.weekAnchor, prefs: prefs, equipment: world.equipment, seed: 42)
        let stapleIDs = Set(world.ingredients.filter { $0.isStaple }.map { $0.id })
        for p in r.leftovers.portions {
            XCTAssertFalse(stapleIDs.contains(p.recipeID))
        }
    }
}

final class EditCascadeTests: XCTestCase {
    func testEditMealRecomputesDownstream() throws {
        let world = SampleData.build()
        let coord = PlanningCoordinator(catalog: world.catalog)
        let r = try coord.generateWeek(template: world.template, weekAnchor: world.weekAnchor, prefs: world.preferences, equipment: world.equipment, seed: 9)
        let target = r.plan.timeline.mealSlots.sorted { ($0.date, $0.meal.order) < ($1.date, $1.meal.order) }[0]
        let newVariant = world.recipe(named: "Soupe de légumes").activeVariant
        let r2 = try coord.editMeal(plan: r.plan, slotID: target.id, newVariantID: newVariant.id, prefs: world.preferences)
        let a = r2.plan.assignment(for: target.id)!
        guard case .cooked(let f) = a.fulfillment else { return XCTFail("attendu cooked") }
        XCTAssertEqual(r2.plan.batch(f.batchID)!.recipeID, world.recipe(named: "Soupe de légumes").id)
        XCTAssertGreaterThan(r2.shoppingList.items.count, 0)
    }
}

final class PromptTests: XCTestCase {
    // Le prompt restes ne porte QUE sur les restes d'ingrédients (garde-manger) :
    // les restes de repas (plats déjà cuisinés, jour des restes) n'y figurent
    // jamais — ils se mangent tels quels, sans besoin d'une recette LLM.
    func testPromptContainsIngredientRemaindersAndEquipmentButNotMealLeftovers() throws {
        let world = SampleData.build()
        let coord = PlanningCoordinator(catalog: world.catalog)
        let r = try coord.generateWeek(template: world.template, weekAnchor: world.weekAnchor, prefs: world.preferences, equipment: world.equipment, seed: 42)
        let prompt = coord.makeRestesPrompt(result: r, equipment: world.equipment, maxMentalLoad: "faible")
        XCTAssertTrue(prompt.text.contains("INGRÉDIENTS RESTANTS À ÉCOULER"))
        XCTAssertFalse(prompt.text.contains("RESTES À ÉCOULER"))
        XCTAssertFalse(prompt.text.contains("portion(s) de"))
        XCTAssertTrue(prompt.text.contains("CONTRAINTES D'ÉQUIPEMENT"))
        XCTAssertTrue(prompt.text.contains("faible"))
    }
}

final class DegradationTests: XCTestCase {
    func testRepetitionAllowedWhenPoolTooSmall() throws {   // A10
        let world = SampleData.build()
        let only = world.recipe(named: "Riz cantonais")
        let catalog = InMemoryCatalog(ingredients: world.ingredients, recipes: [only])
        let coord = PlanningCoordinator(catalog: catalog)
        let r = try coord.generateWeek(template: world.template, weekAnchor: world.weekAnchor, prefs: world.preferences, equipment: world.equipment, seed: 1)
        for slot in r.plan.timeline.mealSlots where !slot.isLeftoverSlot {
            XCTAssertNotNil(r.plan.assignment(for: slot.id))
        }
        XCTAssertTrue(r.plan.warnings.contains { $0.lowercased().contains("répétition") || $0.lowercased().contains("pool") })
    }
}

// Aide : arrondi décimal pour le test conditionnement.
private extension Decimal {
    func truncatingMultiple(of m: Int) -> Decimal {
        let n = NSDecimalNumber(decimal: self).intValue
        return Decimal(n % m)
    }
}

// MARK: - PantryRoller — report d'inventaire d'une semaine à l'autre
//
// Comble le manque relevé sur le cahier des charges : les ingredientRemainders
// (surplus de conditionnement / restes) calculés en fin de semaine ne se
// reportaient jamais sur le Pantry persistant de la semaine suivante.

final class PantryRollerTests: XCTestCase {
    let world = SampleData.build()
    let roller = PantryRoller()
    let converter = UnitConverter()

    func testRollForwardAddsRemainderAsNewStock() {
        let onion = world.ingredient(named: "Oignon")   // catégorie produce, non staple
        let remainder = IngredientRemainder(ingredientID: onion.id, quantity: Quantity(2, Units.piece), isStaple: false)
        let now = Date()

        let result = roller.rollForward(pantry: nil, remainders: [remainder], catalog: world.catalog, converter: converter, now: now)

        XCTAssertEqual(result.addedItems.count, 1)
        XCTAssertTrue(result.discardedExpired.isEmpty)
        let entry = result.pantry.stock.first { $0.ingredientID == onion.id }
        XCTAssertEqual(entry?.quantity.value, 2)
        XCTAssertNotNil(entry?.expiryDate)   // périssable -> péremption fixée
        XCTAssertEqual(entry!.expiryDate!, CalendarUtil.addDays(5, to: now))
    }

    func testRollForwardMergesWithExistingStock() {
        let onion = world.ingredient(named: "Oignon")
        let now = Date()
        let existing = Pantry(stock: [IngredientStock(ingredientID: onion.id, quantity: Quantity(1, Units.piece), expiryDate: CalendarUtil.addDays(2, to: now))])
        let remainder = IngredientRemainder(ingredientID: onion.id, quantity: Quantity(3, Units.piece), isStaple: false)

        let result = roller.rollForward(pantry: existing, remainders: [remainder], catalog: world.catalog, converter: converter, now: now)

        let entry = result.pantry.stock.first { $0.ingredientID == onion.id }
        XCTAssertEqual(entry?.quantity.value, 4)                 // 1 + 3 fusionnés
        XCTAssertEqual(entry?.expiryDate, CalendarUtil.addDays(2, to: now))  // péremption la plus proche retenue
    }

    func testRollForwardPurgesAlreadyExpiredStock() {
        let onion = world.ingredient(named: "Oignon")
        let now = Date()
        let expired = Pantry(stock: [IngredientStock(ingredientID: onion.id, quantity: Quantity(1, Units.piece), expiryDate: CalendarUtil.addDays(-1, to: now))])

        let result = roller.rollForward(pantry: expired, remainders: [], catalog: world.catalog, converter: converter, now: now)

        XCTAssertTrue(result.pantry.stock.isEmpty)
        XCTAssertEqual(result.discardedExpired.count, 1)
        XCTAssertEqual(result.discardedExpired.first?.ingredientID, onion.id)
    }

    func testStapleNeverGetsAnExpiry() {
        let butter = world.ingredient(named: "Beurre")   // isStaple = true
        let now = Date()
        let remainder = IngredientRemainder(ingredientID: butter.id, quantity: Quantity(10, Units.gram), isStaple: true)

        let result = roller.rollForward(pantry: nil, remainders: [remainder], catalog: world.catalog, converter: converter, now: now)
        let entry = result.pantry.stock.first { $0.ingredientID == butter.id }
        XCTAssertNil(entry?.expiryDate)

        // ... et survit indéfiniment à un report ultérieur, même très tardif.
        let muchLater = CalendarUtil.addDays(365, to: now)
        let laterRoll = roller.rollForward(pantry: result.pantry, remainders: [], catalog: world.catalog, converter: converter, now: muchLater)
        XCTAssertTrue(laterRoll.pantry.stock.contains { $0.ingredientID == butter.id })
    }

    func testExpiredPantryStockIsIgnoredForShoppingDeduction() {
        let onion = world.ingredient(named: "Oignon")
        let now = Date()
        let expired = Pantry(stock: [IngredientStock(ingredientID: onion.id, quantity: Quantity(5, Units.piece), expiryDate: CalendarUtil.addDays(-1, to: now))])

        XCTAssertNil(expired.quantity(of: onion.id, on: now))          // périmé -> plus déduit
        XCTAssertNotNil(expired.quantity(of: onion.id))                // sans filtre : toujours visible (affichage manuel)
    }

    /// Bout en bout : le surplus de conditionnement calculé la semaine 1 réduit
    /// bien les courses de la semaine 2 une fois reporté via le coordinateur.
    func testCoordinatorRollPantryForwardReducesNextWeekShopping() throws {
        var prefs = world.preferences
        prefs.packagingEnabled = true
        let coord = PlanningCoordinator(catalog: world.catalog)
        let week1Now = world.weekAnchor

        let result1 = try coord.generateWeek(
            template: world.template, weekAnchor: world.weekAnchor, prefs: prefs,
            equipment: world.equipment, seed: 5, pantry: nil, now: week1Now)
        guard !result1.leftovers.ingredientRemainders.isEmpty else {
            throw XCTSkip("Aucun surplus de conditionnement pour ce seed — rien à reporter.")
        }

        let week2Now = CalendarUtil.addDays(7, to: week1Now)
        let rolled = coord.rollPantryForward(previousResult: result1, pantry: nil, now: week2Now)
        XCTAssertEqual(rolled.addedItems.count, result1.leftovers.ingredientRemainders.count)

        let result2 = try coord.generateWeek(
            template: world.template, weekAnchor: CalendarUtil.addDays(7, to: world.weekAnchor), prefs: prefs,
            equipment: world.equipment, seed: 5, pantry: rolled.pantry, now: week2Now)

        let needsByID = Dictionary(uniqueKeysWithValues: result2.needs.map { ($0.ingredientID, $0.totalNeeded) })
        var reducedFound = false
        for item in result2.shoppingList.items {
            guard let stockQty = rolled.pantry.quantity(of: item.ingredientID, on: week2Now),
                  let brut = needsByID[item.ingredientID] else { continue }
            XCTAssertLessThanOrEqual(item.needed.value, brut.value)
            if stockQty.value > 0 { reducedFound = true }
        }
        XCTAssertTrue(reducedFound, "le report doit réduire au moins un besoin de la semaine 2")
    }
}
