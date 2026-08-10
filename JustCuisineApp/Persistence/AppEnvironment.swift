import Foundation
import Observation
import SwiftData
import JustCuisineKit

/// Composition root + état applicatif observable.
///
/// - Charge le domaine depuis SwiftData (ou amorce avec le jeu d'exemple).
/// - Construit un `InMemoryCatalog` (port du moteur) à partir de l'état courant.
/// - Expose les cas d'usage du `PlanningCoordinator` à l'UI et persiste les
///   changements. AUCUNE règle métier ici : uniquement de l'orchestration.
///
/// Utilisé exclusivement depuis le thread principal (piloté par SwiftUI).
@Observable
final class AppEnvironment {
    // État métier (source de vérité en mémoire, adossée à SwiftData)
    private(set) var ingredients: [Ingredient] = []
    private(set) var recipes: [Recipe] = [] {
        didSet { cachedAllTags = nil }
    }
    var template: WeeklyTemplate
    var preferences: UserPreferences
    var equipment: EquipmentProfile
    var pantry: Pantry
    var weekAnchor: Date
    /// Semaine (début) pour laquelle le report d'inventaire a déjà été fait.
    private var lastRolledWeekStart: Date?
    /// Message informatif après un report automatique d'inventaire (ex. « 3
    /// ingrédients restants ajoutés à ton inventaire »), affiché une fois par
    /// l'UI puis remis à `nil`.
    var pantryRollNotice: String?

    private(set) var currentResult: WeeklyPlanResult?
    private(set) var lastError: String?
    /// Ajouts manuels à la liste de courses (ex. manquant de « cuisiner mon frigo »).
    private(set) var manualExtras: [ShoppingExtra] = []
    /// Cases cochées de la liste de courses — fonctionnalité additive et
    /// purement visuelle (cf. CheckedItemsStore) : cocher un article n'affecte
    /// jamais le planning, le calcul des courses ni le budget. L'app fonctionne
    /// identiquement sans jamais cocher aucun article.
    private(set) var checkedIngredientIDs: Set<UUID> = []
    /// Événements d'ajustement manuel du stock, EN PLUS des courses (ex.
    /// « j'ai mangé une baguette de plus que prévu ») — plusieurs par
    /// ingrédient possibles, chacun avec sa quantité signée ; la valeur
    /// effective est leur SOMME (voir `personalAdjustment(for:)`).
    /// Fonctionnalité additive : sans jamais en créer, l'app fonctionne à
    /// l'identique.
    private(set) var personalAdjustments: [PersonalAdjustmentEvent] = []
    /// Plan pour lequel `checkedIngredientIDs`/`personalAdjustments` ont été
    /// enregistrés : sert à détecter un changement de semaine (nouveau plan →
    /// remise à zéro) sans jamais perturber une simple modification de repas
    /// (même plan).
    @ObservationIgnored private var weeklyUIStatePlanID: UUID?
    /// Collection reçue (AirDrop/Fichiers) en attente de sélection quand elle
    /// contient plusieurs recettes. Déclenche l'écran de sélection d'import.
    var incomingCollection: RecipeCollection?
    /// Dernier bilan d'import, pour informer l'utilisateur (nombre + doublons).
    var lastImportSummary: ImportSummary?
    /// Message d'échec de la réception d'un fichier (AirDrop, Mail, Fichiers…).
    /// Avant, un fichier illisible était ignoré en silence : l'app s'ouvrait et
    /// rien ne se passait, sans que l'on sache si l'envoi avait échoué.
    var incomingFileError: String?

    @ObservationIgnored private let modelContext: ModelContext
    @ObservationIgnored private var coordinator: PlanningCoordinator
    /// Catalogue en mémoire (index ingrédients/recettes/variantes), reconstruit
    /// UNIQUEMENT par `rebuildCoordinator()` (à chaque mutation du référentiel) et
    /// non à chaque lecture : il est relu très fréquemment (par ligne de liste,
    /// par fiche ingrédient…) et reconstruire ses dictionnaires à chaque accès
    /// coûtait cher (listes/fiches perceptiblement lentes à l'affichage).
    private(set) var catalog: InMemoryCatalog
    /// Cache de `allTags` (voir EnvPresentation.swift), invalidé automatiquement
    /// via le `didSet` de `recipes` : évite de reparcourir tout le référentiel à
    /// chaque frappe dans la recherche (barre de tags recalculée à chaque frame).
    @ObservationIgnored var cachedAllTags: [String]?

    // MARK: - Init & chargement

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
        let sample = SampleData.build()
        // Valeurs provisoires (écrasées par load()).
        self.template = sample.template
        self.preferences = sample.preferences
        self.equipment = sample.equipment
        self.pantry = Pantry()
        self.weekAnchor = CalendarUtil.startOfDay(Date())
        self.catalog = sample.catalog
        self.coordinator = PlanningCoordinator(catalog: sample.catalog)
        // Chargé AVANT `load()` : `apply(result:)` (appelé depuis `load()` si
        // aucun plan stocké n'existe) compare au plan courant pour décider de
        // garder ou remettre à zéro les coches/ajustements — il faut donc déjà
        // connaître l'état persisté à ce moment-là.
        let checkedState = CheckedItemsStore.load()
        weeklyUIStatePlanID = checkedState.planID
        checkedIngredientIDs = checkedState.checkedIngredientIDs
        personalAdjustments = PersonalAdjustmentsStore.load()
        load()
        manualExtras = ManualExtrasStore.load()
        reconcileWeeklyUIState()
    }

    private func load() {
        let storedIngredients = (try? modelContext.fetch(FetchDescriptor<StoredIngredient>())) ?? []
        let storedRecipes = (try? modelContext.fetch(FetchDescriptor<StoredRecipe>())) ?? []

        if storedIngredients.isEmpty || storedRecipes.isEmpty {
            seedFromSample()
        } else {
            ingredients = storedIngredients.compactMap { $0.domain }
            recipes = storedRecipes.compactMap { $0.domain }
            if let settings = fetchSettings() {
                template = settings.template ?? template
                preferences = settings.preferences ?? preferences
                equipment = settings.equipment ?? equipment
                pantry = settings.pantry ?? Pantry()
                lastRolledWeekStart = settings.lastRolledWeekStart
            }
        }

        rebuildCoordinator()

        // Recharge le dernier plan, ou en génère un si aucun.
        if let latest = fetchLatestPlan()?.domain {
            reassemble(from: latest)
            rollPantryIfNewWeek(previousPlan: latest)
        } else if !recipes.isEmpty {
            generate()
        }
    }

    // MARK: - Report d'inventaire au changement de semaine

    /// Détecte si « aujourd'hui » appartient à une semaine postérieure à celle
    /// du dernier plan généré (jour de courses suivant atteint) et, si oui,
    /// reporte automatiquement les ingrédients restants (`ingredientRemainders`)
    /// de la semaine écoulée vers le `Pantry` persistant, purge ce qui est
    /// périmé, avance `weekAnchor`, puis régénère. Ne fait rien si on est
    /// toujours dans la même semaine (évite un double report).
    private func rollPantryIfNewWeek(previousPlan: WeeklyPlan) {
        let today = CalendarUtil.startOfDay(Date())
        let currentWeekStart = TimelineBuilder()
            .build(template: template, weekAnchor: today, prefs: preferences).weekStart
        guard currentWeekStart > previousPlan.timeline.weekStart else { return }
        guard lastRolledWeekStart == nil || currentWeekStart > lastRolledWeekStart! else { return }
        guard let result = currentResult else { return }

        let rolled = coordinator.rollPantryForward(previousResult: result, pantry: pantry, now: today)
        pantry = rolled.pantry
        lastRolledWeekStart = currentWeekStart
        weekAnchor = today
        persistSettings()
        pantryRollNotice = pantryRollMessage(rolled)
        generate()
    }

    // MARK: - Fin de semaine : proposer la semaine suivante

    /// Vrai quand le planning affiché arrive à son terme : on a atteint (ou
    /// dépassé) son dernier jour de repas. C'est le moment où l'on met à jour son
    /// inventaire après les dernières courses — et donc le bon moment pour
    /// proposer d'enchaîner sur la semaine suivante, plutôt que de laisser
    /// l'utilisateur deviner qu'il doit aller chercher « Régénérer ».
    ///
    /// Purement informatif : rien n'est déclenché automatiquement, la génération
    /// reste une action explicite (`startNextWeek`).
    var isPlannedWeekEnding: Bool {
        guard let plan = currentResult?.plan,
              let lastMealDay = plan.timeline.mealSlots.map(\.date).max() else { return false }
        return CalendarUtil.startOfDay(Date()) >= CalendarUtil.startOfDay(lastMealDay)
    }

    /// Identifiant du planning courant : permet à l'UI de savoir qu'une nouvelle
    /// semaine a été générée (et donc de réafficher une proposition masquée).
    var currentPlanID: UUID? { currentResult?.plan.id }

    /// Passe à la semaine suivante EN CONSERVANT l'inventaire : les ingrédients
    /// restants de la semaine écoulée sont d'abord reportés dans le stock (même
    /// mécanisme que le report automatique au lancement), puis une nouvelle
    /// semaine est générée à partir d'aujourd'hui. Sans ce report, générer
    /// manuellement une semaine en fin de semaine faisait racheter ce qu'on avait
    /// déjà dans le frigo.
    func startNextWeek() {
        let today = CalendarUtil.startOfDay(Date())
        if let result = currentResult {
            let rolled = coordinator.rollPantryForward(previousResult: result, pantry: pantry, now: today)
            pantry = rolled.pantry
            pantryRollNotice = pantryRollMessage(rolled)
        }
        lastRolledWeekStart = TimelineBuilder()
            .build(template: template, weekAnchor: today, prefs: preferences).weekStart
        weekAnchor = today
        persistSettings()
        generate()
    }

    private func pantryRollMessage(_ result: PantryRollResult) -> String? {
        guard !result.addedItems.isEmpty else { return nil }
        let names = result.addedItems.prefix(4).map { ingredientName($0.ingredientID) }.joined(separator: ", ")
        let suffix = result.addedItems.count > 4 ? "…" : ""
        let count = result.addedItems.count
        let label = count == 1 ? String(localized: "1 ingrédient restant ajouté") : String(format: String(localized: "%ld ingrédients restants ajoutés"), count)
        let toInventory = String(localized: "à ton inventaire")
        return "\(label) \(toInventory) : \(names)\(suffix)."
    }

    private func seedFromSample() {
        let sample = SampleData.build()
        ingredients = sample.ingredients
        recipes = sample.recipes
        template = sample.template
        preferences = sample.preferences
        equipment = sample.equipment
        pantry = Pantry()
        weekAnchor = CalendarUtil.startOfDay(Date())

        for i in ingredients { modelContext.insert(StoredIngredient(i)) }
        for r in recipes { modelContext.insert(StoredRecipe(r)) }
        modelContext.insert(StoredSettings(
            templateData: AppJSON.encode(template),
            preferencesData: AppJSON.encode(preferences),
            equipmentData: AppJSON.encode(equipment),
            pantryData: AppJSON.encode(pantry)))
        saveContext()
    }

    // MARK: - Catalogue & coordinateur

    private func rebuildCoordinator() {
        catalog = InMemoryCatalog(ingredients: ingredients, recipes: recipes)
        coordinator = PlanningCoordinator(catalog: catalog)
    }

    // MARK: - Cas d'usage : génération

    func generate(seed: UInt64? = nil) {
        let usedSeed = seed ?? UInt64.random(in: UInt64.min...UInt64.max)
        do {
            let result = try coordinator.generateWeek(
                template: template, weekAnchor: weekAnchor, prefs: preferences,
                equipment: equipment, seed: usedSeed, pantry: pantry)
            apply(result: result)
        } catch {
            lastError = "\(String(localized: "Génération impossible")) : \(error)"
        }
    }

    func regenerate() { generate(seed: nil) }

    /// Recalcule les dérivés (courses, budget, restes) du plan COURANT sans
    /// changer la sélection de recettes ni la graine. Appelé après un changement
    /// de réglages : les recettes proposées restent identiques.
    func refreshDerived() {
        guard let plan = currentResult?.plan else { return }
        // Sécurité : si une recette du plan a disparu, on ne recalcule pas (on
        // garde l'affichage courant) plutôt que de risquer une incohérence.
        let knownVariantIDs = Set(recipes.flatMap { $0.variants.map(\.id) })
        guard plan.batches.allSatisfy({ knownVariantIDs.contains($0.variantID) }) else { return }
        do {
            let result = try coordinator.reassemble(
                plan: plan, prefs: preferences, pantry: pantry)
            currentResult = result
            IntentSnapshotStore.write(result: result, equipment: equipment, catalog: catalog,
                                      preferences: preferences, pantry: pantry,
                                      recipes: recipes, ingredients: ingredients)
        } catch {
            // Échec silencieux : on conserve le plan courant (aucune régénération).
        }
    }

    func editMeal(slotID: UUID, variantID: UUID) {
        guard let plan = currentResult?.plan else { return }
        do {
            let result = try coordinator.editMeal(
                plan: plan, slotID: slotID, newVariantID: variantID,
                prefs: preferences, pantry: pantry)
            apply(result: result)
        } catch {
            lastError = "\(String(localized: "Modification impossible")) : \(error)"
        }
    }

    private func reassemble(from plan: WeeklyPlan) {
        // Réhydrate les dérivés (courses/restes/budget) d'un plan stocké SANS jamais
        // régénérer : une mise à jour de l'app ne doit pas changer le menu de la semaine.
        // Si les dérivés ne sont pas recalculables (données partielles), on affiche le
        // planning tel quel plutôt que d'en générer un nouveau.
        let knownVariantIDs = Set(recipes.flatMap { $0.variants.map(\.id) })
        guard plan.batches.allSatisfy({ knownVariantIDs.contains($0.variantID) }) else {
            currentResult = coordinator.displayOnly(plan: plan)
            return
        }
        do {
            currentResult = try coordinator.reassemble(
                plan: plan, prefs: preferences, pantry: pantry)
        } catch {
            currentResult = coordinator.displayOnly(plan: plan)
        }
    }

    private func apply(result: WeeklyPlanResult) {
        currentResult = result
        lastError = nil
        persist(plan: result.plan)
        IntentSnapshotStore.write(result: result, equipment: equipment, catalog: catalog,
                                      preferences: preferences, pantry: pantry,
                                      recipes: recipes, ingredients: ingredients)
        reconcileWeeklyUIState()
    }

    /// Remet à zéro les coches de courses ET les ajustements personnels si la
    /// liste de courses affichée ne correspond plus au plan pour lequel ils
    /// avaient été enregistrés (nouvelle semaine, régénération) ; ne fait rien
    /// pour une simple édition de repas ou un relancement de l'app sur le même
    /// plan. Les deux partagent la même notion de « semaine courante » : un
    /// ajustement personnel (« j'ai mangé une baguette en plus ») comme une
    /// coche ne représentent qu'un écart propre à CETTE semaine.
    private func reconcileWeeklyUIState() {
        let planID = currentResult?.shoppingList.generatedForPlanID
        guard weeklyUIStatePlanID != planID else { return }
        weeklyUIStatePlanID = planID
        checkedIngredientIDs = []
        personalAdjustments = []
        persistWeeklyUIState()
    }

    private func persistWeeklyUIState() {
        CheckedItemsStore.save(CheckedShoppingState(planID: weeklyUIStatePlanID, checkedIngredientIDs: checkedIngredientIDs))
        PersonalAdjustmentsStore.save(personalAdjustments)
    }

    // MARK: - Cas d'usage : prompt restes

    func restesPromptText(maxActiveTime: TimeSpan? = nil, mentalLoad: String? = nil) -> String {
        guard let result = currentResult else { return "" }
        return coordinator.makeRestesPrompt(
            result: result, equipment: equipment,
            maxActiveTime: maxActiveTime, maxMentalLoad: mentalLoad).text
    }

    // MARK: - Cas d'usage : jour des restes sans plat (que des ingrédients)

    /// Créneaux « jour des restes » qui n'ont pu être comblés par aucun plat
    /// cuisiné (il ne reste que des ingrédients) : l'utilisateur doit leur
    /// trouver une recette. Vécu dans l'onglet Restes, pas dans Semaine (qui
    /// affiche déjà les jours des restes couverts par un plat).
    var emptyLeftoverSlots: [MealSlot] {
        guard let plan = currentResult?.plan else { return [] }
        return plan.timeline.mealSlots
            .filter { $0.isLeftoverSlot && plan.assignment(for: $0.id) == nil }
            .sorted { $0.order < $1.order }
    }

    /// Prompt de création de recette pour un jour de restes vide : utilise les
    /// ingrédients restants (jamais les restes de repas, qui n'ont pas leur
    /// place ici) pour proposer une recette au LLM.
    func leftoverSlotPromptText(for slot: MealSlot) -> String {
        let names = (currentResult?.leftovers.ingredientRemainders ?? [])
            .map { ingredientName($0.ingredientID) }
            .joined(separator: ", ")
        let input = RecipeCreationPromptInput(
            dishType: "Repas de restes (\(slot.meal.displayName.lowercased()))",
            requiredIngredients: names,
            servings: slot.persons,
            extraNotes: "Utilise en priorité les ingrédients restants ci-dessus pour vider le frigo ; limite les achats complémentaires à l'essentiel.")
        return RecipeCreationPromptBuilder.build(input)
    }

    /// Importe la recette renvoyée par le LLM ET l'assigne directement au jour
    /// des restes concerné (fonction dédiée : contrairement à un import
    /// classique, la recette ne reste jamais orpheline dans ce flux).
    @discardableResult
    func importRecipeForLeftoverSlot(fromJSON text: String, slotID: UUID) -> Recipe? {
        guard let recipe = importRecipe(fromJSON: text) else { return nil }
        editMeal(slotID: slotID, variantID: recipe.defaultVariantID)
        return recipe
    }

    // MARK: - Inventaire (frigo) & recettes possibles

    var inventory: [IngredientStock] {
        pantry.stock.sorted { ingredientName($0.ingredientID) < ingredientName($1.ingredientID) }
    }

    func inventoryQuantity(of ingredientID: UUID) -> Quantity? {
        pantry.quantity(of: ingredientID)
    }

    /// Besoin de consommation du planning courant pour cet ingrédient (issu
    /// des recettes de la semaine), converti dans `unit` pour rester cohérent
    /// avec l'affichage de la quantité en stock. `nil` si aucune recette
    /// planifiée cette semaine n'utilise cet ingrédient.
    func weeklyConsumption(for ingredientID: UUID, in unit: JustCuisineKit.Unit) -> Quantity? {
        guard let result = currentResult,
              let need = result.needs.first(where: { $0.ingredientID == ingredientID })?.totalNeeded else { return nil }
        let ing = catalog.ingredient(ingredientID)
        return try? JustCuisineKit.UnitConverter().convert(need, to: unit, densityGPerML: ing.densityGPerML)
    }

    /// Quantité que les courses de la semaine vont ajouter au stock de cet
    /// ingrédient, MÊME s'il n'est pas déclaré dans l'inventaire et MÊME sans
    /// conditionnement défini — pas réservé aux ingrédients « à paquets ».
    /// Additionne deux sources, chacune optionnelle :
    ///  - le surplus d'arrondi au conditionnement (ex. besoin de 300 g mais
    ///    achat de 2 paquets de 200 g -> 100 g resteront), reporté par
    ///    `PantryRoller` en fin de semaine ;
    ///  - un ajout manuel à la liste de courses (« Cuisiner mon frigo » ou le
    ///    « + » de l'onglet Courses) : comme aucune recette planifiée ne le
    ///    consomme cette semaine, il reste entièrement disponible.
    /// `nil` si rien n'est ajouté cette semaine.
    func weeklyAddition(for ingredientID: UUID) -> Quantity? {
        let converter = JustCuisineKit.UnitConverter()
        let ing = catalog.ingredient(ingredientID)
        var total: Quantity?

        if let surplus = currentResult?.shoppingList.items.first(where: { $0.ingredientID == ingredientID })?.surplus,
           surplus.value > 0 {
            total = surplus
        }
        if let extra = manualExtras.first(where: { $0.ingredientID == ingredientID }) {
            if let existing = total {
                total = try? converter.add(existing, extra.quantity, densityGPerML: ing.densityGPerML)
            } else {
                total = extra.quantity
            }
        }
        return total
    }

    /// Évolution du stock d'un ingrédient SUR LA SEMAINE COURANTE, pour
    /// affichage dans l'onglet Inventaire (bilan « ce qu'on mange » vs « ce
    /// qu'on paye »). La quantité en inventaire reste la valeur déclarée par
    /// l'utilisateur (départ de semaine, inchangée tant qu'il ne la modifie pas
    /// ou que la semaine ne bascule pas — cf. `PantryRoller`) : ceci n'est
    /// qu'une PROJECTION affichée, jamais persistée.
    ///
    /// Bilan massique : fin de semaine = départ + racheté − consommé +
    /// ajustement personnel. Le « racheté » vient de la liste de courses (peut
    /// dépasser le strict nécessaire si le conditionnement arrondit au
    /// paquet) ; le « consommé » est le besoin brut des recettes planifiées,
    /// indépendamment de ce qui a dû être acheté ou non ; l'« ajustement
    /// personnel » est l'écart ponctuel déclaré par l'utilisateur (ex. « j'ai
    /// mangé une baguette de plus »), positif ou négatif.
    func inventoryWeeklyDelta(for ingredientID: UUID) -> Quantity? {
        guard let start = inventoryQuantity(of: ingredientID) else { return nil }
        let converter = JustCuisineKit.UnitConverter()
        let ing = catalog.ingredient(ingredientID)
        let consumed = currentResult?.needs.first { $0.ingredientID == ingredientID }?.totalNeeded
        let bought = currentResult?.shoppingList.items.first { $0.ingredientID == ingredientID }?.toBuy
        let personal = personalAdjustment(for: ingredientID)
        guard consumed != nil || bought != nil || personal != nil else { return nil }
        let consumedInUnit: Quantity? = consumed.flatMap { try? converter.convert($0, to: start.unit, densityGPerML: ing.densityGPerML) }
        let boughtInUnit: Quantity? = bought.flatMap { try? converter.convert($0, to: start.unit, densityGPerML: ing.densityGPerML) }
        let personalInUnit: Quantity? = personal.flatMap { try? converter.convert($0, to: start.unit, densityGPerML: ing.densityGPerML) }
        let delta = (boughtInUnit?.value ?? 0) - (consumedInUnit?.value ?? 0) + (personalInUnit?.value ?? 0)
        guard delta != 0 else { return nil }
        return Quantity(delta, start.unit)
    }

    /// Quantité estimée en fin de semaine (départ + delta, jamais négative).
    func inventoryProjectedEndOfWeek(for ingredientID: UUID) -> Quantity? {
        guard let start = inventoryQuantity(of: ingredientID) else { return nil }
        guard let delta = inventoryWeeklyDelta(for: ingredientID) else { return start }
        return Quantity(max(0, start.value + delta.value), start.unit)
    }

    func setInventory(_ ingredientID: UUID, quantity: Quantity?) {
        var stock = pantry.stock.filter { $0.ingredientID != ingredientID }
        if let q = quantity, q.value > 0 {
            stock.append(IngredientStock(ingredientID: ingredientID, quantity: q))
        }
        pantry = Pantry(stock: stock)
        persistSettings()
        // Cohérence globale : la modification du frigo se répercute immédiatement
        // sur les courses, le budget et les restes du plan courant (sans changer
        // le menu — la régénération reste une action explicite de l'utilisateur).
        refreshDerived()
    }

    func clearInventory() {
        pantry = Pantry()
        persistSettings()
        refreshDerived()
    }

    /// Ingrédients disponibles = inventaire du frigo (hors entrées périmées) +
    /// surplus d'emballage courant.
    var availableIngredients: [UUID: Quantity] {
        var dict: [UUID: Quantity] = [:]
        let today = CalendarUtil.startOfDay(Date())
        for stock in pantry.stock where stock.expiryDate == nil || stock.expiryDate! >= today {
            dict[stock.ingredientID] = stock.quantity
        }
        let converter = JustCuisineKit.UnitConverter()
        if let remainders = currentResult?.leftovers.ingredientRemainders {
            for remainder in remainders {
                if let existing = dict[remainder.ingredientID] {
                    dict[remainder.ingredientID] = (try? converter.add(existing, remainder.quantity)) ?? existing
                } else {
                    dict[remainder.ingredientID] = remainder.quantity
                }
            }
        }
        return dict
    }

    func recipeMatches() -> [RecipeMatch] {
        coordinator.matchRecipes(available: availableIngredients, threshold: preferences.leftoverMatchThreshold)
    }

    // MARK: - Ajouts manuels aux courses

    func addExtra(ingredientID: UUID, quantity: Quantity) {
        if let idx = manualExtras.firstIndex(where: { $0.ingredientID == ingredientID }),
           let sum = try? JustCuisineKit.UnitConverter().add(manualExtras[idx].quantity, quantity) {
            manualExtras[idx] = ShoppingExtra(id: manualExtras[idx].id, ingredientID: ingredientID, quantity: sum)
        } else if !manualExtras.contains(where: { $0.ingredientID == ingredientID }) {
            manualExtras.append(ShoppingExtra(ingredientID: ingredientID, quantity: quantity))
        }
        ManualExtrasStore.save(manualExtras)
    }

    /// Ajoute aux courses tous les ingrédients manquants d'une recette. Retour : nombre ajouté.
    @discardableResult
    func addMissingToShopping(_ match: RecipeMatch) -> Int {
        var added = 0
        for missing in match.missing where missing.quantity.value > 0 {
            addExtra(ingredientID: missing.ingredientID, quantity: missing.quantity)
            added += 1
        }
        return added
    }

    func removeExtra(_ id: UUID) {
        guard let removed = manualExtras.first(where: { $0.id == id }) else { return }
        manualExtras.removeAll { $0.id == id }
        ManualExtrasStore.save(manualExtras)
        // Un ajout manuel retiré n'a plus de raison de rester coché — évite
        // qu'un même ingrédient réajouté plus tard apparaisse déjà coché.
        uncheck(removed.ingredientID)
    }

    func clearExtras() {
        let removedIDs = manualExtras.map(\.ingredientID)
        manualExtras = []
        ManualExtrasStore.save(manualExtras)
        removedIDs.forEach(uncheck)
    }

    // MARK: - Coches de la liste de courses (fonctionnalité additive)

    func isChecked(_ ingredientID: UUID) -> Bool { checkedIngredientIDs.contains(ingredientID) }

    func toggleChecked(_ ingredientID: UUID) {
        if checkedIngredientIDs.contains(ingredientID) {
            checkedIngredientIDs.remove(ingredientID)
        } else {
            checkedIngredientIDs.insert(ingredientID)
        }
        weeklyUIStatePlanID = currentResult?.shoppingList.generatedForPlanID
        persistWeeklyUIState()
    }

    private func uncheck(_ ingredientID: UUID) {
        guard checkedIngredientIDs.remove(ingredientID) != nil else { return }
        persistWeeklyUIState()
    }

    // MARK: - Ajustement personnel du stock (fonctionnalité additive)

    /// Tous les événements de la semaine pour cet ingrédient, du plus récent
    /// au plus ancien (pour un petit historique dans `PersonalAdjustmentSheet`).
    func personalAdjustmentEvents(for ingredientID: UUID) -> [PersonalAdjustmentEvent] {
        personalAdjustments.filter { $0.ingredientID == ingredientID }.sorted { $0.date > $1.date }
    }

    /// Quantité signée EFFECTIVE de l'ajustement personnel : la SOMME de tous
    /// les événements de la semaine pour cet ingrédient (achat surprise, puis
    /// grignotage, puis nouvel achat… tout s'additionne), convertie dans
    /// l'unité par défaut de l'ingrédient. `nil` si aucun événement.
    func personalAdjustment(for ingredientID: UUID) -> Quantity? {
        let events = personalAdjustmentEvents(for: ingredientID)
        guard !events.isEmpty else { return nil }
        let converter = JustCuisineKit.UnitConverter()
        let ing = catalog.ingredient(ingredientID)
        var total = Quantity(0, ing.defaultUnit)
        for event in events {
            guard let converted = try? converter.convert(event.quantity, to: total.unit, densityGPerML: ing.densityGPerML) else { continue }
            total = Quantity(total.value + converted.value, total.unit)
        }
        return total
    }

    /// Enregistre un NOUVEL événement pour cet ingrédient — s'ADDITIONNE aux
    /// éventuels événements déjà présents cette semaine, ne les remplace
    /// jamais. C'est ainsi qu'on peut déclarer plusieurs ajustements dans la
    /// même semaine (ex. +40 g, puis -60 g, puis +30 g -> total +10 g).
    func addPersonalAdjustment(_ ingredientID: UUID, quantity: Quantity, note: String? = nil) {
        guard quantity.value != 0 else { return }
        personalAdjustments.append(PersonalAdjustmentEvent(ingredientID: ingredientID, quantity: quantity, note: note))
        weeklyUIStatePlanID = currentResult?.shoppingList.generatedForPlanID
        persistWeeklyUIState()
    }

    func removePersonalAdjustmentEvent(_ id: UUID) {
        personalAdjustments.removeAll { $0.id == id }
        persistWeeklyUIState()
    }

    /// Retire TOUS les événements de la semaine pour cet ingrédient (remet
    /// l'ajustement personnel à zéro).
    func clearPersonalAdjustments(_ ingredientID: UUID) {
        personalAdjustments.removeAll { $0.ingredientID == ingredientID }
        persistWeeklyUIState()
    }

    /// Quantité que les courses de la semaine ET l'ajustement personnel vont,
    /// ENSEMBLE, ajouter au stock de cet ingrédient (peut être négatif si
    /// l'ajustement personnel dépasse l'ajout des courses). C'est cette somme
    /// qui doit s'afficher dans les vues agrégées (listes) ; le détail
    /// (`IngredientDetailSheet`) sépare les deux portions. `nil` si rien à
    /// signaler.
    func combinedWeeklyAddition(for ingredientID: UUID) -> Quantity? {
        let converter = JustCuisineKit.UnitConverter()
        let ing = catalog.ingredient(ingredientID)
        var total = weeklyAddition(for: ingredientID)
        if let personal = personalAdjustment(for: ingredientID) {
            if let existing = total {
                total = try? converter.add(existing, personal, densityGPerML: ing.densityGPerML)
            } else {
                total = personal
            }
        }
        return total
    }

    // MARK: - Édition du référentiel

    func saveRecipe(_ recipe: Recipe) {
        if let idx = recipes.firstIndex(where: { $0.id == recipe.id }) {
            recipes[idx] = recipe
        } else {
            recipes.append(recipe)
        }
        upsertStoredRecipe(recipe)
        rebuildCoordinator()
        saveContext()
    }

    func deleteRecipe(_ id: UUID) {
        recipes.removeAll { $0.id == id }
        if let stored = fetchStoredRecipe(id) { modelContext.delete(stored) }
        rebuildCoordinator()
        saveContext()
    }

    /// Supprime toutes les recettes de base (fournies par l'app) en une action.
    /// Les recettes créées par l'utilisateur sont conservées intactes.
    func deleteBuiltInRecipes() {
        let builtInIDs = recipes.filter { $0.isBuiltIn }.map { $0.id }
        guard !builtInIDs.isEmpty else { return }
        recipes.removeAll { $0.isBuiltIn }
        for id in builtInIDs {
            if let stored = fetchStoredRecipe(id) { modelContext.delete(stored) }
        }
        rebuildCoordinator()
        saveContext()
    }

    func saveIngredient(_ ingredient: Ingredient) {
        if let idx = ingredients.firstIndex(where: { $0.id == ingredient.id }) {
            ingredients[idx] = ingredient
        } else {
            ingredients.append(ingredient)
        }
        upsertStoredIngredient(ingredient)
        rebuildCoordinator()
        saveContext()
    }

    func persistSettings() {
        if let settings = fetchSettings() {
            settings.apply(template: template, preferences: preferences, equipment: equipment, pantry: pantry,
                            lastRolledWeekStart: lastRolledWeekStart)
        } else {
            modelContext.insert(StoredSettings(
                templateData: AppJSON.encode(template),
                preferencesData: AppJSON.encode(preferences),
                equipmentData: AppJSON.encode(equipment),
                pantryData: AppJSON.encode(pantry),
                lastRolledWeekStart: lastRolledWeekStart))
        }
        saveContext()
    }

    // MARK: - Import / Export JSON

    func makeExportBundle() -> ExportBundle {
        ExportBundle(
            ingredients: ingredients, recipes: recipes, template: template,
            preferences: preferences, equipment: equipment,
            pantry: pantry, plans: currentResult.map { [$0.plan] } ?? [])
    }

    func importBundle(_ bundle: ExportBundle) {
        // Remplace intégralement l'état existant.
        for stored in (try? modelContext.fetch(FetchDescriptor<StoredIngredient>())) ?? [] { modelContext.delete(stored) }
        for stored in (try? modelContext.fetch(FetchDescriptor<StoredRecipe>())) ?? [] { modelContext.delete(stored) }
        for stored in (try? modelContext.fetch(FetchDescriptor<StoredPlan>())) ?? [] { modelContext.delete(stored) }

        ingredients = bundle.ingredients
        recipes = bundle.recipes
        template = bundle.template
        preferences = bundle.preferences
        equipment = bundle.equipment
        pantry = bundle.pantry ?? Pantry()

        for i in ingredients { modelContext.insert(StoredIngredient(i)) }
        for r in recipes { modelContext.insert(StoredRecipe(r)) }
        persistSettings()
        rebuildCoordinator()

        if let plan = bundle.plans.last {
            reassemble(from: plan)
        } else {
            generate()
        }
        saveContext()
    }

    // MARK: - SwiftData helpers

    private func fetchSettings() -> StoredSettings? {
        (try? modelContext.fetch(FetchDescriptor<StoredSettings>()))?.first
    }

    private func fetchLatestPlan() -> StoredPlan? {
        var d = FetchDescriptor<StoredPlan>(sortBy: [SortDescriptor(\.generatedAt, order: .reverse)])
        d.fetchLimit = 1
        return (try? modelContext.fetch(d))?.first
    }

    private func fetchStoredRecipe(_ id: UUID) -> StoredRecipe? {
        (try? modelContext.fetch(FetchDescriptor<StoredRecipe>(predicate: #Predicate { $0.id == id })))?.first
    }

    private func fetchStoredIngredient(_ id: UUID) -> StoredIngredient? {
        (try? modelContext.fetch(FetchDescriptor<StoredIngredient>(predicate: #Predicate { $0.id == id })))?.first
    }

    private func upsertStoredRecipe(_ recipe: Recipe) {
        if let stored = fetchStoredRecipe(recipe.id) { stored.update(from: recipe) }
        else { modelContext.insert(StoredRecipe(recipe)) }
    }

    private func upsertStoredIngredient(_ ingredient: Ingredient) {
        if let stored = fetchStoredIngredient(ingredient.id) { stored.update(from: ingredient) }
        else { modelContext.insert(StoredIngredient(ingredient)) }
    }

    private func persist(plan: WeeklyPlan) {
        modelContext.insert(StoredPlan(plan))
        saveContext()
    }

    private func saveContext() {
        do { try modelContext.save() }
        catch { lastError = "\(String(localized: "Sauvegarde impossible")) : \(error)" }
    }
}
