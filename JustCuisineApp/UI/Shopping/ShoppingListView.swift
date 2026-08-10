import SwiftUI
import JustCuisineKit

/// Écran « Courses » : liste dérivée du planning + ajouts manuels, budget, export Rappels.
///
/// Fonctionnalités additives (n'affectent jamais le planning ni le calcul des
/// courses, l'app fonctionne à l'identique sans y toucher) :
///  - cocher un article pour en faire une vraie liste de courses au magasin ;
///  - toucher un article pour voir sa fiche (nom, émoji, photo — toujours la
///    même à chaque semaine —, prix…) en LECTURE SEULE (`IngredientDetailSheet`),
///    avec un bouton « Modifier » explicite si besoin (`InventoryEditSheet`) ;
///  - ajouter un ingrédient directement depuis cet onglet (bouton « + »),
///    sans passer par « Cuisiner mon frigo ».
struct ShoppingListView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var alert: AlertMessage?
    @State private var isExporting = false

    @State private var detailIngredient: Ingredient?
    @State private var pickingIngredient = false
    @State private var pendingIngredient: Ingredient?

    struct AlertMessage: Identifiable { let id = UUID(); let text: String }

    private var planItems: [ShoppingItem] { env.currentResult?.shoppingList.items ?? [] }
    private var hasContent: Bool { !planItems.isEmpty || !env.manualExtras.isEmpty }

    var body: some View {
        NavigationStack {
            Group {
                if hasContent {
                    list
                } else {
                    ContentUnavailableView("Aucune course", systemImage: "cart",
                                           description: Text("Génère un planning, ajoute des articles depuis « Cuisiner mon frigo », ou touche « + » pour ajouter un article toi-même."))
                }
            }
            .navigationTitle("Courses")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { pickingIngredient = true } label: { Image(systemName: "plus") }
                }
            }
            .alert(item: $alert) { Alert(title: Text("Rappels"), message: Text($0.text), dismissButton: .default(Text("OK"))) }
            .sheet(item: $detailIngredient) { ingredient in IngredientDetailSheet(ingredient: ingredient) }
            .sheet(isPresented: $pickingIngredient) {
                IngredientPickerSheet { ingredient in pendingIngredient = ingredient }
            }
            .sheet(item: $pendingIngredient) { ingredient in
                ShoppingQuantitySheet(ingredient: ingredient) { quantity in
                    env.addExtra(ingredientID: ingredient.id, quantity: quantity)
                }
            }
        }
    }

    private var list: some View {
        List {
            if let budget = env.currentResult?.budget {
                Section {
                    HStack {
                        Label("Budget estimé", systemImage: "eurosign.circle")
                        Spacer()
                        Text(budgetText(budget))
                            .foregroundStyle(budget.isWithinLimit == false ? Theme.danger : .primary)
                    }
                }
            }

            ForEach(env.currentResult?.shoppingList.groupedByCategory ?? [], id: \.category) { group in
                Section(group.category.displayName) {
                    ForEach(group.items) { item in row(item) }
                }
            }

            if !env.manualExtras.isEmpty {
                Section {
                    ForEach(env.manualExtras) { extra in extraRow(extra) }
                    Button(role: .destructive) { env.clearExtras() } label: {
                        Label("Vider les ajouts", systemImage: "trash")
                    }
                } header: {
                    Text("Ajouts manuels")
                } footer: {
                    Text("Ajoutés depuis « Cuisiner mon frigo » ou directement ici. Indépendants du planning.")
                }
            }

            Section {
                Button {
                    export()
                } label: {
                    if isExporting { ProgressView() } else { Label("Envoyer vers Rappels", systemImage: "square.and.arrow.up") }
                }
                .disabled(isExporting)
            }
        }
    }

    private func row(_ item: ShoppingItem) -> some View {
        HStack(spacing: 12) {
            checkButton(item.ingredientID)
            Button {
                detailIngredient = env.ingredient(item.ingredientID)
            } label: {
                HStack {
                    icon(item.ingredientID)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).font(.subheadline)
                        if let packCaption = packSizeCaption(item) {
                            Text(packCaption)
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(quantityText(item)).font(.subheadline).bold()
                        if let cost = item.estimatedCost {
                            Text(cost.display).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .opacity(env.isChecked(item.ingredientID) ? 0.45 : 1)
    }

    /// Quantité à afficher : exprimée en paquets quand l'ingrédient en a un
    /// (ex. « 300 g (2 paquets) » — le besoin réel reste visible, le nombre de
    /// paquets étant l'info pratique pour le magasin), en dose brute sinon
    /// (ex. « 150 g »). Le calcul (arrondi au paquet, coût, surplus reporté en
    /// « reste ») est fait par le moteur (`ShoppingListBuilder`) : cet affichage
    /// ne fait que le rendre lisible.
    private func quantityText(_ item: ShoppingItem) -> String {
        guard let packs = item.packsToBuy, packs > 0 else { return item.toBuy.display }
        let label = packs > 1 ? String(localized: "paquets") : String(localized: "paquet")
        return "\(item.needed.display) (\(packs) \(label))"
    }

    /// Taille du paquet vendu en magasin, pour contexte (ex. « Paquet de
    /// 200 g » ou le libellé personnalisé renseigné sur l'ingrédient).
    private func packSizeCaption(_ item: ShoppingItem) -> String? {
        guard item.packsToBuy != nil, let pack = env.ingredient(item.ingredientID)?.packaging else { return nil }
        if let label = pack.label, !label.trimmingCharacters(in: .whitespaces).isEmpty { return label }
        return String(format: String(localized: "Paquet de %@"), pack.packSize.display)
    }

    private func extraRow(_ extra: ShoppingExtra) -> some View {
        HStack(spacing: 12) {
            checkButton(extra.ingredientID)
            Button {
                detailIngredient = env.ingredient(extra.ingredientID)
            } label: {
                HStack {
                    icon(extra.ingredientID)
                    Text(env.ingredientName(extra.ingredientID)).font(.subheadline)
                    Spacer()
                    Text(extra.quantity.display).font(.subheadline).bold()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .opacity(env.isChecked(extra.ingredientID) ? 0.45 : 1)
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { env.removeExtra(extra.id) } label: {
                Label("Retirer", systemImage: "trash")
            }
        }
    }

    /// Coche circulaire — purement visuelle (voir `AppEnvironment.toggleChecked`).
    private func checkButton(_ ingredientID: UUID) -> some View {
        Button {
            env.toggleChecked(ingredientID)
        } label: {
            Image(systemName: env.isChecked(ingredientID) ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(env.isChecked(ingredientID) ? Theme.accent : Color.secondary)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func icon(_ ingredientID: UUID) -> some View {
        if let ingredient = env.ingredient(ingredientID) {
            IngredientIconView(ingredient: ingredient, size: 28)
        }
    }

    private func budgetText(_ budget: Budget) -> String {
        if let limit = budget.limit {
            let status = budget.isWithinLimit == true ? String(localized: "dans le budget") : String(localized: "dépassé")
            return "\(budget.total.display) / \(limit.display) — \(status)"
        }
        return budget.total.display
    }

    private func export() {
        var lines = planItems.map {
            IntentSnapshot.ShoppingLine(name: $0.name, quantity: $0.toBuy.display,
                                        category: $0.category.displayName,
                                        iconEmoji: env.ingredientEmoji($0.ingredientID))
        }
        lines += env.manualExtras.map {
            IntentSnapshot.ShoppingLine(name: env.ingredientName($0.ingredientID), quantity: $0.quantity.display,
                                        category: String(localized: "Ajouts manuels"),
                                        iconEmoji: env.ingredientEmoji($0.ingredientID))
        }
        guard !lines.isEmpty else { return }
        isExporting = true
        Task {
            do {
                let count = try await RemindersExporter.export(lines: lines)
                await MainActor.run {
                    isExporting = false
                    alert = AlertMessage(text: String(format: String(localized: "%ld ingrédient(s) ajouté(s) à tes Rappels."), count))
                }
            } catch {
                await MainActor.run {
                    isExporting = false
                    alert = AlertMessage(text: error.localizedDescription)
                }
            }
        }
    }
}
