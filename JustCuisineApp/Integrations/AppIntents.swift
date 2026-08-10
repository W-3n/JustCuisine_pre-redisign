import AppIntents
import Foundation

// MARK: - App Intents (Raccourcis / Siri) — pilier d'automatisation (Étape 6 §5)
//
// Deux familles :
//  • CONSULTATION : lisent l'instantané précalculé (IntentSnapshotStore). Aucune
//    logique métier dupliquée. Données quasi complètes : repas, restes, courses,
//    inventaire, recettes, réglages, équipement, budget.
//  • MUTATION : déposent une commande dans une file (PendingCommandStore) que
//    l'app applique à son ouverture. Permet de créer/modifier/supprimer des
//    recettes, gérer les ingrédients et l'inventaire — SANS JSON.
//
// Philosophie : chaîner Inventaire → prompt → LLM → JSON → création automatique
// → ajout au planning, entièrement depuis l'app Raccourcis.

// MARK: Types partagés

/// Unités proposées dans les Raccourcis (picker).
enum ShortcutUnit: String, AppEnum, CaseIterable {
    case gram = "g", kilogram = "kg", milliliter = "ml", liter = "l"
    case piece = "piece", tablespoon = "tbsp", teaspoon = "tsp"

    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Unité")
    static var caseDisplayRepresentations: [ShortcutUnit: DisplayRepresentation] = [
        .gram: "grammes (g)", .kilogram: "kilos (kg)", .milliliter: "millilitres (ml)",
        .liter: "litres (l)", .piece: "pièces", .tablespoon: "c. à soupe", .teaspoon: "c. à café"]
}

/// Filtre de la liste des recettes.
enum RecipeFilter: String, AppEnum, CaseIterable {
    case all, favorites, archived, base

    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Filtre")
    static var caseDisplayRepresentations: [RecipeFilter: DisplayRepresentation] = [
        .all: "Toutes", .favorites: "Favorites", .archived: "Archivées", .base: "Recettes de base"]
}

// MARK: - Consultation

struct ExportShoppingListIntent: AppIntent {
    static var title: LocalizedStringResource = "Exporter la liste de courses"
    static var description = IntentDescription("Envoie les ingrédients de la semaine dans l'app Rappels.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let snapshot = IntentSnapshotStore.read(), !snapshot.shoppingLines.isEmpty else {
            return .result(dialog: "Aucune liste de courses. Génère d'abord un planning dans JustCuisine.")
        }
        let count = try await RemindersExporter.export(lines: snapshot.shoppingLines)
        return .result(dialog: "\(String(format: String(localized: "%ld ingrédient(s) ajouté(s) à tes Rappels."), count))")
    }
}

struct ShowShoppingListIntent: AppIntent {
    static var title: LocalizedStringResource = "Afficher la liste de courses"
    static var description = IntentDescription("Renvoie les ingrédients à acheter cette semaine.")

    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        guard let s = IntentSnapshotStore.read(), !s.shoppingLines.isEmpty else {
            return .result(value: "", dialog: "Aucune liste de courses.")
        }
        let text = s.shoppingLines.map { "\($0.name) — \($0.quantity)" }.joined(separator: "\n")
        return .result(value: text, dialog: "\(s.shoppingLines.count) article(s) à acheter.")
    }
}

struct ShowLeftoversIntent: AppIntent {
    static var title: LocalizedStringResource = "Consulter les restes"
    static var description = IntentDescription("Affiche les restes à écouler cette semaine.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let snapshot = IntentSnapshotStore.read() else {
            return .result(dialog: "Aucun planning généré.")
        }
        if snapshot.leftoverLines.isEmpty {
            return .result(dialog: "Aucun reste prévu cette semaine.")
        }
        return .result(dialog: "Restes à écouler : \(snapshot.leftoverLines.joined(separator: ", ")).")
    }
}

struct LeftoverDayIntent: AppIntent {
    static var title: LocalizedStringResource = "Jour des restes"
    static var description = IntentDescription("Indique le jour prévu pour écouler les restes.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let day = IntentSnapshotStore.read()?.leftoverDay else {
            return .result(dialog: "Aucun jour des restes défini.")
        }
        return .result(dialog: "Jour des restes : \(day).")
    }
}

struct CopyRestesPromptIntent: AppIntent {
    static var title: LocalizedStringResource = "Copier le prompt des restes"
    static var description = IntentDescription("Copie un prompt prêt à coller dans un LLM externe.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        guard let snapshot = IntentSnapshotStore.read(), !snapshot.promptText.isEmpty else {
            return .result(value: "", dialog: "Aucun prompt disponible.")
        }
        Clipboard.copy(snapshot.promptText)
        return .result(value: snapshot.promptText, dialog: "Prompt copié dans le presse-papier.")
    }
}

struct MealOfDayIntent: AppIntent {
    static var title: LocalizedStringResource = "Repas du jour"
    static var description = IntentDescription("Affiche le prochain repas prévu.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let snapshot = IntentSnapshotStore.read() else {
            return .result(dialog: "Aucun planning généré.")
        }
        let startOfToday = Calendar.current.startOfDay(for: Date())
        guard let meal = snapshot.meals.first(where: { $0.date >= startOfToday }) else {
            return .result(dialog: "Aucun repas à venir.")
        }
        let df = DateFormatter()
        df.dateStyle = .full
        df.locale = Locale.autoupdatingCurrent
        return .result(dialog: "\(df.string(from: meal.date)) \(meal.mealLabel.lowercased()) : \(meal.recipe).")
    }
}

struct ShowInventoryIntent: AppIntent {
    static var title: LocalizedStringResource = "Consulter l'inventaire"
    static var description = IntentDescription("Liste les ingrédients déclarés dans votre frigo / placard.")

    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        guard let s = IntentSnapshotStore.read(), !s.inventory.isEmpty else {
            return .result(value: "", dialog: "Inventaire vide.")
        }
        let text = s.inventory.map { "\($0.name) — \($0.quantity)" }.joined(separator: "\n")
        return .result(value: text, dialog: "\(s.inventory.count) ingrédient(s) en stock.")
    }
}

struct ListRecipesIntent: AppIntent {
    static var title: LocalizedStringResource = "Lister les recettes"
    static var description = IntentDescription("Renvoie vos recettes (toutes, favorites ou archivées).")

    @Parameter(title: "Filtre", default: .all) var filter: RecipeFilter

    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        guard let s = IntentSnapshotStore.read() else {
            return .result(value: "", dialog: "Aucune donnée.")
        }
        let filtered = s.recipes.filter {
            switch filter {
            case .all: return !$0.isArchived
            case .favorites: return $0.isFavorite && !$0.isArchived
            case .archived: return $0.isArchived
            case .base: return $0.isBuiltIn && !$0.isArchived
            }
        }
        if filtered.isEmpty { return .result(value: "", dialog: "Aucune recette.") }
        let text = filtered.map { r -> String in
            let stars = r.rating.map { " (\($0)★)" } ?? ""
            return "\(r.name)\(stars)"
        }.joined(separator: "\n")
        return .result(value: text, dialog: "\(filtered.count) recette(s).")
    }
}

struct ShowSettingsIntent: AppIntent {
    static var title: LocalizedStringResource = "Mes réglages"
    static var description = IntentDescription("Résumé des réglages (personnes, budget, options).")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let s = IntentSnapshotStore.read()?.settings else {
            return .result(dialog: "Aucun réglage disponible.")
        }
        var parts = ["\(s.persons) personne(s)"]
        if s.budgetEnabled { parts.append("budget \(s.budgetLimit ?? "activé")") } else { parts.append("budget désactivé") }
        parts.append(s.antiRedundancy ? "anti-répétition activé" : "anti-répétition désactivé")
        return .result(dialog: "Réglages : \(parts.joined(separator: ", ")).")
    }
}

struct ShowEquipmentIntent: AppIntent {
    static var title: LocalizedStringResource = "Mon équipement"
    static var description = IntentDescription("Résumé de l'équipement de cuisine configuré.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let e = IntentSnapshotStore.read()?.equipment else {
            return .result(dialog: "Aucun équipement configuré.")
        }
        let home = e.homeCooking.isEmpty ? "aucun" : e.homeCooking.joined(separator: ", ")
        let reheat = e.awayReheat.isEmpty ? "aucun" : e.awayReheat.joined(separator: ", ")
        // `e.awayStorage` est déjà un libellé lisible : l'instantané le stocke
        // sous forme de texte (voir IntentSnapshotStore), pas sous forme d'enum.
        return .result(dialog: "Maison : \(home). Sur place : stockage \(e.awayStorage), réchauffage \(reheat).")
    }
}

// MARK: - Création de recette (lien, JSON, ou paramètres)

struct AddRecipeFromURLIntent: AppIntent {
    static var title: LocalizedStringResource = "Ajouter une recette depuis un lien"
    static var description = IntentDescription("Crée une recette (titre + lien vidéo) à compléter dans l'app.")

    @Parameter(title: "Lien de la vidéo") var url: URL
    @Parameter(title: "Titre (optionnel)", default: "") var title: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let clean = title.trimmingCharacters(in: .whitespaces)
        let name = clean.isEmpty ? (url.host ?? String(localized: "Nouvelle recette")) : clean
        PendingImportStore.append(PendingImport(kind: .url, title: name, url: url.absoluteString, json: nil))
        return .result(dialog: "Recette « \(name) » ajoutée. Ouvre JustCuisine pour la compléter.")
    }
}

struct ImportRecipeJSONIntent: AppIntent {
    static var title: LocalizedStringResource = "Importer une recette (JSON)"
    static var description = IntentDescription("Importe une recette au format JSON (ex. déduite par une IA à partir d'un lien).")

    @Parameter(title: "JSON de la recette") var json: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        PendingImportStore.append(PendingImport(kind: .json, title: nil, url: nil, json: json))
        return .result(dialog: "Recette reçue. Ouvre JustCuisine pour finaliser l'import.")
    }
}

struct CreateRecipeIntent: AppIntent {
    static var title: LocalizedStringResource = "Créer une recette"
    static var description = IntentDescription("Crée une recette à partir de champs simples, sans JSON. Ingrédients au format « Nom, quantité, unité ».")

    @Parameter(title: "Titre") var recipeTitle: String
    @Parameter(title: "Ingrédients (Nom, quantité, unité)") var ingredients: [String]
    @Parameter(title: "Portions", default: 2) var servings: Int
    @Parameter(title: "Temps actif (min)", default: 15) var activeMinutes: Int
    @Parameter(title: "Temps total (min)", default: 30) var totalMinutes: Int
    @Parameter(title: "Tags") var tags: [String]
    @Parameter(title: "Note (1-5)") var rating: Int?
    @Parameter(title: "Remarques") var notes: String?
    @Parameter(title: "Lien vidéo") var videoURL: URL?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        var cmd = PendingCommand(kind: .createRecipe)
        cmd.newTitle = recipeTitle
        cmd.ingredientLines = ingredients
        cmd.servings = servings
        cmd.activeMinutes = activeMinutes
        cmd.totalMinutes = totalMinutes
        cmd.tags = tags
        cmd.rating = rating
        cmd.notes = notes
        cmd.videoURL = videoURL?.absoluteString
        PendingCommandStore.append(cmd)
        return .result(dialog: "Recette « \(recipeTitle) » en file. Ouvre JustCuisine pour l'appliquer.")
    }
}

// MARK: - Modification de propriétés

struct UpdateRecipeIntent: AppIntent {
    static var title: LocalizedStringResource = "Modifier une recette"
    static var description = IntentDescription("Modifie les propriétés d'une recette existante (titre, temps, portions, note, tags, remarques, vidéo).")

    @Parameter(title: "Nom de la recette") var recipeName: String
    @Parameter(title: "Nouveau titre") var newTitle: String?
    @Parameter(title: "Portions") var servings: Int?
    @Parameter(title: "Temps actif (min)") var activeMinutes: Int?
    @Parameter(title: "Temps total (min)") var totalMinutes: Int?
    @Parameter(title: "Note (1-5)") var rating: Int?
    @Parameter(title: "Remarques") var notes: String?
    @Parameter(title: "Tags") var tags: [String]?
    @Parameter(title: "Lien vidéo") var videoURL: URL?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        var cmd = PendingCommand(kind: .updateRecipe)
        cmd.recipeName = recipeName
        cmd.newTitle = newTitle
        cmd.servings = servings
        cmd.activeMinutes = activeMinutes
        cmd.totalMinutes = totalMinutes
        cmd.rating = rating
        cmd.notes = notes
        cmd.tags = tags
        cmd.videoURL = videoURL?.absoluteString
        PendingCommandStore.append(cmd)
        return .result(dialog: "Modification de « \(recipeName) » en file. Ouvre JustCuisine pour l'appliquer.")
    }
}

struct DeleteRecipeIntent: AppIntent {
    static var title: LocalizedStringResource = "Supprimer une recette"
    static var description = IntentDescription("Supprime définitivement une recette.")

    @Parameter(title: "Nom de la recette") var recipeName: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        var cmd = PendingCommand(kind: .deleteRecipe); cmd.recipeName = recipeName
        PendingCommandStore.append(cmd)
        return .result(dialog: "Suppression de « \(recipeName) » en file. Ouvre JustCuisine pour l'appliquer.")
    }
}

struct DeleteBuiltInRecipesIntent: AppIntent {
    static var title: LocalizedStringResource = "Supprimer les recettes de base"
    static var description = IntentDescription("Supprime toutes les recettes fournies par JustCuisine. Vos recettes personnelles sont conservées.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        PendingCommandStore.append(PendingCommand(kind: .deleteBuiltIn))
        return .result(dialog: "Suppression des recettes de base en file. Ouvre JustCuisine pour l'appliquer.")
    }
}

struct ArchiveRecipeIntent: AppIntent {
    static var title: LocalizedStringResource = "Archiver une recette"
    static var description = IntentDescription("Archive une recette (retirée des propositions, conservée).")

    @Parameter(title: "Nom de la recette") var recipeName: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        var cmd = PendingCommand(kind: .archiveRecipe); cmd.recipeName = recipeName
        PendingCommandStore.append(cmd)
        return .result(dialog: "Archivage de « \(recipeName) » en file. Ouvre JustCuisine pour l'appliquer.")
    }
}

struct RestoreRecipeIntent: AppIntent {
    static var title: LocalizedStringResource = "Restaurer une recette"
    static var description = IntentDescription("Restaure une recette archivée.")

    @Parameter(title: "Nom de la recette") var recipeName: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        var cmd = PendingCommand(kind: .restoreRecipe); cmd.recipeName = recipeName
        PendingCommandStore.append(cmd)
        return .result(dialog: "Restauration de « \(recipeName) » en file. Ouvre JustCuisine pour l'appliquer.")
    }
}

struct SetFavoriteIntent: AppIntent {
    static var title: LocalizedStringResource = "Marquer une recette favorite"
    static var description = IntentDescription("Ajoute ou retire une recette des favorites.")

    @Parameter(title: "Nom de la recette") var recipeName: String
    @Parameter(title: "Favorite ?", default: true) var isFavorite: Bool

    func perform() async throws -> some IntentResult & ProvidesDialog {
        var cmd = PendingCommand(kind: .setFavorite); cmd.recipeName = recipeName; cmd.flag = isFavorite
        PendingCommandStore.append(cmd)
        let verb = isFavorite ? "ajout aux favorites" : "retrait des favorites"
        return .result(dialog: "\(verb.capitalized) de « \(recipeName) » en file. Ouvre JustCuisine pour l'appliquer.")
    }
}

// MARK: - Ingrédients d'une recette

struct AddIngredientIntent: AppIntent {
    static var title: LocalizedStringResource = "Ajouter un ingrédient à une recette"
    static var description = IntentDescription("Ajoute (ou met à jour) un ingrédient dans une recette.")

    @Parameter(title: "Nom de la recette") var recipeName: String
    @Parameter(title: "Ingrédient") var ingredientName: String
    @Parameter(title: "Quantité", default: 1) var amount: Double
    @Parameter(title: "Unité", default: .piece) var unit: ShortcutUnit

    func perform() async throws -> some IntentResult & ProvidesDialog {
        var cmd = PendingCommand(kind: .addIngredient)
        cmd.recipeName = recipeName; cmd.ingredientName = ingredientName
        cmd.amount = amount; cmd.unit = unit.rawValue
        PendingCommandStore.append(cmd)
        return .result(dialog: "Ajout de « \(ingredientName) » à « \(recipeName) » en file. Ouvre JustCuisine.")
    }
}

struct RemoveIngredientIntent: AppIntent {
    static var title: LocalizedStringResource = "Retirer un ingrédient d'une recette"
    static var description = IntentDescription("Retire un ingrédient d'une recette.")

    @Parameter(title: "Nom de la recette") var recipeName: String
    @Parameter(title: "Ingrédient") var ingredientName: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        var cmd = PendingCommand(kind: .removeIngredient)
        cmd.recipeName = recipeName; cmd.ingredientName = ingredientName
        PendingCommandStore.append(cmd)
        return .result(dialog: "Retrait de « \(ingredientName) » de « \(recipeName) » en file. Ouvre JustCuisine.")
    }
}

// MARK: - Inventaire & prix

struct SetInventoryIntent: AppIntent {
    static var title: LocalizedStringResource = "Définir un stock d'inventaire"
    static var description = IntentDescription("Déclare la quantité d'un ingrédient dans votre frigo / placard (0 pour retirer).")

    @Parameter(title: "Ingrédient") var ingredientName: String
    @Parameter(title: "Quantité", default: 0) var amount: Double
    @Parameter(title: "Unité", default: .piece) var unit: ShortcutUnit

    func perform() async throws -> some IntentResult & ProvidesDialog {
        var cmd = PendingCommand(kind: .setInventory)
        cmd.ingredientName = ingredientName; cmd.amount = amount; cmd.unit = unit.rawValue
        PendingCommandStore.append(cmd)
        return .result(dialog: "Stock de « \(ingredientName) » mis à jour en file. Ouvre JustCuisine pour l'appliquer.")
    }
}

struct SetIngredientPriceIntent: AppIntent {
    static var title: LocalizedStringResource = "Définir le prix d'un ingrédient"
    static var description = IntentDescription("Fixe le prix indicatif d'un ingrédient (par kg, L ou pièce selon son unité).")

    @Parameter(title: "Ingrédient") var ingredientName: String
    @Parameter(title: "Prix (par kg / L / pièce)") var price: Double

    func perform() async throws -> some IntentResult & ProvidesDialog {
        var cmd = PendingCommand(kind: .setIngredientPrice)
        cmd.ingredientName = ingredientName; cmd.price = price
        PendingCommandStore.append(cmd)
        return .result(dialog: "Prix de « \(ingredientName) » mis à jour en file. Ouvre JustCuisine pour l'appliquer.")
    }
}

// MARK: - Fourniture des raccourcis (Siri + widget Raccourcis)

struct JustCuisineShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: MealOfDayIntent(),
            phrases: ["Quel est mon prochain repas dans \(.applicationName)"],
            shortTitle: "Repas du jour", systemImageName: "fork.knife")
        AppShortcut(
            intent: ShowLeftoversIntent(),
            phrases: ["Quels sont mes restes dans \(.applicationName)"],
            shortTitle: "Mes restes", systemImageName: "arrow.3.trianglepath")
        AppShortcut(
            intent: ExportShoppingListIntent(),
            phrases: ["Exporte mes courses depuis \(.applicationName)"],
            shortTitle: "Courses vers Rappels", systemImageName: "cart")
        AppShortcut(
            intent: ShowInventoryIntent(),
            phrases: ["Qu'ai-je dans mon frigo selon \(.applicationName)"],
            shortTitle: "Mon inventaire", systemImageName: "refrigerator")
        AppShortcut(
            intent: ListRecipesIntent(),
            phrases: ["Liste mes recettes dans \(.applicationName)"],
            shortTitle: "Mes recettes", systemImageName: "book")
        AppShortcut(
            intent: CopyRestesPromptIntent(),
            phrases: ["Copie le prompt des restes de \(.applicationName)"],
            shortTitle: "Copier le prompt", systemImageName: "doc.on.clipboard")
        AppShortcut(
            intent: CreateRecipeIntent(),
            phrases: ["Crée une recette dans \(.applicationName)"],
            shortTitle: "Créer une recette", systemImageName: "plus.square.on.square")
        AppShortcut(
            intent: ImportRecipeJSONIntent(),
            phrases: ["Importe une recette JSON dans \(.applicationName)"],
            shortTitle: "Importer une recette", systemImageName: "square.and.arrow.down")
        AppShortcut(
            intent: SetInventoryIntent(),
            phrases: ["Mets à jour mon stock dans \(.applicationName)"],
            shortTitle: "Définir un stock", systemImageName: "tray.and.arrow.down")
        AppShortcut(
            intent: AddRecipeFromURLIntent(),
            phrases: ["Ajoute une recette depuis un lien dans \(.applicationName)"],
            shortTitle: "Recette depuis un lien", systemImageName: "link.badge.plus")
    }
}
