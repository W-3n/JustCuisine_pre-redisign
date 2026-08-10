import SwiftUI
import JustCuisineKit

/// Feuille « Générer le planning » : recettes candidates + paramètres semaine.
struct GeneratePlanningSheet: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var env = env
        return NavigationStack {
            Form {
                Section("Recettes candidates") {
                    LabeledContent("Recettes actives", value: "\(env.recipes.filter { !$0.isArchived }.count)")
                }

                Section("Paramètres de la semaine") {
                    Stepper(String(format: String(localized: "Convives : %ld"), env.preferences.defaultPersons),
                            value: $env.preferences.defaultPersons, in: 1...20)
                    Toggle("Éviter la redondance", isOn: $env.preferences.antiRedundancy)
                    Toggle("Un plat par jour", isOn: perDayBinding)
                    if env.preferences.budgetEnabled, let limit = env.preferences.budgetLimit {
                        Label(String(format: String(localized: "Respecter le budget (%@)"), limit.display), systemImage: "eurosign.circle")
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    Text("Le moteur privilégie les recettes qui partagent des ingrédients, tout en gardant de la diversité.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Générer le planning")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Créer") {
                        env.persistSettings()
                        env.generate()
                        dismiss()
                    }
                }
            }
        }
    }

    private var perDayBinding: Binding<Bool> {
        Binding(
            get: { env.preferences.granularity == .perDay },
            set: { env.preferences.granularity = $0 ? .perDay : .perMeal })
    }
}
