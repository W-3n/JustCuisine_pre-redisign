import SwiftUI
import UIKit
import JustCuisineKit

/// Détail d'une recette : vidéo, variantes A/B, temps, ingrédients, étapes, avis.
struct RecipeDetailView: View {
    @Environment(AppEnvironment.self) private var env
    let recipeID: UUID
    @State private var selectedVariantID: UUID?
    @State private var editorRequest: RecipeEditorRequest?
    @State private var confirmDeleteVariant = false
    @State private var shareItem: ShareItem?
    /// Libellé de préparation d'un partage (`nil` = aucun en cours) : même retour
    /// visuel que dans la liste des recettes, pour ne jamais laisser l'app
    /// paraître figée pendant l'encodage du fichier ou du PDF.
    @State private var sharePreparationLabel: String?
    @State private var shareError: String?

    var body: some View {
        if let recipe = env.recipe(withID: recipeID) {
            detail(recipe)
        } else {
            ContentUnavailableView("Recette introuvable", systemImage: "questionmark")
        }
    }

    private func detail(_ recipe: Recipe) -> some View {
        let variant = recipe.variants.first { $0.id == (selectedVariantID ?? recipe.defaultVariantID) }
            ?? recipe.activeVariant

        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                heroMedia(variant)

                versionsBlock(recipe, current: variant)

                if !recipe.tags.isEmpty { tagsRow(recipe) }

                timesRow(variant)
                ingredientsSection(variant)
                if !variant.steps.isEmpty { stepsSection(variant) }
                ratingRow(variant)
                if let notes = variant.notes, !notes.isEmpty {
                    sectionTitle(String(localized: "Avis"))
                    Text("« \(notes) »").italic().foregroundStyle(.secondary)
                }
            }
            .padding(16)
        }
        .background(Theme.groupedBackground)
        .navigationTitle(recipe.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { shareJSON(recipe) } label: {
                        Label("Partager (JustCuisine)", systemImage: "square.and.arrow.up.on.square")
                    }
                    Button { sharePDF(recipe) } label: {
                        Label("Partager en PDF", systemImage: "doc.richtext")
                    }
                } label: { Image(systemName: "square.and.arrow.up") }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { editorRequest = .edit(recipe, variant) } label: {
                        Label("Modifier cette version", systemImage: "pencil")
                    }
                    Button { editorRequest = .decline(recipe, from: variant) } label: {
                        Label("Décliner (nouvelle version)", systemImage: "plus.square.on.square")
                    }
                    if recipe.variants.count > 1 && variant.id != recipe.defaultVariantID {
                        Button {
                            env.saveRecipe(recipe.with(defaultVariantID: variant.id))
                        } label: { Label("Définir comme version par défaut", systemImage: "checkmark.seal") }
                    }
                    Divider()
                    Button {
                        env.saveRecipe(recipe.with(isFavorite: !recipe.isFavorite))
                    } label: {
                        Label(recipe.isFavorite ? "Retirer des favoris" : "Ajouter aux favoris", systemImage: "star")
                    }
                    Button {
                        env.saveRecipe(recipe.with(isArchived: !recipe.isArchived))
                    } label: {
                        Label(recipe.isArchived ? "Désarchiver" : "Archiver", systemImage: "archivebox")
                    }
                    if recipe.variants.count > 1 {
                        Divider()
                        Button(role: .destructive) { confirmDeleteVariant = true } label: {
                            Label("Supprimer cette version", systemImage: "trash")
                        }
                    }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .sheet(item: $editorRequest) { RecipeEditorView(request: $0) }
        .sheet(item: $shareItem) { ShareSheet(items: $0.urls) }
        .overlay {
            if let label = sharePreparationLabel {
                ZStack {
                    Color.black.opacity(0.15).ignoresSafeArea()
                    VStack(spacing: 10) {
                        ProgressView()
                        Text(label).font(.footnote).foregroundStyle(.secondary)
                    }
                    .padding(20)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: sharePreparationLabel)
        .alert("Partage impossible", isPresented: Binding(
            get: { shareError != nil }, set: { if !$0 { shareError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(shareError ?? "") }
        .confirmationDialog(String(format: String(localized: "Supprimer la version « %@ » ?"), variant.label),
                            isPresented: $confirmDeleteVariant, titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) { deleteVariant(variant, from: recipe) }
            Button("Annuler", role: .cancel) {}
        }
    }

    // MARK: - Partage (JSON JustCuisine / PDF)

    private func shareJSON(_ recipe: Recipe) {
        Task { @MainActor in
            sharePreparationLabel = String(localized: "Préparation du fichier…")
            defer { sharePreparationLabel = nil }
            let collection = env.makeRecipeCollection(recipes: [recipe], title: recipe.name)
            guard let url = await RecipeShareFiles.writeCollection(collection, filename: recipe.name) else {
                shareError = String(localized: "Impossible de préparer le fichier de partage. Vérifiez l'espace disponible sur l'appareil.")
                return
            }
            shareItem = ShareItem(urls: [url])
        }
    }

    private func sharePDF(_ recipe: Recipe) {
        Task { @MainActor in
            sharePreparationLabel = String(localized: "Génération du PDF…")
            defer { sharePreparationLabel = nil }
            guard let data = await RecipePDFRenderer.makePDF(recipes: [recipe], nameFor: { env.ingredientName($0) }),
                  let url = await RecipeShareFiles.writePDF(data, filename: recipe.name) else {
                shareError = String(localized: "Impossible de générer le PDF. Vérifiez l'espace disponible sur l'appareil.")
                return
            }
            shareItem = ShareItem(urls: [url])
        }
    }

    // MARK: - Gestion des versions

    @ViewBuilder private func versionsBlock(_ recipe: Recipe, current: RecipeVariant) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if recipe.variants.count > 1 {
                Picker("Version", selection: Binding(
                    get: { selectedVariantID ?? recipe.defaultVariantID },
                    set: { selectedVariantID = $0 })) {
                    ForEach(recipe.variants) { Text(String(format: String(localized: "Version %@"), $0.label)).tag($0.id) }
                }
                .pickerStyle(.segmented)
            }
            HStack {
                if current.id == recipe.defaultVariantID {
                    Label("Version par défaut", systemImage: "checkmark.seal.fill")
                        .font(.caption2).foregroundStyle(Theme.accent)
                }
                Spacer()
                Button { editorRequest = .decline(recipe, from: current) } label: {
                    Label("Décliner", systemImage: "plus.square.on.square")
                }
                .font(.caption)
            }
        }
    }

    private func deleteVariant(_ variant: RecipeVariant, from recipe: Recipe) {
        guard recipe.variants.count > 1 else { return }
        let variants = recipe.variants.filter { $0.id != variant.id }
        let newDefault = recipe.defaultVariantID == variant.id ? variants[0].id : recipe.defaultVariantID
        env.saveRecipe(recipe.with(variants: variants, defaultVariantID: newDefault))
        selectedVariantID = newDefault
    }

    // MARK: - Média (photo / vidéo locale / lien vidéo)

    @ViewBuilder private func heroMedia(_ v: RecipeVariant) -> some View {
        if let ref = v.imageRef, let img = MediaStore.image(for: ref, maxPixelSize: 900) {
            Image(uiImage: img)
                .resizable().scaledToFill()
                .frame(maxWidth: .infinity).frame(height: 200)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        if let video = v.video {
            RecipeVideoPlayer(ref: video)
        }
        if let url = v.videoURL {
            Link(destination: url) {
                Label("Ouvrir la vidéo", systemImage: "play.rectangle.fill")
                    .font(.subheadline).bold()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Theme.accentSoft)
                    .foregroundStyle(Theme.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }

    // MARK: - Tags (au niveau de la recette : communs à toutes les versions)

    private func tagsRow(_ recipe: Recipe) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(recipe.tags.sorted(), id: \.self) { tag in
                    Label(tag, systemImage: "tag")
                        .font(.caption).bold()
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Theme.accentSoft)
                        .foregroundStyle(Theme.accent)
                        .clipShape(Capsule())
                }
            }
        }
    }

    // MARK: - Sections

    private func timesRow(_ v: RecipeVariant) -> some View {
        HStack(spacing: 10) {
            infoPill(title: String(localized: "Actif"), value: activeText(v), icon: "bolt")
            infoPill(title: String(localized: "Total"), value: v.totalTime.display, icon: "clock")
            if !v.constraints.requiredEquipment.isEmpty {
                infoPill(title: String(localized: "Matériel"),
                         value: v.constraints.requiredEquipment.map { $0.displayName }.sorted().joined(separator: ", "),
                         icon: "oven")
            }
        }
    }

    private func activeText(_ v: RecipeVariant) -> String {
        if let override = v.activePrepTimeOverride {
            return "\(override.display) (\(v.activePrepTime.display))"
        }
        return v.activePrepTime.display
    }

    private func ingredientsSection(_ v: RecipeVariant) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(String(format: String(localized: "Ingrédients (pour %ld part(s))"), v.servingsBase))
            ForEach(Array(v.ingredients.enumerated()), id: \.offset) { _, ri in
                HStack {
                    Text(env.ingredientName(ri.ingredientID))
                    Spacer()
                    Text(ri.quantity.display).foregroundStyle(.secondary)
                }
                .font(.subheadline)
            }
        }
        .cardStyle()
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stepsSection(_ v: RecipeVariant) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(String(localized: "Étapes"))
            ForEach(Array(v.steps.enumerated()), id: \.offset) { i, step in
                StepRowView(index: i + 1, step: step)
            }
        }
        .cardStyle()
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func ratingRow(_ v: RecipeVariant) -> some View {
        HStack(spacing: 4) {
            sectionTitle(String(localized: "Note"))
            Spacer()
            ForEach(1...5, id: \.self) { i in
                Image(systemName: i <= (v.rating ?? 0) ? "star.fill" : "star")
                    .foregroundStyle(.yellow)
            }
        }
    }

    private func infoPill(title: String, value: String, icon: String) -> some View {
        VStack(spacing: 2) {
            Label(title, systemImage: icon).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.caption).bold().multilineTextAlignment(.center)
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

// MARK: - Étape avec explication pédagogique facultative (« Pourquoi ? »)

/// Ligne d'étape : l'instruction reste lisible telle quelle ; un discret « ? »
/// n'apparaît que si l'étape porte une explication, et la révèle au toucher.
private struct StepRowView: View {
    let index: Int
    let step: RecipeStep
    @State private var showWhy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 8) {
                Text("\(index).").bold().foregroundStyle(Theme.accent)
                Text(step.instruction)
                Spacer(minLength: 4)
                if let d = step.duration {
                    Text(d.display).font(.caption2).foregroundStyle(.secondary)
                }
                if step.hasExplanation {
                    Button {
                        withAnimation(.snappy) { showWhy.toggle() }
                    } label: {
                        Image(systemName: showWhy ? "questionmark.circle.fill" : "questionmark.circle")
                            .foregroundStyle(Theme.accent)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Pourquoi ?"))
                }
            }
            .font(.subheadline)

            if showWhy, let e = step.explanation {
                WhyView(explanation: e)
                    .padding(.leading, 20)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}

/// Contenu d'une explication « Pourquoi ? » : n'affiche que les champs renseignés.
private struct WhyView: View {
    let explanation: StepExplanation

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let imp = explanation.importance, !imp.isEmpty { paragraph(String(localized: "Pourquoi ?"), imp) }
            if let sci = explanation.science, !sci.isEmpty { paragraph(String(localized: "Ce qui se passe"), sci) }
            bulletList(String(localized: "À réussir"), explanation.successSigns, "checkmark.seal")
            bulletList(String(localized: "Erreurs fréquentes"), explanation.commonMistakes, "exclamationmark.triangle")
            bulletList(String(localized: "Conseils"), explanation.tips, "lightbulb")
            bulletList(String(localized: "Variantes"), explanation.variants, "arrow.triangle.branch")
            bulletList(String(localized: "Substitutions"), explanation.substitutions, "arrow.left.arrow.right")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Theme.accentSoft)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .font(.caption)
    }

    @ViewBuilder private func paragraph(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2.bold()).foregroundStyle(Theme.accent)
            Text(text).foregroundStyle(.primary)
        }
    }

    @ViewBuilder private func bulletList(_ title: String, _ items: [String], _ icon: String) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.caption2.bold()).foregroundStyle(Theme.accent)
                ForEach(items, id: \.self) { item in
                    Label(item, systemImage: icon)
                        .labelStyle(.titleAndIcon)
                        .foregroundStyle(.primary)
                }
            }
        }
    }
}
