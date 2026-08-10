import SwiftUI
import JustCuisineKit

/// Feuille « Modifier le repas » : remplace la recette d'un créneau.
/// La modification déclenche le recalcul en cascade (restes + courses).
struct EditMealSheet: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    let slot: MealSlot
    @State private var search = ""
    // Même filtre avancé que la recherche de l'onglet Recettes (tags
    // combinés, note, temps, origine, conservation) : permet de retrouver
    // rapidement une alternative sans dérouler toute la bibliothèque.
    @State private var advancedFilter = RecipeFilterSet()
    @State private var showAdvancedFilter = false

    var body: some View {
        NavigationStack {
            List {
                Section("Remplacer par") {
                    ForEach(filteredRecipes) { recipe in
                        if recipe.variants.count > 1 {
                            ForEach(recipe.variants) { variant in
                                replaceRow(title: "\(recipe.name) — \(variant.label)", variant: variant)
                            }
                        } else {
                            replaceRow(title: recipe.name, variant: recipe.activeVariant)
                        }
                    }
                    if filteredRecipes.isEmpty {
                        Text("Aucune recette ne correspond à la recherche ou aux filtres.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section {
                    Text("La modification réajuste automatiquement les restes et la liste de courses.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            // Placement explicite : dans une feuille modale, `.automatic`
            // ancre la recherche en BAS de l'écran (comportement par défaut
            // différent du reste de l'app). `.navigationBarDrawer` la remonte
            // sous la barre de navigation, comme partout ailleurs (Recettes).
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Rechercher une recette")
            .navigationTitle(String(format: String(localized: "Modifier — %@"), slot.meal.displayName.lowercased()))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAdvancedFilter = true
                    } label: {
                        Image(systemName: advancedFilter.isEmpty
                              ? "line.3.horizontal.decrease.circle"
                              : "line.3.horizontal.decrease.circle.fill")
                    }
                    .accessibilityLabel("Filtres avancés")
                }
            }
            .sheet(isPresented: $showAdvancedFilter) {
                RecipeFilterSheet(
                    filter: $advancedFilter,
                    title: String(localized: "Filtrer les remplacements"),
                    footer: String(localized: "Combine tags, note, temps de préparation et origine pour retrouver rapidement une alternative (ex. sandwichs ≤ 5 min, hors recettes de base).")
                )
            }
        }
    }

    private var filteredRecipes: [Recipe] {
        env.recipes
            .filter { !$0.isArchived }
            .filter { env.recipe($0, matchesSearch: search) }
            .filter { advancedFilter.isEmpty || advancedFilter.matches($0, effectiveTags: env.effectiveTags($0)) }
            .sorted { $0.name < $1.name }
    }

    private func replaceRow(title: String, variant: RecipeVariant) -> some View {
        Button {
            env.editMeal(slotID: slot.id, variantID: variant.id)
            dismiss()
        } label: {
            HStack {
                Text(title).foregroundStyle(.primary)
                Spacer()
                if currentVariantID == variant.id {
                    Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                }
            }
        }
    }

    private var currentVariantID: UUID? {
        guard let assignment = env.currentResult?.plan.assignment(for: slot.id),
              case .cooked(let f) = assignment.fulfillment,
              let batch = env.currentResult?.plan.batch(f.batchID) else { return nil }
        return batch.variantID
    }
}
