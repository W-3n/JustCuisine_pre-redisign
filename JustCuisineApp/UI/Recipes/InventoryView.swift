import SwiftUI
import UIKit
import PhotosUI
import JustCuisineKit

/// Onglet « Inventaire » : deux vues en une (Recettes / Ingrédients) via un
/// sélecteur en haut, façon segmenté.
struct InventoryView: View {
    @State private var section: Segment = .recipes

    enum Segment: Hashable { case recipes, ingredients }

    var body: some View {
        NavigationStack {
            Group {
                switch section {
                case .recipes: RecipesView()
                case .ingredients: IngredientsView()
                }
            }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("", selection: $section) {
                        Text("Recettes").tag(Segment.recipes)
                        Text("Ingrédients").tag(Segment.ingredients)
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 260)
                }
            }
        }
    }
}

/// Inventaire des ingrédients : ce que vous avez (frigo / placard).
///
/// Structure volontairement alignée sur l'onglet Courses (mêmes sections par
/// catégorie, même geste « toucher = consulter, Modifier = éditer ») pour une
/// cohérence visuelle entre les deux écrans. Les fonctions y sont toutefois
/// celles de la GESTION DE L'INVENTAIRE (déclarer ce qu'on a, sa quantité, sa
/// catégorie…) et non celles des courses (pas de coche, pas d'ajout ponctuel).
struct IngredientsView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var search = ""
    @State private var detailIngredient: Ingredient?
    @State private var creatingNew = false

    var body: some View {
        List {
            Section {
                Text("Déclarez ce que vous avez sous la main. Sert à suggérer des recettes réalisables (onglet Restes) et à alléger les courses.")
                    .font(.footnote).foregroundStyle(.secondary)
                // Fin de semaine : c'est typiquement ici qu'on remet son stock à
                // jour après les courses. On signale — sans rien imposer — que la
                // semaine suivante peut être générée dans la foulée, à partir de
                // l'inventaire qu'on vient justement de corriger.
                if env.isPlannedWeekEnding {
                    Label("Votre semaine se termine : une fois votre stock à jour, l'onglet Semaine propose de générer le menu suivant à partir de ce qu'il vous reste.",
                          systemImage: "calendar.badge.clock")
                        .font(.footnote)
                        .foregroundStyle(Theme.accent)
                }
            }

            ForEach(groupedByCategory, id: \.category) { group in
                Section(group.category.displayName) {
                    ForEach(group.items) { ingredient in
                        Button { detailIngredient = ingredient } label: {
                            row(ingredient)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .searchable(text: $search, prompt: "Rechercher un ingrédient")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { creatingNew = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(item: $detailIngredient) { ingredient in IngredientDetailSheet(ingredient: ingredient) }
        .sheet(isPresented: $creatingNew) {
            NewIngredientSheet { ingredient in env.saveIngredient(ingredient) }
        }
    }

    private var filtered: [Ingredient] {
        env.ingredients
            .filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
    }

    /// Regroupement par catégorie, même logique que `ShoppingList.groupedByCategory`
    /// (tri alphabétique des catégories, puis des ingrédients à l'intérieur).
    private var groupedByCategory: [(category: IngredientCategory, items: [Ingredient])] {
        Dictionary(grouping: filtered, by: { $0.category })
            .map { (category: $0.key, items: $0.value.sorted { $0.name < $1.name }) }
            .sorted { $0.category.displayName < $1.category.displayName }
    }

    private func row(_ ingredient: Ingredient) -> some View {
        HStack {
            IngredientIconView(ingredient: ingredient, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(ingredient.name).foregroundStyle(.primary)
                if ingredient.unitPrice != nil {
                    let ref = PriceReference.referenceText(from: ingredient.unitPrice, unit: ingredient.defaultUnit)
                    Text("≈ \(ref) € / \(PriceReference.label(for: ingredient.defaultUnit))")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let quantity = env.inventoryQuantity(of: ingredient.id) {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(quantity.display).font(.subheadline).bold().foregroundStyle(Theme.accent)
                    if let delta = env.inventoryWeeklyDelta(for: ingredient.id) {
                        Text(WeeklyDeltaText.signed(delta))
                            .font(.caption2).bold()
                            .foregroundStyle(delta.value > 0 ? Theme.ok : Theme.danger)
                    }
                }
            } else {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("—").foregroundStyle(.secondary)
                    // Même non déclaré, ce que les courses de la semaine ET
                    // l'ajustement personnel vont ajouter (ou retirer, s'il est
                    // négatif) — même code visuel que la fiche ingrédient,
                    // valable pour tous les aliments.
                    if let addition = env.combinedWeeklyAddition(for: ingredient.id), addition.value != 0 {
                        Text(SignedQuantityText.compact(addition))
                            .font(.caption2).bold()
                            .foregroundStyle(addition.value > 0 ? Theme.ok : Theme.danger)
                    }
                }
            }
        }
    }
}

/// Formatage d'une variation de stock hebdomadaire (bilan achat − consommation)
/// avec le signe explicite, pour affichage coloré vert/rouge.
enum WeeklyDeltaText {
    static func signed(_ delta: Quantity) -> String {
        let magnitude = Quantity(abs(delta.value), delta.unit)
        let thisWeek = String(localized: "cette semaine")
        return delta.value > 0 ? "+\(magnitude.display) \(thisWeek)" : "-\(magnitude.display) \(thisWeek)"
    }
}

/// Formatage compact d'une quantité signée, sans suffixe — pour les endroits
/// où l'espace est limité (ex. « Courses de la semaine : +100 g », lignes de
/// liste). Complète `WeeklyDeltaText` qui inclut le suffixe « cette semaine ».
enum SignedQuantityText {
    static func compact(_ q: Quantity) -> String {
        let magnitude = Quantity(abs(q.value), q.unit)
        return q.value > 0 ? "+\(magnitude.display)" : "-\(magnitude.display)"
    }
}

/// Édition d'un ingrédient de l'inventaire : quantité en stock, prix indicatif,
/// icône personnalisée et photo (version habituellement achetée).
struct InventoryEditSheet: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    let ingredient: Ingredient

    @State private var amount: String = ""
    @State private var unit: JustCuisineKit.Unit = Units.gram
    @State private var priceText: String = ""
    @State private var category: IngredientCategory = .grocery
    @State private var isStaple: Bool = false
    @State private var notes: String = ""

    // Conditionnement magasin (optionnel — sert à « Arrondir aux paquets »).
    @State private var hasPackaging = false
    @State private var packSizeAmount: String = ""
    @State private var packSizeUnit: JustCuisineKit.Unit = Units.gram
    @State private var packPriceText: String = ""
    @State private var packLabel: String = ""

    // Personnalisation (icône & photo)
    @State private var iconKind: IconKind = .none
    @State private var iconEmoji: String = ""
    @State private var iconSymbol: String = ""
    @State private var photoRef: MediaRef?
    @State private var photoItem: PhotosPickerItem?
    @State private var usePhotoAsIcon = false

    enum IconKind: String, CaseIterable {
        case none = "Catégorie", emoji = "Emoji", symbol = "Icône Apple"

        var displayName: String {
            switch self {
            case .none: return String(localized: "Catégorie")
            case .emoji: return String(localized: "Emoji")
            case .symbol: return String(localized: "Icône Apple")
            }
        }
    }

    private static let units: [JustCuisineKit.Unit] = CommonUnits.all

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("Quantité", text: $amount)
                            .keyboardType(.decimalPad)
                        Picker("", selection: $unit) {
                            ForEach(Self.units, id: \.self) { Text($0.symbol).tag($0) }
                        }
                        .labelsHidden()
                    }
                    weeklyProjectionRow
                } header: {
                    Text("Quantité disponible")
                } footer: {
                    Text("C'est la quantité de DÉPART de la semaine. L'estimation de fin de semaine ci-dessus tient compte de ce que le planning actuel consomme et de ce que la liste de courses rachète — elle est purement indicative et ne modifie pas cette valeur.")
                }
                Section {
                    HStack {
                        TextField("Prix", text: $priceText).keyboardType(.decimalPad)
                        Text("€ / \(PriceReference.label(for: ingredient.defaultUnit))").foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Prix indicatif")
                } footer: {
                    Text("Sert au budget, avec conversion automatique des unités. Laissez vide pour aucun prix.")
                }

                Section {
                    Picker("Catégorie", selection: $category) {
                        ForEach(IngredientCategory.allCases, id: \.self) { Text($0.displayName).tag($0) }
                    }
                } header: {
                    Text("Catégorie")
                } footer: {
                    Text("Regroupe cet ingrédient dans les courses et l'inventaire (« Boulangerie », « Crèmerie », « Fruits & légumes »…).")
                }

                Section {
                    Toggle("Réserve (ingrédient de base)", isOn: $isStaple)
                } footer: {
                    Text("Un ingrédient « réserve » (beurre, sel, huile…) reste affiché comme restant dans l'onglet Restes, mais n'est jamais compté comme un « plat de restes » à part entière.")
                }

                Section {
                    TextField("Ex. « marque préférée », « toujours prendre du bio »…", text: $notes, axis: .vertical)
                        .lineLimit(3...6)
                } header: {
                    Text("Notes")
                } footer: {
                    Text("Facultatif : un rappel personnel affiché sur la fiche de l'ingrédient (Courses/Inventaire).")
                }

                packagingSection

                iconSection
                photoSection

                if env.inventoryQuantity(of: ingredient.id) != nil {
                    Section {
                        Button(role: .destructive) {
                            env.setInventory(ingredient.id, quantity: nil)
                            dismiss()
                        } label: {
                            Label("Retirer de l'inventaire", systemImage: "trash")
                        }
                    }
                }
            }
            .navigationTitle(ingredient.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Enreg.") { save() } }
            }
            .onAppear(perform: load)
            .onChange(of: photoItem) { _, item in loadPhoto(item) }
        }
    }

    /// Bilan de la semaine en cours pour cet ingrédient (achat vs consommation),
    /// purement indicatif : n'affecte jamais la valeur enregistrée ci-dessus.
    @ViewBuilder private var weeklyProjectionRow: some View {
        if let delta = env.inventoryWeeklyDelta(for: ingredient.id),
           let end = env.inventoryProjectedEndOfWeek(for: ingredient.id) {
            HStack {
                Text(WeeklyDeltaText.signed(delta))
                    .font(.footnote).bold()
                    .foregroundStyle(delta.value > 0 ? Theme.ok : Theme.danger)
                Spacer()
                Text(String(format: String(localized: "≈ %@ en fin de semaine"), end.display))
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Conditionnement magasin (facultatif)

    /// Renseigne la taille du paquet vendu en magasin. Purement optionnel :
    /// sans conditionnement défini, les courses utilisent la dose brute comme
    /// aujourd'hui — rien ne casse si on laisse ce champ vide.
    private var packagingSection: some View {
        Section {
            Toggle("Vendu par paquet / conditionnement fixe", isOn: $hasPackaging.animation())
            if hasPackaging {
                HStack {
                    TextField("Taille du paquet", text: $packSizeAmount)
                        .keyboardType(.decimalPad)
                    Picker("", selection: $packSizeUnit) {
                        ForEach(Self.units, id: \.self) { Text($0.symbol).tag($0) }
                    }
                    .labelsHidden()
                }
                HStack {
                    TextField("Prix du paquet (facultatif)", text: $packPriceText)
                        .keyboardType(.decimalPad)
                    Text("€").foregroundStyle(.secondary)
                }
                TextField("Libellé (facultatif, ex. « paquet 500 g »)", text: $packLabel)
            }
        } header: {
            Text("Conditionnement magasin")
        } footer: {
            Text(hasPackaging
                 ? "Les courses arrondiront au nombre de paquets entiers pour cet ingrédient et afficheront le surplus dans les restes (réglage « Arrondir aux paquets » dans Réglages ▸ Budget)."
                 : "Facultatif. Sans conditionnement renseigné, la dose brute est achetée — l'app fonctionne très bien sans.")
        }
    }

    // MARK: - Icône & photo

    private var iconSection: some View {
        Section {
            Picker("Icône", selection: $iconKind) {
                ForEach(IconKind.allCases, id: \.self) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.segmented)
            .disabled(usePhotoAsIcon)

            switch iconKind {
            case .none:
                EmptyView()
            case .emoji:
                TextField("Emoji (ex. 🥕)", text: $iconEmoji)
                    .disabled(usePhotoAsIcon)
                    .onChange(of: iconEmoji) { _, newValue in
                        iconEmoji = String(newValue.suffix(1))
                    }
            case .symbol:
                symbolGrid.disabled(usePhotoAsIcon)
            }
        } header: {
            Text("Icône de l'ingrédient")
        } footer: {
            Text(usePhotoAsIcon
                 ? "La photo est utilisée comme icône. Décochez ci-dessous pour choisir une autre icône."
                 : "Choisissez un emoji ou une icône Apple. Sans choix, l'icône de la catégorie est utilisée.")
        }
    }

    private var symbolGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 10) {
            ForEach(IngredientIconLibrary.foodSymbols, id: \.self) { name in
                Image(systemName: name)
                    .font(.title3)
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .foregroundStyle(iconSymbol == name ? Color.white : Theme.accent)
                    .background(iconSymbol == name ? Theme.accent : Theme.accentSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .onTapGesture { iconSymbol = name }
            }
        }
        .padding(.vertical, 4)
    }

    private var photoSection: some View {
        Section {
            if let ref = photoRef, let img = MediaStore.image(for: ref, maxPixelSize: 700) {
                Image(uiImage: img)
                    .resizable().scaledToFill()
                    .frame(maxWidth: .infinity).frame(height: 160)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                Toggle("Utiliser la photo comme icône", isOn: $usePhotoAsIcon)
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Choisir une autre photo", systemImage: "photo.on.rectangle")
                }
                Button(role: .destructive) {
                    if let ref = photoRef { MediaStore.delete(ref) }
                    photoRef = nil; photoItem = nil; usePhotoAsIcon = false
                } label: {
                    Label("Supprimer la photo", systemImage: "trash")
                }
            } else {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Ajouter une photo (accès privé)", systemImage: "photo.on.rectangle")
                }
            }
        } header: {
            Text("Photo (produit habituel)")
        } footer: {
            Text("Facultatif : la marque ou l'emballage que vous achetez d'habitude, pour vous repérer en magasin.")
        }
    }

    // MARK: - Chargement / sauvegarde

    private func load() {
        if let quantity = env.inventoryQuantity(of: ingredient.id) {
            amount = NSDecimalNumber(decimal: quantity.value).stringValue
            unit = quantity.unit
        } else {
            unit = ingredient.defaultUnit
        }
        priceText = PriceReference.referenceText(from: ingredient.unitPrice, unit: ingredient.defaultUnit)
        category = ingredient.category
        isStaple = ingredient.isStaple
        notes = ingredient.notes ?? ""
        if let pack = ingredient.packaging {
            hasPackaging = true
            packSizeAmount = NSDecimalNumber(decimal: pack.packSize.value).stringValue
            packSizeUnit = pack.packSize.unit
            packPriceText = pack.pricePerPack.map { NSDecimalNumber(decimal: $0.amount).stringValue } ?? ""
            packLabel = pack.label ?? ""
        } else {
            hasPackaging = false
            packSizeUnit = ingredient.defaultUnit
        }
        switch ingredient.icon {
        case .emoji(let e): iconKind = .emoji; iconEmoji = e
        case .symbol(let s): iconKind = .symbol; iconSymbol = s
        case .none: iconKind = .none
        }
        photoRef = ingredient.photo
        usePhotoAsIcon = ingredient.usePhotoAsIcon
    }

    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            if let data = try? await item.loadTransferable(type: Data.self) {
                let ref = try? MediaStore.importImage(data: data)
                await MainActor.run { if let ref { photoRef = ref } }
            }
        }
    }

    private var selectedIcon: RecipeIcon? {
        switch iconKind {
        case .none: return nil
        case .emoji:
            let e = iconEmoji.trimmingCharacters(in: .whitespaces)
            return e.isEmpty ? nil : .emoji(e)
        case .symbol:
            return iconSymbol.isEmpty ? nil : .symbol(iconSymbol)
        }
    }

    /// `nil` si le conditionnement est désactivé ou incomplet (taille manquante
    /// ou nulle) — dans ce cas les courses retombent sur la dose brute, comme
    /// pour tout ingrédient sans conditionnement renseigné.
    private var newPackaging: PackagingUnit? {
        guard hasPackaging else { return nil }
        guard let size = Decimal(string: packSizeAmount.replacingOccurrences(of: ",", with: ".")), size > 0 else { return nil }
        let price = Decimal(string: packPriceText.replacingOccurrences(of: ",", with: ".")).map { Money($0) }
        let label = packLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        return PackagingUnit(packSize: Quantity(size, packSizeUnit), pricePerPack: price, label: label.isEmpty ? nil : label)
    }

    private func save() {
        // Référentiel : prix + personnalisation (icône, photo). Enregistré d'abord
        // pour que le recalcul déclenché par `setInventory` voie les nouveaux prix.
        let newPrice = PriceReference.unitPrice(fromReferenceText: priceText, unit: ingredient.defaultUnit)
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let updated = Ingredient(
            id: ingredient.id, name: ingredient.name, category: category,
            defaultUnit: ingredient.defaultUnit, isStaple: isStaple,
            packaging: newPackaging, densityGPerML: ingredient.densityGPerML,
            unitPrice: newPrice, notes: trimmedNotes.isEmpty ? nil : trimmedNotes,
            icon: selectedIcon, photo: photoRef,
            usePhotoAsIcon: usePhotoAsIcon && photoRef != nil)
        if updated != ingredient { env.saveIngredient(updated) }

        // Inventaire : quantité réellement présente (déclenche le recalcul global).
        let value = Decimal(string: amount.replacingOccurrences(of: ",", with: ".")) ?? 0
        env.setInventory(ingredient.id, quantity: value > 0 ? Quantity(value, unit) : nil)
        dismiss()
    }
}
