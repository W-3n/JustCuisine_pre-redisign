import SwiftUI
import JustCuisineKit

/// Feuille de filtre avancé (tags, combinaisons, note, temps, origine,
/// conservation, favoris). Réutilisée à trois endroits :
///  • recherche de l'onglet Recettes (filtre ponctuel),
///  • remplacement d'un repas (même filtre ponctuel, dans `EditMealSheet`),
///  • filtre du menu de la semaine (persisté, dans les réglages).
///
/// Design volontairement simple (formulaire natif) : la refonte visuelle de
/// l'onglet Recettes est prévue pour une itération ultérieure.
struct RecipeFilterSheet: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @Binding var filter: RecipeFilterSet
    /// Titre adapté au contexte d'ouverture.
    var title: String = String(localized: "Filtres avancés")
    /// Texte d'aide additionnel affiché en pied de feuille (contexte-dépendant).
    var footer: String?

    private static let activeTimePresets = [5, 15, 30, 45, 60]
    private static let totalTimePresets = [15, 30, 45, 60, 90, 120]

    var body: some View {
        NavigationStack {
            Form {
                tagsSection(label: String(localized: "Tags à inclure"), selection: includeBinding, excluding: filter.excludeTags)
                if filter.includeTags.count > 1 {
                    Section {
                        Picker("Combinaison", selection: $filter.tagMatchMode) {
                            Text("Au moins un").tag(TagMatchMode.any)
                            Text("Tous").tag(TagMatchMode.all)
                        }
                        .pickerStyle(.segmented)
                    } footer: {
                        Text("« Tous » : la recette doit porter chacun des tags sélectionnés. « Au moins un » : un seul suffit.")
                    }
                }
                tagsSection(label: String(localized: "Tags à exclure"), selection: excludeBinding, excluding: filter.includeTags)

                Section("Note minimale") {
                    starPicker
                }

                Section {
                    timePicker(selection: $filter.maxActiveMinutes, presets: Self.activeTimePresets)
                } header: {
                    Text("Temps actif")
                } footer: {
                    Text("Temps où vous êtes aux fourneaux (hors cuisson/attente passive).")
                }

                Section {
                    timePicker(selection: $filter.maxTotalMinutes, presets: Self.totalTimePresets)
                } header: {
                    Text("Temps total (temps de prod)")
                } footer: {
                    Text("Temps actif + attente/cuisson passive, du début à l'assiette. Combinable avec le temps actif : les deux critères s'appliquent ensemble.")
                }

                Section("Origine") {
                    Picker("Origine", selection: $filter.origin) {
                        Text("Toutes").tag(RecipeOrigin.any)
                        Text("Recettes de base").tag(RecipeOrigin.builtInOnly)
                        Text("Recettes personnelles").tag(RecipeOrigin.customOnly)
                    }
                    .pickerStyle(.inline)
                }

                Section {
                    Toggle("Peut se manger sans avoir été conservée au frigo", isOn: $filter.excludeRequiresRefrigeration)
                    Toggle("Peut se manger froide (sans réchauffage)", isOn: $filter.requireCanBeEatenCold)
                    Toggle("Favoris uniquement", isOn: $filter.favoritesOnly)
                } header: {
                    Text("Conservation & favoris")
                }

                if let footer {
                    Section { Text(footer).font(.footnote).foregroundStyle(.secondary) }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Réinitialiser", role: .destructive) { filter = RecipeFilterSet() }
                        .disabled(filter.isEmpty)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Terminé") { dismiss() }
                }
            }
        }
    }

    // MARK: - Tags (inclusion / exclusion)

    @ViewBuilder
    private func tagsSection(label: String, selection: Binding<Set<String>>, excluding other: Set<String>) -> some View {
        Section(label) {
            if env.allTags.isEmpty {
                Text("Aucun tag pour l'instant.").font(.footnote).foregroundStyle(.secondary)
            } else {
                ForEach(env.allTags, id: \.self) { tag in
                    let disabled = other.contains(tag)
                    Button {
                        toggle(tag, in: selection)
                    } label: {
                        HStack {
                            Image(systemName: SystemTag.isSystem(tag) ? SystemTag.icon(for: tag) : "tag")
                                .foregroundStyle(disabled ? .secondary : Theme.accent)
                            Text(tag).foregroundStyle(disabled ? .secondary : .primary)
                            Spacer()
                            if selection.wrappedValue.contains(tag) {
                                Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                            }
                        }
                    }
                    .disabled(disabled)
                }
            }
        }
    }

    private func toggle(_ tag: String, in selection: Binding<Set<String>>) {
        if selection.wrappedValue.contains(tag) {
            selection.wrappedValue.remove(tag)
        } else {
            selection.wrappedValue.insert(tag)
        }
    }

    private var includeBinding: Binding<Set<String>> {
        Binding(get: { filter.includeTags }, set: { filter.includeTags = $0 })
    }

    private var excludeBinding: Binding<Set<String>> {
        Binding(get: { filter.excludeTags }, set: { filter.excludeTags = $0 })
    }

    // MARK: - Note minimale (étoiles)

    private var starPicker: some View {
        HStack(spacing: 10) {
            Button {
                filter.minRating = nil
            } label: {
                Text("Aucune")
                    .font(.caption).bold()
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(filter.minRating == nil ? Theme.accent : Theme.accentSoft)
                    .foregroundStyle(filter.minRating == nil ? Color.white : Theme.accent)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)

            ForEach(1...5, id: \.self) { n in
                Button {
                    filter.minRating = (filter.minRating == n) ? nil : n
                } label: {
                    Image(systemName: (filter.minRating ?? 0) >= n ? "star.fill" : "star")
                        .foregroundStyle((filter.minRating ?? 0) >= n ? .yellow : .secondary)
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
    }

    // MARK: - Temps (actif et/ou total, indépendants et cumulables)

    /// Puces de temps réutilisables (temps actif OU temps total selon le
    /// binding fourni). Les deux peuvent être réglés en même temps : un
    /// filtre applique alors les deux bornes simultanément (ET logique).
    private func timePicker(selection: Binding<Int?>, presets: [Int]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                TagChip(label: String(localized: "Aucun"), systemImage: "infinity", selected: selection.wrappedValue == nil) {
                    selection.wrappedValue = nil
                }
                ForEach(presets, id: \.self) { minutes in
                    TagChip(
                        label: "≤ \(TimeSpan(minutes).display)",
                        systemImage: "timer",
                        selected: selection.wrappedValue == minutes
                    ) {
                        selection.wrappedValue = (selection.wrappedValue == minutes) ? nil : minutes
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }
}
