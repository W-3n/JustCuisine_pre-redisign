import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers
import JustCuisineKit

/// Mode d'ouverture de l'éditeur.
enum RecipeEditorMode {
    case newRecipe          // créer une recette (première version)
    case editVariant        // éditer une version existante
    case newVariant         // « Décliner » : créer une nouvelle version d'une recette
}

/// Requête d'édition (Identifiable pour `.sheet(item:)`).
struct RecipeEditorRequest: Identifiable {
    let id = UUID()
    let mode: RecipeEditorMode
    let recipe: Recipe?
    let variant: RecipeVariant?

    static func create() -> RecipeEditorRequest {
        RecipeEditorRequest(mode: .newRecipe, recipe: nil, variant: nil)
    }
    static func edit(_ recipe: Recipe, _ variant: RecipeVariant) -> RecipeEditorRequest {
        RecipeEditorRequest(mode: .editVariant, recipe: recipe, variant: variant)
    }
    static func decline(_ recipe: Recipe, from variant: RecipeVariant) -> RecipeEditorRequest {
        RecipeEditorRequest(mode: .newVariant, recipe: recipe, variant: variant)
    }
}

/// Création / édition d'une recette ou d'une de ses versions. Tout est
/// réellement persisté via `AppEnvironment` (aucune donnée factice).
struct RecipeEditorView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss

    private let mode: RecipeEditorMode
    private let recipeID: UUID?
    private let editVariantID: UUID?     // non-nil uniquement en mode .editVariant

    @State private var name: String
    @State private var variantLabel: String
    @State private var servingsBase: Int
    @State private var activeMinutes: Int
    @State private var useOverride: Bool
    @State private var overrideMinutes: Int
    @State private var totalMinutes: Int
    @State private var shelfLifeDays: Int
    @State private var rating: Int
    @State private var lines: [EditorLine]
    @State private var requiredEquipment: Set<CookingAppliance>
    @State private var canBeEatenCold: Bool
    @State private var isTransportable: Bool
    @State private var requiresReheating: Bool
    /// « Doit rester au frais ». Cette contrainte existait dans le moteur mais
    /// n'était éditable NULLE PART : elle était systématiquement enregistrée à
    /// « inconnu », donc le réglage de conservation au lieu de repas n'avait
    /// aucun effet sur les recettes personnelles.
    @State private var requiresRefrigeration: Bool
    @State private var isFavorite: Bool
    @State private var steps: [EditableStep]
    @State private var editStepIndex: Int?
    @State private var notes: String
    @State private var videoRef: MediaRef?
    @State private var tags: [String]
    @State private var newTag: String = ""

    @State private var videoURLText: String
    @State private var imageRef: MediaRef?
    @State private var photoItem: PhotosPickerItem?
    @State private var iconKind: IconKind
    @State private var iconEmoji: String
    @State private var iconSymbol: String

    @State private var pickingIngredient = false
    @State private var importingVideo = false

    enum IconKind: String, CaseIterable {
        case none = "Aucune", emoji = "Emoji", symbol = "Icône Apple"

        var displayName: String {
            switch self {
            case .none: return String(localized: "Aucune")
            case .emoji: return String(localized: "Emoji")
            case .symbol: return String(localized: "Icône Apple")
            }
        }
    }

    static let foodSymbols = IngredientIconLibrary.foodSymbols

    struct EditorLine: Identifiable {
        let id = UUID()
        var ingredientID: UUID
        var amount: String
        var unit: JustCuisineKit.Unit
    }

    private static let selectableUnits: [JustCuisineKit.Unit] = CommonUnits.all

    init(request: RecipeEditorRequest) {
        self.mode = request.mode
        self.recipeID = request.recipe?.id
        self.editVariantID = (request.mode == .editVariant) ? request.variant?.id : nil

        let v = request.variant
        _name = State(initialValue: request.recipe?.name ?? "")
        _variantLabel = State(initialValue: Self.initialLabel(for: request))
        _servingsBase = State(initialValue: v?.servingsBase ?? 2)
        _activeMinutes = State(initialValue: v?.activePrepTime.minutes ?? 15)
        _useOverride = State(initialValue: v?.activePrepTimeOverride != nil)
        _overrideMinutes = State(initialValue: v?.activePrepTimeOverride?.minutes ?? v?.activePrepTime.minutes ?? 15)
        _totalMinutes = State(initialValue: v?.totalTime.minutes ?? 30)
        _shelfLifeDays = State(initialValue: v?.shelfLifeDays ?? 3)
        _rating = State(initialValue: v?.rating ?? 0)
        _requiredEquipment = State(initialValue: v?.constraints.requiredEquipment ?? [])
        _canBeEatenCold = State(initialValue: v?.constraints.canBeEatenCold == true)
        _isTransportable = State(initialValue: v?.constraints.isTransportable == true)
        _requiresReheating = State(initialValue: v?.constraints.requiresReheating == true)
        _requiresRefrigeration = State(initialValue: v?.constraints.requiresRefrigeration == true)
        _isFavorite = State(initialValue: request.recipe?.isFavorite ?? false)
        _steps = State(initialValue: (v?.steps ?? []).map { EditableStep(step: $0) })
        _notes = State(initialValue: v?.notes ?? "")
        _videoRef = State(initialValue: v?.video)
        _videoURLText = State(initialValue: v?.videoURL?.absoluteString ?? "")
        _imageRef = State(initialValue: v?.imageRef)
        _photoItem = State(initialValue: nil)
        switch request.recipe?.icon {
        case .emoji(let e):
            _iconKind = State(initialValue: .emoji); _iconEmoji = State(initialValue: e); _iconSymbol = State(initialValue: "")
        case .symbol(let s):
            _iconKind = State(initialValue: .symbol); _iconEmoji = State(initialValue: ""); _iconSymbol = State(initialValue: s)
        case .none:
            _iconKind = State(initialValue: .none); _iconEmoji = State(initialValue: ""); _iconSymbol = State(initialValue: "")
        }
        _tags = State(initialValue: (request.recipe?.tags ?? []).sorted())
        _lines = State(initialValue: (v?.ingredients ?? []).map {
            EditorLine(ingredientID: $0.ingredientID,
                       amount: NSDecimalNumber(decimal: $0.quantity.value).stringValue,
                       unit: $0.quantity.unit)
        })
    }

    /// Libellé initial : conservé en édition, prochaine lettre disponible en déclinaison.
    private static func initialLabel(for request: RecipeEditorRequest) -> String {
        switch request.mode {
        case .editVariant:
            return request.variant?.label ?? "A"
        case .newVariant:
            let existing = Set((request.recipe?.variants ?? []).map { $0.label })
            for scalar in 65...90 {                     // A … Z
                let candidate = String(Character(UnicodeScalar(scalar)!))
                if !existing.contains(candidate) { return candidate }
            }
            return "V\((request.recipe?.variants.count ?? 0) + 1)"
        case .newRecipe:
            return "A"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Recette") {
                    TextField("Nom de la recette", text: $name)
                    TextField("Nom de la version (A, B, Épicée…)", text: $variantLabel)
                }

                iconSection
                photoSection

                Section("Vidéo") {
                    if let ref = videoRef {
                        RecipeVideoPlayer(ref: ref)
                        Button(role: .destructive) { videoRef = nil } label: {
                            Label("Retirer la vidéo locale", systemImage: "trash")
                        }
                    } else {
                        Button { importingVideo = true } label: {
                            Label("Vidéo locale (Fichiers)", systemImage: "film.stack")
                        }
                    }
                    TextField("Lien vidéo (YouTube, Instagram…)", text: $videoURLText)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                }

                Section("Durées") {
                    Stepper(String(format: String(localized: "Prépa active : %ld min"), activeMinutes), value: $activeMinutes, in: 0...600, step: 5)
                    Toggle("Ajuster ma durée active", isOn: $useOverride)
                    if useOverride {
                        Stepper(String(format: String(localized: "Ma durée : %ld min (natif %ld)"), overrideMinutes, activeMinutes),
                                value: $overrideMinutes, in: 0...600, step: 5)
                    }
                    Stepper(String(format: String(localized: "Temps total : %ld min"), totalMinutes), value: $totalMinutes, in: 0...600, step: 5)
                }

                Section("Portions & conservation") {
                    Stepper(String(format: String(localized: "Portions de base : %ld"), servingsBase), value: $servingsBase, in: 1...20)
                    Stepper(String(format: String(localized: "Conservation : %ld j"), shelfLifeDays), value: $shelfLifeDays, in: 1...14)
                    ratingPicker
                }

                Section("Ingrédients") {
                    ForEach($lines) { $line in ingredientRow($line) }
                        .onDelete { lines.remove(atOffsets: $0) }
                    Button { pickingIngredient = true } label: {
                        Label("Ajouter un ingrédient", systemImage: "plus.circle")
                    }
                }

                Section("Équipement requis") {
                    ForEach([CookingAppliance.oven, .stovetop, .microwave, .airfryer], id: \.self) { appliance in
                        Toggle(appliance.displayName, isOn: equipmentBinding(appliance))
                    }
                }

                Section {
                    Toggle("Se mange froide", isOn: $canBeEatenCold)
                    Toggle("Se transporte bien", isOn: $isTransportable)
                    Toggle("Doit être réchauffée", isOn: $requiresReheating)
                    Toggle("Doit rester au frais", isOn: $requiresRefrigeration)
                } header: {
                    Text("Repas à l'extérieur (facultatif)")
                } footer: {
                    Text("Ne concerne que les repas marqués « Extérieur » dans votre calendrier. Ces cases DISENT quelque chose sur la recette ; laissées décochées, elles ne disent rien et la recette reste proposée partout. « Doit rester au frais » n'écarte la recette que si vous avez indiqué (Réglages ▸ Équipement) que le repas passe la journée entière hors du frigo.")
                }

                Section {
                    ForEach($steps) { $item in
                        VStack(alignment: .leading, spacing: 6) {
                            TextField("Instruction", text: $item.step.instruction, axis: .vertical)
                            Button {
                                editStepIndex = steps.firstIndex(where: { $0.id == item.id })
                            } label: {
                                Label(item.step.hasExplanation ? "Modifier « Pourquoi ? »" : "Ajouter « Pourquoi ? »",
                                      systemImage: item.step.hasExplanation ? "questionmark.circle.fill" : "questionmark.circle")
                                    .font(.caption)
                            }
                            .buttonStyle(.borderless)
                            .foregroundStyle(Theme.accent)
                        }
                    }
                    .onDelete { steps.remove(atOffsets: $0) }
                    .onMove { steps.move(fromOffsets: $0, toOffset: $1) }
                    Button {
                        steps.append(EditableStep(step: RecipeStep(instruction: "")))
                    } label: {
                        Label("Ajouter une étape", systemImage: "plus")
                    }
                } header: {
                    Text("Étapes")
                } footer: {
                    Text("Chaque étape peut recevoir une explication « Pourquoi ? » facultative (importance, phénomènes, erreurs, réussite, variantes, substitutions).")
                }

                Section("Avis") {
                    TextField("Note libre", text: $notes, axis: .vertical)
                }

                Section("Tags") {
                    ForEach(tags, id: \.self) { tag in
                        HStack {
                            Label(tag, systemImage: "tag")
                            Spacer()
                            Button { tags.removeAll { $0 == tag } } label: {
                                Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    HStack {
                        TextField("Ajouter un tag (ex. plats/rapides)", text: $newTag)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .onSubmit { addTag() }
                        Button("Ajouter") { addTag() }
                            .disabled(newTag.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    if !suggestedTags.isEmpty {
                        Menu("Réutiliser un tag existant…") {
                            ForEach(suggestedTags, id: \.self) { tag in
                                Button(tag) { addExisting(tag) }
                            }
                        }
                        .font(.footnote)
                    }
                }

                Section {
                    Toggle("Ajouter aux favoris", isOn: $isFavorite)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enreg.") { save() }.disabled(!canSave)
                }
            }
            .sheet(isPresented: $pickingIngredient) {
                IngredientPickerSheet { ingredient in
                    lines.append(EditorLine(ingredientID: ingredient.id, amount: "1", unit: ingredient.defaultUnit))
                }
            }
            .sheet(isPresented: Binding(
                get: { editStepIndex != nil },
                set: { if !$0 { editStepIndex = nil } })) {
                if let i = editStepIndex, steps.indices.contains(i) {
                    StepExplanationSheet(step: $steps[i].step)
                }
            }
            .fileImporter(isPresented: $importingVideo, allowedContentTypes: [.movie, .video]) { result in
                if case .success(let url) = result { importVideo(url) }
            }
            .onChange(of: photoItem) { _, item in loadPhoto(item) }
        }
    }

    // MARK: - Apparence (icône & photo)

    private var iconSection: some View {
        Section("Icône de la recette") {
            Picker("Type d'icône", selection: $iconKind) {
                ForEach(IconKind.allCases, id: \.self) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.segmented)

            switch iconKind {
            case .none:
                EmptyView()
            case .emoji:
                TextField("Emoji (ex. 🍝)", text: $iconEmoji)
                    .onChange(of: iconEmoji) { _, newValue in
                        iconEmoji = String(newValue.suffix(1))   // conserve le dernier caractère saisi
                    }
            case .symbol:
                symbolGrid
            }
        }
    }

    private var symbolGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 10) {
            ForEach(Self.foodSymbols, id: \.self) { name in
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
        Section("Photo (par version)") {
            if let ref = imageRef, let img = MediaStore.image(for: ref, maxPixelSize: 700) {
                Image(uiImage: img)
                    .resizable().scaledToFill()
                    .frame(maxWidth: .infinity).frame(height: 160)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                Button(role: .destructive) { imageRef = nil; photoItem = nil } label: {
                    Label("Retirer la photo", systemImage: "trash")
                }
            } else {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Choisir une photo (accès privé)", systemImage: "photo.on.rectangle")
                }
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

    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            if let data = try? await item.loadTransferable(type: Data.self) {
                let ref = try? MediaStore.importImage(data: data)
                await MainActor.run { imageRef = ref }
            }
        }
    }

    private var title: String {
        switch mode {
        case .newRecipe: return String(localized: "Nouvelle recette")
        case .editVariant: return String(localized: "Modifier la version")
        case .newVariant: return String(localized: "Nouvelle version")
        }
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && !variantLabel.trimmingCharacters(in: .whitespaces).isEmpty
    }

    // MARK: - Sous-vues

    private var ratingPicker: some View {
        HStack {
            Text("Note")
            Spacer()
            ForEach(1...5, id: \.self) { i in
                Image(systemName: i <= rating ? "star.fill" : "star")
                    .foregroundStyle(.yellow)
                    .onTapGesture { rating = (rating == i) ? 0 : i }
            }
        }
    }

    private func ingredientRow(_ line: Binding<EditorLine>) -> some View {
        HStack {
            Text(env.ingredientName(line.wrappedValue.ingredientID)).font(.subheadline)
            Spacer()
            TextField("Qté", text: line.amount)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 60)
            Picker("", selection: line.unit) {
                ForEach(Self.selectableUnits, id: \.self) { Text($0.symbol).tag($0) }
            }
            .labelsHidden()
        }
    }

    private func equipmentBinding(_ appliance: CookingAppliance) -> Binding<Bool> {
        Binding(
            get: { requiredEquipment.contains(appliance) },
            set: { on in
                if on { requiredEquipment.insert(appliance) } else { requiredEquipment.remove(appliance) }
            })
    }

    // MARK: - Tags

    private var suggestedTags: [String] {
        env.allTags.filter { !tags.contains($0) }
    }

    private func addTag() {
        let t = newTag.trimmingCharacters(in: .whitespaces).lowercased()
        newTag = ""
        guard !t.isEmpty, !tags.contains(t) else { return }
        tags.append(t)
        tags.sort()
    }

    private func addExisting(_ tag: String) {
        guard !tags.contains(tag) else { return }
        tags.append(tag)
        tags.sort()
    }

    // MARK: - Actions

    private func importVideo(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        videoRef = try? MediaStore.importVideo(from: url)
    }

    private func buildVariant() -> RecipeVariant {
        let ingredients: [RecipeIngredient] = lines.compactMap { line in
            guard let value = Decimal(string: line.amount.replacingOccurrences(of: ",", with: ".")) else { return nil }
            return RecipeIngredient(ingredientID: line.ingredientID, quantity: Quantity(value, line.unit))
        }
        let builtSteps: [RecipeStep] = steps.map(\.step)
            .map { RecipeStep(instruction: $0.instruction.trimmingCharacters(in: .whitespaces),
                              duration: $0.duration, explanation: $0.explanation) }
            .filter { !$0.instruction.isEmpty }
        let constraints = RecipeConstraints(
            requiredEquipment: requiredEquipment,
            // Convention A7 (permissive) : une case décochée vaut « on ne sait
            // pas » (`nil`) et non « non » — la recette reste alors proposée.
            // Seule une case COCHÉE affirme une contrainte.
            requiresReheating: requiresReheating ? true : nil,
            requiresRefrigeration: requiresRefrigeration ? true : nil,
            canBeEatenCold: canBeEatenCold ? true : nil,
            isTransportable: isTransportable ? true : nil)
        let trimmedURL = videoURLText.trimmingCharacters(in: .whitespaces)
        let videoURL: URL? = trimmedURL.isEmpty ? nil : URL(string: trimmedURL)
        return RecipeVariant(
            id: editVariantID ?? UUID(),
            label: variantLabel.trimmingCharacters(in: .whitespaces),
            ingredients: ingredients,
            servingsBase: servingsBase,
            activePrepTime: TimeSpan(activeMinutes),
            activePrepTimeOverride: useOverride ? TimeSpan(overrideMinutes) : nil,
            totalTime: TimeSpan(totalMinutes),
            shelfLifeDays: shelfLifeDays,
            rating: rating > 0 ? rating : nil,
            constraints: constraints,
            steps: builtSteps,
            video: videoRef,
            videoURL: videoURL,
            imageRef: imageRef,
            notes: notes.trimmingCharacters(in: .whitespaces).isEmpty ? nil : notes)
    }

    private func save() {
        let variant = buildVariant()

        let tagSet = Set(tags)

        switch mode {
        case .newRecipe:
            let recipe = Recipe(name: name, variants: [variant], defaultVariantID: variant.id,
                                isFavorite: isFavorite, tags: tagSet, icon: selectedIcon,
                                addedAt: Date())
            env.saveRecipe(recipe)

        case .editVariant:
            guard let id = recipeID, let base = env.recipe(withID: id) else { break }
            var variants = base.variants
            if let idx = variants.firstIndex(where: { $0.id == variant.id }) {
                variants[idx] = variant
            } else {
                variants.append(variant)
            }
            env.saveRecipe(base.with(name: name, isFavorite: isFavorite, variants: variants,
                                     tags: tagSet, icon: selectedIcon))

        case .newVariant:
            guard let id = recipeID, let base = env.recipe(withID: id) else { break }
            var variants = base.variants
            variants.append(variant)
            env.saveRecipe(base.with(name: name, isFavorite: isFavorite, variants: variants,
                                     tags: tagSet, icon: selectedIcon))
        }
        dismiss()
    }
}

// MARK: - Édition d'une étape (wrapper identifiable + feuille « Pourquoi ? »)

/// Enveloppe identifiable pour éditer les étapes dans un `ForEach`.
struct EditableStep: Identifiable, Equatable {
    let id = UUID()
    var step: RecipeStep
}

/// Feuille d'édition de l'explication pédagogique d'une étape (tous les champs
/// facultatifs : listes saisies une entrée par ligne).
private struct StepExplanationSheet: View {
    @Binding var step: RecipeStep
    @Environment(\.dismiss) private var dismiss

    @State private var importance = ""
    @State private var science = ""
    @State private var successSigns = ""
    @State private var commonMistakes = ""
    @State private var tips = ""
    @State private var variants = ""
    @State private var substitutions = ""
    @State private var hasDuration = false
    @State private var minutes = 5

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Indiquer une durée", isOn: $hasDuration)
                    if hasDuration { Stepper(String(format: String(localized: "%ld min"), minutes), value: $minutes, in: 1...600) }
                } header: {
                    Text("Durée de l'étape (facultatif)")
                }
                Section("Pourquoi ? (résumé)") {
                    TextField("Pourquoi cette étape est importante", text: $importance, axis: .vertical)
                }
                Section("Ce qui se passe") {
                    TextField("Phénomène culinaire ou chimique", text: $science, axis: .vertical)
                }
                multiSection(String(localized: "Signes de réussite"), $successSigns)
                multiSection(String(localized: "Erreurs fréquentes"), $commonMistakes)
                multiSection(String(localized: "Conseils"), $tips)
                multiSection(String(localized: "Variantes"), $variants)
                multiSection(String(localized: "Substitutions"), $substitutions)
            }
            .navigationTitle("Pourquoi ?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Enreg.") { apply(); dismiss() } }
            }
            .onAppear(perform: load)
        }
    }

    @ViewBuilder private func multiSection(_ title: String, _ text: Binding<String>) -> some View {
        Section {
            TextField("Une entrée par ligne", text: text, axis: .vertical).frame(minHeight: 44)
        } header: {
            Text(title)
        } footer: {
            Text("Une entrée par ligne.")
        }
    }

    private func load() {
        if let d = step.duration { hasDuration = true; minutes = d.minutes }
        let e = step.explanation
        importance = e?.importance ?? ""
        science = e?.science ?? ""
        successSigns = (e?.successSigns ?? []).joined(separator: "\n")
        commonMistakes = (e?.commonMistakes ?? []).joined(separator: "\n")
        tips = (e?.tips ?? []).joined(separator: "\n")
        variants = (e?.variants ?? []).joined(separator: "\n")
        substitutions = (e?.substitutions ?? []).joined(separator: "\n")
    }

    private func apply() {
        func lines(_ s: String) -> [String] {
            s.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
        func nilIfEmpty(_ s: String) -> String? {
            let t = s.trimmingCharacters(in: .whitespaces); return t.isEmpty ? nil : t
        }
        let e = StepExplanation(
            importance: nilIfEmpty(importance), science: nilIfEmpty(science),
            successSigns: lines(successSigns), commonMistakes: lines(commonMistakes),
            tips: lines(tips), variants: lines(variants), substitutions: lines(substitutions))
        step.duration = hasDuration ? TimeSpan(minutes) : nil
        step.explanation = e.isEmpty ? nil : e
    }
}
