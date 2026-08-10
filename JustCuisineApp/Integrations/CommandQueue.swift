import Foundation
import JustCuisineKit

// MARK: - File de commandes des Raccourcis (mutations)
//
// Même principe que PendingImportStore : les App Intents ne touchent pas
// SwiftData. Ils déposent une commande dans une file (fichier JSON) que l'app
// draine à son ouverture / passage au premier plan. Robuste quel que soit le
// process d'exécution de l'intent, au prix d'un léger différé (transparent pour
// l'utilisateur : « ouvrez JustCuisine pour appliquer »).

/// Commande en attente. Un seul type porteur de champs optionnels : simple à
/// encoder et à faire évoluer sans casser la compatibilité.
struct PendingCommand: Codable {
    enum Kind: String, Codable {
        case createRecipe, updateRecipe, deleteRecipe, archiveRecipe, restoreRecipe
        case setFavorite, addIngredient, removeIngredient, setInventory, setIngredientPrice
        case deleteBuiltIn
    }
    let kind: Kind
    var recipeName: String?
    var newTitle: String?
    var ingredientName: String?
    var amount: Double?
    var unit: String?
    var tags: [String]?
    var rating: Int?
    var notes: String?
    var servings: Int?
    var activeMinutes: Int?
    var totalMinutes: Int?
    var videoURL: String?
    var flag: Bool?                 // valeur pour favori / archivage
    var ingredientLines: [String]?  // createRecipe : « Nom, quantité, unité »
    var price: Double?              // setIngredientPrice : prix par unité de référence

    init(kind: Kind) { self.kind = kind }
}

enum PendingCommandStore {
    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("JustCuisine", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("pending_commands.json")
    }

    static func append(_ item: PendingCommand) {
        var items = readAll()
        items.append(item)
        try? AppJSON.encoder.encode(items).write(to: fileURL, options: .atomic)
    }

    static func drain() -> [PendingCommand] {
        let items = readAll()
        try? FileManager.default.removeItem(at: fileURL)
        return items
    }

    private static func readAll() -> [PendingCommand] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return AppJSON.decode([PendingCommand].self, from: data) ?? []
    }
}

// MARK: - Application des commandes (côté app, avec accès SwiftData)

extension AppEnvironment {
    /// Draine et applique les commandes en attente. Appelé à l'ouverture / retour
    /// au premier plan, après processPendingImports.
    func processPendingCommands() {
        let commands = PendingCommandStore.drain()
        guard !commands.isEmpty else { return }
        for command in commands { apply(command) }
        // Recalcule courses/budget/restes du plan courant (l'inventaire ou les
        // recettes ont pu changer). Ne régénère jamais le menu.
        refreshDerived()
    }

    private func apply(_ c: PendingCommand) {
        switch c.kind {
        case .createRecipe: createRecipeFromCommand(c)
        case .updateRecipe: updateRecipeFromCommand(c)
        case .deleteRecipe: if let r = findRecipe(c.recipeName) { deleteRecipe(r.id) }
        case .archiveRecipe: setArchived(c.recipeName, true)
        case .restoreRecipe: setArchived(c.recipeName, false)
        case .setFavorite: setFavoriteByName(c.recipeName, c.flag ?? true)
        case .addIngredient: addIngredientFromCommand(c)
        case .removeIngredient: removeIngredientFromCommand(c)
        case .setInventory: setInventoryFromCommand(c)
        case .setIngredientPrice: setIngredientPriceFromCommand(c)
        case .deleteBuiltIn: deleteBuiltInRecipes()
        }
    }

    // MARK: Résolution par nom

    /// Recette par nom (insensible à la casse). Non-archivées prioritaires.
    func findRecipe(_ name: String?) -> Recipe? {
        guard let raw = name?.trimmingCharacters(in: .whitespaces), !raw.isEmpty else { return nil }
        let matches = recipes.filter { $0.name.localizedCaseInsensitiveCompare(raw) == .orderedSame }
        return matches.first(where: { !$0.isArchived }) ?? matches.first
    }

    private func findIngredient(_ name: String?) -> Ingredient? {
        guard let raw = name?.trimmingCharacters(in: .whitespaces), !raw.isEmpty else { return nil }
        return ingredients.first { $0.name.localizedCaseInsensitiveCompare(raw) == .orderedSame }
    }

    // MARK: Création par paramètres (sans JSON)

    private func createRecipeFromCommand(_ c: PendingCommand) {
        var items: [RecipeIngredient] = []
        for line in c.ingredientLines ?? [] {
            guard let parsed = Self.parseIngredientLine(line) else { continue }
            let unit = Self.resolveUnit(parsed.unit)
            let ing = resolveOrCreateIngredient(name: parsed.name, unit: unit)
            items.append(RecipeIngredient(ingredientID: ing.id, quantity: Quantity(Decimal(parsed.amount), unit)))
        }
        let rating = c.rating.flatMap { (1...5).contains($0) ? $0 : nil }
        let variant = RecipeVariant(
            label: "A", ingredients: items, servingsBase: c.servings ?? 2,
            activePrepTime: TimeSpan(c.activeMinutes ?? 15), totalTime: TimeSpan(c.totalMinutes ?? 30),
            rating: rating, videoURL: c.videoURL.flatMap { URL(string: $0) }, notes: c.notes)
        let name = (c.newTitle?.trimmingCharacters(in: .whitespaces)).flatMap { $0.isEmpty ? nil : $0 } ?? String(localized: "Nouvelle recette")
        let recipe = Recipe(name: name, variants: [variant], defaultVariantID: variant.id,
                            tags: Set(c.tags ?? []))
        saveRecipe(recipe)
    }

    // MARK: Mise à jour de propriétés

    private func updateRecipeFromCommand(_ c: PendingCommand) {
        guard let recipe = findRecipe(c.recipeName) else { return }
        var v = recipe.activeVariant
        if let s = c.servings { v = v.with(servingsBase: s) }
        if let a = c.activeMinutes { v = v.with(activePrepTime: TimeSpan(a)) }
        if let t = c.totalMinutes { v = v.with(totalTime: TimeSpan(t)) }
        if let r = c.rating, (1...5).contains(r) { v = v.with(rating: .some(r)) }
        if let n = c.notes { v = v.with(notes: .some(n)) }
        if let u = c.videoURL, let url = URL(string: u) { v = v.with(videoURL: .some(url)) }
        let newVariants = recipe.variants.map { $0.id == v.id ? v : $0 }
        var updated = recipe.with(variants: newVariants)
        if let title = c.newTitle?.trimmingCharacters(in: .whitespaces), !title.isEmpty {
            updated = updated.with(name: title)
        }
        if let tags = c.tags { updated = updated.with(tags: Set(tags)) }
        saveRecipe(updated)
    }

    private func setArchived(_ name: String?, _ value: Bool) {
        guard let recipe = findRecipe(name) else { return }
        saveRecipe(recipe.with(isArchived: value))
    }

    private func setFavoriteByName(_ name: String?, _ value: Bool) {
        guard let recipe = findRecipe(name) else { return }
        saveRecipe(recipe.with(isFavorite: value))
    }

    // MARK: Ingrédients d'une recette

    private func addIngredientFromCommand(_ c: PendingCommand) {
        guard let recipe = findRecipe(c.recipeName), let name = c.ingredientName else { return }
        let unit = Self.resolveUnit(c.unit)
        let ing = resolveOrCreateIngredient(name: name, unit: unit)
        var v = recipe.activeVariant
        var items = v.ingredients.filter { $0.ingredientID != ing.id }   // remplace si déjà présent
        items.append(RecipeIngredient(ingredientID: ing.id, quantity: Quantity(Decimal(c.amount ?? 1), unit)))
        v = v.with(ingredients: items)
        let newVariants = recipe.variants.map { $0.id == v.id ? v : $0 }
        saveRecipe(recipe.with(variants: newVariants))
    }

    private func removeIngredientFromCommand(_ c: PendingCommand) {
        guard let recipe = findRecipe(c.recipeName), let ing = findIngredient(c.ingredientName) else { return }
        var v = recipe.activeVariant
        v = v.with(ingredients: v.ingredients.filter { $0.ingredientID != ing.id })
        let newVariants = recipe.variants.map { $0.id == v.id ? v : $0 }
        saveRecipe(recipe.with(variants: newVariants))
    }

    // MARK: Inventaire & prix

    private func setInventoryFromCommand(_ c: PendingCommand) {
        let unit = Self.resolveUnit(c.unit)
        // Crée l'ingrédient si inconnu (l'utilisateur peut déclarer un stock d'un
        // produit non encore répertorié).
        let ing = resolveOrCreateIngredient(name: c.ingredientName ?? "", unit: unit)
        let amount = Decimal(c.amount ?? 0)
        setInventory(ing.id, quantity: amount > 0 ? Quantity(amount, unit) : nil)
    }

    private func setIngredientPriceFromCommand(_ c: PendingCommand) {
        guard let ing = findIngredient(c.ingredientName), let ref = c.price else { return }
        // `price` est un prix par unité de référence (€/kg, €/L, €/pièce) : on le
        // convertit vers le prix par unité par défaut stocké sur l'ingrédient.
        let factor: Decimal = (ing.defaultUnit.symbol == "g" || ing.defaultUnit.symbol == "ml") ? 1000 : 1
        let unitPrice = Money(Decimal(ref) / factor)
        let updated = Ingredient(
            id: ing.id, name: ing.name, category: ing.category, defaultUnit: ing.defaultUnit,
            isStaple: ing.isStaple, packaging: ing.packaging, densityGPerML: ing.densityGPerML,
            unitPrice: unitPrice, notes: ing.notes)
        saveIngredient(updated)
    }

    // MARK: Analyse d'une ligne d'ingrédient « Nom, quantité, unité »

    static func parseIngredientLine(_ line: String) -> (name: String, amount: Double, unit: String)? {
        let parts = line.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let name = parts.first, !name.isEmpty else { return nil }
        let amount = parts.count > 1
            ? (Double(parts[1].replacingOccurrences(of: ",", with: ".")) ?? 1)
            : 1
        let unit = parts.count > 2 ? parts[2] : "piece"
        return (name, amount, unit)
    }
}
