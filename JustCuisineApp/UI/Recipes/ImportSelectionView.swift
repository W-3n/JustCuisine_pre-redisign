import SwiftUI
import JustCuisineKit

/// Écran de sélection à l'import de PLUSIEURS recettes reçues (AirDrop, Fichiers…).
/// Toutes cochées par défaut ; aperçu possible avant décision ; confirmation ensuite.
struct ImportSelectionView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    let collection: RecipeCollection
    @State private var selected: Set<UUID>

    init(collection: RecipeCollection) {
        self.collection = collection
        _selected = State(initialValue: Set(collection.recipes.map(\.id)))
    }

    private var nameByIngredientID: [UUID: String] {
        Dictionary(collection.ingredients.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(collection.recipes) { recipe in
                        HStack(spacing: 12) {
                            Button {
                                toggle(recipe.id)
                            } label: {
                                Image(systemName: selected.contains(recipe.id) ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(selected.contains(recipe.id) ? Theme.accent : .secondary)
                            }
                            .buttonStyle(.plain)

                            NavigationLink {
                                ImportRecipePreview(recipe: recipe, nameByIngredientID: nameByIngredientID)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(recipe.name).font(.subheadline).bold()
                                    Text(subtitle(recipe)).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } header: {
                    Text(String(format: String(localized: "%ld recette(s) reçue(s)"), collection.recipes.count))
                } footer: {
                    Text("Décochez celles à ne pas importer. Touchez une recette pour ouvrir sa fiche complète avant de décider.")
                }
            }
            .navigationTitle("Importer des recettes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(allSelected ? "Tout décocher" : "Tout cocher") { toggleAll() }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { finish() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(format: String(localized: "Importer (%ld)"), selected.count)) { confirm() }
                        .disabled(selected.isEmpty)
                }
            }
        }
    }

    private var allSelected: Bool { selected.count == collection.recipes.count }

    private func toggle(_ id: UUID) {
        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
    }

    private func toggleAll() {
        selected = allSelected ? [] : Set(collection.recipes.map(\.id))
    }

    private func confirm() {
        let summary = env.importRecipeCollection(collection, selecting: selected)
        finish()
        // Le bilan est une ALERTE présentée par la racine de l'app : il faut
        // attendre que cet écran ait fini de se refermer, sinon iOS l'ignore et
        // l'utilisateur n'a aucune confirmation de son import.
        env.presentImportSummary(summary, afterDismissingModal: true)
    }

    private func finish() {
        env.incomingCollection = nil
        dismiss()
    }

    private func subtitle(_ recipe: Recipe) -> String {
        let v = recipe.activeVariant
        var parts = ["\(v.servingsBase) portion(s)", "\(v.effectiveActivePrep.display) \(String(localized: "actif"))"]
        if !recipe.tags.isEmpty { parts.append(recipe.tags.sorted().prefix(2).joined(separator: ", ")) }
        return parts.joined(separator: " · ")
    }
}

/// Aperçu en lecture seule d'une recette pas encore importée (données de la collection).
struct ImportRecipePreview: View {
    let recipe: Recipe
    let nameByIngredientID: [UUID: String]

    private var v: RecipeVariant { recipe.activeVariant }
    private func ingredientName(_ id: UUID) -> String { nameByIngredientID[id] ?? "—" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 16) {
                    pill(String(localized: "Portions"), "\(v.servingsBase)")
                    pill(String(localized: "Actif"), v.effectiveActivePrep.display)
                    pill(String(localized: "Total"), v.totalTime.display)
                    if let s = v.shelfLifeDays { pill(String(localized: "Conservation"), "\(s) j") }
                }
                if !recipe.tags.isEmpty {
                    Text(recipe.tags.sorted().joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }

                sectionTitle(String(localized: "Ingrédients"))
                ForEach(Array(v.ingredients.enumerated()), id: \.offset) { _, ri in
                    Text("•  \(ingredientName(ri.ingredientID)) — \(ri.quantity.display)").font(.subheadline)
                }

                if !v.steps.isEmpty {
                    sectionTitle(String(localized: "Étapes"))
                    ForEach(Array(v.steps.enumerated()), id: \.offset) { i, step in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(i + 1).  \(step.instruction)").font(.subheadline)
                            if let e = step.explanation, let why = e.importance, !why.isEmpty {
                                Text(String(format: String(localized: "Pourquoi : %@"), why)).font(.caption).italic().foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                if let notes = v.notes, !notes.isEmpty {
                    sectionTitle(String(localized: "Notes"))
                    Text(notes).italic().foregroundStyle(.secondary)
                }
            }
            .padding(16)
        }
        .background(Theme.groupedBackground)
        .navigationTitle(recipe.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func pill(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(title.uppercased()).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.caption).bold()
        }
        .frame(maxWidth: .infinity)
        .padding(10)
        .background(Theme.accentSoft)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text.uppercased()).font(.caption).bold().foregroundStyle(.secondary)
    }
}
