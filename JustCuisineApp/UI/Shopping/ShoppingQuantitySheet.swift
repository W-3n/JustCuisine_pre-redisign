import SwiftUI
import JustCuisineKit

/// Saisie de la quantité à ajouter manuellement aux courses, une fois
/// l'ingrédient choisi (ajout direct depuis l'onglet Courses, indépendant du
/// planning — cf. « Ajouts manuels » dans ShoppingListView).
struct ShoppingQuantitySheet: View {
    @Environment(\.dismiss) private var dismiss
    let ingredient: Ingredient
    var onConfirm: (Quantity) -> Void

    @State private var amount: String
    @State private var unit: JustCuisineKit.Unit

    init(ingredient: Ingredient, onConfirm: @escaping (Quantity) -> Void) {
        self.ingredient = ingredient
        self.onConfirm = onConfirm
        _amount = State(initialValue: "1")
        _unit = State(initialValue: ingredient.defaultUnit)
    }

    private static let units: [JustCuisineKit.Unit] = CommonUnits.all

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        IngredientIconView(ingredient: ingredient, size: 28)
                        Text(ingredient.name)
                    }
                    HStack {
                        TextField("Quantité", text: $amount)
                            .keyboardType(.decimalPad)
                        Picker("", selection: $unit) {
                            ForEach(Self.units, id: \.self) { Text($0.symbol).tag($0) }
                        }
                        .labelsHidden()
                    }
                } footer: {
                    Text("Ajouté à ta liste de courses, indépendamment du planning de la semaine.")
                }
            }
            .navigationTitle("Ajouter aux courses")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ajouter") { confirm() }
                        .disabled(!isValid)
                }
            }
        }
    }

    private var isValid: Bool {
        guard let value = Decimal(string: amount.replacingOccurrences(of: ",", with: ".")) else { return false }
        return value > 0
    }

    private func confirm() {
        guard let value = Decimal(string: amount.replacingOccurrences(of: ",", with: ".")), value > 0 else { return }
        onConfirm(Quantity(value, unit))
        dismiss()
    }
}
