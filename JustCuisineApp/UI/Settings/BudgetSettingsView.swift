import SwiftUI
import JustCuisineKit

/// Réglage du budget (opt-in) et des modules complémentaires (conditionnement,
/// garde-manger). Le budget n'est qu'une aide facultative (décision A3).
struct BudgetSettingsView: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        @Bindable var env = env
        return Form {
            Section {
                Toggle("Limiter le budget hebdomadaire", isOn: budgetEnabledBinding)
            } footer: {
                Text("Fonction complémentaire. Chaque ingrédient a un prix indicatif par défaut (modifiable dans Inventaire ▸ Ingrédients). Le coût est calculé quelle que soit l'unité, avec conversion automatique (g↔kg, ml↔l…).")
            }

            if env.preferences.budgetEnabled {
                Section("Plafond par semaine") {
                    Stepper(String(format: String(localized: "Plafond : %ld €"), limitEuros), value: limitBinding, in: 0...500, step: 5)
                }
                if let budget = env.currentResult?.budget {
                    Section("Estimation actuelle") {
                        Text(status(budget))
                            .foregroundStyle(budget.isWithinLimit == false ? Theme.danger : Theme.ok)
                    }
                }
                Section {
                    Text("L'algorithme privilégie les recettes moins coûteuses quand la limite est atteinte.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }

            // Indépendant du budget : arrondit les quantités à acheter au paquet
            // entier (utile même sans plafond hebdomadaire).
            Section {
                Toggle("Arrondir aux paquets du magasin", isOn: $env.preferences.packagingEnabled)
            } header: {
                Text("Conditionnement magasin")
            } footer: {
                Text("Pour les ingrédients dont vous avez renseigné un conditionnement (Inventaire ▸ Ingrédients ▸ modifier un ingrédient), les courses arrondissent au paquet entier au lieu de la dose brute. Facultatif : sans conditionnement renseigné, rien ne change.")
            }

            Section {
                Text("Votre inventaire (Inventaire ▸ Ingrédients) est toujours déduit des courses : les restes et ce que vous avez déjà ne sont jamais rachetés.")
                    .font(.footnote).foregroundStyle(.secondary)
            } header: {
                Text("Garde-manger")
            }
        }
        .navigationTitle("Budget")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: env.preferences) { _, _ in env.persistSettings() }
        .onDisappear {
            env.persistSettings()
            env.refreshDerived()
        }
    }

    private var budgetEnabledBinding: Binding<Bool> {
        Binding(
            get: { env.preferences.budgetEnabled },
            set: { on in
                env.preferences.budgetEnabled = on
                // Le budget ne pèse sur la sélection que si son poids est > 0.
                env.preferences.weights.budget = on ? 1 : 0
                if on && env.preferences.budgetLimit == nil {
                    env.preferences.budgetLimit = Money(40)
                }
            })
    }

    private var limitEuros: Int {
        NSDecimalNumber(decimal: env.preferences.budgetLimit?.amount ?? 0).intValue
    }

    private var limitBinding: Binding<Int> {
        Binding(
            get: { limitEuros },
            set: { env.preferences.budgetLimit = Money(Decimal($0)) })
    }

    private func status(_ budget: Budget) -> String {
        guard let limit = budget.limit else { return budget.total.display }
        let ok = budget.isWithinLimit == true
        return "\(budget.total.display) / \(limit.display) — \(ok ? String(localized: "dans le budget") : String(localized: "dépassé"))"
    }
}
