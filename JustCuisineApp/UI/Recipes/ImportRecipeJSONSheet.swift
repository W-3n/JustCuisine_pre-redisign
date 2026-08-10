import SwiftUI
import JustCuisineKit

/// Import d'une recette (ou collection) en collant directement du JSON, sans
/// passer par un fichier — la fonction Partager d'iOS couvre déjà le cas du
/// fichier `.justcuisine` reçu par AirDrop/Fichiers/Mail (voir `DataSettingsView`
/// et `AppEnvironment.handleIncomingFile`).
///
/// Deux formats reconnus automatiquement :
///  1. Format natif JustCuisine (`RecipeCollection`, identique à ce que produit
///     Recettes ▸ Partager) : une ou plusieurs recettes, avec les ingrédients
///     référencés. Même infra que l'import par fichier (écran de sélection si
///     plusieurs recettes, bilan affiché par la racine de l'app).
///  2. Format simplifié (réponse d'un LLM, ingrédients désignés par leur nom) —
///     une seule recette ; schéma visible dans Réglages ▸ Import/Export ▸ Avancé.
struct ImportRecipeJSONSheet: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var importMessage: String?
    @State private var importSucceeded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $text)
                        .font(.callout.monospaced())
                        .frame(minHeight: 220)
                } header: {
                    Text("JSON de la recette")
                } footer: {
                    Text("Collez le JSON d'une recette (ou collection) JustCuisine, ou la réponse d'un LLM suivant le schéma disponible dans Réglages ▸ Import/Export ▸ Avancé.")
                }
            }
            .navigationTitle("Importer un JSON")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Importer") { importJSON() }
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .alert("Import", isPresented: Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })) {
                Button("OK", role: .cancel) { if importSucceeded { dismiss() } }
            } message: { Text(importMessage ?? "") }
        }
    }

    private func importJSON() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        // 1) Format natif (identique à un fichier .justcuisine partagé) : gère
        //    aussi bien une recette que plusieurs (écran de sélection si besoin),
        //    via la même route que la réception d'un fichier. On ferme d'ABORD
        //    cette feuille, et la suite est présentée une fois la fermeture
        //    terminée — sinon l'écran de sélection (ou le bilan) est ignoré par
        //    iOS et l'import paraît sans effet.
        if let data = trimmed.data(using: .utf8),
           let collection = AppJSON.decode(RecipeCollection.self, from: data) {
            dismiss()
            env.receiveCollection(collection, afterDismissingModal: true)
            return
        }

        // 2) Format simplifié (réponse LLM) — une seule recette.
        if let recipe = env.importRecipe(fromJSON: trimmed) {
            importSucceeded = true
            importMessage = String(format: String(localized: "Recette « %@ » importée."), recipe.name)
            return
        }

        importSucceeded = false
        importMessage = String(localized: "JSON illisible : vérifiez le format (recette JustCuisine partagée, ou réponse d'un LLM — voir Réglages ▸ Import/Export ▸ Avancé).")
    }
}
