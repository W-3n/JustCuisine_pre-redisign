import SwiftUI
import JustCuisineKit

/// Page « Avancé » (Réglages ▸ Import / Export) pour utilisateurs avertis :
///  • structure JSON complète d'une recette JustCuisine (copiable) ;
///  • générateur de prompt LLM à partir de quelques indications.
struct AdvancedDataView: View {
    // Indications du générateur de prompt
    @State private var dishType = ""
    @State private var cuisine = ""
    @State private var dietary = ""
    @State private var requiredIngredients = ""
    @State private var servings = 2
    @State private var limitActive = false
    @State private var maxActive = 30
    @State private var extraNotes = ""

    @State private var generatedPrompt = ""
    @State private var copiedSchema = false
    @State private var copiedPrompt = false

    private var schema: String { RecipeImportDTO.jsonSchemaExample }

    var body: some View {
        List {
            // MARK: Structure JSON
            Section {
                Text(schema)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                Button {
                    Clipboard.copy(schema)
                    copiedSchema = true
                } label: {
                    Label(copiedSchema ? "Copié ✓" : "Copier la structure", systemImage: "doc.on.doc")
                }
            } header: {
                Text("Structure JSON d'une recette")
            } footer: {
                Text("Format attendu par l'import automatique. Les étapes peuvent être de simples chaînes ou des objets avec explications pédagogiques (« Pourquoi ? »).")
            }

            // MARK: Générateur de prompt
            Section {
                TextField("Type de plat (ex. plat principal, dessert…)", text: $dishType)
                TextField("Cuisine / style (ex. italienne, healthy…)", text: $cuisine)
                TextField("Contraintes alimentaires (ex. végétarien, sans gluten…)", text: $dietary, axis: .vertical)
                TextField("Ingrédients imposés (ex. courgette, feta…)", text: $requiredIngredients, axis: .vertical)
                Stepper(String(format: String(localized: "Portions : %ld"), servings), value: $servings, in: 1...12)
                Toggle("Limiter le temps de préparation actif", isOn: $limitActive)
                if limitActive {
                    Stepper(String(format: String(localized: "Max actif : %ld min"), maxActive), value: $maxActive, in: 5...180, step: 5)
                }
                TextField("Autres indications (facultatif)", text: $extraNotes, axis: .vertical)
                Button {
                    generatePrompt()
                } label: {
                    Label("Générer le prompt", systemImage: "sparkles")
                }
            } header: {
                Text("Générateur de prompt LLM")
            } footer: {
                Text("Compose un prompt complet (indications + structure JSON + consignes) à coller dans ChatGPT, Claude, Apple Intelligence… La réponse s'importe ensuite dans l'app.")
            }

            if !generatedPrompt.isEmpty {
                Section {
                    Text(generatedPrompt)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                    Button {
                        Clipboard.copy(generatedPrompt)
                        copiedPrompt = true
                    } label: {
                        Label(copiedPrompt ? "Copié ✓" : "Copier le prompt", systemImage: "doc.on.clipboard")
                    }
                } header: {
                    Text("Prompt généré")
                }
            }
        }
        .navigationTitle("Avancé (JSON & prompts)")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func generatePrompt() {
        let input = RecipeCreationPromptInput(
            dishType: dishType, cuisine: cuisine, dietaryConstraints: dietary,
            requiredIngredients: requiredIngredients, servings: servings,
            maxActiveMinutes: limitActive ? maxActive : nil, extraNotes: extraNotes)
        generatedPrompt = RecipeCreationPromptBuilder.build(input)
        copiedPrompt = false
    }
}
