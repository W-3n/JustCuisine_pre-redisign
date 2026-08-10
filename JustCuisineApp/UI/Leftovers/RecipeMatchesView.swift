import SwiftUI
import JustCuisineKit

/// Suggère des recettes existantes réalisables à partir de l'inventaire.
/// En dessous du seuil, on invite à utiliser le prompt « idée recette ».
struct RecipeMatchesView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var toast: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(String(format: String(localized: "Seuil : %ld %%"), Int((env.preferences.leftoverMatchThreshold * 100).rounded())))
                            .font(.subheadline).bold()
                        Slider(value: thresholdBinding, in: 0.1...1.0, step: 0.05)
                    }
                } footer: {
                    Text("Une recette est proposée si vous avez au moins ce pourcentage de ses ingrédients (hors sel, beurre et autres basiques).")
                }

                let matches = env.recipeMatches()
                if matches.isEmpty {
                    Section {
                        ContentUnavailableView(
                            "Aucune recette au-dessus du seuil",
                            systemImage: "fork.knife",
                            description: Text("Ajoutez des ingrédients à votre inventaire, baissez le seuil, ou générez un prompt « idée recette »."))
                    }
                } else {
                    Section {
                        ForEach(matches, id: \.recipeID) { match in
                            NavigationLink {
                                RecipeDetailView(recipeID: match.recipeID)
                            } label: {
                                matchRow(match)
                            }
                            .swipeActions(edge: .trailing) {
                                Button { addMissing(match) } label: {
                                    Label("Aux courses", systemImage: "cart.badge.plus")
                                }
                                .tint(Theme.accent)
                            }
                        }
                    } header: {
                        Text("Réalisables avec votre inventaire")
                    } footer: {
                        Text("Glissez une recette vers la gauche pour ajouter le manquant à la liste de courses.")
                    }
                }
            }
            .navigationTitle("Cuisiner mon frigo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .onDisappear { env.persistSettings() }
            .alert("Courses", isPresented: Binding(get: { toast != nil }, set: { if !$0 { toast = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(toast ?? "") }
        }
    }

    private func addMissing(_ match: RecipeMatch) {
        let count = env.addMissingToShopping(match)
        toast = count == 0 ? String(localized: "Vous avez déjà tous les ingrédients.") : String(format: String(localized: "%ld ingrédient(s) ajouté(s) à la liste de courses."), count)
    }

    private var thresholdBinding: Binding<Double> {
        Binding(
            get: { env.preferences.leftoverMatchThreshold },
            set: { env.preferences.leftoverMatchThreshold = $0 })
    }

    private func matchRow(_ match: RecipeMatch) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(env.recipeName(match.recipeID)).font(.subheadline).bold()
                Spacer()
                Text("\(Int((match.coverage * 100).rounded())) %")
                    .font(.caption).bold().foregroundStyle(Theme.accent)
            }
            Text(String(format: String(localized: "%ld/%ld ingrédients disponibles"), match.availableCount, match.neededCount))
                .font(.caption).foregroundStyle(.secondary)
            if !match.missing.isEmpty {
                Text(String(localized: "Manque : ") + match.missing.map { env.ingredientName($0.ingredientID) }.joined(separator: ", "))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
