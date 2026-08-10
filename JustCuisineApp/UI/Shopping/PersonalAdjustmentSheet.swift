import SwiftUI
import JustCuisineKit

/// Journal des ajustements manuels du stock d'un ingrédient, EN PLUS de ce que
/// calculent les courses de la semaine — pour des écarts ponctuels non
/// planifiés (ex. « j'ai acheté 40 g de plus », puis « j'ai mangé 60 g de
/// plus que prévu », puis « racheté 30 g » -> total +10 g).
///
/// Chaque enregistrement ajoute un NOUVEL événement qui s'ADDITIONNE aux
/// précédents de la semaine (jamais un remplacement) : c'est la somme de tous
/// ces événements qui corrige le stock affiché, sans toucher au planning ni
/// aux courses. Le petit historique ci-dessous permet de vérifier/corriger
/// (suppression d'un événement précis). Tout est remis à zéro la semaine
/// prochaine.
struct PersonalAdjustmentSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppEnvironment.self) private var env
    let ingredient: Ingredient

    @State private var direction: Direction = .add
    @State private var amount: String = ""
    @State private var unit: JustCuisineKit.Unit
    @State private var note: String = ""

    enum Direction: String, CaseIterable {
        case add = "J'en ai ajouté"
        case remove = "J'en ai consommé en plus"

        var displayName: String {
            switch self {
            case .add: return String(localized: "J'en ai ajouté")
            case .remove: return String(localized: "J'en ai consommé en plus")
            }
        }
    }

    private static let units: [JustCuisineKit.Unit] = CommonUnits.all

    init(ingredient: Ingredient) {
        self.ingredient = ingredient
        _unit = State(initialValue: ingredient.defaultUnit)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let total = env.personalAdjustment(for: ingredient.id), total.value != 0 {
                    Section {
                        HStack {
                            Text("Ajustement actuel").foregroundStyle(.secondary)
                            Spacer()
                            Text(SignedQuantityText.compact(total))
                                .bold()
                                .foregroundStyle(total.value > 0 ? Theme.ok : Theme.danger)
                        }
                    }
                }

                Section {
                    Picker("", selection: $direction) {
                        ForEach(Direction.allCases, id: \.self) { Text($0.displayName).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    HStack {
                        TextField("Quantité", text: $amount)
                            .keyboardType(.decimalPad)
                        Picker("", selection: $unit) {
                            ForEach(Self.units, id: \.self) { Text($0.symbol).tag($0) }
                        }
                        .labelsHidden()
                    }
                    TextField("Note (facultatif, ex. « baguette du dimanche »)", text: $note)
                    Button {
                        addEvent()
                    } label: {
                        Label("Ajouter cet événement", systemImage: "plus.circle.fill")
                    }
                    .disabled(!isValid)
                } header: {
                    Text("Nouvel événement")
                } footer: {
                    Text("Chaque événement s'additionne aux précédents de la semaine — tu peux en ajouter plusieurs. Remis à zéro la semaine prochaine.")
                }

                let events = env.personalAdjustmentEvents(for: ingredient.id)
                if !events.isEmpty {
                    Section {
                        ForEach(events) { event in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(event.note?.isEmpty == false ? event.note! : String(localized: "Ajustement"))
                                        .font(.subheadline)
                                    Text(event.date, style: .date)
                                        .font(.caption2).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(SignedQuantityText.compact(event.quantity))
                                    .bold()
                                    .foregroundStyle(event.quantity.value > 0 ? Theme.ok : Theme.danger)
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets { env.removePersonalAdjustmentEvent(events[index].id) }
                        }
                        Button(role: .destructive) {
                            env.clearPersonalAdjustments(ingredient.id)
                        } label: {
                            Label("Vider l'historique", systemImage: "trash")
                        }
                    } header: {
                        Text("Historique de la semaine")
                    }
                }
            }
            .navigationTitle("Ajustement personnel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
        }
    }

    private var isValid: Bool {
        guard let value = Decimal(string: amount.replacingOccurrences(of: ",", with: ".")) else { return false }
        return value > 0
    }

    private func addEvent() {
        guard let magnitude = Decimal(string: amount.replacingOccurrences(of: ",", with: ".")), magnitude > 0 else { return }
        let signed = direction == .remove ? -magnitude : magnitude
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        env.addPersonalAdjustment(ingredient.id, quantity: Quantity(signed, unit), note: trimmedNote.isEmpty ? nil : trimmedNote)
        // Le formulaire se vide pour permettre d'enchaîner un autre événement
        // (« multi ajout ») sans refermer la fenêtre.
        amount = ""
        note = ""
    }
}
