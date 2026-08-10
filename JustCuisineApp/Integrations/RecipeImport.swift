import Foundation
import JustCuisineKit

// MARK: - Import de recette depuis Raccourcis / partage
//
// Les App Intents ne touchent pas SwiftData : ils déposent une demande dans une
// file (fichier JSON). L'app draine cette file à son ouverture et crée les
// recettes. Robuste quel que soit le process d'exécution de l'intent.

/// Demande d'import en attente.
struct PendingImport: Codable {
    enum Kind: String, Codable { case url, json }
    let kind: Kind
    var title: String?
    var url: String?
    var json: String?
}

enum PendingImportStore {
    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("JustCuisine", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("pending_imports.json")
    }

    static func append(_ item: PendingImport) {
        var items = readAll()
        items.append(item)
        try? AppJSON.encoder.encode(items).write(to: fileURL, options: .atomic)
    }

    static func drain() -> [PendingImport] {
        let items = readAll()
        try? FileManager.default.removeItem(at: fileURL)
        return items
    }

    private static func readAll() -> [PendingImport] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return AppJSON.decode([PendingImport].self, from: data) ?? []
    }
}

// Note : le schéma d'import `RecipeImportDTO` vit désormais dans JustCuisineKit
// (Domain/RecipeImportDTO.swift), pour être partagé avec le générateur de prompt.

extension AppEnvironment {
    /// Draine la file des demandes en attente (appelé à l'ouverture de l'app).
    /// N'ajoute que des recettes : ne régénère jamais le planning courant.
    func processPendingImports() {
        let items = PendingImportStore.drain()
        guard !items.isEmpty else { return }
        for item in items {
            switch item.kind {
            case .url:
                if let raw = item.url, let url = URL(string: raw) {
                    addRecipeFromURL(title: item.title ?? (url.host ?? String(localized: "Nouvelle recette")), url: url)
                }
            case .json:
                if let json = item.json, let data = json.data(using: .utf8),
                   let dto = AppJSON.decode(RecipeImportDTO.self, from: data) {
                    importRecipe(dto: dto)
                }
            }
        }
    }

    /// Crée une recette minimale (titre + lien vidéo) — l'utilisateur complète ensuite.
    func addRecipeFromURL(title: String, url: URL) {
        let variant = RecipeVariant(
            label: "A", ingredients: [], servingsBase: 2,
            activePrepTime: TimeSpan(15), totalTime: TimeSpan(30), videoURL: url)
        let recipe = Recipe(name: title, variants: [variant], defaultVariantID: variant.id)
        saveRecipe(recipe)
    }

    /// Importe une recette décrite au format externe (ingrédients par nom).
    /// Retourne la recette créée (pour confirmation UI).
    @discardableResult
    func importRecipe(dto: RecipeImportDTO) -> Recipe {
        var recipeIngredients: [RecipeIngredient] = []
        for di in dto.ingredients ?? [] {
            let unit = Self.resolveUnit(di.unit)
            let ingredient = resolveOrCreateIngredient(name: di.name, unit: unit)
            let amount = Decimal(di.amount ?? 1)
            recipeIngredients.append(RecipeIngredient(ingredientID: ingredient.id, quantity: Quantity(amount, unit)))
        }
        // La note est une évaluation PERSONNELLE : une recette importée arrive
        // « Non noté » (tag système), à charge pour l'utilisateur de l'évaluer.
        let variant = RecipeVariant(
            label: "A",
            ingredients: recipeIngredients,
            servingsBase: dto.servings ?? 2,
            activePrepTime: TimeSpan(dto.activeMinutes ?? 15),
            totalTime: TimeSpan(dto.totalMinutes ?? 30),
            shelfLifeDays: dto.shelfLifeDays,
            rating: nil,
            steps: (dto.steps ?? []).map { $0.domainStep },
            videoURL: dto.videoURL.flatMap { URL(string: $0) },
            notes: dto.notes)
        let recipe = Recipe(name: dto.name, variants: [variant], defaultVariantID: variant.id,
                            tags: Set(dto.tags ?? []))
        saveRecipe(recipe)
        return recipe
    }

    /// Importe depuis une chaîne JSON (peut contenir du texte autour du JSON).
    /// Retourne la recette créée, ou nil si illisible.
    @discardableResult
    func importRecipe(fromJSON text: String) -> Recipe? {
        guard let data = Self.extractJSON(from: text),
              let dto = AppJSON.decode(RecipeImportDTO.self, from: data) else { return nil }
        return importRecipe(dto: dto)
    }

    /// Extrait le premier objet JSON `{ … }` d'un texte (les LLM ajoutent parfois du texte autour).
    static func extractJSON(from text: String) -> Data? {
        if let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end {
            return String(text[start...end]).data(using: .utf8)
        }
        return text.data(using: .utf8)
    }

    // MARK: - Collections de recettes (partage entre utilisateurs)

    /// Construit une collection partageable à partir d'un sous-ensemble de recettes,
    /// en y joignant les ingrédients référencés (pour la résolution à l'import).
    func makeRecipeCollection(recipes: [Recipe], title: String? = nil) -> RecipeCollection {
        let ingredientIDs = Set(recipes.flatMap { $0.variants.flatMap { $0.ingredients.map(\.ingredientID) } })
        let referenced = ingredients.filter { ingredientIDs.contains($0.id) }
        return RecipeCollection(title: title, recipes: recipes, ingredients: referenced)
    }

    /// Bilan d'un import (pour informer l'utilisateur).
    struct ImportSummary: Equatable {
        var imported: Int = 0
        var duplicateNames: [String] = []
        var hasDuplicates: Bool { !duplicateNames.isEmpty }
    }

    /// Point d'entrée d'un fichier reçu (AirDrop, Fichiers, Mail…). Décode une
    /// collection JustCuisine puis route : 1 recette → import automatique ;
    /// plusieurs → écran de sélection. Renvoie `false` si le fichier n'est pas
    /// une collection lisible, pour que l'appelant puisse le signaler.
    @discardableResult
    func handleIncomingFile(_ url: URL) -> Bool {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url),
              let collection = AppJSON.decode(RecipeCollection.self, from: data) else {
            incomingFileError = String(localized: "Ce fichier n'a pas pu être lu comme une collection de recettes JustCuisine. Demandez à l'expéditeur de le repartager depuis l'onglet Recettes ▸ Partager (JustCuisine).")
            return false
        }
        // Un fichier ouvert depuis l'extérieur arrive souvent pendant que l'app
        // se réveille et/ou qu'une feuille se ferme : on passe par la voie
        // temporisée, sinon l'écran de sélection peut être ignoré par iOS.
        receiveCollection(collection, afterDismissingModal: true)
        return true
    }

    /// Route une collection reçue selon son nombre de recettes.
    ///
    /// `afterDismissingModal` diffère la présentation de quelques dixièmes de
    /// seconde. C'est indispensable quand l'appel suit la fermeture d'une autre
    /// modale (feuille « Importer un JSON », sélecteur de fichiers, ouverture
    /// depuis AirDrop) : iOS ignore purement et simplement une présentation
    /// demandée pendant qu'une autre est en train de disparaître — l'écran de
    /// sélection, ou le bilan d'import, ne s'affichait alors jamais et l'import
    /// semblait « ne rien faire ».
    func receiveCollection(_ collection: RecipeCollection, afterDismissingModal: Bool = false) {
        guard afterDismissingModal else { deliver(collection); return }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: Self.modalHandoffDelay)
            self?.deliver(collection)
        }
    }

    private func deliver(_ collection: RecipeCollection) {
        if collection.recipes.count <= 1 {
            lastImportSummary = importRecipeCollection(collection)   // import automatique
        } else {
            incomingCollection = collection                          // → écran de sélection
        }
    }

    /// Publie le bilan d'un import une fois la modale courante refermée (même
    /// contrainte de présentation que ci-dessus).
    func presentImportSummary(_ summary: ImportSummary, afterDismissingModal: Bool = false) {
        guard afterDismissingModal else { lastImportSummary = summary; return }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: Self.modalHandoffDelay)
            self?.lastImportSummary = summary
        }
    }

    /// Délai laissé à iOS pour terminer la fermeture d'une modale avant d'en
    /// présenter une autre (~0,45 s : au-delà de l'animation standard de 0,35 s).
    static var modalHandoffDelay: UInt64 { 450_000_000 }

    /// Importe une collection en FUSIONNANT (jamais d'écrasement). Les ingrédients
    /// sont dédupliqués par nom ; les recettes reçoivent de nouveaux identifiants ;
    /// les médias locaux (photo/vidéo) sont ignorés (fichiers non partagés) ; liens
    /// vidéo, icône et tags conservés. Les recettes importées reçoivent `addedAt`
    /// (tag système « Ajout récent ») et, si un nom identique existe déjà, le suffixe
    /// « (importé) » — jamais d'écrasement. `selecting` limite l'import à un
    /// sous-ensemble (par id de recette dans la collection). Retourne un bilan.
    @discardableResult
    func importRecipeCollection(_ collection: RecipeCollection, selecting selected: Set<UUID>? = nil) -> ImportSummary {
        let chosen = collection.recipes.filter { selected?.contains($0.id) ?? true }
        guard !chosen.isEmpty else { return ImportSummary() }

        // N'importer que les ingrédients réellement référencés par les recettes choisies.
        let neededIngredientIDs = Set(chosen.flatMap { $0.variants.flatMap { $0.ingredients.map(\.ingredientID) } })

        var idMap: [UUID: UUID] = [:]   // id ingrédient importé -> id local
        for imported in collection.ingredients where neededIngredientIDs.contains(imported.id) {
            if let existing = ingredients.first(where: { $0.name.localizedCaseInsensitiveCompare(imported.name) == .orderedSame }) {
                idMap[imported.id] = existing.id
            } else {
                let newIngredient = Ingredient(
                    id: UUID(), name: imported.name, category: imported.category,
                    defaultUnit: imported.defaultUnit, isStaple: imported.isStaple,
                    packaging: imported.packaging, densityGPerML: imported.densityGPerML,
                    unitPrice: imported.unitPrice, notes: imported.notes)
                saveIngredient(newIngredient)
                idMap[imported.id] = newIngredient.id
            }
        }

        var summary = ImportSummary()
        let existingNames = Set(recipes.map { $0.name.lowercased() })
        for rec in chosen {
            var variantIDMap: [UUID: UUID] = [:]
            let newVariants = rec.variants.map { v -> RecipeVariant in
                let newVID = UUID()
                variantIDMap[v.id] = newVID
                let remapped = v.ingredients.map { ri in
                    RecipeIngredient(ingredientID: idMap[ri.ingredientID] ?? ri.ingredientID,
                                     quantity: ri.quantity, optional: ri.optional, note: ri.note)
                }
                // La note du partageur n'est pas reprise : c'est une évaluation
                // personnelle. La recette importée arrive « Non noté ».
                return RecipeVariant(
                    id: newVID, label: v.label, ingredients: remapped, servingsBase: v.servingsBase,
                    activePrepTime: v.activePrepTime, activePrepTimeOverride: v.activePrepTimeOverride,
                    totalTime: v.totalTime, shelfLifeDays: v.shelfLifeDays, rating: nil,
                    constraints: v.constraints, steps: v.steps,
                    video: nil, videoURL: v.videoURL, imageRef: nil, notes: v.notes)
            }
            let newDefault = variantIDMap[rec.defaultVariantID] ?? newVariants.first?.id ?? UUID()
            let isDuplicate = existingNames.contains(rec.name.lowercased())
            let name = isDuplicate ? "\(rec.name) (importé)" : rec.name
            if isDuplicate { summary.duplicateNames.append(rec.name) }
            // Recette reçue : jamais « de base », datée pour « Ajout récent ».
            let newRecipe = Recipe(
                id: UUID(), name: name, variants: newVariants, defaultVariantID: newDefault,
                isFavorite: false, isArchived: false, tags: rec.tags, icon: rec.icon,
                isBuiltIn: false, addedAt: Date())
            saveRecipe(newRecipe)
            summary.imported += 1
        }
        return summary
    }

    /// Résout un ingrédient par nom (insensible à la casse), ou le crée. Interne :
    /// réutilisé par la file de commandes des Raccourcis.
    func resolveOrCreateIngredient(name: String, unit: JustCuisineKit.Unit) -> Ingredient {
        if let existing = ingredients.first(where: { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) {
            return existing
        }
        let ingredient = Ingredient(name: name, category: .other, defaultUnit: unit)
        saveIngredient(ingredient)
        return ingredient
    }

    static func resolveUnit(_ string: String?) -> JustCuisineKit.Unit {
        switch (string ?? "").lowercased() {
        case "g", "gram", "gramme", "grammes": return Units.gram
        case "kg", "kilogram", "kilo": return Units.kilogram
        case "ml", "milliliter": return Units.milliliter
        case "l", "liter", "litre": return Units.liter
        case "tbsp", "cs", "cuillère à soupe", "c. à s.": return Units.tablespoon
        case "tsp", "cc", "cuillère à café", "c. à c.": return Units.teaspoon
        default: return Units.piece
        }
    }
}
