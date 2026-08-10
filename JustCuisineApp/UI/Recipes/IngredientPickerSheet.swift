import SwiftUI
import JustCuisineKit

/// Sélecteur d'ingrédient (référentiel existant) + création d'un nouvel ingrédient.
struct IngredientPickerSheet: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    var onSelect: (Ingredient) -> Void

    @State private var search = ""
    @State private var creating = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(filtered) { ingredient in
                    Button {
                        onSelect(ingredient); dismiss()
                    } label: {
                        HStack {
                            IngredientIconView(ingredient: ingredient, size: 26)
                            Text(ingredient.name)
                            Spacer()
                            Text(ingredient.defaultUnit.symbol).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            // Placement explicite (voir EditMealSheet) : sans ça, une feuille
            // modale ancre la recherche en bas au lieu de sous la barre de nav.
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Rechercher un ingrédient")
            .navigationTitle("Ingrédient")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { creating = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $creating) {
                NewIngredientSheet { ingredient in
                    env.saveIngredient(ingredient)
                    onSelect(ingredient)
                    dismiss()
                }
            }
        }
    }

    private var filtered: [Ingredient] {
        env.ingredients
            .filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
            .sorted { $0.name < $1.name }
    }
}

/// Formulaire de création d'un ingrédient (réutilisable).
struct NewIngredientSheet: View {
    @Environment(\.dismiss) private var dismiss
    var onCreate: (Ingredient) -> Void

    @State private var name = ""
    @State private var category: IngredientCategory = .grocery
    @State private var unit: JustCuisineKit.Unit = Units.gram
    @State private var isStaple = false
    @State private var priceText = ""

    private static let units: [JustCuisineKit.Unit] = CommonUnits.all

    var body: some View {
        NavigationStack {
            Form {
                TextField("Nom de l'ingrédient", text: $name)
                Picker("Catégorie", selection: $category) {
                    ForEach(IngredientCategory.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                Picker("Unité par défaut", selection: $unit) {
                    ForEach(Self.units, id: \.self) { Text($0.symbol).tag($0) }
                }
                Toggle("Réserve (ingrédient de base)", isOn: $isStaple)
                Section {
                    HStack {
                        TextField("Prix", text: $priceText).keyboardType(.decimalPad)
                        Text("€ / \(PriceReference.label(for: unit))").foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Prix indicatif (optionnel)")
                } footer: {
                    Text("Utilisé par le budget. Modifiable à tout moment.")
                }
            }
            .navigationTitle("Nouvel ingrédient")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Créer") {
                        let ingredient = Ingredient(
                            name: name, category: category, defaultUnit: unit, isStaple: isStaple,
                            unitPrice: PriceReference.unitPrice(fromReferenceText: priceText, unit: unit))
                        onCreate(ingredient)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

/// Aide à la saisie/affichage des prix : l'utilisateur saisit un prix par unité
/// « pratique » (€/kg, €/L, €/pièce) que l'on convertit en prix par unité par
/// défaut (€/g, €/ml…) stocké sur l'ingrédient.
enum PriceReference {
    static func label(for unit: JustCuisineKit.Unit) -> String {
        switch unit.symbol {
        case "g", "kg": return "kg"
        case "ml", "l": return "L"
        case "piece": return String(localized: "pièce")
        default: return unit.symbol
        }
    }

    /// Nombre d'unités par défaut contenues dans 1 unité de référence.
    private static func factor(for unit: JustCuisineKit.Unit) -> Decimal {
        switch unit.symbol {
        case "g", "ml": return 1000   // 1 kg = 1000 g ; 1 L = 1000 ml
        default: return 1             // kg, l, piece, tbsp, tsp : référence == défaut
        }
    }

    /// Texte pré-rempli (prix par unité de référence) à partir du prix stocké.
    static func referenceText(from unitPrice: Money?, unit: JustCuisineKit.Unit) -> String {
        guard let up = unitPrice else { return "" }
        let ref = up.amount * factor(for: unit)
        return NSDecimalNumber(decimal: ref).stringValue
    }

    /// Convertit le texte saisi (prix par unité de référence) en prix par unité par défaut.
    static func unitPrice(fromReferenceText text: String, unit: JustCuisineKit.Unit) -> Money? {
        let cleaned = text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard !cleaned.isEmpty, let value = Decimal(string: cleaned), value > 0 else { return nil }
        return Money(value / factor(for: unit))
    }
}
