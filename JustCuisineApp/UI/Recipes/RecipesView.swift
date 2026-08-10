import SwiftUI
import UniformTypeIdentifiers
import JustCuisineKit

/// Écran « Recettes » : recherche, filtre, menu contextuel, création, partage.
struct RecipesView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var search = ""
    @State private var filter: RecipeFilter = .all
    @State private var selectedTag: String?
    @State private var browsePath: [String] = []
    @State private var editorRequest: RecipeEditorRequest?
    @State private var showJSONImport = false
    @State private var hideBuiltIn = false
    @State private var confirmDeleteBase = false
    // Recherche par filtre avancé (tags combinés, note, temps, origine…).
    @State private var advancedFilter = RecipeFilterSet()
    @State private var showAdvancedFilter = false
    // Sélection multiple native
    @State private var selection = Set<UUID>()
    @State private var isSelecting = false
    @State private var shareItem: ShareItem?
    @State private var confirmDeleteSelected = false
    /// Libellé affiché pendant la préparation d'un partage (`nil` = aucun en
    /// cours). Vaut pour LES DEUX formats : le fichier JustCuisine d'une grosse
    /// collection demande lui aussi un vrai temps d'encodage, et sans retour
    /// visuel l'app semblait figée — c'était le « freeze » du premier partage.
    @State private var sharePreparationLabel: String?
    /// Message d'échec d'un partage (fichier impossible à écrire…).
    @State private var shareError: String?

    enum RecipeFilter: String, CaseIterable, Identifiable {
        case all = "Toutes", favorites = "Favoris", archived = "Archivées"
        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .all: return String(localized: "Toutes")
            case .favorites: return String(localized: "Favoris")
            case .archived: return String(localized: "Archivées")
            }
        }
    }

    /// Recettes visées par un partage : la sélection en mode sélection, sinon la vue filtrée.
    private var selectedRecipes: [Recipe] { filtered.filter { selection.contains($0.id) } }

    var body: some View {
        Group {
            if isSelecting { selectionList } else { browsingList }
        }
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
                .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: sharePreparationLabel)
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Rechercher une recette")
        .navigationDestination(for: UUID.self) { id in
            if let recipe = env.recipe(withID: id) { RecipeDetailView(recipeID: recipe.id) }
        }
        .toolbar { toolbarContent }
        .sheet(item: $editorRequest) { RecipeEditorView(request: $0) }
        .sheet(isPresented: $showJSONImport) { ImportRecipeJSONSheet() }
        .sheet(item: $shareItem) { ShareSheet(items: $0.urls) }
        .sheet(isPresented: $showAdvancedFilter) {
            RecipeFilterSheet(
                filter: $advancedFilter,
                title: String(localized: "Filtres avancés"),
                footer: String(localized: "Combine tags, note, temps de préparation, origine et conservation pour affiner la recherche. Ex. : sandwichs ≤ 5 min, hors recettes de base, se mangeant sans avoir été conservés au frigo.")
            )
        }
        .confirmationDialog("Supprimer toutes les recettes de base ?",
                            isPresented: $confirmDeleteBase, titleVisibility: .visible) {
            Button("Supprimer les recettes de base", role: .destructive) { env.deleteBuiltInRecipes() }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Vos recettes personnelles sont conservées. Cette action est irréversible.")
        }
        .confirmationDialog(String(format: String(localized: "Supprimer %ld recette(s) ?"), selection.count),
                            isPresented: $confirmDeleteSelected, titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) { deleteSelected() }
            Button("Annuler", role: .cancel) {}
        }
        .alert("Partage impossible", isPresented: Binding(
            get: { shareError != nil }, set: { if !$0 { shareError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(shareError ?? "") }
    }

    // MARK: - Liste de navigation (mode normal, identique à l'ancienne — cliquable)

    private var browsingList: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                Picker("Filtre", selection: $filter) {
                    ForEach(RecipeFilter.allCases) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                tagBar
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 4)

            List {
                ForEach(filtered) { recipe in
                    NavigationLink(value: recipe.id) {
                        RecipeRow(recipe: recipe)
                    }
                    .contextMenu { contextMenu(for: recipe) }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) { env.deleteRecipe(recipe.id) } label: {
                            Label("Supprimer", systemImage: "trash")
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
        }
    }

    // MARK: - Liste de sélection (cercles + glissement à deux doigts natifs)

    private var selectionList: some View {
        List(selection: $selection) {
            ForEach(filtered) { recipe in
                RecipeRow(recipe: recipe).tag(recipe.id)
            }
        }
        .listStyle(.insetGrouped)
        .environment(\.editMode, .constant(.active))
    }

    // MARK: - Barre d'outils (modes normal / sélection)

    @ToolbarContentBuilder private var toolbarContent: some ToolbarContent {
        if isSelecting {
            ToolbarItem(placement: .topBarLeading) {
                Button("Terminé") { exitSelection() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { shareSelected(.json) } label: { Label("Partager (JustCuisine)", systemImage: "square.and.arrow.up.on.square") }
                    Button { shareSelected(.pdf) } label: { Label("Partager en PDF", systemImage: "doc.richtext") }
                } label: { Image(systemName: "square.and.arrow.up") }
                .disabled(selection.isEmpty || sharePreparationLabel != nil)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) { confirmDeleteSelected = true } label: { Image(systemName: "trash") }
                    .disabled(selection.isEmpty)
            }
        } else {
            ToolbarItem(placement: .topBarLeading) {
                Menu {
                    Button { shareVisible(.json) } label: { Label("Partager (JustCuisine)", systemImage: "square.and.arrow.up.on.square") }
                    Button { shareVisible(.pdf) } label: { Label("Partager en PDF", systemImage: "doc.richtext") }
                } label: { Image(systemName: "square.and.arrow.up") }
                .disabled(filtered.isEmpty || sharePreparationLabel != nil)
                .accessibilityLabel("Partager les recettes")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showAdvancedFilter = true } label: {
                        Label(
                            advancedFilter.isEmpty ? String(localized: "Filtres avancés…") : String(format: String(localized: "Filtres avancés… (%ld)"), advancedFilter.activeCriteriaCount),
                            systemImage: "line.3.horizontal.decrease.circle")
                    }
                    if !advancedFilter.isEmpty {
                        Button(role: .destructive) { advancedFilter = RecipeFilterSet() } label: {
                            Label("Effacer les filtres avancés", systemImage: "xmark.circle")
                        }
                    }
                    Divider()
                    Button { enterSelection() } label: { Label("Sélectionner", systemImage: "checkmark.circle") }
                    if env.recipes.contains(where: { $0.isBuiltIn }) {
                        Divider()
                        Button {
                            hideBuiltIn.toggle()
                        } label: {
                            Label(hideBuiltIn ? "Afficher les recettes de base" : "Masquer les recettes de base",
                                  systemImage: hideBuiltIn ? "eye" : "eye.slash")
                        }
                        Button(role: .destructive) { confirmDeleteBase = true } label: {
                            Label("Supprimer les recettes de base", systemImage: "trash")
                        }
                    }
                } label: { Image(systemName: advancedFilter.isEmpty ? "ellipsis.circle" : "ellipsis.circle.fill") }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { editorRequest = .create() } label: {
                        Label("Créer manuellement", systemImage: "square.and.pencil")
                    }
                    Button { showJSONImport = true } label: {
                        Label("Importer un JSON…", systemImage: "curlybraces")
                    }
                } label: { Image(systemName: "plus") }
                .accessibilityLabel("Ajouter une recette")
            }
        }
    }

    // MARK: - Sélection & partage

    private func enterSelection(preselect id: UUID? = nil) {
        selection = id.map { [$0] } ?? []
        withAnimation { isSelecting = true }
    }

    private func exitSelection() {
        withAnimation { isSelecting = false }
        selection = []
    }

    private func deleteSelected() {
        for id in selection { env.deleteRecipe(id) }
        exitSelection()
    }

    private enum ShareFormat { case json, pdf }

    private func shareVisible(_ format: ShareFormat) { Task { await share(filtered, format: format) } }

    private func shareSelected(_ format: ShareFormat) { Task { await share(selectedRecipes, format: format) } }

    /// LES DEUX formats sont préparés de façon asynchrone, avec un indicateur de
    /// chargement : PDF (une page par recette, potentiellement des dizaines) comme
    /// fichier JustCuisine (encodage JSON de toutes les recettes et de leurs
    /// ingrédients). Sans ça, l'app se figeait pendant toute la préparation et
    /// paraissait avoir planté — d'autant plus au tout premier partage, où iOS
    /// initialise en plus la feuille de partage (AirDrop & co).
    ///
    /// Si la préparation échoue (disque plein, encodage impossible), on le DIT :
    /// avant, le bouton ne faisait simplement rien, sans la moindre explication.
    @MainActor private func share(_ recipesToShare: [Recipe], format: ShareFormat) async {
        guard !recipesToShare.isEmpty else { return }
        let title = selectedTag ?? (recipesToShare.count == 1 ? recipesToShare[0].name : String(localized: "JustCuisine-recettes"))
        defer { sharePreparationLabel = nil }

        switch format {
        case .json:
            sharePreparationLabel = String(localized: "Préparation du fichier…")
            let collection = env.makeRecipeCollection(recipes: recipesToShare, title: selectedTag)
            guard let url = await RecipeShareFiles.writeCollection(collection, filename: title) else {
                shareError = String(localized: "Impossible de préparer le fichier de partage. Vérifiez l'espace disponible sur l'appareil.")
                return
            }
            shareItem = ShareItem(urls: [url])
        case .pdf:
            sharePreparationLabel = String(localized: "Génération du PDF…")
            guard let data = await RecipePDFRenderer.makePDF(recipes: recipesToShare, nameFor: { env.ingredientName($0) }),
                  let url = await RecipeShareFiles.writePDF(data, filename: title) else {
                shareError = String(localized: "Impossible de générer le PDF. Vérifiez l'espace disponible sur l'appareil.")
                return
            }
            shareItem = ShareItem(urls: [url])
        }
    }

    // MARK: - Barre de tags hiérarchique (drill-down façon Bear)

    @ViewBuilder private var tagBar: some View {
        if !env.allTags.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    TagChip(
                        label: browsePath.isEmpty ? String(localized: "Tous") : "‹ " + browsePath.joined(separator: "/"),
                        systemImage: browsePath.isEmpty ? "tray.full" : "chevron.left",
                        selected: browsePath.isEmpty && selectedTag == nil
                    ) { goUp() }

                    ForEach(childSegments, id: \.self) { segment in
                        let full = fullPath(segment)
                        TagChip(
                            label: segment,
                            systemImage: SystemTag.isSystem(full) ? SystemTag.icon(for: full) : "tag",
                            selected: selectedTag == full,
                            showChevron: hasChildren(full)
                        ) { selectSegment(segment) }
                    }

                    if childSegments.isEmpty && (!search.isEmpty || !advancedFilter.isEmpty) {
                        Text(search.isEmpty ? "Aucun tag pour ce filtre" : "Aucun tag pour « \(search) »")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    /// Recettes prises en compte pour la barre de tags : mêmes critères que la
    /// recherche/filtre principaux (recherche texte, favoris/archivées, recettes
    /// de base masquées, filtres avancés) mais SANS le tag sélectionné lui-même —
    /// sinon on perdrait les segments de son propre sous-arbre en drill-down.
    /// Sert à ne proposer que les tags réellement pertinents pendant une
    /// recherche, au lieu de toujours afficher tout le référentiel de tags.
    private var recipesForTagBar: [Recipe] {
        env.recipes
            .filter { recipe in
                switch filter {
                case .all: return !recipe.isArchived
                case .favorites: return recipe.isFavorite && !recipe.isArchived
                case .archived: return recipe.isArchived
                }
            }
            .filter { !hideBuiltIn || !$0.isBuiltIn }
            .filter { env.recipe($0, matchesSearch: search) }
            .filter { advancedFilter.isEmpty || advancedFilter.matches($0, effectiveTags: env.effectiveTags($0)) }
    }

    /// Tags effectifs portés par les recettes actuellement en lice (voir
    /// `recipesForTagBar`) — c'est ce sous-ensemble, et non `env.allTags`, qui
    /// détermine quels segments de la barre de tags sont proposés.
    ///
    /// Pendant une recherche texte, une recette peut matcher par son NOM (ex.
    /// « sandwich ») tout en portant plein d'autres tags sans rapport (ex.
    /// « froid », « végétarien »…) : si on affichait tous ses tags, la barre
    /// serait encombrée de puces hors-sujet et noierait celle qu'on cherche
    /// réellement. On ne garde donc, tant qu'il y a du texte, que les tags qui
    /// matchent eux-mêmes la recherche — les tags système (Non noté, Ajout
    /// récent) restent visibles dans tous les cas : ce sont des repères de
    /// navigation, pas des résultats de recherche.
    private var scopedTags: [String] {
        let effective = Set(recipesForTagBar.flatMap { env.effectiveTags($0) })
        guard !search.isEmpty else { return effective.sorted() }
        return effective
            .filter { SystemTag.isSystem($0) || $0.localizedCaseInsensitiveContains(search) }
            .sorted()
    }

    /// Segments enfants immédiats du niveau courant. Sans recherche en cours :
    /// ordre alphabétique (comme avant). Pendant une recherche : trié par
    /// pertinence — le segment qui matche le mieux le texte tapé en premier
    /// (juste après la puce « Tous »), puis les correspondances plus vagues,
    /// et les tags système (Non noté, Ajout récent) toujours en dernier à
    /// droite puisqu'ils ne sont pas des résultats de recherche.
    private var childSegments: [String] {
        let prefix = browsePath.isEmpty ? "" : browsePath.joined(separator: "/") + "/"
        var segments = Set<String>()
        for tag in scopedTags {
            if browsePath.isEmpty {
                let first = tag.split(separator: "/", maxSplits: 1).first.map(String.init) ?? tag
                if !first.isEmpty { segments.insert(first) }
            } else if tag.hasPrefix(prefix) {
                let rest = String(tag.dropFirst(prefix.count))
                let seg = rest.split(separator: "/", maxSplits: 1).first.map(String.init) ?? rest
                if !seg.isEmpty { segments.insert(seg) }
            }
        }
        guard !search.isEmpty else { return segments.sorted() }
        return segments.sorted { lhs, rhs in
            let lScore = searchRelevance(ofSegment: lhs)
            let rScore = searchRelevance(ofSegment: rhs)
            if lScore != rScore { return lScore < rScore }
            return lhs.localizedCaseInsensitiveCompare(rhs) == .orderedAscending
        }
    }

    /// Score de pertinence d'un segment vis-à-vis de la recherche en cours
    /// (plus petit = plus pertinent = plus à gauche). Un tag système obtient
    /// toujours le score le plus faible en pertinence (donc relégué à
    /// droite) : ce sont des repères de navigation fixes, pas des résultats.
    private func searchRelevance(ofSegment segment: String) -> Int {
        let full = fullPath(segment)
        if SystemTag.isSystem(full) { return .max }
        if segment.localizedCaseInsensitiveCompare(search) == .orderedSame { return 0 }
        if let range = segment.range(of: search, options: [.caseInsensitive]), range.lowerBound == segment.startIndex {
            return 1
        }
        if segment.localizedCaseInsensitiveContains(search) { return 2 }
        // Le segment lui-même ne matche pas le texte : seul un tag descendant
        // (plus profond dans la hiérarchie) matche — on le montre, mais après.
        return 3
    }

    private func fullPath(_ segment: String) -> String {
        (browsePath + [segment]).joined(separator: "/")
    }

    private func hasChildren(_ full: String) -> Bool {
        scopedTags.contains { $0.hasPrefix(full + "/") }
    }

    private func selectSegment(_ segment: String) {
        let full = fullPath(segment)
        if hasChildren(full) {
            browsePath.append(segment)          // on entre dans le tag
            selectedTag = full                  // et on filtre par ce tag (+ descendants)
        } else {
            let parent = browsePath.isEmpty ? nil : browsePath.joined(separator: "/")
            selectedTag = (selectedTag == full) ? parent : full   // feuille : (dé)sélection
        }
    }

    private func goUp() {
        if browsePath.isEmpty {
            selectedTag = nil
        } else {
            browsePath.removeLast()
            selectedTag = browsePath.isEmpty ? nil : browsePath.joined(separator: "/")
        }
    }

    private var filtered: [Recipe] {
        env.recipes
            .filter { recipe in
                switch filter {
                case .all: return !recipe.isArchived
                case .favorites: return recipe.isFavorite && !recipe.isArchived
                case .archived: return recipe.isArchived
                }
            }
            .filter { !hideBuiltIn || !$0.isBuiltIn }
            .filter { env.recipe($0, matchesSearch: search) }
            .filter { recipe in
                guard let tag = selectedTag else { return true }
                return env.recipe(recipe, hasTag: tag)
            }
            .filter { advancedFilter.isEmpty || advancedFilter.matches($0, effectiveTags: env.effectiveTags($0)) }
            .sorted { $0.name < $1.name }
    }

    @ViewBuilder private func contextMenu(for recipe: Recipe) -> some View {
        Button { enterSelection(preselect: recipe.id) } label: {
            Label("Sélectionner", systemImage: "checkmark.circle")
        }
        Divider()
        Button { editorRequest = .edit(recipe, recipe.activeVariant) } label: {
            Label("Modifier", systemImage: "pencil")
        }
        Button { editorRequest = .decline(recipe, from: recipe.activeVariant) } label: {
            Label("Décliner (A/B)", systemImage: "plus.square.on.square")
        }
        Button {
            env.saveRecipe(recipe.with(isFavorite: !recipe.isFavorite))
        } label: {
            Label(recipe.isFavorite ? "Retirer des favoris" : "Favori", systemImage: "star")
        }
        Button {
            env.saveRecipe(recipe.with(isArchived: !recipe.isArchived))
        } label: {
            Label(recipe.isArchived ? "Désarchiver" : "Archiver", systemImage: "archivebox")
        }
        Button(role: .destructive) { env.deleteRecipe(recipe.id) } label: {
            Label("Supprimer", systemImage: "trash")
        }
    }
}

private struct RecipeRow: View {
    @Environment(AppEnvironment.self) private var env
    let recipe: Recipe

    var body: some View {
        let v = recipe.activeVariant
        return HStack(spacing: 12) {
            RecipeThumbnail(recipe: recipe)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(recipe.name).font(.subheadline).bold()
                    if recipe.isFavorite { Image(systemName: "star.fill").font(.caption2).foregroundStyle(.yellow) }
                    if recipe.isBuiltIn {
                        Text("Base")
                            .font(.caption2.bold())
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Theme.accentSoft)
                            .foregroundStyle(Theme.accent)
                            .clipShape(Capsule())
                    }
                }
                Text(subtitle(v)).font(.caption).foregroundStyle(.secondary)
                if !recipe.tags.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(recipe.tags.sorted().prefix(3), id: \.self) { tag in
                            Text(tag)
                                .font(.caption2)
                                .padding(.horizontal, 6).padding(.vertical, 1)
                                .background(Theme.accentSoft)
                                .foregroundStyle(Theme.accent)
                                .clipShape(Capsule())
                        }
                    }
                }
            }
        }
    }

    private func subtitle(_ v: RecipeVariant) -> String {
        var parts = ["\(v.effectiveActivePrep.display) \(String(localized: "actif"))"]
        if !v.constraints.requiredEquipment.isEmpty {
            parts.append(v.constraints.requiredEquipment.map { $0.displayName.lowercased() }.sorted().joined(separator: ", "))
        }
        if recipe.variants.count > 1 { parts.append("\(recipe.variants.count) versions") }
        return parts.joined(separator: " · ")
    }
}

/// Puce de tag cliquable (filtre par tag, style Bear). Interne (non
/// `private`) : réutilisée par `RecipeFilterSheet` pour les puces de temps.
struct TagChip: View {
    let label: String
    var systemImage: String = "tag"
    let selected: Bool
    var showChevron: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                Text(label)
                if showChevron {
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).opacity(0.7)
                }
            }
            .font(.caption).bold()
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(selected ? Theme.accent : Theme.accentSoft)
            .foregroundStyle(selected ? Color.white : Theme.accent)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
