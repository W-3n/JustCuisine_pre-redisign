import Foundation
import JustCuisineKit

/// Helpers de présentation dérivés de l'état (lecture seule).
extension AppEnvironment {
    func recipeName(_ id: UUID) -> String {
        recipes.first { $0.id == id }?.name ?? "—"
    }

    func ingredientName(_ id: UUID) -> String {
        ingredients.first { $0.id == id }?.name ?? "—"
    }

    /// Ingrédient complet du référentiel (photo, notes, icône…), `nil` si
    /// introuvable (ex. référentiel modifié depuis). Utilisé pour afficher le
    /// détail d'un ingrédient depuis la liste de courses.
    func ingredient(_ id: UUID) -> Ingredient? {
        ingredients.first { $0.id == id }
    }

    /// Emoji personnalisé d'un ingrédient, s'il en possède un (sert de repère
    /// visuel, ex. dans l'export vers Rappels). `nil` sinon.
    func ingredientEmoji(_ id: UUID) -> String? {
        guard let icon = ingredients.first(where: { $0.id == id })?.icon,
              case .emoji(let e) = icon else { return nil }
        return e
    }

    func recipe(withID id: UUID) -> Recipe? {
        recipes.first { $0.id == id }
    }

    func variant(withID id: UUID) -> RecipeVariant? {
        for r in recipes {
            if let v = r.variants.first(where: { $0.id == id }) { return v }
        }
        return nil
    }

    /// Tags système (virtuels) applicables à une recette, dérivés de son état.
    /// « Non noté » = variante active sans note ; « Ajout récent » = ajoutée
    /// récemment. Non stockés : ils se mettent à jour automatiquement.
    func systemTags(for recipe: Recipe) -> Set<String> {
        var tags: Set<String> = []
        if recipe.activeVariant.rating == nil { tags.insert(SystemTag.unrated) }
        if let added = recipe.addedAt, Date().timeIntervalSince(added) <= SystemTag.recentWindow {
            tags.insert(SystemTag.recent)
        }
        return tags
    }

    /// Tags effectifs = tags utilisateur + tags système virtuels.
    func effectiveTags(_ recipe: Recipe) -> Set<String> {
        recipe.tags.union(systemTags(for: recipe))
    }

    /// Tous les tags distincts (recettes non archivées), triés — style Bear.
    /// Inclut les tags système présents sur au moins une recette. Mémoïsé (voir
    /// `cachedAllTags` dans AppEnvironment) : cette propriété est relue plusieurs
    /// fois par frame par la barre de tags (une fois par puce affichée), donc
    /// reparcourir tout le référentiel à chaque lecture était coûteux.
    var allTags: [String] {
        if let cachedAllTags { return cachedAllTags }
        let computed = Set(recipes.filter { !$0.isArchived }.flatMap { effectiveTags($0) }).sorted()
        cachedAllTags = computed
        return computed
    }

    /// Une recette porte-t-elle ce tag (match exact ou tag hiérarchique enfant) ?
    /// Prend en compte les tags système virtuels.
    func recipe(_ recipe: Recipe, hasTag tag: String) -> Bool {
        effectiveTags(recipe).contains { $0 == tag || $0.hasPrefix(tag + "/") }
    }

    /// La recherche texte (barre `.searchable`) correspond-elle à cette
    /// recette ? Cherche dans le NOM **et** dans les TAGS (utilisateur +
    /// système) : taper « sandwich » retrouve aussi bien « Sandwich au
    /// thon » que toute recette simplement taguée « sandwich », même si ce
    /// mot n'apparaît pas dans son nom. Insensible à la casse et aux accents.
    func recipe(_ recipe: Recipe, matchesSearch query: String) -> Bool {
        guard !query.isEmpty else { return true }
        if recipe.name.localizedCaseInsensitiveContains(query) { return true }
        return effectiveTags(recipe).contains { $0.localizedCaseInsensitiveContains(query) }
    }

    /// Libellé d'un créneau (plat cuisiné ou restes combinés).
    func slotDescription(for slot: MealSlot, in plan: WeeklyPlan) -> (title: String, isLeftover: Bool) {
        guard let assignment = plan.assignment(for: slot.id) else { return (String(localized: "Non planifié"), false) }
        switch assignment.fulfillment {
        case .cooked(let f):
            if let batch = plan.batch(f.batchID) { return (recipeName(batch.recipeID), false) }
            return ("—", false)
        case .leftovers(let f):
            let names = f.draws.compactMap { draw in plan.batch(draw.batchID).map { recipeName($0.recipeID) } }
            return (names.joined(separator: " + "), true)
        }
    }

    /// Jours de la semaine avec leurs créneaux, ordonnés.
    func daysOfWeek(in plan: WeeklyPlan) -> [(date: Date, slots: [MealSlot])] {
        let grouped = Dictionary(grouping: plan.timeline.mealSlots) { CalendarUtil.startOfDay($0.date) }
        return grouped.keys.sorted().map { day in
            (date: day, slots: grouped[day]!.sorted { $0.meal.order < $1.meal.order })
        }
    }
}
