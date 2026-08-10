import SwiftUI
import JustCuisineKit

/// Personnalisation du petit-déjeuner : aucun / le même chaque jour / rotation.
struct BreakfastSettingsView: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        Form {
            Section("Formule du matin") {
                Picker("Formule", selection: modeBinding) {
                    ForEach(BreakfastMode.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.inline)
            }

            switch env.preferences.breakfast.mode {
            case .none:
                Section {
                    Text("Aucun petit-déjeuner ne sera planifié.")
                        .font(.footnote).foregroundStyle(.secondary)
                }

            case .fixed:
                Section("Petit-déjeuner quotidien") {
                    Picker("Recette", selection: fixedBinding) {
                        Text("Aucune").tag(UUID?.none)
                        ForEach(activeRecipes) { Text($0.name).tag(UUID?.some($0.id)) }
                    }
                    .pickerStyle(.inline)
                }

            case .rotation:
                Section {
                    ForEach(activeRecipes) { recipe in
                        Button { toggleRotation(recipe.id) } label: {
                            HStack {
                                Text(recipe.name).foregroundStyle(.primary)
                                Spacer()
                                if inRotation(recipe.id) {
                                    Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                                }
                            }
                        }
                    }
                } header: {
                    Text("Recettes de la rotation")
                } footer: {
                    Text("L'app choisit automatiquement un petit-déjeuner parmi cette liste, en variant d'un jour à l'autre.")
                }
            }

            Section {
                Toggle("Autoriser ces recettes aux repas midi/soir", isOn: allowAnywhereBinding)
            } header: {
                Text("Recettes de petit-déjeuner")
            } footer: {
                Text(String(format: String(localized: "Taguez vos recettes du matin « %@ ». Par défaut, elles ne sont pas proposées à midi/soir. Activez ce réglage si vous voulez, par ex., des céréales au dîner."), env.preferences.breakfastTag))
            }

            Section {
                Text("Les jours avec petit-déjeuner se règlent dans « Calendrier & créneaux » (créneau Matin).")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Petit-déjeuner")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            env.persistSettings()
            env.refreshDerived()
        }
    }

    /// Seules les recettes tagguées « petit-déj » sont proposées comme petits-déjeuners.
    private var activeRecipes: [Recipe] {
        env.recipes
            .filter { !$0.isArchived && env.recipe($0, hasTag: env.preferences.breakfastTag) }
            .sorted { $0.name < $1.name }
    }

    // MARK: - Bindings & helpers

    private var modeBinding: Binding<BreakfastMode> {
        Binding(
            get: { env.preferences.breakfast.mode },
            set: { env.preferences.breakfast.mode = $0 })
    }

    private var allowAnywhereBinding: Binding<Bool> {
        Binding(
            get: { env.preferences.allowBreakfastRecipesAnywhere },
            set: { env.preferences.allowBreakfastRecipesAnywhere = $0 })
    }

    private var fixedBinding: Binding<UUID?> {
        Binding(
            get: { env.preferences.breakfast.fixedRecipeID },
            set: { env.preferences.breakfast.fixedRecipeID = $0 })
    }

    private func inRotation(_ id: UUID) -> Bool {
        env.preferences.breakfast.rotationRecipeIDs.contains(id)
    }

    private func toggleRotation(_ id: UUID) {
        if let idx = env.preferences.breakfast.rotationRecipeIDs.firstIndex(of: id) {
            env.preferences.breakfast.rotationRecipeIDs.remove(at: idx)
        } else {
            env.preferences.breakfast.rotationRecipeIDs.append(id)
        }
    }
}
