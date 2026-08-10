import SwiftUI
import JustCuisineKit

/// Écran « Restes » : à écouler, ingrédients restants, générateur de prompt LLM.
struct LeftoversView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var showPrompt = false
    @State private var showMatches = false
    @State private var promptForSlot: MealSlot?

    var body: some View {
        NavigationStack {
            Group {
                if let result = env.currentResult {
                    list(result)
                } else {
                    ContentUnavailableView("Aucun reste", systemImage: "arrow.3.trianglepath",
                                           description: Text("Génère un planning pour voir tes restes."))
                }
            }
            .navigationTitle("Restes")
            .sheet(isPresented: $showPrompt) { RestesPromptSheet() }
            .sheet(isPresented: $showMatches) { RecipeMatchesView() }
            .sheet(item: $promptForSlot) { slot in LeftoverSlotPromptSheet(slot: slot) }
        }
    }

    // « Restes » = ce qu'il reste EN FIN DE SEMAINE une fois tout planifié :
    // les ingrédients qui traînent dans le frigo/placard. Le jour des restes
    // (repas fait de plats déjà cuisinés) n'y figure PAS : il se consulte comme
    // n'importe quel autre repas dans l'onglet Semaine. Exception : un jour des
    // restes qui n'a pu être comblé par AUCUN plat (il ne reste que des
    // ingrédients) — dans ce cas cet onglet propose de lui trouver une recette.
    private func list(_ result: WeeklyPlanResult) -> some View {
        List {
            let advanceWarnings = result.warnings.filter { PlanWarnings.isAdvanceSuggestion($0) }
            if !advanceWarnings.isEmpty {
                Section {
                    ForEach(Array(advanceWarnings.enumerated()), id: \.offset) { _, w in
                        Label(PlanWarnings.displayText(w), systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
                    }
                }
            }

            let emptySlots = env.emptyLeftoverSlots
            if !emptySlots.isEmpty {
                Section("Jour des restes sans plat") {
                    ForEach(emptySlots) { slot in
                        Button {
                            promptForSlot = slot
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(String(format: String(localized: "%@ du %@"), slot.meal.displayName, DateText.longWeekday(slot.date)))
                                    Text("Il ne reste que des ingrédients : génère une recette pour ce repas.")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "sparkles").foregroundStyle(Theme.accent)
                            }
                        }
                    }
                }
            }

            Section("Ingrédients restants en fin de semaine") {
                if result.leftovers.ingredientRemainders.isEmpty {
                    Text("Aucun ingrédient en reste.").foregroundStyle(.secondary)
                } else {
                    ForEach(Array(result.leftovers.ingredientRemainders.enumerated()), id: \.offset) { _, rem in
                        HStack {
                            Text(env.ingredientName(rem.ingredientID))
                            if rem.isStaple {
                                Text("réserve").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(rem.quantity.display).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section {
                Button { showMatches = true } label: {
                    Label("Cuisiner avec mon frigo", systemImage: "refrigerator")
                }
                Button { showPrompt = true } label: {
                    Label("Générer un prompt « idée recette »", systemImage: "sparkles")
                }
            } footer: {
                Text("« Cuisiner avec mon frigo » propose des recettes réalisables selon votre inventaire (onglet Inventaire ▸ Ingrédients). Modifier une quantité dans l'inventaire met immédiatement à jour les restes ci-dessus.")
            }
        }
    }
}

/// Feuille dédiée à un jour des restes non comblé par un plat : prompt LLM
/// centré sur les ingrédients restants, dont la réponse est importée ET
/// assignée directement à ce repas (jamais une recette orpheline).
struct LeftoverSlotPromptSheet: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    let slot: MealSlot
    @State private var copied = false
    @State private var response = ""
    @State private var importMessage: String?

    private var prompt: String { env.leftoverSlotPromptText(for: slot) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("1) Copiez le prompt.  2) Collez-le dans ChatGPT, Claude ou Apple Intelligence.  3) Copiez sa réponse.  4) Collez-la plus bas et importez : la recette sera directement placée sur ce repas de restes.")
                        .font(.footnote).foregroundStyle(.secondary)
                }

                Section("Prompt à copier") {
                    Text(prompt)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                    Button {
                        Clipboard.copy(prompt)
                        copied = true
                    } label: {
                        Label(copied ? "Copié ✓" : "Copier le prompt", systemImage: "doc.on.doc")
                    }
                }

                Section {
                    TextEditor(text: $response)
                        .font(.callout.monospaced())
                        .frame(minHeight: 120)
                    Button {
                        importResponse()
                    } label: {
                        Label("Importer et assigner à ce repas", systemImage: "square.and.arrow.down")
                    }
                    .disabled(response.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } header: {
                    Text("Coller la réponse du LLM")
                } footer: {
                    Text("Pas besoin de comprendre le JSON : collez la réponse, JustCuisine crée la recette et l'ajoute directement à ce jour des restes.")
                }
            }
            .navigationTitle("Recette pour ce jour de restes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .alert("Import", isPresented: Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })) {
                Button("OK", role: .cancel) { if importSucceeded { dismiss() } }
            } message: { Text(importMessage ?? "") }
        }
    }

    @State private var importSucceeded = false

    private func importResponse() {
        if let recipe = env.importRecipeForLeftoverSlot(fromJSON: response, slotID: slot.id) {
            importSucceeded = true
            importMessage = String(format: String(localized: "Recette « %@ » importée et assignée à ce jour des restes."), recipe.name)
            response = ""
        } else {
            importSucceeded = false
            importMessage = String(localized: "Réponse illisible : collez le JSON renvoyé par le LLM (ou réessayez le prompt).")
        }
    }
}

/// Feuille du prompt restes : copier le prompt, coller la réponse du LLM, importer.
/// Pensée pour deux profils : simple copier-coller (classique) ou JSON/automatisation (avancé).
struct RestesPromptSheet: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false
    @State private var response = ""
    @State private var importMessage: String?

    private var prompt: String { env.restesPromptText(mentalLoad: "faible") }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("1) Copiez le prompt.  2) Collez-le dans ChatGPT, Claude ou Apple Intelligence.  3) Copiez sa réponse.  4) Collez-la plus bas et importez.")
                        .font(.footnote).foregroundStyle(.secondary)
                }

                Section("Prompt à copier") {
                    Text(prompt)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                    Button {
                        Clipboard.copy(prompt)
                        copied = true
                    } label: {
                        Label(copied ? "Copié ✓" : "Copier le prompt", systemImage: "doc.on.doc")
                    }
                }

                Section {
                    TextEditor(text: $response)
                        .font(.callout.monospaced())
                        .frame(minHeight: 120)
                    Button {
                        importResponse()
                    } label: {
                        Label("Importer la recette", systemImage: "square.and.arrow.down")
                    }
                    .disabled(response.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } header: {
                    Text("Coller la réponse du LLM")
                } footer: {
                    Text("Pas besoin de comprendre le JSON : collez simplement la réponse, JustCuisine crée la recette automatiquement.")
                }
            }
            .navigationTitle("Prompt « idée recette »")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .alert("Import", isPresented: Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(importMessage ?? "") }
        }
    }

    private func importResponse() {
        if let recipe = env.importRecipe(fromJSON: response) {
            importMessage = String(format: String(localized: "Recette « %@ » importée. Vous la trouverez dans l'onglet Inventaire."), recipe.name)
            response = ""
        } else {
            importMessage = String(localized: "Réponse illisible : collez le JSON renvoyé par le LLM (ou réessayez le prompt).")
        }
    }
}
