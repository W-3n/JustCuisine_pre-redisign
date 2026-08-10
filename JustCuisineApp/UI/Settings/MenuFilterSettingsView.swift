import SwiftUI
import JustCuisineKit

/// Filtre appliqué aux recettes candidates lors de la génération du menu de
/// la semaine (tags inclus/exclus, note minimale, temps, origine,
/// conservation…). Généralise l'exclusion du petit-déjeuner (Réglages >
/// Petit-déjeuner, qui reste réglée séparément) à n'importe quel critère —
/// ex. exclure le tag « apéro », n'inclure que des recettes notées ≥ 4
/// étoiles, exclure ce qui nécessite le frigo pour un repas transportable…
struct MenuFilterSettingsView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var showEditor = false

    var body: some View {
        @Bindable var env = env
        return Form {
            Section {
                summaryRow
                Button {
                    showEditor = true
                } label: {
                    Label(env.preferences.menuFilter.isEmpty ? "Configurer le filtre" : "Modifier le filtre",
                          systemImage: "line.3.horizontal.decrease.circle")
                }
                if !env.preferences.menuFilter.isEmpty {
                    Button(role: .destructive) {
                        env.preferences.menuFilter = RecipeFilterSet()
                    } label: {
                        Label("Réinitialiser (aucun filtre)", systemImage: "xmark.circle")
                    }
                }
            } header: {
                Text("Filtre des recettes candidates")
            } footer: {
                Text("S'applique aux repas midi/soir générés automatiquement (le petit-déjeuner se règle séparément). Prend effet à la prochaine génération du planning.")
            }

            Section {
                Text("Exemples : exclure le tag « apéro » ; n'inclure que « sandwichs » notés au moins 4 étoiles et prêts en 5 min ; exclure les recettes qui nécessitent le frigo pour un repas transportable.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Filtre du menu")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showEditor) {
            RecipeFilterSheet(
                filter: $env.preferences.menuFilter,
                title: String(localized: "Filtre du menu de la semaine"),
                footer: String(localized: "Les recettes qui ne correspondent pas à ce filtre ne sont jamais proposées pour un repas midi/soir généré automatiquement.")
            )
        }
        .onDisappear {
            env.persistSettings()
        }
    }

    @ViewBuilder private var summaryRow: some View {
        if env.preferences.menuFilter.isEmpty {
            Label("Aucun filtre : toutes les recettes actives sont candidates.", systemImage: "checkmark.circle")
                .foregroundStyle(.secondary)
        } else {
            Label(String(format: String(localized: "%ld critère(s) actif(s)."), env.preferences.menuFilter.activeCriteriaCount), systemImage: "line.3.horizontal.decrease.circle")
                .foregroundStyle(Theme.accent)
        }
    }
}
